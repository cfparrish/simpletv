// WHAT: when a card moves between Continue Watching and Finished or moved
// on, over a fake platform bridge with the real tracker, history and
// Continue Watching repository: a movie its app lists at 95 percent is
// Finished at once and a pause short of that is not; a row its app drops is
// held in Continue Watching for a day, then Stopped where it was (a movie
// dropped near its end is Finished at once, a show whose last episode was
// seen there is Caught up); a next episode under a new row or a slightly
// different name moves nothing; a card in Finished goes back to Continue
// Watching when its app lists something new for it (the title again, another
// episode, the title played on; a show on its newest episode comes back with
// the next one, wherever its app last saved the place), and a finished movie
// listed again at its end stays; a short start is moved on a week after it
// was first seen; an
// app's rows vanishing together move nothing; where a row got to while
// another app was in front counts; entries older versions stored are judged
// again; one title keeps one Finished card; a Finished movie played again
// comes back even as a short start; and through the controller (one look at
// a time, so a card leaving Finished shows at once), the viewer's own move,
// the move back (held by Simple TV when the app no longer lists the title,
// even with the show in Finished under another row), Remove and Play (with
// the TV's search when the app refuses its link).
// WHY: titles kept landing in Finished that should not have: the decision
// came five minutes after a row vanished (apps add the next episode later),
// went on progress read before the viewer pressed play, never undid a moved
// on show that came back, and counted short starts and small profile
// switches; and a card there could neither play nor go back.
// USED BY: lib/simple_tv/data/device_history_tracker.dart,
// lib/simple_tv/data/continue_watching_repository.dart,
// lib/simple_tv/data/local_history_repository.dart,
// lib/simple_tv/presentation/home_controller.dart (moveToFinished,
// moveBackToContinue, removeFromFinished, playFinished, observing while
// away), lib/simple_tv/presentation/cards/history_card.dart (label).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/cards/history_card.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _minute = 60000;

