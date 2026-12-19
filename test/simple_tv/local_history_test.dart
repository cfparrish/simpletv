// WHAT: the SharedPreferences-backed local history: a hidden disposition is
// stored and read back by a fresh repository; an entry keeps its whole row
// (episode, place, whether its app listed it, the show's episodes then);
// Remove on a Finished card keeps it off Continue Watching and the history
// shelf on every load, refresh and restart; the 100-entry cap on automatic
// entries never evicts the viewer's own move; and entries older versions
// stored (with a TV rating, or with suppressesContinueWatching) still read
// back with the same meaning.
// WHY: a hide used to be dropped on save, so the card came back on the next
// refresh; a Finished card is played and brought back from what it kept; a
// move is the viewer's own record, which the bound on automatic entries must
// not discard; and a stored history must survive every update.
// USED BY: lib/simple_tv/data/production_repositories.dart
// (SharedPreferencesLocalHistoryRepository),
// lib/simple_tv/presentation/home_controller.dart.

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  ContinueWatchingItem item(String id, {ProgramContentType? type}) =>
      ContinueWatchingItem(
        id: id,
        providerName: 'Provider',
        providerPackageName: 'provider.package',
        title: 'Title $id',
        playbackIntent: Uri.parse('fixture-intent://provider/$id'),
        artwork: const ArtworkReference(),
        contentType: type ?? ProgramContentType.movie,
      );

  test('a hidden disposition round-trips through the stored history', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await SharedPreferencesLocalHistoryRepository(preferences)
        .saveDisposition(item('hidden-movie'), LocalDisposition.hidden);

    final reloaded =
        await SharedPreferencesLocalHistoryRepository(preferences).loadItems();
    expect(reloaded, hasLength(1));
    expect(reloaded.single.id, 'hidden-movie');
    expect(reloaded.single.disposition, LocalDisposition.hidden);
    expect(reloaded.single.byViewer, isTrue);
  });

  test('an entry keeps the row it came from', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final episode = ContinueWatchingItem(
      id: 'show-row',
      providerName: 'Provider',
      providerPackageName: 'provider.package',
      title: 'A Show',
      episodeTitle: 'The Fifth',
      playbackIntent: _intent,
      artwork: const ArtworkReference(),
      position: const Duration(minutes: 12),
      duration: const Duration(minutes: 44),
      contentType: ProgramContentType.tvEpisode,
      seasonNumber: 2,
      episodeNumber: 5,
      contentId: 'content-5',
      description: 'Fifth episode',
    );

    await SharedPreferencesLocalHistoryRepository(preferences).saveDisposition(
      episode,
      LocalDisposition.stopped,
      byViewer: false,
      listed: false,
      seenEpisodes: const ['s2e6'],
    );

    final entry = (await SharedPreferencesLocalHistoryRepository(preferences)
            .loadItems())
        .single;
    expect(entry.disposition, LocalDisposition.stopped);
    expect(entry.byViewer, isFalse);
    expect(entry.listed, isFalse);
    expect(entry.seenEpisodes, unorderedEquals(['s2e5', 's2e6']));
    final card = entry.asContinueItem();
    expect(card.playbackIntent, _intent);
    expect(card.episodeTitle, 'The Fifth');
    expect(card.seasonNumber, 2);
    expect(card.episodeNumber, 5);
    expect(card.position, const Duration(minutes: 12));
    expect(card.duration, const Duration(minutes: 44));
    expect(card.contentId, 'content-5');
    expect(card.description, 'Fifth episode');
  });

  test('Remove keeps a card off both rows on every load and refresh',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final continueWatching = _StaticContinueWatchingRepository([
      item('hidden-movie'),
      item('kept-movie'),
    ]);
    SimpleTvDependencies dependencies() => SimpleTvDependencies(
          continueWatching: continueWatching,
          newArrivals: FixtureNewArrivalsRepository(),
          installedApps: FixtureInstalledAppsRepository(),
          localHistory: SharedPreferencesLocalHistoryRepository(preferences),
          deviceHistory: FixtureDeviceHistoryTracker(),
          artwork: FixtureArtworkRepository(),
          background: FixtureBackgroundRepository(),
          settings: FixtureSettingsRepository(),
          launcher: FixtureContentLauncher(),
          diagnostics: FixtureDiagnosticsRepository(),
        );

    final controller = HomeController(dependencies());
    await controller.load();
    expect(controller.continueWatching.map((entry) => entry.id),
        ['hidden-movie', 'kept-movie']);

    await controller.moveToFinished(controller.continueWatching.first);
    expect(
        controller.continueWatching.map((entry) => entry.id), ['kept-movie']);
    expect(controller.history.map((entry) => entry.id), ['hidden-movie']);

    await controller.removeFromFinished(controller.history.single);
    expect(
        controller.continueWatching.map((entry) => entry.id), ['kept-movie']);
    expect(controller.history, isEmpty);

    await controller.refreshProviderContent();
    expect(
        controller.continueWatching.map((entry) => entry.id), ['kept-movie']);
    expect(controller.history, isEmpty);
    controller.dispose();

    final restarted = HomeController(dependencies());
    await restarted.load();
    expect(restarted.continueWatching.map((entry) => entry.id), ['kept-movie']);
    expect(restarted.history, isEmpty);
    restarted.dispose();
  });

  test("the bound on automatic entries keeps the viewer's own moves", () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final now = DateTime.now().toUtc();

    // Moved by the viewer, and older than the 180-day bound on automatic
    // entries.
    await history.saveDisposition(
      item('moved-and-old'),
      LocalDisposition.gaveUp,
      recordedAt: now.subtract(const Duration(days: 400)),
    );
    for (var index = 0; index < 110; index++) {
      await history.saveDisposition(
        item('automatic-$index'),
        LocalDisposition.finished,
        byViewer: false,
        recordedAt: now,
      );
    }

    final items = await history.loadItems();
    expect(
      items.where((entry) => !entry.byViewer),
      hasLength(100),
    );
    expect(items.map((entry) => entry.id), contains('moved-and-old'));
    expect(items.map((entry) => entry.id), isNot(contains('automatic-0')));
  });

  test('entries older versions stored still read back', () async {
    SharedPreferences.setMockInitialValues({
      'simple_tv.local_history.v1': [
        '{"id":"old","providerName":"Prime Video","title":"Old Title",'
            '"intent":"fixture-intent://provider/old","disposition":"finished",'
            '"rating":4,"suppressesContinueWatching":true}',
        '{"id":"auto","providerName":"Prime Video","title":"Auto Title",'
            '"intent":"fixture-intent://provider/auto","disposition":"gaveUp",'
            '"suppressesContinueWatching":false}',
      ],
    });
    final preferences = await SharedPreferences.getInstance();
    final items =
        await SharedPreferencesLocalHistoryRepository(preferences).loadItems();
    expect(items.map((entry) => entry.id), ['old', 'auto']);
    expect(items.first.disposition, LocalDisposition.finished);
    expect(items.first.byViewer, isTrue);
    expect(items.last.byViewer, isFalse,
        reason: 'suppressesContinueWatching false was Simple TV\'s own entry');
    expect(items.map((entry) => entry.listed), [null, null],
        reason: 'whether their apps list them is not known yet');
  });
}

final _intent = Uri.parse('fixture-intent://provider/show-row');

class _StaticContinueWatchingRepository implements ContinueWatchingRepository {
  _StaticContinueWatchingRepository(this.items);

  final List<ContinueWatchingItem> items;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => items;

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}
