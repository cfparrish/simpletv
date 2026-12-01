// WHAT: the Android-backed repositories over a fake platform bridge: which
// provider channels and Watch Next rows New and Continue Watching show, and
// how the device history tracker turns rows appearing and disappearing into
// history entries, including the viewer's removals and a provider's bulk
// reset.
// WHY: the rows come straight from the TV's providers, so every rule here is
// one that was wrong on the TV at some point.
// USED BY: lib/simple_tv/data/production_repositories.dart.

import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
      'New keeps all provider channels but excludes false watchlists and music',
      () async {
    final bridge = _FakeBridge(
      watchNext: [
        _watchlist(
          id: 1,
          packageName: 'netflix',
          title: 'Older saved movie',
          savedAt: 1000,
        ),
        _watchlist(
          id: 2,
          packageName: 'disney',
          title: 'Newer saved movie',
          savedAt: 2000,
        ),
        _watchlist(
          id: 3,
          packageName: 'com.spotify.tv.android',
          title: 'Excluded album',
          savedAt: 3000,
        ),
      ],
      previewChannels: [
        _channel('hulu', 'Hulu', [_program(1, 'Static')]),
        _channel('apple', 'Apple Original Shows and Movies', [
          _program(2, 'Original'),
        ]),
        _channel('youtube', 'Trending', [
          _program(3, 'Trending one', contentId: 'same'),
        ]),
        _channel('youtube', 'Trending', [
          _program(4, 'Trending one duplicate', contentId: 'same'),
          _program(5, 'Trending two'),
        ]),
        _channel('youtube', 'Top 10', [
          _program(11, 'Top ten duplicate row'),
        ]),
        _channel('disney', 'Watchlist', [_program(6, 'List item')]),
        _channel('disney', 'Recommended for you', [
          _program(7, 'Personalized'),
        ]),
        _channel('espn', 'Live', [_program(8, 'Live game')]),
        _channel(
          'youtube',
          'Trending',
          [_program(9, 'Available outside Google Home')],
          browsable: 0,
        ),
        _channel(
          'com.spotify.tv.android',
          'Trending',
          [_program(10, 'Excluded music')],
        ),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
          id: 'netflix', label: 'Netflix', packageName: 'netflix'),
      ConfiguredService(id: 'hulu', label: 'Hulu', packageName: 'hulu'),
      ConfiguredService(id: 'apple', label: 'Apple TV', packageName: 'apple'),
      ConfiguredService(
          id: 'youtube', label: 'YouTube', packageName: 'youtube'),
      ConfiguredService(id: 'disney', label: 'Disney+', packageName: 'disney'),
      ConfiguredService(id: 'espn', label: 'ESPN', packageName: 'espn'),
      ConfiguredService(
        id: 'spotify',
        label: 'Spotify',
        packageName: 'com.spotify.tv.android',
      ),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();

    expect(
      channels.map((channel) => channel.title),
      [
        'Hulu',
        'Apple Original Shows and Movies',
        'Trending',
        'Recommended for you',
        'Live',
      ],
    );
    // A TV may leave provider channels disabled on Google's home screen while
    // still exposing valid programs to another launcher.
    expect(channels[2].items, hasLength(3));
    expect(channels.map((channel) => channel.title), isNot(contains('Top 10')));
    expect(
        channels.map((channel) => channel.title), isNot(contains('Watchlist')));
    expect(
      channels.expand((channel) => channel.items).map((item) => item.title),
      isNot(contains('Excluded album')),
    );
  });

  test('public Watch Next and Preview Channel watchlists are omitted',
      () async {
    final bridge = _FakeBridge(
      watchNext: [
        _watchlist(
          id: 1,
          packageName: 'disney',
          title: 'Only public saved title',
          savedAt: 1000,
        ),
      ],
      previewChannels: [
        _channel('disney', 'My List', [_program(1, 'Promotional saved item')]),
        _channel('hulu', 'Hulu Picks', [_program(2, 'Available provider row')]),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(id: 'disney', label: 'Disney+', packageName: 'disney'),
      ConfiguredService(id: 'hulu', label: 'Hulu', packageName: 'hulu'),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();

    expect(channels.map((channel) => channel.title), ['Hulu Picks']);
    expect(channels.single.items.single.title, 'Available provider row');
  });

  test("New follows the apps the viewer chose, in the viewer's order",
      () async {
    // The preview channels come from the home screen's apps, in its
    // order, not from the fixed service list.
    final bridge = _FakeBridge(
      previewChannels: [
        _channel('hulu', 'Hulu Picks', [_program(1, 'Hulu show')]),
        _channel('disney', 'Recommended for you', [_program(2, 'Disney show')]),
        _channel('crunchy', 'Simulcasts', [_program(3, 'Anime')]),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(id: 'hulu', label: 'Hulu', packageName: 'hulu'),
      ConfiguredService(id: 'disney', label: 'Disney+', packageName: 'disney'),
    ]);

    final channels = await AndroidNewArrivalsRepository(
      bridge,
      catalog,
      packagesInOrder: () => ['crunchy', 'disney'],
    ).loadChannels();

    expect(channels.map((channel) => channel.title),
        ['Simulcasts', 'Recommended for you']);
  });

  test('duplicate Apple shelves collapse by their published content', () async {
    final bridge = _FakeBridge(
      previewChannels: [
        _channel('apple', 'Apple TV', [
          _program(1, 'Show one', contentId: 'show-1'),
          _program(2, 'Show two', contentId: 'show-2'),
        ]),
        _channel('apple', 'Featured on Apple TV', [
          _program(11, 'Show one', contentId: 'show-1'),
          _program(12, 'Show two', contentId: 'show-2'),
        ]),
        _channel('apple', 'Apple TV Originals', [
          _program(20, 'Different show', contentId: 'show-3'),
        ]),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(id: 'apple', label: 'Apple TV', packageName: 'apple'),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();

    expect(channels, hasLength(2));
    expect(
      channels.map((channel) => channel.title),
      contains('Apple TV Originals'),
    );
    expect(
      channels.where(
        (channel) => channel.items.any((item) => item.contentId == 'show-1'),
      ),
      hasLength(1),
    );
  });

  test('only a high-confidence new season is duplicated into New', () async {
    final bridge = _FakeBridge(
      watchNext: [
        _newEpisode(
          id: 1,
          title: 'Season premiere',
          season: 2,
          episode: 1,
        ),
        _newEpisode(
          id: 2,
          title: 'Mid-season episode',
          season: 2,
          episode: 5,
        ),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
          id: 'service', label: 'Service', packageName: 'service'),
    ]);

    final newChannels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();
    final continueItems =
        await AndroidContinueWatchingRepository(bridge, catalog).loadItems();

    expect(
        newChannels.map((channel) => channel.title), ['New seasons for you']);
    expect(newChannels.single.items.single.title, 'Season premiere');
    expect(
      continueItems.map((item) => item.title),
      unorderedEquals(['Season premiere', 'Mid-season episode']),
    );
  });

  test('YouTube\'s recommendations lead the provider rows', () async {
    const youtube = 'com.google.android.youtube.tv';
    final bridge = _FakeBridge(
      previewChannels: [
        _channel('hulu', 'Hulu', [_program(1, 'Static')]),
        _channel(youtube, 'Free movies from YouTube', [_program(2, 'Movie')]),
        _channel(youtube, 'Recommended for you', [_program(3, 'Video')]),
        _channel('disney', 'Recommended for you', [_program(4, 'Show')]),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(id: 'hulu', label: 'Hulu', packageName: 'hulu'),
      ConfiguredService(id: 'youtube', label: 'YouTube', packageName: youtube),
      ConfiguredService(id: 'disney', label: 'Disney+', packageName: 'disney'),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();

    expect(
      [
        for (final channel in channels)
          '${channel.items.first.providerPackageName}: ${channel.title}',
      ],
      [
        '$youtube: Recommended for you',
        'hulu: Hulu',
        '$youtube: Free movies from YouTube',
        'disney: Recommended for you',
      ],
    );
  });

  test('a value an app wrote as the word null is no value', () async {
    final bridge = _FakeBridge(
      previewChannels: [
        _channel('peacock', 'Featured Content', [
          {
            ..._program(1, 'Bravo Fan Fest'),
            'releaseDate': 'null',
            'canonicalGenres': 'null',
            'description': ' null ',
          },
        ]),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
          id: 'peacock', label: 'Peacock', packageName: 'peacock'),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();
    final item = channels.single.items.single;
    expect(item.releaseDate, isNull);
    expect(item.canonicalGenres, isEmpty);
    expect(item.description, isEmpty);
  });

  test('the low-signal YouTube Trending channel is excluded', () async {
    final bridge = _FakeBridge(
      previewChannels: [
        _channel(
          'com.google.android.youtube.tv',
          'Trending',
          [_program(1, 'Unrelated video')],
        ),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
        id: 'youtube',
        label: 'YouTube',
        packageName: 'com.google.android.youtube.tv',
      ),
    ]);

    final channels =
        await AndroidNewArrivalsRepository(bridge, catalog).loadChannels();

    expect(channels, isEmpty);
  });

  test('Continue suppresses only known accidental movie and S1E1 starts',
      () async {
    final bridge = _FakeBridge(
      watchNext: [
        _played(
          id: 1,
          packageName: 'service',
          title: 'Accidental movie',
          position: 119000,
          duration: 7200000,
          programType: 0,
        ),
        _played(
          id: 2,
          packageName: 'service',
          title: 'Accidental pilot',
          position: 30000,
          duration: 2700000,
          programType: 3,
          season: 1,
          episode: 1,
        ),
        _played(
          id: 3,
          packageName: 'service',
          title: 'Established episode',
          position: 30000,
          duration: 2700000,
          programType: 3,
          season: 1,
          episode: 2,
        ),
        _played(
          id: 4,
          packageName: 'service',
          title: 'Next episode',
          position: 0,
          duration: 2700000,
          programType: 3,
          season: 1,
          episode: 1,
          watchNextType: 1,
        ),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
        id: 'service',
        label: 'Service',
        packageName: 'service',
      ),
    ]);

    final items =
        await AndroidContinueWatchingRepository(bridge, catalog).loadItems();

    expect(
      items.map((item) => item.title),
      unorderedEquals(['Established episode', 'Next episode']),
    );
  });

  test('Continue promotes meaningful local playback activity', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var now = DateTime.utc(2026, 10, 25, 12);
    final bridge = _FakeBridge(
      watchNext: [
        _played(
          id: 1,
          packageName: 'service',
          title: 'Provider newer',
          position: 10000,
          duration: 100000,
          engagement: 2000,
          programType: 3,
          season: 2,
          episode: 2,
        ),
        _played(
          id: 2,
          packageName: 'service',
          title: 'Played now',
          position: 10000,
          duration: 100000,
          engagement: 1000,
          programType: 3,
          season: 2,
          episode: 3,
        ),
      ],
    );
    const catalog = ServiceCatalog([
      ConfiguredService(
        id: 'service',
        label: 'Service',
        packageName: 'service',
      ),
    ]);
    final repository = AndroidContinueWatchingRepository(
      bridge,
      catalog,
      preferences: preferences,
      clock: () => now,
    );

    var items = await repository.loadItems();
    expect(items.first.title, 'Provider newer');

    now = now.add(const Duration(minutes: 1));
    bridge.watchNext[1]['positionMillis'] = 20000;
    items = await repository.loadItems();
    expect(items.first.title, 'Played now');
  });

  test('device history archives completion without suppressing live Continue',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final bridge = _FakeBridge(
      watchNext: [
        _played(
          id: 10,
          packageName: 'any.provider',
          title: 'Finished title',
          position: 95,
          duration: 100,
        ),
      ],
    );
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => DateTime.utc(2026, 10, 22),
    );

    await tracker.reconcile();

    final items = await history.loadItems();
    expect(items, hasLength(1));
    expect(items.single.disposition, LocalDisposition.finished);
    expect(items.single.suppressesContinueWatching, isFalse);
  });

  test(
      'device history confirms individual disappearance but ignores bulk reset',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final bridge = _FakeBridge(
      watchNext: [
        _played(id: 20, packageName: 'one', title: 'Individual'),
        _played(id: 30, packageName: 'profile', title: 'Profile one'),
        _played(id: 31, packageName: 'profile', title: 'Profile two'),
        _played(id: 32, packageName: 'profile', title: 'Profile three'),
      ],
    );
    var now = DateTime.utc(2026, 10, 22);
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => now,
    );

    await tracker.reconcile();
    bridge.watchNext = const [];
    await tracker.reconcile();
    now = now.add(const Duration(minutes: 6));
    await tracker.reconcile();

    final items = await history.loadItems();
    expect(items.map((item) => item.title), ['Individual']);
    expect(items.single.disposition, LocalDisposition.gaveUp);
  });

  test('episodes become Caught up only when no next episode appears', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final bridge = _FakeBridge(
      watchNext: [
        _played(
          id: 40,
          packageName: 'service',
          title: 'Series',
          position: 95,
          duration: 100,
          programType: 3,
          season: 2,
          episode: 8,
        ),
      ],
    );
    var now = DateTime.utc(2026, 10, 25);
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => now,
    );

    await tracker.reconcile();
    expect(await history.loadItems(), isEmpty);
    bridge.watchNext = const [];
    await tracker.reconcile();
    now = now.add(const Duration(minutes: 6));
    await tracker.reconcile();
    var items = await history.loadItems();
    expect(items.single.disposition, LocalDisposition.caughtUp);

    bridge.watchNext = [
      _played(
        id: 41,
        packageName: 'service',
        title: 'Series',
        position: 0,
        duration: 100,
        programType: 3,
        season: 3,
        episode: 1,
        watchNextType: 2,
      ),
    ];
    await tracker.reconcile();
    items = await history.loadItems();
    expect(items, isEmpty);
  });

  test('a provider-published next episode prevents Caught up history',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final bridge = _FakeBridge(
      watchNext: [
        _played(
          id: 50,
          packageName: 'service',
          title: 'Series',
          position: 95,
          duration: 100,
          programType: 3,
          season: 1,
          episode: 4,
        ),
      ],
    );
    var now = DateTime.utc(2026, 10, 25);
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => now,
    );

    await tracker.reconcile();
    bridge.watchNext = [
      _played(
        id: 51,
        packageName: 'service',
        title: 'Series',
        position: 0,
        duration: 100,
        programType: 3,
        season: 1,
        episode: 5,
        watchNextType: 1,
      ),
    ];
    await tracker.reconcile();
    now = now.add(const Duration(minutes: 6));
    await tracker.reconcile();

    expect(await history.loadItems(), isEmpty);
  });

  test('a removed archive stays removed while its provider row persists',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final watched = _played(
      id: 60,
      packageName: 'service',
      title: 'Watched movie',
      position: 95,
      duration: 100,
    );
    final bridge = _FakeBridge(watchNext: [watched]);
    var now = DateTime.utc(2026, 10, 25);
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => now,
    );

    await tracker.reconcile();
    var items = await history.loadItems();
    expect(items.single.disposition, LocalDisposition.finished);

    await history.remove(items.single.id);
    await tracker.reconcile();
    now = now.add(const Duration(days: 1));
    await tracker.reconcile();
    expect(await history.loadItems(), isEmpty,
        reason: 'the row is still published, so the removal holds');

    // Once the provider drops the row the removal is spent: watching the
    // movie again later is a new finish.
    bridge.watchNext = const [];
    await tracker.reconcile();
    expect(await history.loadItems(), isEmpty);
    bridge.watchNext = [watched];
    await tracker.reconcile();
    items = await history.loadItems();
    expect(items.single.disposition, LocalDisposition.finished);
  });

  test('rows held through a bulk reset expire instead of freezing the tracker',
      () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final history = SharedPreferencesLocalHistoryRepository(preferences);
    final bridge = _FakeBridge(
      watchNext: [
        _played(id: 30, packageName: 'profile', title: 'Profile one'),
        _played(id: 31, packageName: 'profile', title: 'Profile two'),
        _played(id: 32, packageName: 'profile', title: 'Profile three'),
      ],
    );
    var now = DateTime.utc(2026, 10, 25);
    final tracker = SharedPreferencesDeviceHistoryTracker(
      bridge,
      preferences,
      history,
      clock: () => now,
    );

    await tracker.reconcile();
    bridge.watchNext = const [];
    await tracker.reconcile();
    now = now.add(const Duration(days: 6));
    await tracker.reconcile();
    expect(await history.loadItems(), isEmpty,
        reason: 'a bulk disappearance is held, not archived');

    now = now.add(const Duration(days: 2));
    await tracker.reconcile();
    expect(await history.loadItems(), isEmpty,
        reason: 'rows that never came back are forgotten, not archived');

    // With the hold gone, the provider's next single disappearance is judged
    // on its own again rather than as yet another reset.
    bridge.watchNext = [
      _played(id: 33, packageName: 'profile', title: 'Profile later'),
    ];
    await tracker.reconcile();
    bridge.watchNext = const [];
    await tracker.reconcile();
    now = now.add(const Duration(minutes: 6));
    await tracker.reconcile();
    final items = await history.loadItems();
    expect(items.map((item) => item.title), ['Profile later']);
    expect(items.single.disposition, LocalDisposition.gaveUp);
  });
}