void main() {
  test('a movie its app lists at 95 percent is Finished at once; a pause '
      'short of that stays in Continue Watching', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Credits Rolling', position: 95, duration: 100),
      _row(2, 'Paused Late', position: 186, duration: 200),
    ];
    await world.pass();

    final rows = await world.shown();
    expect(rows.continueWatching, ['Paused Late']);
    expect(rows.finished, ['Credits Rolling']);
    final entry = (await world.history.loadItems()).single;
    expect(entry.disposition, LocalDisposition.finished);
    expect(entry.byViewer, isFalse);
    expect(entry.listed, isTrue);
  });

  test("a movie in its last ten minutes is in its credits: Finished; one "
      'with twenty minutes left is paused', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Seven Minutes Left', position: 82.8, duration: 90),
      _row(2, 'Twenty Minutes Left', position: 85.9, duration: 107.4),
      _row(3, 'Short Special', position: 44, duration: 52.6),
    ];
    await world.pass();
    final shown = await world.shown();
    expect(shown.finished, ['Seven Minutes Left']);
    expect(shown.continueWatching,
        unorderedEquals(['Twenty Minutes Left', 'Short Special']),
        reason: 'the special has under ten minutes left but is 84 percent in');
  });

  test('a row its app drops is held in Continue Watching for a day, then '
      'Stopped where it was', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Paused Film', position: 30, duration: 100),
    ];
    await world.pass();
    world.rows = [];
    await world.pass();

    var shown = await world.shown();
    expect(shown.continueWatching, ['Paused Film']);
    expect(shown.kept, ['Paused Film'], reason: 'Simple TV holds the card');
    expect(shown.finished, isEmpty);

    world.advance(const Duration(hours: 23));
    await world.pass();
    expect((await world.shown()).continueWatching, ['Paused Film']);

    world.advance(const Duration(hours: 2));
    await world.pass();
    shown = await world.shown();
    expect(shown.continueWatching, isEmpty);
    expect(shown.finished, ['Paused Film']);
    final entry = (await world.history.loadItems()).single;
    expect(entry.disposition, LocalDisposition.stopped);
    expect(entry.listed, isFalse);
    expect(HistoryCard.label(entry), 'Stopped with 1 h 10 min left');
  });

  test('a movie its app drops near its end is Finished at once', () async {
    final world = await _World.create();
    world.rows = [_row(1, 'Long Credits', position: 182, duration: 200)];
    await world.pass();
    expect((await world.shown()).continueWatching, ['Long Credits'],
        reason: 'listed at 91 percent with 18 minutes left, it may be paused');

    world.rows = [];
    await world.pass();
    final shown = await world.shown();
    expect(shown.continueWatching, isEmpty);
    expect(shown.finished, ['Long Credits']);
    expect(
      (await world.history.loadItems()).single.disposition,
      LocalDisposition.finished,
    );
  });

  test('a show whose last episode was seen at its end is Caught up after a '
      'day with no next episode; a new episode brings it back', () async {
    final world = await _World.create();
    world.rows = [
      _row(40, 'Series', position: 95, duration: 100, season: 2, episode: 8),
    ];
    await world.pass();
    world.rows = [];
    await world.pass();
    expect((await world.shown()).kept, ['Series']);

    world.advance(const Duration(hours: 25));
    await world.pass();
    var shown = await world.shown();
    expect(shown.finished, ['Series']);
    final entry = (await world.history.loadItems()).single;
    expect(entry.disposition, LocalDisposition.caughtUp);
    expect(HistoryCard.label(entry), 'Caught up');

    world.rows = [
      _row(41, 'Series',
          position: 0, duration: 100, season: 3, episode: 1, kind: 2),
    ];
    await world.pass();
    shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(shown.continueWatching, ['Series']);
  });

  test("a show on its newest episode comes back when its app lists the next "
      "one, wherever the app last saved the place", () async {
    // The shapes two apps publish: Paramount+ saved 1:42 of a 54-minute
    // episode and then dropped the row once it was watched (so Simple TV
    // filed it Stopped); HBO Max dropped a row seen at its end (Caught up). Each lists the next episode as a new row, and HBO Max's
    // new-episode row has no place at all.
    final world = await _World.create();
    world.rows = [
      _row(1, 'Dexter: Resurrection',
          package: 'paramount', position: 1.7, duration: 54, season: 2,
          episode: 8),
      _row(2, "Harry Potter and the Philosopher's Stone",
          package: 'hbo', position: 62.5, duration: 62.75, season: 1,
          episode: 2, kind: 1),
    ];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();
    final labels = {
      for (final entry in await world.history.loadItems())
        entry.title: HistoryCard.label(entry),
    };
    expect(labels, {
      'Dexter: Resurrection': 'Stopped at S2 · E8',
      "Harry Potter and the Philosopher's Stone": 'Caught up',
    });

    world.advance(const Duration(days: 6));
    world.rows = [
      _row(3, 'Dexter: Resurrection',
          package: 'paramount', position: 0, duration: 55, season: 2,
          episode: 9, kind: 1),
      {
        ..._row(4, "Harry Potter and the Philosopher's Stone",
            package: 'hbo', duration: 60, season: 1, episode: 3, kind: 2),
        'positionMillis': null,
      },
    ];
    await world.pass();
    final shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(
      shown.continueWatching,
      unorderedEquals(
          ['Dexter: Resurrection', "Harry Potter and the Philosopher's Stone"]),
    );
    expect(shown.kept, isEmpty, reason: "the apps' own rows, not held cards");
  });

  test('a next episode under a new row, or a slightly different name, moves '
      'nothing', () async {
    final world = await _World.create();
    world.rows = [
      _row(50, 'Series', position: 40, duration: 100, season: 1, episode: 4),
    ];
    await world.pass();
    world.rows = [
      _row(51, 'Series (4K UHD)',
          position: 0, duration: 100, season: 1, episode: 5, kind: 1),
    ];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();

    final shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(shown.continueWatching, ['Series (4K UHD)']);
    expect(shown.kept, isEmpty, reason: 'the new row carries the show on');
  });

  test('a Stopped title goes back to Continue Watching when its app lists it '
      'again; a finished movie listed again at its end stays', () async {
    final world = await _World.create();
    final stopped = _row(1, 'Came Back', position: 30, duration: 100);
    world.rows = [stopped, _row(2, 'Seen Through', position: 95, duration: 100)];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();
    expect((await world.shown()).finished,
        unorderedEquals(['Came Back', 'Seen Through']));

    world.rows = [stopped, _row(2, 'Seen Through', position: 96, duration: 100)];
    await world.pass();
    final shown = await world.shown();
    expect(shown.continueWatching, ['Came Back']);
    expect(shown.finished, ['Seen Through']);
  });

  test('a short start is left out of Continue Watching and moved on a week '
      'after it was first seen, listed or not', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Quick Look', position: 0.5, duration: 100),
      _row(2, 'Pilot Peek',
          position: 0.5,
          duration: 45,
          season: 1,
          episode: 1,
          package: 'other'),
    ];
    await world.pass();
    expect((await world.shown()).continueWatching, isEmpty);

    world.rows = [world.rows.first];
    world.advance(const Duration(days: 3));
    await world.pass();
    expect((await world.shown()).finished, isEmpty);
    expect((await world.shown()).kept, isEmpty,
        reason: 'a dropped short start is not held either');

    world.advance(const Duration(days: 4, minutes: 1));
    await world.pass();
    final shown = await world.shown();
    expect(shown.finished, unorderedEquals(['Quick Look', 'Pilot Peek']));
    expect(
      (await world.history.loadItems()).map((entry) => entry.disposition),
      everyElement(LocalDisposition.gaveUp),
    );

    // Watched on past two minutes: a normal card again.
    world.rows = [
      _row(1, 'Quick Look', position: 5, duration: 100),
    ];
    await world.pass();
    expect((await world.shown()).continueWatching, ['Quick Look']);
  });

  test("an app's rows vanishing together move nothing, and come back as they "
      'were', () async {
    final world = await _World.create();
    final profile = [
      _row(30, 'Profile One', package: 'profile'),
      _row(31, 'Profile Two', package: 'profile'),
    ];
    world.rows = [...profile, _row(20, 'Single', package: 'one')];
    await world.pass();
    world.rows = [];
    await world.pass();
    expect((await world.shown()).kept, ['Single'],
        reason: 'held rows of a reset are not shown');
    world.advance(const Duration(days: 2));
    await world.pass();
    expect((await world.shown()).finished, ['Single']);

    world.rows = profile;
    await world.pass();
    final shown = await world.shown();
    expect(shown.continueWatching, unorderedEquals(['Profile One', 'Profile Two']));
    expect(shown.finished, ['Single']);
  });

  test('held rows that never come back are forgotten, and do not make the '
      "app's next single drop look like another reset", () async {
    final world = await _World.create();
    world.rows = [
      _row(30, 'Profile One', package: 'profile'),
      _row(31, 'Profile Two', package: 'profile'),
      _row(32, 'Profile Three', package: 'profile'),
    ];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.advance(const Duration(days: 8));
    await world.pass();
    expect(await world.history.loadItems(), isEmpty);

    world.rows = [_row(33, 'Profile Later', package: 'profile')];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();
    expect((await world.shown()).finished, ['Profile Later']);
  });

  test('where a row got to while another app was in front decides how it '
      'ends', () async {
    final world = await _World.create();
    world.rows = [_row(1, 'Watched Away', position: 20, duration: 100)];
    await world.pass();
    world.rows = [_row(1, 'Watched Away', position: 93, duration: 100)];
    await world.tracker.observe();
    world.rows = [];
    await world.pass();

    expect((await world.shown()).finished, ['Watched Away']);
    expect(
      (await world.history.loadItems()).single.disposition,
      LocalDisposition.finished,
    );
  });

  test('entries older versions stored are judged again from the rows the '
      "apps list now; the viewer's own keep their place", () async {
    final world = await _World.create(initial: {
      'simple_tv.device_watch_history.movie_and_series_v2': true,
      'simple_tv.local_history.v1': [
        _legacy('service:1', 'Old Guess', byViewer: false),
        _legacy('service:2', 'Old Move', byViewer: true),
        _legacy('service:3', 'Gone Long Ago', byViewer: false),
      ],
      'simple_tv.local_history_removed.v1': ['service:9'],
    });
    world.rows = [
      _row(1, 'Old Guess', position: 50, duration: 100),
      _row(2, 'Old Move', position: 40, duration: 100),
    ];
    await world.pass();

    final shown = await world.shown();
    expect(shown.continueWatching, ['Old Guess']);
    expect(shown.finished, unorderedEquals(['Old Move', 'Gone Long Ago']));
    final move = (await world.history.loadItems())
        .firstWhere((entry) => entry.title == 'Old Move');
    expect(move.listed, isTrue);
    expect(move.position, const Duration(minutes: 40));
    expect(
      world.preferences.getStringList('simple_tv.local_history_removed.v1'),
      isNull,
      reason: 'the old removals list is retired',
    );
  });

  test('a Finished movie played again from the start comes back, and is not '
      'hidden as a short start', () async {
    final world = await _World.create();
    world.rows = [_row(1, 'Seen Again', position: 96, duration: 100)];
    await world.pass();
    expect((await world.shown()).finished, ['Seen Again']);

    world.rows = [_row(1, 'Seen Again', position: 1, duration: 100)];
    await world.pass();
    var shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(shown.continueWatching, ['Seen Again']);

    world.advance(const Duration(days: 8));
    await world.pass();
    shown = await world.shown();
    expect(shown.continueWatching, ['Seen Again'],
        reason: 'not moved on a week later either');
    expect(shown.finished, isEmpty);
  });

  test('a title its app lists again under a new row stays one Finished card',
      () async {
    final world = await _World.create();
    world.rows = [_row(1, 'One Film', position: 96, duration: 100)];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.rows = [_row(2, 'One Film', position: 97, duration: 100)];
    await world.pass();

    final entries = await world.history.loadItems();
    expect(entries.map((entry) => entry.id), ['service:2']);
    expect(entries.single.disposition, LocalDisposition.finished);
    expect((await world.shown()).continueWatching, isEmpty);
  });

  test('a movie the viewer moved on from, later played to its end, is '
      'Finished', () async {
    final world = await _World.create();
    world.rows = [_row(1, 'Later Seen', position: 40, duration: 100)];
    await world.pass();
    await world.history.saveDisposition(
      (await world.continueWatching.loadItems()).single,
      LocalDisposition.gaveUp,
    );
    world.rows = [_row(1, 'Later Seen', position: 97, duration: 100)];
    await world.pass();

    final entry = (await world.history.loadItems()).single;
    expect(entry.disposition, LocalDisposition.finished);
    expect(HistoryCard.label(entry), 'Finished');
  });

  test('a row an app dropped on its own keeps its count when the rest of the '
      "app's rows vanish together", () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Dropped First', package: 'app'),
      _row(2, 'Profile Two', package: 'app'),
      _row(3, 'Profile Three', package: 'app'),
    ];
    await world.pass();
    world.rows = [world.rows[1], world.rows[2]];
    await world.pass();
    world.rows = [];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();

    expect((await world.shown()).finished, ['Dropped First']);
  });

  test("an earlier version's move back carries over: the row is not moved "
      'again while its app lists it', () async {
    final world = await _World.create(initial: {
      'simple_tv.device_watch_history.movie_and_series_v2': true,
      'simple_tv.local_history_removed.v1': ['service:9'],
    });
    world.rows = [_row(9, 'Watching Again', position: 97, duration: 100)];
    await world.pass();
    await world.pass();

    final shown = await world.shown();
    expect(shown.continueWatching, ['Watching Again']);
    expect(shown.finished, isEmpty);
  });

  test('an app that names episode rows "Show - Episode" keeps one show: the '
      'next episode moves nothing', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Dexter: Resurrection - Panic Attack',
          package: 'paramount', position: 50, season: 1, episode: 9),
    ];
    await world.pass();
    final card = (await world.continueWatching.loadItems()).single;
    expect(card.title, 'Dexter: Resurrection');
    expect(card.episodeTitle, 'Panic Attack');

    world.rows = [
      _row(2, 'Dexter: Resurrection - Backseat Driver',
          package: 'paramount', position: 0, season: 1, episode: 10, kind: 1),
    ];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();
    final shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(shown.continueWatching, ['Dexter: Resurrection']);
  });

  test("an app that puts the episode's number in the show's name keeps one "
      'show', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'The Traitors S5 E3',
          package: 'peacock', position: 0, season: 5, episode: 3, kind: 1),
    ];
    await world.pass();
    expect((await world.continueWatching.loadItems()).single.title,
        'The Traitors');
    world.rows = [
      _row(2, 'The Traitors S5 E4',
          package: 'peacock', position: 0, season: 5, episode: 4, kind: 1),
    ];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();
    expect((await world.shown()).finished, isEmpty);
  });

  test('a movie its app numbers season 0 is still a movie', () async {
    final world = await _World.create();
    world.rows = [
      _row(1, 'Movie - Directors Cut',
          package: 'paramount', position: 96, season: 0, type: 0),
    ];
    await world.pass();
    final entry = (await world.history.loadItems()).single;
    expect(entry.title, 'Movie - Directors Cut', reason: 'no episode split');
    expect(entry.isEpisodic, isFalse);
    expect(entry.disposition, LocalDisposition.finished);
  });

  test('an app dropping three or more rows at once moves none of them',
      () async {
    final world = await _World.create();
    world.rows = [
      for (var id = 1; id <= 5; id++) _row(id, 'Title $id', package: 'trims'),
    ];
    await world.pass();
    world.rows = [world.rows[3], world.rows[4]];
    await world.pass();
    world.advance(const Duration(hours: 25));
    await world.pass();

    final shown = await world.shown();
    expect(shown.finished, isEmpty);
    expect(shown.continueWatching, unorderedEquals(['Title 4', 'Title 5']));
    expect(shown.kept, isEmpty);
  });

  test('entries an earlier version made from one bulk drop are cleared, and '
      'an episode per card of a "Show - Episode" app becomes one card',
      () async {
    String legacy(String id, String title, String package, String at,
            {String type = 'movie', String disposition = 'gaveUp'}) =>
        '{"id":"$id","providerName":"$package","providerPackageName":"$package",'
        '"title":"$title","intent":"fixture-intent://$id",'
        '"disposition":"$disposition","contentType":"$type",'
        '"suppressesContinueWatching":false,"recordedAt":"$at"}';
    final world = await _World.create(initial: {
      'simple_tv.device_watch_history.movie_and_series_v2': true,
      'simple_tv.local_history.v1': [
        legacy('paramount:9', 'Dexter: Resurrection - Panic Attack',
            'paramount', '2026-12-15T06:22:00.000Z',
            type: 'tvEpisode', disposition: 'caughtUp'),
        for (var index = 0; index < 11; index++)
          legacy('bulk:$index', 'Trimmed $index', 'bulk',
              '2026-12-12T22:33:${'$index'.padLeft(2, '0')}.000Z'),
        legacy('paramount:8', 'Dexter: Resurrection - Fallen', 'paramount',
            '2026-12-10T21:50:00.000Z',
            type: 'tvEpisode'),
        legacy('a:1', 'Seen One', 'a', '2026-10-25T18:39:00.000Z',
            disposition: 'finished'),
        legacy('b:1', 'Seen Two', 'b', '2026-10-25T18:39:00.000Z',
            disposition: 'finished'),
      ],
    });
    world.rows = [];
    await world.pass();

    final entries = await world.history.loadItems();
    expect(entries.map((entry) => entry.title),
        ['Dexter: Resurrection', 'Seen One', 'Seen Two']);
    expect(entries.first.disposition, LocalDisposition.caughtUp);
    expect(entries.first.episodeTitle, 'Panic Attack');
  });

  group('through the controller', () {
    test("the viewer's own move stays while the app lists the same place; "
        'playing it on, or a new episode, brings it back', () async {
      final world = await _World.create();
      world.rows = [
        _row(60, 'Drama',
            position: 20,
            duration: 45,
            season: 1,
            episode: 3),
        _row(61, 'Drama',
            position: 0,
            duration: 45,
            season: 2,
            episode: 1,
            kind: 2),
      ];
      final controller = await world.controller();
      final card = controller.continueWatching
          .firstWhere((item) => item.id == 'service:60');
      await controller.moveToFinished(card);
      await world.settle(controller);
      expect(controller.history.map((entry) => entry.id), ['service:60'],
          reason: 'the episode the app already listed is not new');
      expect(HistoryCard.label(controller.history.single),
          'Moved on at S1 · E3');

      world.rows = [
        _row(60, 'Drama',
            position: 20 + 10 / 60,
            duration: 45,
            season: 1,
            episode: 3),
        world.rows.last,
      ];
      await world.settle(controller);
      expect(controller.history, hasLength(1));

      world.rows = [
        _row(60, 'Drama',
            position: 22,
            duration: 45,
            season: 1,
            episode: 3),
        world.rows.last,
      ];
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching.map((item) => item.id),
          contains('service:60'));

      await controller.moveToFinished(controller.continueWatching
          .firstWhere((item) => item.id == 'service:60'));
      world.rows = [
        ...world.rows,
        _row(62, 'Drama',
            position: 0,
            duration: 45,
            season: 1,
            episode: 4,
            kind: 1),
      ];
      await world.settle(controller);
      expect(controller.history, isEmpty);
      controller.dispose();
    });

    test('Move back for a card its app dropped: Simple TV holds it first in '
        'Continue Watching past a day, until the app lists the title again',
        () async {
      final world = await _World.create();
      world.rows = [
        _row(70, 'Dropped Show',
            position: 10,
            duration: 40,
            season: 1,
            episode: 6),
        _row(71, 'Other Show',
            position: 5,
            duration: 40,
            season: 1,
            episode: 2,
            package: 'other',
            engagement: 9000),
      ];
      final controller = await world.controller();
      world.rows = [world.rows.last];
      await world.settle(controller);
      world.advance(const Duration(hours: 25));
      await world.settle(controller);
      expect(controller.history.map((entry) => entry.title), ['Dropped Show']);
      expect(HistoryCard.label(controller.history.single),
          'Stopped at S1 · E6');

      await controller.moveBackToContinue(controller.history.single);
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching.first.title, 'Dropped Show');
      expect(controller.continueWatching.first.kept, isTrue);
      expect(controller.continueWatching.first.episodeNumber, 6);

      world.advance(const Duration(days: 3));
      await world.settle(controller);
      expect(controller.history, isEmpty, reason: 'held until moved');
      expect(controller.continueWatching.map((item) => item.title),
          contains('Dropped Show'));

      world.rows = [
        ...world.rows,
        _row(72, 'Dropped Show',
            position: 0,
            duration: 40,
            season: 1,
            episode: 7,
            kind: 1),
      ];
      await world.settle(controller);
      final dropped = controller.continueWatching
          .where((item) => item.title == 'Dropped Show')
          .toList();
      expect(dropped.map((item) => item.id), ['service:72'],
          reason: "the app's own row takes over, once");
      expect(dropped.single.kept, isFalse);
      controller.dispose();
    });

    test('a title moves as one: both of its rows go to Finished as one card, '
        'and come back together, even after its app dropped one', () async {
      final world = await _World.create();
      world.rows = [
        _row(60, 'Drama', position: 20, duration: 45, season: 1, episode: 3),
        _row(61, 'Drama',
            position: 0, duration: 45, season: 2, episode: 1, kind: 2),
      ];
      final controller = await world.controller();
      await controller.moveToFinished(controller.continueWatching
          .firstWhere((item) => item.id == 'service:60'));
      expect(controller.continueWatching, isEmpty);
      expect(controller.history.map((item) => item.id), ['service:60'],
          reason: 'one card for the title');
      world.rows = [world.rows.last];
      await world.settle(controller);
      expect(controller.continueWatching, isEmpty);

      await controller.moveBackToContinue(controller.history.single);
      await world.settle(controller);
      world.advance(const Duration(days: 2));
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching.map((item) => item.title), ['Drama'],
          reason: 'back once, by the row its app lists');
      controller.dispose();
    });

    test('Remove clears every row of a title', () async {
      final world = await _World.create();
      world.rows = [
        _row(64, 'Twin Rows', position: 20, duration: 45, season: 1, episode: 3),
        _row(65, 'Twin Rows',
            position: 0, duration: 45, season: 2, episode: 1, kind: 2),
      ];
      final controller = await world.controller();
      await controller.moveToFinished(controller.continueWatching.first);
      await controller.removeFromFinished(controller.history.single);
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching, isEmpty);
      controller.dispose();
    });

    test('Move back for a movie its app lists at its end keeps it in '
        'Continue Watching', () async {
      final world = await _World.create();
      world.rows = [_row(80, 'Rewatch Me', position: 97, duration: 100)];
      final controller = await world.controller();
      expect(controller.history.map((entry) => entry.title), ['Rewatch Me']);

      await controller.moveBackToContinue(controller.history.single);
      await world.settle(controller);
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching.map((item) => item.title),
          ['Rewatch Me']);
      controller.dispose();
    });

    test('Remove clears a card from Finished without putting it in Continue '
        'Watching; something new from its app shows it again', () async {
      final world = await _World.create();
      world.rows = [
        _row(90, 'Cleared',
            position: 10,
            duration: 40,
            season: 1,
            episode: 2),
      ];
      final controller = await world.controller();
      await controller.moveToFinished(controller.continueWatching.single);
      await controller.removeFromFinished(controller.history.single);
      await world.settle(controller);
      expect(controller.history, isEmpty);
      expect(controller.continueWatching, isEmpty);

      world.rows = [
        _row(90, 'Cleared',
            position: 0,
            duration: 40,
            season: 1,
            episode: 3,
            kind: 1),
      ];
      await world.settle(controller);
      expect(controller.continueWatching.map((item) => item.title),
          ['Cleared']);
      expect(controller.history, isEmpty);
      controller.dispose();
    });

    test("Play opens the app's own link, and the TV's search when the app "
        'refuses it', () async {
      final world = await _World.create();
      world.rows = [_row(95, 'Play Me', position: 98, duration: 100)];
      final controller = await world.controller();
      final entry = controller.history.single;

      expect(await controller.playFinished(entry), isTrue);
      expect(world.launcher.launched, [entry.playbackIntent]);
      expect(world.services.searches, isEmpty);

      world.launcher.acceptsLinks = false;
      expect(await controller.playFinished(entry), isTrue);
      expect(world.services.searches, ['Play Me']);
      controller.dispose();
    });

    test('while another app is in front, a change to the rows is noted, not '
        'shown or judged', () async {
      final world = await _World.create();
      world.rows = [_row(1, 'Away', position: 20, duration: 100)];
      final changes = StreamController<String>();
      addTearDown(changes.close);
      final controller = await world.controller(changes: changes.stream);
      controller.suspendRefreshes();

      world.rows = [_row(1, 'Away', position: 92, duration: 100)];
      changes.add('providerContentChanged');
      await Future<void>.delayed(
          HomeController.observeDelay + const Duration(milliseconds: 50));
      await pumpEventQueue();
      expect(controller.continueWatching.single.position,
          const Duration(minutes: 20),
          reason: 'nothing on screen changes while away');

      world.rows = [];
      await controller.resumeRefreshes();
      await world.settle(controller);
      expect(controller.history.map((entry) => entry.title), ['Away']);
      expect(controller.history.single.disposition, LocalDisposition.finished,
          reason: 'it got to 92 percent while away');
      controller.dispose();
    });
  });
}

