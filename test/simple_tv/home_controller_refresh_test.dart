// WHAT: HomeController's reaction to provider change events: a change
// refreshes the Watch Next rows in place, a change seen while the launcher is
// suspended (another app in front) refreshes nothing, and resuming reloads
// both the provider rows and the installed apps once.
// WHY: refreshing while another app plays costs that app CPU and provider
// reads for rows nobody can see, and an app installed or removed while the
// launcher was away never appeared until the launcher restarted.
// USED BY: lib/simple_tv/presentation/home_controller.dart,
// lib/simple_tv/presentation/home_screen.dart (lifecycle wiring).

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';

void main() {
  test('provider changes refresh Watch Next without reloading the shell',
      () async {
    final changes = StreamController<String>();
    final continueWatching = _CountingContinueWatchingRepository();
    final artwork = _CompletingArtworkRepository();
    final controller = HomeController(
      SimpleTvDependencies(
        continueWatching: continueWatching,
        newArrivals: FixtureNewArrivalsRepository(),
        installedApps: FixtureInstalledAppsRepository(),
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: FixtureDeviceHistoryTracker(),
        artwork: artwork,
        background: FixtureBackgroundRepository(),
        settings: FixtureSettingsRepository(),
        launcher: FixtureContentLauncher(),
        diagnostics: FixtureDiagnosticsRepository(),
        contentChanges: changes.stream,
      ),
    );

    await controller.load();
    await Future<void>.delayed(Duration.zero);
    expect(continueWatching.loads, 1);
    expect(controller.continueWatching.single.title, 'Refresh 1');
    expect(controller.continueWatching.single.artwork.primaryBytes, isNotEmpty);

    changes.add('providerContentChanged');
    await Future<void>.delayed(const Duration(milliseconds: 550));

    expect(continueWatching.loads, 2);
    expect(controller.continueWatching.single.title, 'Refresh 2');
    expect(controller.state, LoadState.ready);

    controller.dispose();
    await changes.close();
  });

  test('a suspended controller only refreshes again on resume', () async {
    final changes = StreamController<String>();
    final continueWatching = _CountingContinueWatchingRepository();
    final apps = _CountingInstalledAppsRepository();
    final controller = HomeController(
      SimpleTvDependencies(
        continueWatching: continueWatching,
        newArrivals: FixtureNewArrivalsRepository(),
        installedApps: apps,
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: FixtureDeviceHistoryTracker(),
        artwork: _CompletingArtworkRepository(),
        background: FixtureBackgroundRepository(),
        settings: FixtureSettingsRepository(),
        launcher: FixtureContentLauncher(),
        diagnostics: FixtureDiagnosticsRepository(),
        contentChanges: changes.stream,
      ),
    );

    await controller.load();
    expect(continueWatching.loads, 1);
    expect(apps.loads, 1);
    expect(controller.apps.single.label, 'Load 1');

    controller.suspendRefreshes();
    changes.add('providerContentChanged');
    await Future<void>.delayed(const Duration(milliseconds: 550));
    await controller.refreshProviderContent();
    expect(continueWatching.loads, 1,
        reason: 'nothing is refreshed while another app is in front');

    await controller.resumeRefreshes();
    expect(continueWatching.loads, 2);
    expect(controller.continueWatching.single.title, 'Refresh 2');
    expect(apps.loads, 2);
    expect(controller.apps.single.label, 'Load 2');

    changes.add('providerContentChanged');
    await Future<void>.delayed(const Duration(milliseconds: 550));
    expect(continueWatching.loads, 3);

    controller.dispose();
    await changes.close();
  });
}

class _CountingInstalledAppsRepository implements InstalledAppsRepository {
  var loads = 0;

  @override
  Future<List<InstalledApp>> loadApprovedApps() async {
    loads++;
    return [
      InstalledApp(
        id: 'counting-app',
        label: 'Load $loads',
        accentColor: 0xFF000000,
      ),
    ];
  }
}

class _CountingContinueWatchingRepository
    implements ContinueWatchingRepository {
  var loads = 0;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async {
    loads++;
    return [
      ContinueWatchingItem(
        id: 'refresh-item',
        providerName: 'Provider',
        providerPackageName: 'provider.package',
        title: 'Refresh $loads',
        playbackIntent: Uri.parse('fixture-intent://refresh/$loads'),
        artwork: ArtworkReference(
          primaryUri: Uri.parse('https://provider.example/art.jpg'),
        ),
      ),
    ];
  }

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

class _CompletingArtworkRepository implements ArtworkRepository {
  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async =>
      ArtworkReference(
        primaryUri: artwork.primaryUri,
        thumbnailUri: artwork.thumbnailUri,
        primaryBytes: Uint8List.fromList([1, 2, 3]),
      );
}
