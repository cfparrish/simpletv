// WHAT: HomeController's artwork cache and batching: a refresh whose rows
// carry a picture already fetched gets the very same bytes without another
// fetch (so the card neither flashes nor decodes again), the cache serves a
// title that moves between Ruh lists, and the listeners hear about a burst
// of arriving pictures once rather than once per picture, and the cache's
// bounds by count and by bytes. Also the decode
// step ArtworkSurface rounds a shown width to.
// WHY: the provider rows refresh on every resume and content change; before
// this every refresh re-fetched and re-decoded every visible picture, and
// every arriving picture rebuilt the whole screen.
// USED BY: lib/simple_tv/presentation/home_controller.dart
// (_ArtworkCache, _applyCachedArtwork, _notifyArtworkSoon),
// lib/simple_tv/presentation/widgets/artwork.dart (decodeStep).

import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/artwork.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  test('a refresh with the same picture keeps the same bytes, no refetch',
      () async {
    final artwork = _CountingArtwork();
    final rows = _Rows();
    final home = HomeController(
      SimpleTvDependencies(
        continueWatching: rows,
        newArrivals: FixtureNewArrivalsRepository(),
        installedApps: FixtureInstalledAppsRepository(),
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: FixtureDeviceHistoryTracker(),
        artwork: artwork,
        background: FixtureBackgroundRepository(),
        settings: FixtureSettingsRepository(),
        launcher: FixtureContentLauncher(),
        diagnostics: FixtureDiagnosticsRepository(),
      ),
    );
    addTearDown(home.dispose);

    await home.load();
    await settle();
    final before = home.continueWatching.single.artwork.primaryBytes;
    expect(before, isNotNull);
    expect(artwork.fetches['https://provider.example/row.jpg'], 1);

    rows.title = 'Renamed';
    await home.refreshProviderContent();
    expect(home.continueWatching.single.title, 'Renamed');
    expect(
      identical(home.continueWatching.single.artwork.primaryBytes, before),
      isTrue,
      reason: 'the cache hands the refreshed row the same bytes at once',
    );
    await settle();
    expect(artwork.fetches['https://provider.example/row.jpg'], 1,
        reason: 'nothing was fetched again');
  });

  test('a burst of arriving pictures notifies the listeners once or twice',
      () async {
    final artwork = _CountingArtwork();
    final home = HomeController(
      SimpleTvDependencies(
        continueWatching: _Rows(count: 12),
        newArrivals: FixtureNewArrivalsRepository(),
        installedApps: FixtureInstalledAppsRepository(),
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: FixtureDeviceHistoryTracker(),
        artwork: artwork,
        background: FixtureBackgroundRepository(),
        settings: FixtureSettingsRepository(),
        launcher: FixtureContentLauncher(),
        diagnostics: FixtureDiagnosticsRepository(),
      ),
    );
    addTearDown(home.dispose);
    await home.load();
    var notifications = 0;
    home.addListener(() => notifications++);

    await settle();
    expect(
      home.continueWatching.every((item) => item.artwork.primaryBytes != null),
      isTrue,
    );
    expect(notifications, lessThanOrEqualTo(3),
        reason: 'twelve pictures, a batch or two of notifications');
  });

  test('the decode width steps up in 64s between 64 and 1600', () {
    expect(ArtworkSurface.decodeStep(1), 64);
    expect(ArtworkSurface.decodeStep(300), 320);
    expect(ArtworkSurface.decodeStep(320), 320);
    expect(ArtworkSurface.decodeStep(321), 384);
    expect(ArtworkSurface.decodeStep(1560), 1600,
        reason: 'the billboard decodes at the edge the native reader keeps');
    expect(ArtworkSurface.decodeStep(4000), ArtworkSurface.maxDecodeWidth);
  });

  group('ArtworkCache bounds', () {
    ArtworkReference art(int bytes) =>
        ArtworkReference(primaryBytes: Uint8List(bytes));

    test('holds at most maxEntries and drops the least recently used', () {
      final cache = ArtworkCache(maxEntries: 3);
      cache.put('a', art(1));
      cache.put('b', art(1));
      cache.put('c', art(1));
      expect(cache.get('a'), isNotNull, reason: 'a is now the most recent');
      cache.put('d', art(1));
      expect(cache.length, 3);
      expect(cache.get('b'), isNull,
          reason: 'b was the oldest once a was used');
      expect(cache.get('a'), isNotNull);
      expect(cache.get('c'), isNotNull);
      expect(cache.get('d'), isNotNull);
    });

    test('holds at most maxBytes, but always the newest picture', () {
      final cache = ArtworkCache(maxBytes: 10);
      cache.put('a', art(4));
      cache.put('b', art(4));
      cache.put('c', art(4));
      expect(cache.bytes, 8);
      expect(cache.length, 2);
      expect(cache.get('a'), isNull);

      cache.put('big', art(50));
      expect(cache.length, 1, reason: 'one picture over the bound is kept');
      expect(cache.bytes, 50);

      cache.put('big', art(2));
      expect(cache.bytes, 2, reason: 'replacing a key releases its old size');
      expect(cache.length, 1);
    });
  });
}

class _Rows implements ContinueWatchingRepository {
  _Rows({this.count = 1});

  final int count;
  String title = 'Row';

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        for (var index = 0; index < count; index++)
          ContinueWatchingItem(
            id: 'row-$index',
            providerName: 'Provider',
            providerPackageName: 'provider.package',
            title: index == 0 ? title : 'Row $index',
            playbackIntent: Uri.parse('fixture-intent://row/$index'),
            artwork: ArtworkReference(
              primaryUri: Uri.parse(
                index == 0
                    ? 'https://provider.example/row.jpg'
                    : 'https://provider.example/row-$index.jpg',
              ),
            ),
          ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

class _CountingArtwork implements ArtworkRepository {
  final Map<String, int> fetches = {};

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async {
    final url = artwork.primaryUri.toString();
    fetches[url] = (fetches[url] ?? 0) + 1;
    return ArtworkReference(
      primaryUri: artwork.primaryUri,
      thumbnailUri: artwork.thumbnailUri,
      primaryBytes: Uint8List.fromList([1, 2, 3]),
      intrinsicAspectRatio: 16 / 9,
    );
  }
}