class _World {
  _World._(this.preferences, this.now);

  static Future<_World> create({Map<String, Object> initial = const {}}) async {
    SharedPreferences.setMockInitialValues(initial);
    final preferences = await SharedPreferences.getInstance();
    return _World._(preferences, DateTime.now().toUtc());
  }

  final SharedPreferences preferences;
  DateTime now;
  final bridge = _FakeBridge();
  final launcher = FixtureContentLauncher();
  final services = FixtureSystemServices();

  late final history =
      SharedPreferencesLocalHistoryRepository(preferences, clock: () => now);
  late final tracker = SharedPreferencesDeviceHistoryTracker(
    bridge,
    preferences,
    history,
    clock: () => now,
  );
  late final continueWatching = AndroidContinueWatchingRepository(
    bridge,
    const ServiceCatalog([]),
    preferences: preferences,
    kept: tracker,
    clock: () => now,
  );

  set rows(List<Map<String, Object?>> value) => bridge.watchNext = value;
  List<Map<String, Object?>> get rows => bridge.watchNext;

  void advance(Duration by) => now = now.add(by);

  /// One look by the launcher: the rows read, then the tracker's pass.
  Future<void> pass() async {
    await continueWatching.loadItems();
    await tracker.reconcile();
  }

  /// What For You shows: Continue Watching without the cards in Finished,
  /// which of those Simple TV holds, and Finished without removed cards.
  Future<({List<String> continueWatching, List<String> kept, List<String> finished})>
      shown() async {
    final entries = await history.loadItems();
    final archived = {for (final entry in entries) entry.id};
    final cards = [
      for (final item in await continueWatching.loadItems())
        if (!archived.contains(item.id)) item,
    ];
    return (
      continueWatching: [for (final item in cards) item.title],
      kept: [
        for (final item in cards)
          if (item.kept) item.title,
      ],
      finished: [
        for (final entry in entries)
          if (entry.disposition != LocalDisposition.hidden) entry.title,
      ],
    );
  }

