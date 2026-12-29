/*
 * Simple TV - replaceable Phase 1 data boundaries.
 * Licensed under GPL-3.0-or-later.
 */

import 'package:flutter/foundation.dart';

import '../ruh/ruh_shelves_repository.dart';
import 'models.dart';

abstract interface class ContinueWatchingRepository {
  Future<List<ContinueWatchingItem>> loadItems();

  Future<void> recordLaunch(ContinueWatchingItem item);
}

abstract interface class NewArrivalsRepository {
  Future<List<ArrivalChannel>> loadChannels();
}

abstract interface class InstalledAppsRepository {
  /// The apps the home screen shows, in the viewer's order.
  Future<List<InstalledApp>> loadApprovedApps();
}

/// The viewer's choice of apps for the home screen, made in Settings under
/// Apps.
abstract interface class AppChoiceRepository {
  /// Every app on this TV that Simple TV can open: the ones shown, in
  /// order, and the rest, by name.
  Future<AppChoice> loadChoice();

  /// Saves the apps shown, by package, in order.
  Future<void> saveShown(List<String> packageNames);
}

/// Each app's own icon, for the circles.
abstract interface class AppIconSource {
  /// The icon already at hand for [app], or null.
  Uint8List? cached(InstalledApp app);

  /// [app]'s icon as the TV draws it, or null when it has none.
  Future<Uint8List?> load(InstalledApp app);
}

abstract interface class LocalHistoryRepository {
  Future<List<CompletedItem>> loadItems();

  /// Puts [item] first in Finished or moved on. [listed] says whether its
  /// app lists the row now; [seenEpisodes] are the show's episodes the
  /// app lists now (see [CompletedItem.seenEpisodes]).
  Future<void> saveDisposition(
    ContinueWatchingItem item,
    LocalDisposition disposition, {
    bool byViewer = true,
    DateTime? recordedAt,
    bool listed = true,
    List<String> seenEpisodes = const [],
  });

  /// Replaces the whole history, in order (the tracker's pass).
  Future<void> saveItems(List<CompletedItem> items);

  Future<void> remove(String id);

  /// The viewer's Remove: the card leaves Finished and stays off Continue
  /// Watching until its app lists something new for it.
  Future<void> hide(String id);

  Future<void> clearLegacyAutomaticItems();
}

abstract interface class DeviceHistoryTracker {
  /// Decides what has moved, with the launcher in front.
  Future<void> reconcile();

  /// While another app is in front: notes where the apps' rows have got
  /// to, and decides nothing.
  Future<void> observe();

  /// The viewer's move back to Continue Watching for a Finished card,
  /// already taken out of the history. [listed]: its app lists the row
  /// now; otherwise Simple TV holds the card until the app lists the title
  /// again or the viewer moves it.
  Future<void> bringBack(ContinueWatchingItem item, {required bool listed});
}

/// The cards Simple TV holds in Continue Watching beyond the apps' rows.
abstract interface class KeptCards {
  /// Given every row the apps list now: the cards to add, and the listed
  /// rows to show even though they look like short starts (the viewer
  /// brought them back).
  Future<KeptCardsView> keptCards(List<ContinueWatchingItem> listed);
}

@immutable
class KeptCardsView {
  const KeptCardsView({
    this.items = const [],
    this.showAnyway = const {},
    this.waiting = const {},
  });

  static const empty = KeptCardsView();

  final List<ContinueWatchingItem> items;
  final Set<String> showAnyway;

  /// Rows their apps still list, at the end of an episode whose next one is
  /// still to come: shown waiting for it, by row id.
  final Map<String, NextEpisode> waiting;
}

/// When a show's episodes come out, from the viewer's linked Ruh account.
/// Without an account nothing is ever asked, and nothing leaves the TV.
abstract interface class EpisodeSchedule {
  /// Whether an account is linked, so asking can answer.
  bool get canAsk;

  /// The dates of the season [item] is in. [item] is the row its app last
  /// listed: the show's name, and the episode the viewer was on.
  Future<SeasonLookup> season(ContinueWatchingItem item);
}

sealed class SeasonLookup {
  const SeasonLookup();
}

/// The season's episodes by number, each with the day it comes out (null
/// when not known yet), and the day the next season starts when known.
class SeasonFound extends SeasonLookup {
  const SeasonFound(this.season, this.airDates, {this.nextSeasonStart});

  final int season;
  final Map<int, DateTime?> airDates;
  final DateTime? nextSeasonStart;
}

