// WHAT: three small New fixes: a provider channel named after its app shows
// the name once in the shelf heading, Android's canonical genre codes become
// words, and a failed provider read is recorded for Diagnostics instead of
// being swallowed.
// WHY: "Prime Video  Prime Video" and "FAMILY_KIDS" showed on screen, and an
// empty New could not be told apart from a broken provider read.
// USED BY: lib/simple_tv/presentation/home_screen.dart
// (_buildProviderShelf), lib/simple_tv/data/production_repositories.dart
// (humanizeGenre, AndroidNewArrivalsRepository.lastError,
// AndroidDiagnosticsRepository).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('canonical genre codes become words', () {
    expect(humanizeGenre('FAMILY_KIDS'), 'Family Kids');
    expect(humanizeGenre('TECH_SCIENCE'), 'Tech Science');
    expect(humanizeGenre('DRAMA'), 'Drama');
    expect(humanizeGenre(' Comedy '), 'Comedy');
    expect(humanizeGenre('Sci-Fi & Fantasy'), 'Sci-Fi & Fantasy');
  });

  testWidgets('a channel named after its provider shows the name once',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: _NamedChannels(),
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
        ),
        initialDestination: HomeDestination.newArrivals,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Prime Video'), findsOneWidget);
    expect(find.text('Trending'), findsOneWidget);
    expect(find.text('Hulu'), findsOneWidget,
        reason: 'a differently named channel keeps its provider subtitle');
  });

  test('a failed provider read is reported through Diagnostics', () async {
    final catalog = ServiceCatalog(const [
      ConfiguredService(id: 'hulu', label: 'Hulu', packageName: 'hulu'),
    ]);
    final arrivals = AndroidNewArrivalsRepository(_DeniedBridge(), catalog);
    final diagnostics = AndroidDiagnosticsRepository(
      _DeniedBridge(),
      catalog,
      newArrivalsError: () => arrivals.lastError,
    );

    expect(await arrivals.loadChannels(), isEmpty);
    expect(arrivals.lastError, contains('ACCESS_DENIED'));
    final snapshot = await diagnostics.loadSnapshot();
    expect(snapshot.newArrivalsError, arrivals.lastError);
  });
}

class _NamedChannels implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => [
        ArrivalChannel(
          id: 'prime-home',
          providerName: 'Prime Video',
          title: 'Prime Video',
          items: [_item('prime-1', 'Prime Video')],
        ),
        ArrivalChannel(
          id: 'hulu-trending',
          providerName: 'Hulu',
          title: 'Trending',
          items: [_item('hulu-1', 'Hulu')],
        ),
      ];

  static ArrivalItem _item(String id, String provider) => ArrivalItem(
        id: id,
        providerName: provider,
        channelTitle: 'channel',
        title: 'Program $id',
        description: 'A program.',
        playbackIntent: Uri.parse('fixture-intent://new/$id'),
        artwork: const ArtworkReference(),
      );
}

class _DeniedBridge extends AndroidPlatformBridge {
  @override
  Future<List<Map<String, Object?>>> getWatchNextPrograms(
    List<String> packages,
  ) async =>
      throw PlatformException(
        code: 'ACCESS_DENIED',
        message: 'Android denied read-only TV provider access.',
      );

  @override
  Future<List<Map<String, Object?>>> getPreviewChannels(
    List<String> packages, {
    List<String> titlePhrases = const [],
  }) async =>
      const [];

  @override
  Future<Map<String, Object?>> getDiagnostics() async => const {
        'manufacturer': 'Fixture',
        'model': 'Test',
        'sdk': 28,
        'packageName': 'test',
        'readTvListingsPermission': false,
      };
}