  Future<HomeController> controller({Stream<String>? changes}) async {
    final controller = HomeController(
      SimpleTvDependencies(
        continueWatching: continueWatching,
        newArrivals: FixtureNewArrivalsRepository(),
        installedApps: FixtureInstalledAppsRepository(),
        localHistory: history,
        deviceHistory: tracker,
        artwork: FixtureArtworkRepository(),
        background: FixtureBackgroundRepository(),
        settings: FixtureSettingsRepository(),
        launcher: launcher,
        diagnostics: FixtureDiagnosticsRepository(),
        systemServices: services,
        contentChanges: changes ?? const Stream<String>.empty(),
      ),
    );
    await controller.load();
    await settle(controller);
    return controller;
  }

  /// The launcher looks again once, as a resume or a change from an app
  /// makes it, and everything that look starts has finished.
  Future<void> settle(HomeController controller) async {
    await controller.refreshProviderContent();
    await pumpEventQueue(times: 200);
  }
}

class _FakeBridge extends AndroidPlatformBridge {
  List<Map<String, Object?>> watchNext = const [];

  @override
  Future<List<Map<String, Object?>>> getWatchNextPrograms(
    List<String> packages,
  ) async =>
      watchNext;

  @override
  Future<List<Map<String, Object?>>> getDeviceWatchNextPrograms() async =>
      watchNext;