class _FakeBridge extends AndroidPlatformBridge {
  _FakeBridge({
    this.watchNext = const [],
    this.previewChannels = const [],
  });

  List<Map<String, Object?>> watchNext;
  List<Map<String, Object?>> previewChannels;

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
      previewChannels;
}

Map<String, Object?> _watchlist({
  required int id,
  required String packageName,
  required String title,
  required int savedAt,
}) =>
    {
      'id': id,
      'packageName': packageName,
      'providerName': packageName,
      'title': title,
      'intentUri': 'fixture-intent://$packageName/$id',
      'watchNextType': 3,
      'lastEngagementTimeMillis': savedAt,
    };

Map<String, Object?> _played({
  required int id,
  required String packageName,
  required String title,
  int position = 10,
  int duration = 100,
  int programType = 0,
  int? season,
  int? episode,
  int watchNextType = 0,
  int engagement = 1000,
}) =>
    {
      'id': id,
      'packageName': packageName,
      'providerName': packageName,
      'title': title,
      'intentUri': 'fixture-intent://$packageName/$id',
      'watchNextType': watchNextType,
      'positionMillis': position,
      'durationMillis': duration,
      'lastEngagementTimeMillis': engagement,
      'programType': programType,
      'seasonNumber': season,
      'episodeNumber': episode,
    };

Map<String, Object?> _newEpisode({
  required int id,
  required String title,
  required int season,
  required int episode,
}) =>
    {
      'id': id,
      'packageName': 'service',
      'providerName': 'Service',
      'title': title,
      'intentUri': 'fixture-intent://service/$id',
      'watchNextType': 2,
      'seasonNumber': season,
      'episodeNumber': episode,
      'lastEngagementTimeMillis': 1000 + id,
    };

Map<String, Object?> _channel(
  String packageName,
  String title,
  List<Map<String, Object?>> programs, {
  int browsable = 1,
}) =>
    {
      'id': '$packageName-$title',
      'packageName': packageName,
      'providerName': packageName,
      'title': title,
      'browsable': browsable,
      'programs': programs,
    };

Map<String, Object?> _program(
  int id,
  String title, {
  String? contentId,
}) =>
    {
      'id': id,
      'title': title,
      'contentId': contentId,
      'intentUri': 'fixture-intent://program/$id',
      'weight': id,
    };
