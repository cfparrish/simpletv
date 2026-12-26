/* Simple TV - production repository adapters. GPL-3.0-or-later */

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import '../ruh/ruh_client.dart';
import '../ruh/ruh_config.dart';
import '../ruh/ruh_shelves_repository.dart';
import '../ruh/ruh_stores.dart';
import 'android_platform_bridge.dart';
import 'artwork_repository.dart';
import 'content_launcher.dart';
import 'continue_watching_repository.dart';
import 'device_history_tracker.dart';
import 'diagnostics_repository.dart';
import 'installed_apps_repository.dart';
import 'local_history_repository.dart';
import 'new_arrivals_repository.dart';
import 'service_catalog.dart';
import 'system_services.dart';

// The production data layer, one file per job. This file wires them up and
// stays the one import the rest of the app and the tests use.
export 'artwork_repository.dart';
export 'content_launcher.dart';
export 'continue_watching_repository.dart';
export 'device_history_tracker.dart';
export 'diagnostics_repository.dart';
export 'installed_apps_repository.dart';
export 'local_history_repository.dart';
export 'new_arrivals_repository.dart';
export 'provider_rows.dart' show humanizeGenre;
export 'service_catalog.dart';
export 'system_services.dart';

class BundledBackgroundRepository implements BackgroundRepository {
  const BundledBackgroundRepository();

  /// Public-domain paintings; sources in assets/simple_tv/credits.
  @override
  Future<List<BackgroundSelection>> loadPictures() async => const [
        BackgroundSelection(
          assetPath: 'assets/simple_tv/background-bierstadt.jpg',
          description: 'Yosemite Valley scenic painting',
        ),
        BackgroundSelection(
          assetPath:
              'assets/simple_tv/background-bierstadt-rocky-mountains.jpg',
          description: 'Rocky Mountains scenic painting',
        ),
        BackgroundSelection(
          assetPath: 'assets/simple_tv/background-turner.jpg',
          description: 'Harbour at sunrise scenic painting',
        ),
      ];

  @override
  Future<String?> picturesFolder() async => null;
}

/// The bundled paintings, then the viewer's own pictures from Simple TV's
/// folder on the TV: JPEG, PNG or WebP files, in name order, at
/// most [maxPictures], none over [maxBytes]. The folder is the app's own
/// (Android/data/<app id>/files/Backgrounds): no permission, gone with the
/// app, filled over ADB. A missing or unreadable folder leaves the
/// paintings. Only the picture on screen is ever decoded, at the screen's
/// width, so the count costs storage, not speed.
class PicturesBackgroundRepository implements BackgroundRepository {
  const PicturesBackgroundRepository(
    this.folder, {
    this.bundled = const BundledBackgroundRepository(),
    this.maxPictures = 200,
    this.maxBytes = 30 * 1024 * 1024,
  });

  /// The folder's path, or null.
  final Future<String?> Function() folder;
  final BackgroundRepository bundled;
  final int maxPictures;
  final int maxBytes;

  static const _extensions = {'.jpg', '.jpeg', '.png', '.webp'};

  @override
  Future<List<BackgroundSelection>> loadPictures() async {
    final paintings = await bundled.loadPictures();
    try {
      final path = await folder();
      if (path == null) return paintings;
      final directory = Directory(path);
      if (!await directory.exists()) return paintings;
      final pictures = <File>[];
      await for (final entry in directory.list(followLinks: false)) {
        if (entry is! File) continue;
        final name = entry.uri.pathSegments.last.toLowerCase();
        final dot = name.lastIndexOf('.');
        if (dot < 0 || !_extensions.contains(name.substring(dot))) continue;
        if (await entry.length() > maxBytes) continue;
        pictures.add(entry);
      }
      pictures.sort((a, b) {
        final first = a.uri.pathSegments.last;
        final second = b.uri.pathSegments.last;
        final order = first.toLowerCase().compareTo(second.toLowerCase());
        // Names that differ only in case keep one order between reads.
        return order != 0 ? order : first.compareTo(second);
      });
      return [
        ...paintings,
        for (final picture in pictures.take(maxPictures))
          BackgroundSelection(
            filePath: picture.path,
            description: 'Background picture',
          ),
      ];
    } on Object {
      return paintings;
    }
  }

  @override
  Future<String?> picturesFolder() async {
    try {
      return await folder();
    } on Object {
      return null;
    }
  }
}