  @override
  Future<List<Map<String, Object?>>> getPreviewChannels(List<String> packages,
          {List<String> titlePhrases = const []}) async =>
      const [];
}

/// A Watch Next row, [position] and [duration] in minutes: a movie unless
/// [season] or [episode] is given; [kind]
/// is the Watch Next type (0 continue, 1 next episode, 2 new episode).
Map<String, Object?> _row(
  int id,
  String title, {
  String package = 'service',
  double position = 10,
  double duration = 100,
  int? season,
  int? episode,
  int kind = 0,
  int engagement = 1000,
  int? type,
}) =>
    {
      'id': id,
      'packageName': package,
      'providerName': package,
      'title': title,
      'intentUri': 'fixture-intent://$package/$id',
      'watchNextType': kind,
      'positionMillis': (position * _minute).round(),
      'durationMillis': (duration * _minute).round(),
      'lastEngagementTimeMillis': engagement,
      'programType': type ?? (season == null && episode == null ? 0 : 3),
      'seasonNumber': season,
      'episodeNumber': episode,
    };

String _legacy(String id, String title, {required bool byViewer}) =>
    '{"id":"$id","providerName":"service","providerPackageName":"service",'
    '"title":"$title","intent":"fixture-intent://$id",'
    '"disposition":"gaveUp","contentType":"movie",'
    '"suppressesContinueWatching":$byViewer}';
