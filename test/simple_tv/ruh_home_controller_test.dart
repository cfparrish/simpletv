// WHAT: HomeController's handling of the Ruh repository: a slow or failing
// cache restore never delays or breaks the shell (ready first, the Ruh
// error only in Diagnostics); catalog posters are fetched after the provider
// rows, only for the first few shelves until New is showing, and a poster
// whose download failed is not asked for again until the feed changes or
// the launcher resumes. A title's title art and logo are fetched with its
// picture, the card's own first, and carried across a new feed.
// WHY: at a cold start the posters of twenty lists must not compete with
// the Continue Watching artwork the viewer is looking at, and a dead image
// URL must not be downloaded on every pass.
// USED BY: lib/simple_tv/presentation/home_controller.dart (_loadRuhCache,
// setDestination, _hydrateArtwork, _carryArtwork),
// lib/simple_tv/presentation/home_screen.dart (setDestination calls).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_link_controller.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> settle() async {
    for (var round = 0; round < 8; round++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  HomeController controller({
    required RuhShelvesRepository ruh,
    ArtworkRepository? artwork,
    ContinueWatchingRepository? continueWatching,
  }) =>
      HomeController(
        SimpleTvDependencies(
          continueWatching:
              continueWatching ?? FixtureContinueWatchingRepository(),
          newArrivals: _NoChannels(),
          installedApps: FixtureInstalledAppsRepository(),
          localHistory: InMemoryLocalHistoryRepository(),
          deviceHistory: FixtureDeviceHistoryTracker(),
          artwork: artwork ?? FixtureArtworkRepository(),
          background: FixtureBackgroundRepository(),
          settings: FixtureSettingsRepository(),
          launcher: FixtureContentLauncher(),
          diagnostics: FixtureDiagnosticsRepository(),
          ruhShelves: ruh,
        ),
      );

  test('a cache restore that never answers does not hold the shell', () async {
    final ruh = _StubRuh()
      ..shelves = _shelves(1)
      ..cacheCompleter = Completer();
    final home = controller(ruh: ruh);
    addTearDown(home.dispose);

    await home.load();
    expect(home.state, LoadState.ready);
    expect(home.ruhShelves, isEmpty);
    expect(home.ruhLoadError, isNull);
    expect(ruh.refreshCalls, 0, reason: 'the refresh waits for the cache');

    ruh.cacheCompleter!.complete(_shelves(1));
    await settle();
    expect(home.ruhShelves, hasLength(1));
    expect(ruh.refreshCalls, 1);
  });

  test('a cache restore that throws is recorded, not fatal', () async {
    final ruh = _StubRuh()
      ..shelves = _shelves(1)
      ..cacheError = StateError('corrupt cache');
    final home = controller(ruh: ruh);
    addTearDown(home.dispose);

    await home.load();
    expect(home.state, LoadState.ready);
    expect(home.ruhLoadError, contains('corrupt cache'),
        reason: 'the failure is kept for Diagnostics');

    await settle();
    expect(home.state, LoadState.ready);
    expect(ruh.refreshCalls, 1, reason: 'the refresh is still attempted');
    expect(home.ruhShelves, hasLength(1), reason: 'and its shelves arrive');
    expect(home.ruhLoadError, isNull, reason: 'a good refresh clears it');
  });

  test('trending art: only the titles its rows show, ahead of the lists',
      () async {
    final artwork = _RecordingArtwork();
    CatalogTitle trend(String id, WatchAvailability watch) => CatalogTitle(
          entryId: id,
          title: id,
          watch: watch,
          artwork: ArtworkReference(
            primaryUri: Uri.parse('https://image.tmdb.org/t/p/w500/$id.jpg'),
          ),
        );
    final ruh = _StubRuh()
      ..shelves = [
        ..._shelves(1),
        CatalogShelf(
          listId: 'trending',
          title: 'Trending this week',
          kind: CatalogShelfKind.trending,
          items: [
            trend(
                'on-netflix',
                const WatchAvailability(
                  stream: [WatchOffer(providerName: 'Netflix')],
                )),
            trend(
                'elsewhere',
                const WatchAvailability(
                  stream: [WatchOffer(providerName: 'Tubi TV')],
                )),
            trend(
                'to-rent',
                const WatchAvailability(
                  rent: [WatchOffer(providerName: 'Amazon Video')],
                )),
          ],
        ),
      ];
    final home = controller(ruh: ruh, artwork: artwork);
    addTearDown(home.dispose);
    await home.load();
    await settle();
    expect(
      artwork.resolved
          .where((url) => url.startsWith('https://image.tmdb.org/')),
      [
        'https://image.tmdb.org/t/p/w500/on-netflix.jpg',
        'https://image.tmdb.org/t/p/w500/to-rent.jpg',
        'https://image.tmdb.org/t/p/w500/poster-1.jpg',
      ],
      reason: 'the two trending rows first, then the list; never a title '
          'neither row shows',
    );
    expect(
      home.trendingRows.services?.items.single.artwork.primaryBytes,
      isNotNull,
      reason: 'the row shows the art once it arrives',
    );
  });

  test('posters come after the provider rows and only for the eager shelves',
      () async {
    final artwork = _RecordingArtwork();
    final ruh = _StubRuh()..shelves = _shelves(5);
    final home = controller(
      ruh: ruh,
      artwork: artwork,
      continueWatching: _OneRow(),
    );
    addTearDown(home.dispose);

    await home.load();
    await settle();
    List<String> posters() => artwork.resolved
        .where((url) => url.contains('poster-'))
        .toList(growable: false);
    expect(artwork.resolved.first, 'https://provider.example/row.jpg',
        reason: 'the Continue Watching art comes first');
    expect(
      posters(),
      [
        'https://image.tmdb.org/t/p/w500/poster-1.jpg',
        'https://image.tmdb.org/t/p/w500/poster-2.jpg',
        'https://image.tmdb.org/t/p/w500/poster-3.jpg',
        'https://image.tmdb.org/t/p/w500/poster-4.jpg',
      ],
      reason: 'four shelves eagerly (room for the two trending rows), in '
          'shelf order, after the provider rows',
    );

    home.setDestination(HomeDestination.newArrivals);
    await settle();
    expect(
      posters().skip(4).toList(),
      [
        'https://image.tmdb.org/t/p/w500/poster-5.jpg',
      ],
      reason: 'the rest once New is showing',
    );
    expect(
      home.ruhShelves.every(
        (shelf) => shelf.items.single.artwork.primaryBytes != null,
      ),
      isTrue,
    );
  });

  test(
      'title art and logos are fetched with the picture, the card\'s own '
      'first, and kept across a new feed', () async {
    final artwork = _RecordingArtwork();
    final ruh = _StubRuh()..shelves = _artShelves();
    final home = controller(ruh: ruh, artwork: artwork);
    addTearDown(home.dispose);

    await home.load();
    await settle();
    List<String> catalog() => artwork.resolved
        .where((url) => url.contains('image.tmdb.org'))
        .toList(growable: false);
    expect(
      catalog(),
      [
        'https://image.tmdb.org/t/p/w780/titled-1.jpg',
        'https://image.tmdb.org/t/p/w1280/wide-1.jpg',
        'https://image.tmdb.org/t/p/w500/logo-2.png',
        'https://image.tmdb.org/t/p/w1280/wide-2.jpg',
        'https://image.tmdb.org/t/p/w1280/wide-3.jpg',
      ],
      reason: 'no logo is fetched for a title that has title art',
    );
    final first = home.ruhShelves[0].items.single;
    expect(first.cardArtwork?.primaryBytes, isNotNull);
    expect(first.artwork.primaryBytes, isNotNull);
    expect(first.logoArtwork, isNull);
    final second = home.ruhShelves[1].items.single;
    expect(second.cardArtwork, isNull);
    expect(second.logoArtwork?.primaryBytes, isNotNull);

    ruh.shelves = _artShelves();
    ruh.notifyListeners();
    await settle();
    expect(catalog(), hasLength(5),
        reason: 'a new feed carries every picture it already had');
    expect(
        home.ruhShelves[0].items.single.cardArtwork?.primaryBytes, isNotNull);
    expect(
        home.ruhShelves[1].items.single.logoArtwork?.primaryBytes, isNotNull);
  });

  test('a failed poster is not retried until the feed changes or a resume',
      () async {
    final artwork = _RecordingArtwork()
      ..failing.add('https://image.tmdb.org/t/p/w500/poster-2.jpg');
    final ruh = _StubRuh()..shelves = _shelves(3);
    final home = controller(ruh: ruh, artwork: artwork);
    addTearDown(home.dispose);

    await home.load();
    await settle();
    int attempts() =>
        artwork.resolved.where((url) => url.endsWith('poster-2.jpg')).length;
    expect(attempts(), 1);

    await home.refreshProviderContent();
    await settle();
    expect(attempts(), 1, reason: 'another pass leaves it alone');

    await home.resumeRefreshes();
    await settle();
    expect(attempts(), 2, reason: 'a resume gives it another chance');

    ruh.shelves = _shelves(3);
    ruh.notifyListeners();
    await settle();
    expect(attempts(), 3, reason: 'so does a new feed');
    expect(home.ruhShelves[1].items.single.artwork.primaryBytes, isNull);
    expect(home.ruhShelves[0].items.single.artwork.primaryBytes, isNotNull,
        reason: 'the others carried their bytes across the new feed');
  });
}

