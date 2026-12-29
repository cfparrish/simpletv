// WHAT: the parts of a waiting card around the tracker's rules: the day
// on the card (Today, Tomorrow, a weekday within the week, a date and its
// short weekday after it, "is out" from the day after, a new season's
// first episode with its season), the line under it, when an episode
// counts as out; Ruh's answer read (days, a missing day, nonsense dropped); the ask
// as the TV sends it to the tv-episodes function and each answer mapped
// (found, unknown, unlinked, a limit, a server error, another season); and
// the Ruh connection sending nothing while the TV is not linked, and the
// Ruh show the TV matches by name with the ask when it has one.
// WHY: a wrong day on a card is the one thing the viewer sees of all this,
// and nothing about what is watched may leave a TV that is not linked.
// USED BY: lib/simple_tv/domain/models.dart (NextEpisode),
// lib/simple_tv/presentation/cards/continue_card.dart (waitingBadge,
// waitingCaption), lib/simple_tv/ruh/ruh_models.dart (RuhSeason),
// lib/simple_tv/ruh/ruh_client.dart (fetchSeason, postFunction),
// lib/simple_tv/ruh/ruh_shelves_repository.dart (season).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/cards/continue_card.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';

import 'ruh_test_support.dart';

void main() {
  // Saturday, December 26, 2026, mid-afternoon on the TV's clock.
  final now = DateTime(2026, 12, 26, 15);
  NextEpisode next(int season, int episode, int year, int month, int day) =>
      NextEpisode(
        season: season,
        episode: episode,
        airDate: DateTime(year, month, day),
      );

  group('the day on a waiting card', () {
    test('names the day within the week and dates it after', () {
      expect(ContinueCard.waitingBadge(next(2, 9, 2026, 12, 26), now),
          'E9 · Today');
      expect(ContinueCard.waitingBadge(next(2, 9, 2026, 12, 27), now),
          'E9 · Tomorrow');
      expect(ContinueCard.waitingBadge(next(2, 9, 2026, 12, 31), now),
          'E9 · Thursday');
      expect(ContinueCard.waitingBadge(next(1, 3, 2027, 1, 2), now),
          'E3 · Jan 2 · Sat');
      expect(ContinueCard.waitingBadge(next(1, 3, 2027, 1, 3), now),
          'E3 · Jan 3 · Sun');
      expect(ContinueCard.waitingBadge(next(1, 4, 2027, 1, 13), now),
          'E4 · Jan 13 · Wed');
      expect(ContinueCard.waitingBadge(next(2, 1, 2026, 12, 31), now),
          'S2 E1 · Thursday');
      expect(ContinueCard.waitingBadge(next(2, 1, 2026, 12, 20), now),
          'S2 E1 is out');
    });

    test('reads "is out" from the day after its date', () {
      final yesterday = next(2, 9, 2026, 12, 25);
      expect(yesterday.isOut(now), isTrue);
      expect(ContinueCard.waitingBadge(yesterday, now), 'E9 is out');
      final today = next(2, 9, 2026, 12, 26);
      expect(today.isOut(DateTime(2026, 12, 26, 23, 59)), isFalse);
      expect(today.isOut(DateTime(2026, 12, 27, 0, 1)), isTrue);
    });

    test('the line under a focused card gives the full day', () {
      expect(ContinueCard.waitingCaption(next(1, 3, 2027, 1, 3), now),
          'Next: S1 · E3 · Sunday, Jan 3');
      expect(ContinueCard.waitingCaption(next(2, 9, 2026, 12, 25), now),
          'S2 · E9 is out');
    });

    test('counts whole days on the calendar', () {
      expect(next(1, 1, 2026, 12, 26).daysUntil(now), 0);
      expect(next(1, 1, 2026, 12, 27).daysUntil(DateTime(2026, 12, 26, 23)), 1);
      expect(next(1, 1, 2027, 1, 3).daysUntil(now), 8);
      expect(next(1, 1, 2026, 12, 20).daysUntil(now), -6);
    });
  });

  group("Ruh's answer", () {
    test('reads each episode with its day, a missing day as none', () {
      final season = RuhSeason.fromJson({
        'season': 2,
        'episodes': [
          {'number': 8, 'air_date': '2026-12-20'},
          {'number': 9, 'air_date': '2026-12-27'},
          {'number': 10, 'air_date': null},
          {'number': 0, 'air_date': '2026-12-01'},
          {'number': '11', 'air_date': '2027-01-10'},
          {'number': 12, 'air_date': 'soon'},
        ],
      })!;
      expect(season.season, 2);
      expect(season.airDates, {
        8: DateTime(2026, 12, 20),
        9: DateTime(2026, 12, 27),
        10: null,
        12: null,
      });
    });

    test('refuses an answer without a season or episodes', () {
      expect(RuhSeason.fromJson({'episodes': []}), isNull);
      expect(RuhSeason.fromJson({'season': 1}), isNull);
    });

    test("reads the next season's first day, only for the season after",
        () {
      RuhSeason read(Object? next) => RuhSeason.fromJson({
            'season': 1,
            'episodes': const [],
            'next_season': next,
          })!;
      expect(read({'number': 2, 'air_date': '2027-03-04'}).nextSeasonStart,
          DateTime(2027, 3, 4));
      expect(read({'number': 2, 'air_date': null}).nextSeasonStart, isNull);
      expect(read({'number': 3, 'air_date': '2027-03-04'}).nextSeasonStart,
          isNull);
      expect(read(null).nextSeasonStart, isNull);
    });
  });

  group('the ask', () {
    RuhRpcResponse json(Object? body, {int status = 200}) =>
        RuhRpcResponse(statusCode: status, body: jsonEncode(body));

    test('goes to the tv-episodes function with the show and the episode',
        () async {
      final transport = FakeTransport(
        (_, __) => json({
          'status': 'ok',
          'season': 2,
          'episodes': [
            {'number': 9, 'air_date': '2026-12-27'},
          ],
          'next_season': null,
        }),
      );
      final result = await RuhRpcClient(transport).fetchSeason(
        'secret-1',
        title: 'Dexter: Resurrection',
        entryId: 'show-1',
        season: 2,
        episode: 8,
        episodeTitle: 'Rule Number One',
      );
      expect(transport.posts.single.$1, 'functions/tv-episodes');
      expect(transport.posts.single.$2, {
        'secret': 'secret-1',
        'title': 'Dexter: Resurrection',
        'entry_id': 'show-1',
        'season': 2,
        'episode': 8,
        'episode_title': 'Rule Number One',
      });
      expect((result as SeasonAnswered).season.airDates,
          {9: DateTime(2026, 12, 27)});
    });

    test('maps every other answer', () async {
      Future<SeasonResult> ask(RuhRpcResponse response) =>
          RuhRpcClient(FakeTransport((_, __) => response)).fetchSeason(
            's',
            title: 'Show',
            season: 1,
            episode: 1,
          );
      expect(await ask(json({'status': 'unknown'})), isA<SeasonUnknown>());
      expect(await ask(json({'status': 'unlinked'})), isA<SeasonUnknown>());
      expect(await ask(json({'error': 'rate_limited'}, status: 429)),
          isA<SeasonUnavailable>());
      expect(await ask(json({'error': 'x'}, status: 500)),
          isA<SeasonUnavailable>());
      expect(
        await ask(json({'status': 'ok', 'season': 2, 'episodes': []})),
        isA<SeasonUnavailable>(),
        reason: 'another season is no answer',
      );
    });
  });

  group('the Ruh connection', () {
    final item = ContinueWatchingItem(
      id: 'paramount:e8',
      providerName: 'Paramount+',
      providerPackageName: 'com.cbs.ott',
      title: 'Dexter: Resurrection',
      episodeTitle: 'Rule Number One',
      playbackIntent: Uri.parse('pplus://dexter/e8'),
      artwork: const ArtworkReference(),
      contentType: ProgramContentType.tvEpisode,
      seasonNumber: 2,
      episodeNumber: 8,
    );

    test('sends nothing while the TV is not linked', () async {
      final client = FakeRuhClient();
      final ruh = CachedRuhShelvesRepository(
        client: client,
        secureStore: InMemoryKeyValueStore(),
        privateStore: InMemoryKeyValueStore(),
      );
      await ruh.loadCached();
      expect(ruh.canAsk, isFalse);
      expect(await ruh.season(item), isA<SeasonNotKnown>());
      expect(client.calls.where((call) => call.startsWith('season:')), isEmpty);
    });

    test("asks with the Ruh show the TV matches the app's name to", () async {
      final client = FakeRuhClient();
      client.feedAnswer = (_, __) => FeedUpdated(
            CatalogFeed.fromJson({
              ...sampleFeedJson(),
              'titles': [
                {
                  'entry_id': 'dexter-on-ruh',
                  'kind': 'show',
                  'title': 'Dexter: Resurrection',
                  'year': '2025',
                },
              ],
            })!,
          );
      client.seasonAnswer = (_, __) => SeasonAnswered(
            RuhSeason(season: 2, airDates: {9: DateTime(2026, 12, 27)}),
          );
      final ruh = CachedRuhShelvesRepository(
        client: client,
        secureStore: InMemoryKeyValueStore()
          ..values[CachedRuhShelvesRepository.secretKey] = 'secret-1',
        privateStore: InMemoryKeyValueStore(),
      );
      await ruh.loadCached();
      await ruh.refresh(force: true);
      expect(ruh.canAsk, isTrue);
      final found = await ruh.season(item) as SeasonFound;
      expect(found.season, 2);
      expect(found.airDates, {9: DateTime(2026, 12, 27)});
      expect(
        client.calls.last,
        'season:secret-1:Dexter: Resurrection:dexter-on-ruh:2:8',
      );

      client.seasonAnswer = (_, __) => const SeasonUnavailable();
      expect(await ruh.season(item), isA<SeasonLookupFailed>());
      client.seasonAnswer = (_, __) => const SeasonUnknown();
      expect(await ruh.season(item), isA<SeasonNotKnown>());
    });
  });
}
