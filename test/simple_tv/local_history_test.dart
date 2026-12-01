// WHAT: the SharedPreferences-backed local history: a hidden disposition is
// stored and read back by a fresh repository, the controller keeps a hidden
// item off Continue Watching and the history shelf on every load, the
// 100-entry cap on automatic entries never evicts the viewer's own move, and
// an entry an older version stored with a TV rating still reads back (the TV
// keeps no rating of its own; Rate is Ruh's).
// WHY: "Hide from home screen" used to be dropped on save, so the card came
// back on the next refresh; a move is the viewer's own record, which the
// bound on automatic entries must not discard; and a stored history must
// survive the update that dropped TV ratings.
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
    expect(reloaded.single.suppressesContinueWatching, isTrue);
  });

  test('the controller applies a hidden item on every load and refresh',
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

    await controller.setDisposition(
      controller.continueWatching.first,
      LocalDisposition.hidden,
    );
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
        suppressesContinueWatching: false,
        recordedAt: now,
      );
    }

    final items = await history.loadItems();
    expect(
      items.where((entry) => !entry.suppressesContinueWatching),
      hasLength(100),
    );
    expect(items.map((entry) => entry.id), contains('moved-and-old'));
    expect(items.map((entry) => entry.id), isNot(contains('automatic-0')));
  });

  test('an entry an older version stored with a TV rating still reads back',
      () async {
    SharedPreferences.setMockInitialValues({
      'simple_tv.local_history.v1': [
        '{"id":"old","providerName":"Prime Video","title":"Old Title",'
            '"intent":"fixture-intent://provider/old","disposition":"finished",'
            '"rating":4,"suppressesContinueWatching":true}',
      ],
    });
    final preferences = await SharedPreferences.getInstance();
    final items =
        await SharedPreferencesLocalHistoryRepository(preferences).loadItems();
    expect(items.single.id, 'old');
    expect(items.single.disposition, LocalDisposition.finished);
  });
}

class _StaticContinueWatchingRepository implements ContinueWatchingRepository {
  _StaticContinueWatchingRepository(this.items);

  final List<ContinueWatchingItem> items;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => items;

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}