class ProductionSettingsRepository implements SettingsRepository {
  const ProductionSettingsRepository(
    this.catalog,
    this.preferences,
    this.sessionTurn,
  );

  // Every preference key in the app starts with 'simple_tv.': renaming one
  // would lose what an install has saved.
  static const sessionTurnKey = 'simple_tv.session_turn';
  static const backgroundSourceKey = 'simple_tv.background.source';
  static const lastPictureKey = 'simple_tv.background.last_picture';

  final ServiceCatalog catalog;
  final SharedPreferences preferences;
  final int sessionTurn;

  @override
  Future<LauncherSettings> loadSettings() async => LauncherSettings(
        motionPreviewsEnabled:
            preferences.getBool('simple_tv.motion_previews') ?? true,
        approvedServiceIds: catalog.configuredPackages,
        sessionTurn: sessionTurn,
        backgroundSource: BackgroundSource.values
                .asNameMap()[preferences.getString(backgroundSourceKey)] ??
            BackgroundSource.pictures,
        lastPicture: preferences.getString(lastPictureKey),
      );

  @override
  Future<void> saveSessionTurn(int turn) =>
      preferences.setInt(sessionTurnKey, turn);

  @override
  Future<void> saveBackgroundSource(BackgroundSource source) =>
      preferences.setString(backgroundSourceKey, source.name);

  @override
  Future<void> saveLastPicture(String key) =>
      preferences.setString(lastPictureKey, key);
}

/// The Ruh shelves for this build, or null when the build carries no Ruh
/// configuration (see RuhConfig): then nothing of the feature exists.
CachedRuhShelvesRepository? createRuhShelvesRepository(
  AndroidPlatformBridge bridge,
) {
  const config = RuhConfig.fromEnvironment;
  if (!config.isConfigured) return null;
  return CachedRuhShelvesRepository(
    client: RuhRpcClient(HttpRuhTransport(config)),
    secureStore: AndroidSecureStore(bridge),
    privateStore: AndroidPrivateFileStore(bridge),
  );
}

Future<SimpleTvDependencies> createProductionDependencies() async {
  const bridge = AndroidPlatformBridge();
  final catalog = await ServiceCatalog.load();
  final preferences = await SharedPreferences.getInstance();
  try {
    await bridge.requestTvListingsPermission();
  } on PlatformException {
    // The launcher remains usable when the viewer declines provider access.
  }
  // Each start of the launcher's process is a session; so is each time it
  // opens fresh while running (HomeController.startSession).
  const sessionTurnKey = ProductionSettingsRepository.sessionTurnKey;
  final sessionTurn = (preferences.getInt(sessionTurnKey) ?? -1) + 1;
  await preferences.setInt(sessionTurnKey, sessionTurn);
  final localHistory = SharedPreferencesLocalHistoryRepository(preferences);
  final ruhShelves = createRuhShelvesRepository(bridge);
  final deviceHistory = SharedPreferencesDeviceHistoryTracker(
    bridge,
    preferences,
    localHistory,
    // With an account linked, a dropped show is asked about (its next
    // episode); a build without Ruh asks nothing.
    schedule: ruhShelves,
  );
  final appChoice = AppChoiceStore(preferences, catalog);
  final installedApps =
      AndroidInstalledAppsRepository(bridge, catalog, appChoice);
  final newArrivals = AndroidNewArrivalsRepository(
    bridge,
    catalog,
    packagesInOrder: appChoice.packagesInOrder,
  );
  return SimpleTvDependencies(
    continueWatching: AndroidContinueWatchingRepository(
      bridge,
      catalog,
      preferences: preferences,
      kept: deviceHistory,
    ),
    newArrivals: newArrivals,
    installedApps: installedApps,
    localHistory: localHistory,
    deviceHistory: deviceHistory,
    artwork: const AndroidArtworkRepository(bridge),
    background: PicturesBackgroundRepository(bridge.getBackgroundsFolder),
    settings: ProductionSettingsRepository(
      catalog,
      preferences,
      sessionTurn,
    ),
    launcher: const AndroidContentLauncher(bridge),
    diagnostics: AndroidDiagnosticsRepository(
      bridge,
      catalog,
      newArrivalsError: () => newArrivals.lastError,
    ),
    contentChanges: bridge.contentChanges,
    homeIntents: bridge.homeIntents,
    systemServices: const AndroidSystemServices(bridge),
    ruhShelves: ruhShelves,
    appChoice: installedApps,
    appIcons: AndroidAppIconSource(bridge),
  );
}