List<CatalogShelf> _artShelves() => [
      for (final (index, titleArt, logo) in [
        (1, true, true),
        (2, false, true),
        (3, false, false),
      ])
        CatalogShelf.fromJson({
          'list_id': 'list-$index',
          'title': 'List $index',
          'items': [
            {
              'entry_id': 'entry-$index',
              'title': 'Title $index',
              'backdrop_url':
                  'https://image.tmdb.org/t/p/w1280/wide-$index.jpg',
              if (titleArt)
                'title_art_url':
                    'https://image.tmdb.org/t/p/w780/titled-$index.jpg',
              if (logo)
                'logo_url': 'https://image.tmdb.org/t/p/w500/logo-$index.png',
            },
          ],
        })!,
    ];

List<CatalogShelf> _shelves(int count) => [
      for (var index = 1; index <= count; index++)
        CatalogShelf(
          listId: 'list-$index',
          title: 'List $index',
          items: [
            CatalogTitle(
              entryId: 'entry-$index',
              title: 'Title $index',
              artwork: ArtworkReference(
                primaryUri: Uri.parse(
                  'https://image.tmdb.org/t/p/w500/poster-$index.jpg',
                ),
              ),
            ),
          ],
        ),
    ];

class _StubRuh extends ChangeNotifier implements RuhShelvesRepository {
  @override
  List<RuhKnownTitle> get titles => const [];

