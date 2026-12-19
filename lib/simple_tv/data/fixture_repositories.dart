/*
 * Simple TV - offline fixture adapters for the first UI vertical slice.
 * Licensed under GPL-3.0-or-later.
 */

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'local_history_repository.dart' show completedFrom;

const _fixtureArtworkRatio = 16 / 9;

ArtworkReference _art(int index) => ArtworkReference(
      primaryUri: Uri.parse('fixture://program/$index'),
      intrinsicAspectRatio: _fixtureArtworkRatio,
    );

class FixtureContinueWatchingRepository implements ContinueWatchingRepository {
  FixtureContinueWatchingRepository({this.kept});

  /// The cards held beyond the fixed rows, first, as a real repository
  /// ranks a card the viewer just brought back.
  final KeptCards? kept;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async {
    final listed = _listed;
    final ids = {for (final item in listed) item.id};
    final view = await kept?.keptCards(listed) ?? KeptCardsView.empty;
    return [
      for (final item in view.items)
        if (!ids.contains(item.id)) item,
      ...listed,
    ];
  }

  List<ContinueWatchingItem> get _listed => [
        ContinueWatchingItem(
          id: 'continue-coastline',
          providerName: 'Hulu',
          title: 'Edge of the Coast',
          episodeTitle: 'The Long Way Home',
          playbackIntent: Uri.parse('fixture-intent://continue/coastline'),
          artwork: _art(0),
          position: const Duration(minutes: 31),
          duration: const Duration(minutes: 52),
        ),
        ContinueWatchingItem(
          id: 'continue-orbit',
          providerName: 'Apple TV',
          title: 'Beyond Orbit',
          episodeTitle: 'First Light',
          playbackIntent: Uri.parse('fixture-intent://continue/orbit'),
          artwork: _art(1),
          position: const Duration(minutes: 18),
          duration: const Duration(minutes: 47),
        ),
        ContinueWatchingItem(
          id: 'continue-table',
          providerName: 'Max',
          title: 'At the Table',
          episodeTitle: 'Fire and Salt',
          playbackIntent: Uri.parse('fixture-intent://continue/table'),
          artwork: _art(2),
          position: const Duration(minutes: 22),
          duration: const Duration(minutes: 44),
        ),
        ContinueWatchingItem(
          id: 'continue-alpine',
          providerName: 'Prime Video',
          title: 'Alpine Passage',
          episodeTitle: 'The Crossing',
          playbackIntent: Uri.parse('fixture-intent://continue/alpine'),
          artwork: _art(3),
          position: const Duration(minutes: 12),
          duration: const Duration(minutes: 49),
        ),
        ContinueWatchingItem(
          id: 'continue-archive',
          providerName: 'Apple TV',
          title: 'The Archive',
          episodeTitle: 'Index',
          playbackIntent: Uri.parse('fixture-intent://continue/archive'),
          artwork: _art(4),
          position: const Duration(minutes: 26),
          duration: const Duration(minutes: 51),
        ),
        ContinueWatchingItem(
          id: 'continue-north',
          providerName: 'Disney+',
          title: 'North of Night',
          episodeTitle: 'Aurora',
          playbackIntent: Uri.parse('fixture-intent://continue/north'),
          artwork: _art(5),
          position: const Duration(minutes: 8),
          duration: const Duration(minutes: 46),
        ),
        ContinueWatchingItem(
          id: 'continue-return',
          providerName: 'Peacock',
          title: 'The Return',
          episodeTitle: 'Home Water',
          playbackIntent: Uri.parse('fixture-intent://continue/return'),
          artwork: _art(0),
          position: const Duration(minutes: 16),
          duration: const Duration(minutes: 43),
        ),
        ContinueWatchingItem(
          id: 'continue-field',
          providerName: 'Paramount+',
          title: 'Open Field',
          episodeTitle: 'Dusk',
          playbackIntent: Uri.parse('fixture-intent://continue/field'),
          artwork: _art(1),
          position: const Duration(minutes: 21),
          duration: const Duration(minutes: 50),
        ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

class FixtureNewArrivalsRepository implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => [
        ArrivalChannel(
          id: 'hulu-spotlight',
          providerName: 'Hulu',
          title: 'Hulu Spotlight',
          items: [
            ArrivalItem(
              id: 'arrival-coastline',
              providerName: 'Hulu',
              channelTitle: 'Hulu Spotlight',
              title: 'Edge of the Coast',
              description:
                  'A photographer follows a disappearing road along the northern sea.',
              playbackIntent: Uri.parse('fixture-intent://new/coastline'),
              artwork: _art(0),
              runtime: const Duration(minutes: 48),
              previewVideoUri:
                  Uri.parse('https://example.com/arctic-preview.mp4'),
            ),
            ArrivalItem(
              id: 'arrival-table',
              providerName: 'Hulu',
              channelTitle: 'Hulu Spotlight',
              title: 'At the Table',
              description:
                  'Two chefs rebuild a neighborhood restaurant one service at a time.',
              playbackIntent: Uri.parse('fixture-intent://new/table'),
              artwork: _art(2),
              runtime: const Duration(minutes: 42),
            ),
            ArrivalItem(
              id: 'arrival-alpine',
              providerName: 'Hulu',
              channelTitle: 'Hulu Spotlight',
              title: 'Alpine Passage',
              description:
                  'An expedition crosses the high country before winter closes in.',
              playbackIntent: Uri.parse('fixture-intent://new/alpine'),
              artwork: _art(3),
            ),
            ArrivalItem(
              id: 'arrival-archive-hulu',
              providerName: 'Hulu',
              channelTitle: 'Hulu Spotlight',
              title: 'The Archive',
              description: 'A sealed collection opens for one night.',
              playbackIntent: Uri.parse('fixture-intent://new/archive-hulu'),
              artwork: _art(4),
            ),
            ArrivalItem(
              id: 'arrival-north-hulu',
              providerName: 'Hulu',
              channelTitle: 'Hulu Spotlight',
              title: 'North of Night',
              description: 'Winter light returns to a remote valley.',
              playbackIntent: Uri.parse('fixture-intent://new/north-hulu'),
              artwork: _art(5),
            ),
          ],
        ),
        ArrivalChannel(
          id: 'apple-first-look',
          providerName: 'Apple TV',
          title: 'First Look',
          items: [
            ArrivalItem(
              id: 'arrival-orbit',
              providerName: 'Apple TV',
              channelTitle: 'First Look',
              title: 'Beyond Orbit',
              description:
                  'A lunar field team finds evidence that changes the mission overnight.',
              playbackIntent: Uri.parse('fixture-intent://new/orbit'),
              artwork: _art(1),
              runtime: const Duration(minutes: 51),
            ),
            ArrivalItem(
              id: 'arrival-archive',
              providerName: 'Apple TV',
              channelTitle: 'First Look',
              title: 'The Archive',
              description:
                  'A historian enters a sealed collection where every record has a cost.',
              playbackIntent: Uri.parse('fixture-intent://new/archive'),
              artwork: _art(4),
            ),
            ArrivalItem(
              id: 'arrival-north',
              providerName: 'Apple TV',
              channelTitle: 'First Look',
              title: 'North of Night',
              description:
                  'A remote community prepares for the brightest winter in a generation.',
              playbackIntent: Uri.parse('fixture-intent://new/north'),
              artwork: _art(5),
              runtime: const Duration(minutes: 57),
            ),
            ArrivalItem(
              id: 'arrival-coastline-apple',
              providerName: 'Apple TV',
              channelTitle: 'First Look',
              title: 'Coastline',
              description: 'A northern road reaches its last harbor.',
              playbackIntent: Uri.parse('fixture-intent://new/coastline-apple'),
              artwork: _art(0),
            ),
            ArrivalItem(
              id: 'arrival-table-apple',
              providerName: 'Apple TV',
              channelTitle: 'First Look',
              title: 'The Last Table',
              description: 'One final service changes a neighborhood.',
              playbackIntent: Uri.parse('fixture-intent://new/table-apple'),
              artwork: _art(2),
            ),
          ],
        ),
        ArrivalChannel(
          id: 'disney-recommended',
          providerName: 'Disney+',
          title: 'Recommended for you',
          items: [
            ArrivalItem(
              id: 'arrival-disney-north',
              providerName: 'Disney+',
              channelTitle: 'Recommended for you',
              title: 'North of Night',
              description: 'A family follows the winter lights home.',
              playbackIntent: Uri.parse('fixture-intent://new/disney-north'),
              artwork: _art(5),
            ),
            ArrivalItem(
              id: 'arrival-disney-coast',
              providerName: 'Disney+',
              channelTitle: 'Recommended for you',
              title: 'Coastline',
              description: 'The sea reveals an overlooked path.',
              playbackIntent: Uri.parse('fixture-intent://new/disney-coast'),
              artwork: _art(0),
            ),
            ArrivalItem(
              id: 'arrival-disney-orbit',
              providerName: 'Disney+',
              channelTitle: 'Recommended for you',
              title: 'Beyond Orbit',
              description: 'A lunar team makes an impossible discovery.',
              playbackIntent: Uri.parse('fixture-intent://new/disney-orbit'),
              artwork: _art(1),
            ),
            ArrivalItem(
              id: 'arrival-disney-table',
              providerName: 'Disney+',
              channelTitle: 'Recommended for you',
              title: 'At the Table',
              description: 'A kitchen brings old friends together.',
              playbackIntent: Uri.parse('fixture-intent://new/disney-table'),
              artwork: _art(2),
            ),
            ArrivalItem(
              id: 'arrival-disney-alpine',
              providerName: 'Disney+',
              channelTitle: 'Recommended for you',
              title: 'Alpine Passage',
              description: 'An expedition races the first snow.',
              playbackIntent: Uri.parse('fixture-intent://new/disney-alpine'),
              artwork: _art(3),
            ),
          ],
        ),
      ];
}

/// The fixture TV's apps: eleven shown, three more on the TV, and the
/// choice kept in memory (Settings, Apps).
class FixtureInstalledAppsRepository
    implements InstalledAppsRepository, AppChoiceRepository {
  static const _apps = [
    ('netflix', 'Netflix', 0xFFE50914),
    ('prime-video', 'Prime Video', 0xFF1399E5),
    ('max', 'Max', 0xFF4556FF),
    ('hulu', 'Hulu', 0xFF35D26F),
    ('apple-tv', 'Apple TV', 0xFFF2F2F2),
    ('peacock', 'Peacock', 0xFFF2C94C),
    ('youtube', 'YouTube', 0xFFFF3B30),
    ('disney-plus', 'Disney+', 0xFF2778B9),
    ('espn', 'ESPN', 0xFFE52B34),
    ('paramount-plus', 'Paramount+', 0xFF328ED8),
    ('spotify', 'Spotify', 0xFF1ED760),
  ];

  static const _more = [
    ('crunchyroll', 'Crunchyroll', 0xFFF47521),
    ('pluto', 'Pluto TV', 0xFFFFF200),
    ('tubi', 'Tubi', 0xFF7408FF),
  ];

  static InstalledApp _app((String, String, int) entry) => InstalledApp(
        id: 'fixture-${entry.$1}',
        label: entry.$2,
        accentColor: entry.$3,
        packageName: 'fixture.${entry.$1}',
      );

  final Map<String, InstalledApp> _all = {
    for (final entry in [..._apps, ..._more])
      'fixture.${entry.$1}': _app(entry),
  };

  late List<String> _shown = [for (final entry in _apps) 'fixture.${entry.$1}'];

  @override
  Future<List<InstalledApp>> loadApprovedApps() async =>
      [for (final packageName in _shown) _all[packageName]!];

  @override
  Future<AppChoice> loadChoice() async => AppChoice(
        shown: await loadApprovedApps(),
        others: [
          for (final entry in _all.entries)
            if (!_shown.contains(entry.key)) entry.value,
        ]..sort((a, b) => a.label.compareTo(b.label)),
      );

  @override
  Future<void> saveShown(List<String> packageNames) async {
    _shown = [
      for (final packageName in packageNames)
        if (_all.containsKey(packageName)) packageName,
    ];
  }
}

class InMemoryLocalHistoryRepository implements LocalHistoryRepository {
  final List<CompletedItem> _items = [
    CompletedItem(
      id: 'history-alpine',
      providerName: 'Prime Video',
      title: 'Alpine Passage',
      playbackIntent: Uri.parse('fixture-intent://history/alpine'),
      artwork: ArtworkReference(
        primaryUri: Uri.parse('fixture://program/3'),
        intrinsicAspectRatio: _fixtureArtworkRatio,
      ),
      disposition: LocalDisposition.finished,
    ),
  ];

  @override
  Future<List<CompletedItem>> loadItems() async => List.unmodifiable(_items);

  @override
  Future<void> saveDisposition(
    ContinueWatchingItem item,
    LocalDisposition disposition, {
    bool byViewer = true,
    DateTime? recordedAt,
    bool listed = true,
    List<String> seenEpisodes = const [],
  }) async {
    _items.removeWhere((candidate) => candidate.id == item.id);
    _items.insert(
      0,
      completedFrom(
        item,
        disposition,
        byViewer: byViewer,
        recordedAt: recordedAt,
        listed: listed,
        seenEpisodes: seenEpisodes,
      ),
    );
  }

  @override
  Future<void> saveItems(List<CompletedItem> items) async {
    _items
      ..clear()
      ..addAll(items);
  }

  @override
  Future<void> remove(String id) async {
    _items.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> hide(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(
      disposition: LocalDisposition.hidden,
      byViewer: true,
    );
  }

  @override
  Future<void> clearLegacyAutomaticItems() async {
    _items.removeWhere((item) => !item.byViewer);
  }
}

/// Decides nothing on its own; holds the cards the viewer brings back.
class FixtureDeviceHistoryTracker implements DeviceHistoryTracker, KeptCards {
  final Map<String, ContinueWatchingItem> _restored = {};
  final Set<String> _broughtBack = {};

  @override
  Future<void> reconcile() async {}

  @override
  Future<void> observe() async {}

  @override
  Future<void> bringBack(
    ContinueWatchingItem item, {
    required bool listed,
  }) async {
    if (listed) {
      _broughtBack.add(item.id);
    } else {
      _restored[item.id] = item;
    }
  }

  @override
  Future<KeptCardsView> keptCards(List<ContinueWatchingItem> listed) async {
    final ids = {for (final item in listed) item.id};
    return KeptCardsView(
      items: [
        for (final item in _restored.values)
          if (!ids.contains(item.id)) item.asKept(),
      ],
      showAnyway: _broughtBack.intersection(ids),
    );
  }
}

class FixtureBackgroundRepository implements BackgroundRepository {
  @override
  Future<List<BackgroundSelection>> loadPictures() async => const [
        BackgroundSelection(
          assetPath: 'assets/simple_tv/background-bierstadt.jpg',
          description: 'Yosemite Valley scenic painting',
        ),
      ];

  @override
  Future<String?> picturesFolder() async => null;
}

/// Settings kept in memory.
class FixtureSettingsRepository implements SettingsRepository {
  var _backgroundSource = BackgroundSource.pictures;
  String? _lastPicture;

  @override
  Future<void> saveSessionTurn(int turn) async {}

  @override
  Future<void> saveBackgroundSource(BackgroundSource source) async {
    _backgroundSource = source;
  }

  @override
  Future<void> saveLastPicture(String key) async {
    _lastPicture = key;
  }

  @override
  Future<LauncherSettings> loadSettings() async => LauncherSettings(
        motionPreviewsEnabled: false,
        backgroundSource: _backgroundSource,
        lastPicture: _lastPicture,
        approvedServiceIds: const [
          'netflix',
          'prime-video',
          'max',
          'hulu',
          'apple-tv',
          'peacock',
          'youtube',
          'disney-plus',
          'espn',
          'paramount-plus',
          'spotify',
        ],
      );
}

class FixtureContentLauncher implements ContentLauncher {
  /// Whether apps accept the links they are handed.
  bool acceptsLinks = true;

  /// The links handed to apps, in order.
  final List<Uri> launched = [];

  @override
  Future<bool> launchApp(InstalledApp app) async => true;

  @override
  Future<bool> launchProviderIntent(
    Uri intentUri, {
    required String? expectedPackage,
  }) async {
    launched.add(intentUri);
    return acceptsLinks;
  }
}

class FixtureArtworkRepository implements ArtworkRepository {
  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async => artwork;
}

class FixtureDiagnosticsRepository implements DiagnosticsRepository {
  @override
  Future<DiagnosticsSnapshot> loadSnapshot() async => const DiagnosticsSnapshot(
        manufacturer: 'Fixture',
        model: '1920x1080 test canvas',
        sdk: 0,
        applicationId: 'fixture',
        readTvListingsPermission: false,
        watchNext: DiagnosticProviderStatus(readable: true, count: 3),
        previewChannels: DiagnosticProviderStatus(readable: true, count: 2),
        launchableApps: [],
      );
}

/// Records every launch and answers with the availability it was given.
class FixtureSystemServices implements SystemServices {
  FixtureSystemServices({
    this.searchAvailable = true,
    this.youtubeAvailable = true,
    this.settingsAvailable = true,
    this.version = '0.1.0',
  });

  final bool searchAvailable;
  final bool youtubeAvailable;
  final bool settingsAvailable;
  final String? version;
  final List<String> searches = [];
  final List<String> trailers = [];
  final List<String> trailerSearches = [];
  var settingsOpened = 0;
  var quickSettingsOpened = 0;

  @override
  Future<bool> openSystemSearch(String query) async {
    searches.add(query);
    return searchAvailable;
  }

  @override
  Future<bool> playYouTubeTrailer(String videoId) async {
    trailers.add(videoId);
    return youtubeAvailable;
  }

  @override
  Future<bool> searchYouTubeTrailer(String title) async {
    trailerSearches.add(title);
    return youtubeAvailable;
  }

  @override
  Future<bool> openSystemSettings() async {
    settingsOpened++;
    return settingsAvailable;
  }

  @override
  Future<bool> openQuickSettings() async {
    quickSettingsOpened++;
    return settingsAvailable;
  }

  @override
  Future<String?> appVersion() async => version;
}

SimpleTvDependencies createFixtureDependencies() {
  final apps = FixtureInstalledAppsRepository();
  final deviceHistory = FixtureDeviceHistoryTracker();
  return SimpleTvDependencies(
    continueWatching: FixtureContinueWatchingRepository(kept: deviceHistory),
    newArrivals: FixtureNewArrivalsRepository(),
    installedApps: apps,
    localHistory: InMemoryLocalHistoryRepository(),
    deviceHistory: deviceHistory,
    artwork: FixtureArtworkRepository(),
    background: FixtureBackgroundRepository(),
    settings: FixtureSettingsRepository(),
    launcher: FixtureContentLauncher(),
    diagnostics: FixtureDiagnosticsRepository(),
    systemServices: FixtureSystemServices(),
    appChoice: apps,
  );
}