/// No account, or no show found for certain: nothing to wait for.
class SeasonNotKnown extends SeasonLookup {
  const SeasonNotKnown();
}

/// The ask failed (no network, a limit): it may be asked again later.
class SeasonLookupFailed extends SeasonLookup {
  const SeasonLookupFailed();
}

abstract interface class ArtworkRepository {
  Future<ArtworkReference> resolve(ArtworkReference artwork);
}

abstract interface class BackgroundRepository {
  /// The pictures the background takes turns with, never empty: the
  /// bundled paintings, then the viewer's own.
  Future<List<BackgroundSelection>> loadPictures();

  /// Where the viewer's own pictures go: the folder's path on this TV, or
  /// null when it has none.
  Future<String?> picturesFolder();
}

abstract interface class SettingsRepository {
  Future<LauncherSettings> loadSettings();

  /// Keeps the session count across starts of the launcher.
  Future<void> saveSessionTurn(int turn);

  /// Keeps what the background shows (Settings, Background).
  Future<void> saveBackgroundSource(BackgroundSource source);

  /// Keeps the picture the background showed last, by its key in the
  /// rotation.
  Future<void> saveLastPicture(String key);
}

abstract interface class ContentLauncher {
  Future<bool> launchApp(InstalledApp app);

  Future<bool> launchProviderIntent(
    Uri intentUri, {
    required String? expectedPackage,
  });
}

abstract interface class DiagnosticsRepository {
  Future<DiagnosticsSnapshot> loadSnapshot();
}

/// Launches into the television's own services. Every method builds its
/// intent from validated input and answers false when nothing on this
/// television handles it.
abstract interface class SystemServices {
  /// Opens the system search with [query] (a title) typed in.
  Future<bool> openSystemSearch(String query);

  /// Plays the YouTube video [videoId] in the YouTube app, or in another
  /// handler of YouTube links when the app is absent.
  Future<bool> playYouTubeTrailer(String videoId);

  /// Opens the YouTube app on a search for [title]'s trailer, for a title
  /// the feed names no usable video for.
  Future<bool> searchYouTubeTrailer(String title);

  /// Opens the television's settings.
  Future<bool> openSystemSettings();

  /// Opens the television's quick settings panel (picture, sound, inputs
  /// and the like), or its settings where it has no such panel.
  Future<bool> openQuickSettings();

  /// The installed version of this launcher, or null when unknown.
  Future<String?> appVersion();
}

/// The default without a platform behind it: nothing can be opened.
class UnavailableSystemServices implements SystemServices {
  const UnavailableSystemServices();

  @override
  Future<bool> openSystemSearch(String query) async => false;

  @override
  Future<bool> playYouTubeTrailer(String videoId) async => false;

  @override
  Future<bool> searchYouTubeTrailer(String title) async => false;

  @override
  Future<bool> openSystemSettings() async => false;

  @override
  Future<bool> openQuickSettings() async => false;

  @override
  Future<String?> appVersion() async => null;
}

class SimpleTvDependencies {
  const SimpleTvDependencies({
    required this.continueWatching,
    required this.newArrivals,
    required this.installedApps,
    required this.localHistory,
    required this.deviceHistory,
    required this.artwork,
    required this.background,
    required this.settings,
    required this.launcher,
    required this.diagnostics,
    this.contentChanges = const Stream<String>.empty(),
    this.homeIntents = const Stream<String>.empty(),
    this.systemServices = const UnavailableSystemServices(),
    this.ruhShelves,
    this.appChoice,
    this.appIcons,
  });

  final ContinueWatchingRepository continueWatching;
  final NewArrivalsRepository newArrivals;
  final InstalledAppsRepository installedApps;
  final LocalHistoryRepository localHistory;
  final DeviceHistoryTracker deviceHistory;
  final ArtworkRepository artwork;
  final BackgroundRepository background;
  final SettingsRepository settings;
  final ContentLauncher launcher;
  final DiagnosticsRepository diagnostics;
  final Stream<String> contentChanges;

  /// `alreadyHome` when Home is pressed on the home screen itself.
  final Stream<String> homeIntents;
  final SystemServices systemServices;

  /// Null when this build has no Ruh configuration: then nothing of the Ruh
  /// feature exists in the interface.
  final RuhShelvesRepository? ruhShelves;

  /// Settings' Apps page; null leaves it out.
  final AppChoiceRepository? appChoice;

  /// The apps' own icons; null draws every app's circle in its colour with
  /// its initial.
  final AppIconSource? appIcons;
}