  @override
  List<CatalogShelf> shelves = const [];
  Completer<List<CatalogShelf>>? cacheCompleter;
  Object? cacheError;
  var refreshCalls = 0;

  @override
  bool get isLinked => true;

  @override
  String? get tvName => 'Stub';

  @override
  DateTime? get lastFetchAt => null;

  @override
  RuhDiagnostics get diagnostics => const RuhDiagnostics(linked: true);

  @override
  Future<List<CatalogShelf>> loadCached() {
    if (cacheError case final error?) throw error;
    return cacheCompleter?.future ?? Future.value(shelves);
  }

  @override
  Future<List<CatalogShelf>> refresh({bool force = false}) async {
    refreshCalls++;
    return shelves;
  }

  @override
  RuhLinkController startLink() => throw UnimplementedError();

  @override
  Future<void> disconnect() async {}
}

class _NoChannels implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => const [];
}

class _OneRow implements ContinueWatchingRepository {
  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        ContinueWatchingItem(
          id: 'row',
          providerName: 'Provider',
          providerPackageName: 'provider.package',
          title: 'Row',
          playbackIntent: Uri.parse('fixture-intent://row'),
          artwork: ArtworkReference(
            primaryUri: Uri.parse('https://provider.example/row.jpg'),
          ),
        ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

/// Records every URL asked for, in order, and answers bytes unless the URL
/// is on the failing list.
class _RecordingArtwork implements ArtworkRepository {
  final List<String> resolved = [];
  final Set<String> failing = {};

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async {
    final url = artwork.primaryUri.toString();
    resolved.add(url);
    if (failing.contains(url)) return artwork;
    return ArtworkReference(
      primaryUri: artwork.primaryUri,
      thumbnailUri: artwork.thumbnailUri,
      primaryBytes: Uint8List.fromList([1, 2, 3]),
    );
  }
}
