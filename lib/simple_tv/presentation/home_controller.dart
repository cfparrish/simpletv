/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/larger_artwork.dart';
import '../domain/models.dart';
import '../domain/picture_rotation.dart';
import '../domain/repositories.dart';
import '../ruh/ruh_models.dart';
import '../ruh/ruh_shelves_repository.dart';
import '../ruh/ruh_title_match.dart';
import '../ruh/ruh_trending.dart';
import 'widgets/art_shape.dart';

class HomeController extends ChangeNotifier {
  HomeController(this.dependencies) : _ruh = dependencies.ruhShelves {
    _ruh?.addListener(_handleRuhChange);
    if (_ruh != null) {
      // The repository only fetches when its feed is older than the feed's
      // own refresh interval; this tick just gives it the chance while the
      // launcher sits in front with nothing else happening.
      _ruhTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!_suspended) unawaited(_refreshRuh());
      });
    }
    // A card's day in Continue Watching after its app dropped it, and a
    // short start's week, end on a pass: while the launcher sits in front
    // with nothing changing, this gives it one.
    _historyTimer = Timer.periodic(historyPassInterval, (_) {
      if (!_suspended) unawaited(refreshProviderContent());
    });
    _contentSubscription = dependencies.contentChanges.listen(
      (_) {
        // While another app is in front the rows are only noted (where each
        // has got to, for Finished or moved on), never shown or judged;
        // resumeRefreshes reloads them once the launcher is back.
        if (_suspended) {
          _observeDebounce?.cancel();
          _observeDebounce = Timer(observeDelay, () => unawaited(_observe()));
          return;
        }
        _contentDebounce?.cancel();
        _contentDebounce = Timer(
          const Duration(milliseconds: 400),
          () => unawaited(refreshProviderContent()),
        );
      },
      onError: (_) {
        // Lifecycle refresh remains available when an OEM blocks observation.
      },
    );
  }

  final SimpleTvDependencies dependencies;

  LoadState state = LoadState.loading;
  Object? error;
  List<ContinueWatchingItem> continueWatching = const [];
  List<ArrivalChannel> arrivalChannels = const [];

  /// The linked Ruh account's shelves, empty when nothing is linked or this
  /// build has no Ruh configuration: its lists, then the week's trending
  /// titles (kind trending), which [trendingRows] splits for this TV.
  List<CatalogShelf> ruhShelves = const [];

  /// The account's own lists, without the trending titles.
  List<CatalogShelf> get listShelves => [
        for (final shelf in ruhShelves)
          if (shelf.kind != CatalogShelfKind.trending) shelf,
      ];

  /// The week's trending titles as this TV's two rows: those its apps
  /// include or play free, and those it could rent or buy (null when none).
  /// Worked out again only when the feed or the apps change.
  ({CatalogShelf? services, CatalogShelf? toBuy}) get trendingRows {
    CatalogShelf? trending;
    for (final shelf in ruhShelves) {
      if (shelf.kind == CatalogShelfKind.trending) trending = shelf;
    }
    if (trending == null) return (services: null, toBuy: null);
    final memo = _trendingMemo;
    if (memo != null &&
        identical(memo.from, trending) &&
        identical(memo.apps, installedApps)) {
      return memo.rows;
    }
    final rows = splitTrending(trending, installedApps);
    _trendingMemo = (from: trending, apps: installedApps, rows: rows);
    return rows;
  }

  ({
    CatalogShelf from,
    List<InstalledApp> apps,
    ({CatalogShelf? services, CatalogShelf? toBuy}) rows,
  })? _trendingMemo;

  /// How many cards of a row show on screen at rest: four and part of a
  /// fifth.
  static const cardsOnScreen = 5;

  /// Whether For You's first two rows have what they show on screen: the
  /// data is loaded, and the pictures of the cards on screen have arrived
  /// (or could not be had) in Continue Watching and, on a linked TV, in
  /// Trending (whose row is known once the saved feed has been read). The
  /// home screen keeps the rows dark until then, or until it stops waiting.
  bool get firstRowsReady {
    if (state != LoadState.ready) return false;
    bool pending(ArtworkReference? artwork) =>
        artwork != null &&
        artworkPending(artwork) &&
        !_unreadableArtwork.contains(_artworkKey(artwork));
    if (continueWatching
        .take(cardsOnScreen)
        .any((item) => pending(item.artwork))) {
      return false;
    }
    final ruh = _ruh;
    if (ruh == null) return true;
    if (!_ruhRestored) return false;
    if (!ruh.isLinked) return true;
    final trending = trendingRows.services;
    return trending == null ||
        !trending.items
            .take(cardsOnScreen)
            .any((title) => pending(title.artwork) || pending(title.cardArtwork));
  }

  /// New's catalog rows, top to bottom: trending on this TV's services,
  /// trending to buy, then the account's lists.
  List<CatalogShelf> get newCatalogShelves {
    final trending = trendingRows;
    return [
      if (trending.services case final services?) services,
      if (trending.toBuy case final toBuy?) toBuy,
      ...listShelves,
    ];
  }

  /// Why the Ruh cache or refresh failed inside the launcher, for
  /// Diagnostics. The repository reports its own network and storage errors.
  String? ruhLoadError;

  /// The destination on screen. Posters for the catalog shelves beyond the
  /// first few are fetched only while New is showing.
  HomeDestination destination = HomeDestination.forYou;

  /// The apps the home screen shows, in the viewer's order.
  List<InstalledApp> apps = const [];

  /// Every app on this TV, shown or not: what the cards' where-to-watch
  /// marks and the trending rows count as the viewer's services, so hiding
  /// an app from the home screen does not make its titles look unavailable.
  List<InstalledApp> installedApps = const [];

  /// The history the viewer sees: hidden entries are stored like any other
  /// disposition so they survive a refresh, but they belong on no shelf.
  List<CompletedItem> history = const [];
  List<CompletedItem> _storedHistory = const [];
  BackgroundSelection? background;

  /// What the background shows (Settings, Background).
  BackgroundSource get backgroundSource => _backgroundSource;
  var _backgroundSource = BackgroundSource.pictures;
  LauncherSettings settings = const LauncherSettings(
    motionPreviewsEnabled: false,
    approvedServiceIds: [],
  );

  /// How many catalog shelves get their posters while another destination
  /// is showing: the two trending rows (For You shows the first) and the
  /// first two lists.
  static const eagerRuhShelves = 4;

  final RuhShelvesRepository? _ruh;
  List<CatalogShelf>? _appliedRuhShelves;

  /// Whether the Ruh state on disk has been read, so the TV knows whether it
  /// is linked: until then the background takes no card's picture.
  var _ruhRestored = false;
  RuhTitleMatcher _ruhMatcher = RuhTitleMatcher.empty;

  /// Every Continue Watching row the apps publish now, before the TV's own
  /// moves hide some, and without the cards Simple TV holds: whether a card
  /// moving between the rows is one its app lists.
  Set<String> _providerContinueIds = const {};
  Timer? _ruhTimer;
  StreamSubscription<String>? _contentSubscription;
  Timer? _contentDebounce;
  Timer? _observeDebounce;
  Timer? _historyTimer;

  /// How often the rows are read again while the launcher sits in front.
  static const historyPassInterval = Duration(minutes: 30);

  /// Continue Watching as last read, before the cards in Finished or moved
  /// on are taken out: what [continueWatching] is drawn from again whenever
  /// the history changes, so a card that leaves Finished shows at once.
  List<ContinueWatchingItem> _published = const [];

  /// How long the rows are left to settle, while another app is in front,
  /// before they are noted: an app writes its row several times as playback
  /// starts and stops.
  static const observeDelay = Duration(seconds: 5);

  /// Changes to the history, the tracker's passes and the viewer's moves,
  /// one at a time, so neither saves over the other.
  Future<void> _historyWork = Future.value();
  var _refreshing = false;
  var _refreshAgain = false;
  var _hydrating = false;
  var _hydrateAgain = false;
  var _suspended = false;
  var _syncingDeviceHistory = false;

  /// The pictures the background takes turns with: the bundled paintings,
  /// then the viewer's own.
  List<BackgroundSelection> _pictures = const [];

  /// The picture the background showed last, by its key in the rotation.
  String? _lastPicture;
  var _sessionTurn = 0;
  var _backgroundChosen = false;
  var _disposed = false;
  final Map<String, Future<ArtworkReference>> _artworkLoads = {};

  /// Pictures asked for that came back without bytes: no longer on their
  /// way, so the rows' first appearance does not wait for them.
  final Set<String> _unreadableArtwork = {};

  /// Artwork already fetched, by address. A row that comes back from a
  /// refresh with the same picture gets the very same bytes, so its card
  /// neither flashes nor decodes again.
  final ArtworkCache _artworkCache = ArtworkCache();

  /// Artwork arrives one picture at a time from three workers; the
  /// listeners hear about a batch of them at once rather than per picture.
  Timer? _artworkNotify;

  /// Catalog posters whose download failed. They are not asked for again
  /// until the feed changes or the launcher resumes.
  final Set<String> _failedRuhArtwork = {};

  /// Hero pictures that could be had neither bigger nor as they were; they
  /// are not asked for again until the launcher resumes.
  final Set<String> _failedHeroArtwork = {};

  Future<void> load() async {
    state = LoadState.loading;
    error = null;
    notifyListeners();

    try {
      final results = await Future.wait<Object>([
        dependencies.continueWatching.loadItems(),
        dependencies.newArrivals.loadChannels(),
        _loadApps(),
        dependencies.localHistory.loadItems(),
        dependencies.background.loadPictures(),
        dependencies.settings.loadSettings(),
      ]);
      _published = results[0] as List<ContinueWatchingItem>;
      _providerContinueIds = _listedIds(_published);
      arrivalChannels = results[1] as List<ArrivalChannel>;
      final loadedApps =
          results[2] as ({List<InstalledApp> shown, List<InstalledApp> all});
      apps = loadedApps.shown;
      installedApps = loadedApps.all;
      _setHistory(results[3] as List<CompletedItem>);
      continueWatching = _withoutLocalHistory(_published);
      _pictures = results[4] as List<BackgroundSelection>;
      settings = results[5] as LauncherSettings;
      _sessionTurn = settings.sessionTurn;
      _backgroundSource = settings.backgroundSource;
      _lastPicture = settings.lastPicture;
      _backgroundChosen = false;
      _chooseBackground();
      // Each destination owns its honest empty state; keep navigation usable
      // even when the TV has not supplied any rows yet.
      state = LoadState.ready;
      unawaited(_hydrateArtwork());
      unawaited(_reconcileDeviceHistory());
      // The Ruh cache and feed come after the shell is up: a slow secure
      // store or a bad cache file can never hold the first frame or put the
      // launcher into its error state.
      unawaited(_loadRuhCache());
    } catch (caught) {
      error = caught;
      state = LoadState.error;
    }
    notifyListeners();
  }

  /// Stops provider refreshes while another app is in front. Querying the
  /// providers and decoding artwork then only costs the app that is playing.
  void suspendRefreshes() {
    _suspended = true;
    _contentDebounce?.cancel();
  }

  /// Notes where the apps' rows have got to while another app is in front.
  Future<void> _observe() => _historyTask(() async {
        if (_disposed || !_suspended) return;
        await dependencies.deviceHistory.observe();
      });

  /// Reloads what may have changed while the launcher was away: the provider
  /// rows (the viewer has probably been watching) and the installed apps
  /// (one may have been installed or removed). Posters and hero pictures
  /// that failed before get another chance.
  Future<void> resumeRefreshes() async {
    _suspended = false;
    _observeDebounce?.cancel();
    _failedRuhArtwork.clear();
    _failedHeroArtwork.clear();
    await Future.wait<void>([
      refreshProviderContent(),
      reloadApps(),
      _reloadPictures(),
    ]);
  }

  /// Reads the pictures again, so pictures added to the TV's folder take
  /// their turns from the next session; the one on screen stays.
  Future<void> _reloadPictures() async {
    final List<BackgroundSelection> pictures;
    try {
      pictures = await dependencies.background.loadPictures();
    } on Object {
      return; // The list from before serves.
    }
    if (_disposed || pictures.isEmpty) return;
    _pictures = pictures;
  }

  /// Tells the controller which destination is showing; entering New fetches
  /// the posters of the catalog shelves beyond the eager few.
  void setDestination(HomeDestination value) {
    if (destination == value) return;
    destination = value;
    if (value == HomeDestination.newArrivals) unawaited(_hydrateArtwork());
  }

  /// The viewer changed the home screen's apps in Settings: the app row,
  /// the Apps page and New's rows follow.
  Future<void> appsChosen() =>
      Future.wait<void>([reloadApps(), refreshProviderContent()]);

  /// Reads the home screen's apps again, after a resume (one may have been
  /// installed or removed) or a change in Settings.
  Future<void> reloadApps() async {
    final loaded = await _loadApps();
    if (_disposed) return;
    apps = loaded.shown;
    installedApps = loaded.all;
    notifyListeners();
  }

  /// The apps the home screen shows, and every app on the TV. Without a
  /// choice to read (a build or test without Settings' Apps page) the two
  /// are the same list.
  Future<({List<InstalledApp> shown, List<InstalledApp> all})>
      _loadApps() async {
    final choice = dependencies.appChoice;
    if (choice == null) {
      final shown = await dependencies.installedApps.loadApprovedApps();
      return (shown: shown, all: shown);
    }
    try {
      final loaded = await choice.loadChoice();
      return (shown: loaded.shown, all: [...loaded.shown, ...loaded.others]);
    } catch (_) {
      // The TV did not list its apps: the Apps page shows its empty state.
      return (shown: const <InstalledApp>[], all: const <InstalledApp>[]);
    }
  }

  Future<void> refreshProviderContent() async {
    if (_disposed || _suspended) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      do {
        _refreshAgain = false;
        final results = await Future.wait<Object>([
          dependencies.continueWatching.loadItems(),
          dependencies.newArrivals.loadChannels(),
        ]);
        if (_disposed) return;
        _published = results[0] as List<ContinueWatchingItem>;
        _providerContinueIds = _listedIds(_published);
        continueWatching = _withoutLocalHistory(_published);
        arrivalChannels = results[1] as List<ArrivalChannel>;
        _applyCachedArtwork();
        notifyListeners();
        unawaited(_hydrateArtwork());
        unawaited(_reconcileDeviceHistory());
        unawaited(_refreshRuh());
      } while (_refreshAgain && !_disposed);
    } finally {
      _refreshing = false;
    }
  }

  /// Restores the last good feed from disk, then asks for a fresh one.
  Future<void> _loadRuhCache() async {
    final ruh = _ruh;
    if (ruh == null) return;
    try {
      final shelves = await ruh.loadCached();
      if (_disposed) return;
      _ruhRestored = true;
      _applyRuhShelves(shelves);
      // Heard even when the saved shelves match what is shown: the home
      // screen waits to know whether the TV is linked.
      notifyListeners();
    } on Object catch (caught) {
      if (_disposed) return;
      _ruhRestored = true;
      ruhLoadError = '$caught';
      notifyListeners();
    }
    _chooseBackground();
    await _refreshRuh();
  }

  /// Rate and Lists for the title panel, while the TV is linked to an
  /// account.
  RuhTitleActions? get ruhTitleActions {
    final ruh = _ruh;
    if (ruh == null || !ruh.isLinked) return null;
    return switch (ruh) {
      final RuhTitleActions actions => actions,
      _ => null,
    };
  }

  /// The Ruh title a Continue Watching or Finished card stands for, on a
  /// linked TV: one in the account's lists or trending this week, matched by
  /// name on the TV. Null when there is none, or no telling which.
  RuhKnownTitle? ruhTitleFor(String name, ProgramContentType type) =>
      ruhTitleActions == null ? null : _ruhMatcher.match(name, type);

  /// The card the feed has for a Ruh title, for its runtime or seasons in a
  /// Continue Watching or Finished card's panel; null when no shelf has it.
  CatalogTitle? ruhCatalogTitle(String entryId) {
    for (final shelf in ruhShelves) {
      for (final item in shelf.items) {
        if (item.entryId == entryId) return item;
      }
    }
    return null;
  }

  /// Continue Watching's one move: the title goes to Finished or moved on,
  /// as the viewer's own (moved on), whether it was finished or given up,
  /// with every row its app lists for it, and stays there until its app
  /// lists something new for it.
  Future<void> moveToFinished(ContinueWatchingItem item) =>
      _historyTask(() async {
        final rows = [
          for (final other in continueWatching)
            if (other.id != item.id && sameTitle(item.identity, other.identity))
              other,
          item,
        ];
        final seen = [
          for (final other in _published)
            if (!other.kept && sameTitle(item.identity, other.identity))
              other.episodeKey,
        ];
        // The card the viewer moved goes in last, so it leads the title.
        for (final row in rows) {
          await dependencies.localHistory.saveDisposition(
            row,
            LocalDisposition.gaveUp,
            listed: _providerContinueIds.contains(row.id),
            seenEpisodes: seen,
          );
        }
        await _reloadHistory();
      });

  /// A Finished card back to Continue Watching, first in the row, at the
  /// episode and place it had. When its app no longer lists it, Simple TV
  /// holds the card until the app lists the title again.
  Future<void> moveBackToContinue(CompletedItem item) async {
    await _historyTask(() async {
      // The whole title: every entry stored for it, the card shown last so
      // it leads Continue Watching.
      final entries = [
        for (final entry in _storedHistory)
          if (entry.id != item.id && sameTitle(item.identity, entry.identity))
            entry,
        item,
      ];
      for (final entry in entries) {
        final card = entry.asContinueItem();
        // Held first, then out of Finished: closed between the two, the
        // card is still in Finished rather than in neither row.
        await dependencies.deviceHistory.bringBack(
          card,
          listed: _providerContinueIds.contains(entry.id),
        );
        await dependencies.localHistory.remove(entry.id);
        await dependencies.continueWatching.recordLaunch(card);
      }
      await _reloadHistory();
    });
    if (_disposed) return;
    await refreshProviderContent();
  }

  /// The viewer's Remove: the card leaves Finished and does not go to
  /// Continue Watching. It shows again only if its app lists something new
  /// for it.
  Future<void> removeFromFinished(CompletedItem item) =>
      _historyTask(() async {
        for (final entry in _storedHistory) {
          if (sameTitle(item.identity, entry.identity)) {
            await dependencies.localHistory.hide(entry.id);
          }
        }
        await _reloadHistory();
      });

  /// Play on a Finished card: its app's own link for the episode or movie,
  /// which most apps resume where it stopped; when the app refuses the link,
  /// the app itself, to find the title there (the TV's search no longer
  /// takes a title from another app). False when neither opened.
  Future<bool> playFinished(CompletedItem item) async {
    final opened = await dependencies.launcher.launchProviderIntent(
      item.playbackIntent,
      expectedPackage: item.providerPackageName,
    );
    if (opened) return true;
    final package = item.providerPackageName;
    if (package == null) return false;
    for (final app in installedApps) {
      if (app.packageName == package) return dependencies.launcher.launchApp(app);
    }
    return false;
  }

  /// After the panel changed a rating or a list the feed differs (a
  /// first score takes a title off Up next; a list gained or lost it),
  /// so it is fetched now rather than when it is next due.
  void refreshRuhAfterChange() => unawaited(_refreshRuh(force: true));

  /// Asks the Ruh repository for its shelves; it fetches only when due.
  Future<void> _refreshRuh({bool force = false}) async {
    final ruh = _ruh;
    if (ruh == null || _disposed || _suspended) return;
    try {
      final shelves = await ruh.refresh(force: force);
      if (_disposed) return;
      ruhLoadError = null;
      _applyRuhShelves(shelves);
    } on Object catch (caught) {
      if (_disposed) return;
      ruhLoadError = '$caught';
      notifyListeners();
    }
  }

  void _handleRuhChange() {
    final ruh = _ruh;
    if (ruh == null || _disposed) return;
    _applyRuhShelves(ruh.shelves);
  }

  /// The repository hands out one list instance per feed, so an unchanged
  /// feed costs nothing here. A changed feed keeps the artwork already
  /// decoded for titles that stayed, so cards do not flash on a refresh,
  /// and gives posters that failed before another chance.
  void _applyRuhShelves(List<CatalogShelf> next) {
    if (identical(next, _appliedRuhShelves)) return;
    _appliedRuhShelves = next;
    // The account's titles first, so a list title that is also trending
    // matches as the list's.
    _ruhMatcher = RuhTitleMatcher([
      ...?_ruh?.titles,
      for (final shelf in next)
        if (shelf.kind == CatalogShelfKind.trending)
          for (final item in shelf.items)
            if (item.kind != CatalogTitleKind.unknown)
              RuhKnownTitle(
                entryId: item.entryId,
                kind: item.kind,
                title: item.title,
                year: item.year,
              ),
    ]);
    _failedRuhArtwork.clear();
    ruhShelves = _carryArtwork(ruhShelves, next);
    _applyCachedArtwork();
    notifyListeners();
    unawaited(_hydrateArtwork());
  }

  /// Gives every row whose picture is already in the cache its bytes at
  /// once, before any worker runs. Lists are replaced only when a row
  /// changes, so an untouched list keeps its identity.
  void _applyCachedArtwork() {
    if (_artworkCache.isEmpty) return;
    ArtworkReference? cached(ArtworkReference artwork) =>
        _needsArtwork(artwork) ? _artworkCache.get(_artworkKey(artwork)) : null;

    if (continueWatching.any((item) => cached(item.artwork) != null)) {
      continueWatching = [
        for (final item in continueWatching)
          switch (cached(item.artwork)) {
            final hit? => item.copyWithArtwork(hit),
            null => item,
          },
      ];
    }
    if (arrivalChannels.any(
      (channel) => channel.items.any((item) => cached(item.artwork) != null),
    )) {
      arrivalChannels = [
        for (final channel in arrivalChannels)
          ArrivalChannel(
            id: channel.id,
            providerName: channel.providerName,
            title: channel.title,
            items: [
              for (final item in channel.items)
                switch (cached(item.artwork)) {
                  final hit? => item.copyWithArtwork(hit),
                  null => item,
                },
            ],
          ),
      ];
    }
    if (history.any((item) => cached(item.artwork) != null)) {
      history = [
        for (final item in history)
          switch (cached(item.artwork)) {
            final hit? => item.copyWithArtwork(hit),
            null => item,
          },
      ];
    }
    bool hasCached(CatalogTitle title) => CatalogPicture.values.any(
          (which) => switch (title.picture(which)) {
            final picture? => cached(picture) != null,
            null => false,
          },
        );
    if (ruhShelves.any((shelf) => shelf.items.any(hasCached))) {
      ruhShelves = [
        for (final shelf in ruhShelves)
          shelf.copyWithItems([
            for (final title in shelf.items) _withPictures(title, cached),
          ]),
      ];
    }
  }

  /// [title] with each of its pictures that [found] has bytes for replaced
  /// by those.
  static CatalogTitle _withPictures(
    CatalogTitle title,
    ArtworkReference? Function(ArtworkReference picture) found,
  ) {
    var result = title;
    for (final which in CatalogPicture.values) {
      final picture = title.picture(which);
      if (picture == null) continue;
      if (found(picture) case final hit?) {
        result = result.copyWithPicture(which, hit);
      }
    }
    return result;
  }

  void _notifyArtworkSoon() {
    if (_disposed || _artworkNotify != null) return;
    _artworkNotify = Timer(const Duration(milliseconds: 24), () {
      _artworkNotify = null;
      if (!_disposed) notifyListeners();
    });
  }

  List<CatalogShelf> _carryArtwork(
    List<CatalogShelf> previous,
    List<CatalogShelf> next,
  ) {
    final loaded = <String, ArtworkReference>{};
    for (final shelf in previous) {
      for (final title in shelf.items) {
        for (final which in CatalogPicture.values) {
          final picture = title.picture(which);
          if (picture != null &&
              !_needsArtwork(picture) &&
              !picture.isMissing) {
            loaded[_artworkKey(picture)] = picture;
          }
        }
      }
    }
    if (loaded.isEmpty) return next;
    return [
      for (final shelf in next)
        shelf.copyWithItems([
          for (final title in shelf.items)
            _withPictures(
              title,
              (picture) =>
                  _needsArtwork(picture) ? loaded[_artworkKey(picture)] : null,
            ),
        ]),
    ];
  }

  static String _artworkKey(ArtworkReference artwork) =>
      '${artwork.primaryUri}|${artwork.thumbnailUri}';

  Future<void> _reloadHistory() async {
    _setHistory(await dependencies.localHistory.loadItems());
    if (_disposed) return;
    continueWatching = _withoutLocalHistory(_published);
    _applyCachedArtwork();
    notifyListeners();
  }

  /// Runs [task] after every history change before it, and before any
  /// after it.
  Future<void> _historyTask(Future<void> Function() task) {
    final run = _historyWork.then((_) => task());
    _historyWork = run.catchError((Object _) {});
    return run;
  }

  Future<bool> launchContinue(ContinueWatchingItem item) async {
    final launched = await dependencies.launcher.launchProviderIntent(
      item.playbackIntent,
      expectedPackage: item.providerPackageName,
    );
    if (launched) await dependencies.continueWatching.recordLaunch(item);
    return launched;
  }

  Future<bool> launchArrival(ArrivalItem item) =>
      dependencies.launcher.launchProviderIntent(
        item.playbackIntent,
        expectedPackage: item.providerPackageName,
      );

  Future<bool> launchApp(InstalledApp app) =>
      dependencies.launcher.launchApp(app);

  Future<DiagnosticsSnapshot> loadDiagnostics() =>
      dependencies.diagnostics.loadSnapshot();

  /// The row shows one card per title, the newest; a title the viewer
  /// removed shows none.
  void _setHistory(List<CompletedItem> stored) {
    _storedHistory = stored;
    final leads = <CompletedItem>[];
    for (final item in stored) {
      if (leads.any((lead) => sameTitle(lead.identity, item.identity))) {
        continue;
      }
      leads.add(item);
    }
    history = leads
        .where((item) => item.disposition != LocalDisposition.hidden)
        .toList(growable: false);
  }

  /// A card is in one row at a time: one in Finished or moved on (or
  /// removed) is not in Continue Watching.
  List<ContinueWatchingItem> _withoutLocalHistory(
    List<ContinueWatchingItem> items,
  ) {
    final completedIds = {for (final item in _storedHistory) item.id};
    return items
        .where((item) => !completedIds.contains(item.id))
        .toList(growable: false);
  }

  static Set<String> _listedIds(List<ContinueWatchingItem> items) => {
        for (final item in items)
          if (!item.kept) item.id,
      };

  Future<void> _reconcileDeviceHistory() async {
    if (_syncingDeviceHistory || _disposed) return;
    _syncingDeviceHistory = true;
    var returned = false;
    try {
      await _historyTask(() async {
        if (_disposed) return;
        final before = {for (final item in _storedHistory) item.id};
        await dependencies.deviceHistory.reconcile();
        if (_disposed) return;
        _setHistory(await dependencies.localHistory.loadItems());
        returned = before
            .difference({for (final item in _storedHistory) item.id})
            .isNotEmpty;
      });
      if (_disposed) return;
      continueWatching = _withoutLocalHistory(_published);
      _applyCachedArtwork();
      notifyListeners();
      unawaited(_hydrateArtwork());
    } finally {
      _syncingDeviceHistory = false;
    }
    // Cards went back to Continue Watching: the rows are read again, so one
    // the last read left out (a short start played again) shows too.
    if (returned && !_disposed) unawaited(refreshProviderContent());
  }

  /// One pipeline at a time: a call during a pass queues one more pass, so
  /// rows that arrive mid-pass (the catalog shelves after the provider
  /// rows at a cold start) wait their turn instead of competing for the
  /// three workers.
  Future<void> _hydrateArtwork() async {
    if (_hydrating) {
      _hydrateAgain = true;
      return;
    }
    _hydrating = true;
    try {
      do {
        _hydrateAgain = false;
        await _hydrateArtworkOnce();
      } while (_hydrateAgain && !_disposed);
    } finally {
      _hydrating = false;
    }
  }

  Future<void> _hydrateArtworkOnce() async {
    final tasks = <Future<void> Function()>[];
    final continueDone = <Future<void>>[];
    for (final item in continueWatching) {
      if (!_needsArtwork(item.artwork)) continue;
      final done = Completer<void>();
      continueDone.add(done.future);
      tasks.add(() async {
        try {
          final artwork = await _resolveArtwork(item.artwork);
          if (_disposed) return;
          final index = continueWatching.indexWhere(
            (candidate) => candidate.id == item.id,
          );
          if (index < 0 ||
              !_sameArtwork(continueWatching[index].artwork, item.artwork)) {
            return;
          }
          continueWatching = [...continueWatching]..[index] =
              continueWatching[index].copyWithArtwork(artwork);
          _notifyArtworkSoon();
        } finally {
          done.complete();
        }
      });
    }
    // The background waits until every Continue Watching picture has had its
    // chance, so a session picks from all of them in turn, not from
    // whichever arrived first.
    unawaited(Future.wait(continueDone).then((_) => _chooseBackground()));
    for (final channel in arrivalChannels) {
      for (final item in channel.items) {
        if (!_needsArtwork(item.artwork)) continue;
        tasks.add(() async {
          final artwork = await _resolveArtwork(item.artwork);
          if (_disposed) return;
          final channelIndex = arrivalChannels.indexWhere(
            (candidate) => candidate.id == channel.id,
          );
          if (channelIndex < 0) return;
          final currentChannel = arrivalChannels[channelIndex];
          final itemIndex = currentChannel.items.indexWhere(
            (candidate) => candidate.id == item.id,
          );
          if (itemIndex < 0 ||
              !_sameArtwork(
                  currentChannel.items[itemIndex].artwork, item.artwork)) {
            return;
          }
          final items = [...currentChannel.items]..[itemIndex] =
                currentChannel.items[itemIndex].copyWithArtwork(
              artwork,
            );
          final channels = [...arrivalChannels]..[channelIndex] =
                ArrivalChannel(
              id: currentChannel.id,
              providerName: currentChannel.providerName,
              title: currentChannel.title,
              items: items,
            );
          arrivalChannels = channels;
          _notifyArtworkSoon();
        });
      }
    }
    for (final item in history) {
      if (!_needsArtwork(item.artwork)) continue;
      tasks.add(() async {
        final artwork = await _resolveArtwork(item.artwork);
        if (_disposed) return;
        final index =
            history.indexWhere((candidate) => candidate.id == item.id);
        if (index < 0 || !_sameArtwork(history[index].artwork, item.artwork)) {
          return;
        }
        history = [...history]..[index] =
            history[index].copyWithArtwork(artwork);
        _notifyArtworkSoon();
      });
    }
    // The catalog shelves come last, after every provider row, and in shelf
    // order so the first shelves' pictures arrive first: for each title the
    // card's own title art, then its logo, then the picture the hero shows
    // (which is also the card's while there is no title art). While another
    // destination is showing only the first few shelves are fetched; the
    // rest wait until New is entered. One title can sit in several lists;
    // a resolved picture is applied to every card that shows it, and one
    // that failed is left alone until the feed changes or the launcher
    // resumes.
    final queuedRuhArtwork = <String>{};
    // In the order New shows them: the trending rows first (For You shows
    // the first of them too), and only the titles a row shows, never the
    // whole of TMDB's list.
    final catalogShelves = newCatalogShelves;
    final eagerShelves = destination == HomeDestination.newArrivals
        ? catalogShelves
        : catalogShelves.take(eagerRuhShelves);
    const fetchOrder = [
      CatalogPicture.card,
      CatalogPicture.logo,
      CatalogPicture.hero,
    ];
    for (final shelf in eagerShelves) {
      for (final title in shelf.items) {
        for (final which in fetchOrder) {
          final picture = title.picture(which);
          if (picture == null) continue;
          final key = _artworkKey(picture);
          if (!_needsArtwork(picture) ||
              _failedRuhArtwork.contains(key) ||
              !queuedRuhArtwork.add(key)) {
            continue;
          }
          tasks.add(() async {
            final artwork = await _resolveArtwork(picture);
            if (_disposed) return;
            if (artwork.primaryBytes == null &&
                artwork.thumbnailBytes == null) {
              _failedRuhArtwork.add(key);
              return;
            }
            bool showsIt(CatalogTitle candidate) {
              final current = candidate.picture(which);
              return current != null &&
                  _needsArtwork(current) &&
                  _sameArtwork(current, picture);
            }

            if (!ruhShelves.any((shelf) => shelf.items.any(showsIt))) return;
            ruhShelves = [
              for (final current in ruhShelves)
                current.copyWithItems([
                  for (final candidate in current.items)
                    showsIt(candidate)
                        ? candidate.copyWithPicture(which, artwork)
                        : candidate,
                ]),
            ];
            _notifyArtworkSoon();
          });
        }
      }
    }

    var next = 0;
    Future<void> worker() async {
      while (next < tasks.length && !_disposed) {
        final task = tasks[next++];
        await task();
      }
    }

    await Future.wait(
      List.generate(tasks.length.clamp(0, 3), (_) => worker()),
    );
    _chooseBackground();
  }

  /// The launcher opened fresh: from the TV's apps row, or after the screen
  /// went off or the screensaver ran. That is a new session, with the next
  /// background. Coming back from something the launcher started is not.
  /// The pictures folder is read first (the open's resume reads it too, but
  /// too late for this choice), so a picture added while the launcher was
  /// away takes its turn now and one removed is never chosen.
  Future<void> startSession() async {
    await _reloadPictures();
    if (_disposed) return;
    _sessionTurn++;
    unawaited(dependencies.settings.saveSessionTurn(_sessionTurn));
    _backgroundChosen = false;
    _chooseBackground();
  }

  /// The viewer chose what the background shows (Settings, Background). It
  /// holds for the sessions to come; when the pictures alone are chosen, a
  /// Continue Watching picture on screen gives way to the next picture at
  /// once.
  Future<void> setBackgroundSource(BackgroundSource source) async {
    if (_backgroundSource == source) return;
    _backgroundSource = source;
    if (source == BackgroundSource.pictures &&
        (!_backgroundChosen || background?.artwork != null)) {
      _backgroundChosen = false;
      _chooseBackground();
    }
    await dependencies.settings.saveBackgroundSource(source);
  }

  /// Each session shows the next picture, so every one has its turn once
  /// before any comes round again, across restarts too. With
  /// Continue Watching chosen as well, the sessions between show its
  /// pictures in turn instead, each already fetched for its card, wide and
  /// large enough to fill the screen, and of an actual title;
  /// until one has arrived, the picture shown last stays. Once
  /// chosen, the background stays until the next session, whatever the
  /// focus does.
  void _chooseBackground() {
    if (_disposed || _backgroundChosen || _pictures.isEmpty) return;
    if (_backgroundSource == BackgroundSource.pictures || _sessionTurn.isEven) {
      _backgroundChosen = true;
      _showBackground(_nextPicture());
      return;
    }
    final pictures = [
      for (final item in continueWatching)
        if (fillsScreen(item.artwork) && _isTitlePicture(item)) item,
    ];
    if (pictures.isEmpty) {
      _showBackground(_lastShownPicture());
      return;
    }
    final item = pictures[(_sessionTurn ~/ 2) % pictures.length];
    _backgroundChosen = true;
    _showBackground(
      BackgroundSelection(
        artwork: item.artwork,
        description: '${item.title} artwork from ${item.providerName}',
      ),
    );
  }

  /// Whether a Continue Watching card's picture may be the background: it
  /// must show an actual title. On a linked TV that is a card the TV
  /// matched to a Ruh title, the ones with the Ruh dot, so an app's channel
  /// or its own logo never stands in for a show. Without Ruh, any card but a
  /// channel, a clip or an event.
  bool _isTitlePicture(ContinueWatchingItem item) {
    // Not yet known whether the TV is linked: no picture can be judged.
    if (_ruh != null && !_ruhRestored) return false;
    if (ruhTitleActions != null) {
      return ruhTitleFor(item.title, item.contentType) != null;
    }
    return switch (item.contentType) {
      ProgramContentType.channel ||
      ProgramContentType.clip ||
      ProgramContentType.event =>
        false,
      _ => true,
    };
  }

  /// The next picture in turn, kept as the one shown last.
  BackgroundSelection _nextPicture() {
    final picture = _pictures[nextPictureIndex(_pictures, _lastPicture)];
    final key = pictureKey(picture);
    _lastPicture = key;
    unawaited(dependencies.settings.saveLastPicture(key));
    return picture;
  }

  /// The picture shown last, or the first when none has been.
  BackgroundSelection _lastShownPicture() => _pictures.firstWhere(
        (picture) => pictureKey(picture) == _lastPicture,
        orElse: () => _pictures.first,
      );

  void _showBackground(BackgroundSelection selection) {
    if (identical(background, selection)) return;
    background = selection;
    notifyListeners();
  }

  /// Whether [artwork] has arrived and can fill the screen: about 16:9 and
  /// at least 900 by 450 pixels.
  static bool fillsScreen(ArtworkReference artwork) {
    final ratio = artwork.intrinsicAspectRatio;
    final width = artwork.pixelWidth ?? 0;
    final height = artwork.pixelHeight ?? 0;
    final bytes = artwork.primaryBytes ?? artwork.thumbnailBytes;
    return bytes != null &&
        bytes.isNotEmpty &&
        ratio != null &&
        ratio >= 1.55 &&
        ratio <= 2.15 &&
        width >= 900 &&
        height >= 450;
  }

  /// The picture New's hero shows for a provider program, and whether a
  /// bigger one is on its way. The apps hand the launcher pictures sized
  /// for their cards; where the app's image server takes a size in the
  /// address ([largerArtworkUri]), the hero asks it for a bigger copy and
  /// the screen hears when it has arrived. Meanwhile, and when the server
  /// refuses, the hero has the card's picture.
  ({ArtworkReference artwork, bool largerComing}) heroArtwork(
    ArtworkReference artwork,
  ) {
    final primary = artwork.primaryUri;
    final larger = primary == null ? null : largerArtworkUri(primary);
    if (larger == null) return (artwork: artwork, largerComing: false);
    // The card's own address stays behind the bigger one, for a refusal.
    final request = ArtworkReference(primaryUri: larger, thumbnailUri: primary);
    final key = _artworkKey(request);
    if (_artworkCache.get(key) case final hit?) {
      return (artwork: hit, largerComing: false);
    }
    if (_failedHeroArtwork.contains(key)) {
      return (artwork: artwork, largerComing: false);
    }
    if (!_artworkLoads.containsKey(key)) {
      unawaited(_loadHeroArtwork(request, key));
    }
    return (artwork: artwork, largerComing: true);
  }

  /// Fetches the bigger pictures of the programs either side of [id] in
  /// its row, so the hero has them when the viewer moves there.
  void prepareHeroArtwork(String id) {
    for (final channel in arrivalChannels) {
      final index = channel.items.indexWhere((item) => item.id == id);
      if (index < 0) continue;
      for (final near in [index + 1, index - 1]) {
        if (near >= 0 && near < channel.items.length) {
          heroArtwork(channel.items[near].artwork);
        }
      }
      return;
    }
  }

  Future<void> _loadHeroArtwork(ArtworkReference request, String key) async {
    try {
      final resolved = await _resolveArtwork(request);
      if (resolved.primaryBytes == null && resolved.thumbnailBytes == null) {
        _failedHeroArtwork.add(key);
      }
    } on Object {
      _failedHeroArtwork.add(key);
    }
    _notifyArtworkSoon();
  }

  Future<ArtworkReference> _resolveArtwork(ArtworkReference artwork) {
    final key = _artworkKey(artwork);
    final cached = _artworkCache.get(key);
    if (cached != null) return Future.value(cached);
    return _artworkLoads.putIfAbsent(
      key,
      () => dependencies.artwork.resolve(artwork).then((resolved) {
        if (resolved.primaryBytes != null || resolved.thumbnailBytes != null) {
          _artworkCache.put(key, resolved);
        }
        return resolved;
      }).whenComplete(
        () {
          _artworkLoads.remove(key);
          if (_artworkCache.get(key) == null) _unreadableArtwork.add(key);
        },
      ),
    );
  }

  bool _needsArtwork(ArtworkReference artwork) =>
      (artwork.primaryBytes == null && artwork.thumbnailBytes == null) &&
      (artwork.primaryUri != null || artwork.thumbnailUri != null);

  bool _sameArtwork(ArtworkReference current, ArtworkReference requested) =>
      current.primaryUri == requested.primaryUri &&
      current.thumbnailUri == requested.thumbnailUri;

  @override
  void dispose() {
    _disposed = true;
    _contentDebounce?.cancel();
    _observeDebounce?.cancel();
    _historyTimer?.cancel();
    _artworkNotify?.cancel();
    _ruhTimer?.cancel();
    _ruh?.removeListener(_handleRuhChange);
    unawaited(_contentSubscription?.cancel());
    super.dispose();
  }
}

/// Fetched artwork by address, most recently used last, bounded by count and
/// by bytes. The bound keeps the launcher's heap sane on older TVs while the
/// pictures on screen stay hot; a row still showing a picture keeps its
/// bytes alive whatever the cache does. The controller owns the one
/// instance; the class is public for its tests.
class ArtworkCache {
  ArtworkCache({
    this.maxEntries = 320,
    this.maxBytes = 64 * 1024 * 1024,
  });

  final int maxEntries;
  final int maxBytes;

  final Map<String, ArtworkReference> _entries = {};
  var _bytes = 0;

  bool get isEmpty => _entries.isEmpty;

  /// How many pictures are held, and the bytes they come to.
  int get length => _entries.length;
  int get bytes => _bytes;

  ArtworkReference? get(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    _entries[key] = entry;
    return entry;
  }

  void put(String key, ArtworkReference artwork) {
    final size = _sizeOf(artwork);
    final previous = _entries.remove(key);
    if (previous != null) _bytes -= _sizeOf(previous);
    _entries[key] = artwork;
    _bytes += size;
    while (_entries.length > maxEntries || _bytes > maxBytes) {
      if (_entries.length <= 1) break;
      final oldest = _entries.keys.first;
      _bytes -= _sizeOf(_entries.remove(oldest)!);
    }
  }

  static int _sizeOf(ArtworkReference artwork) =>
      (artwork.primaryBytes?.length ?? 0) +
      (artwork.thumbnailBytes?.length ?? 0);
}
