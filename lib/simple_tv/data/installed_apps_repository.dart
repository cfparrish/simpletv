/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'service_catalog.dart';

/// The viewer's choice of apps, kept on this TV. The first time the
/// TV lists its apps, the choice is the services the launcher knows that
/// this TV has, in the service list's order, then Google TV's own home
/// screen (the way back to it), and it is saved at once. From then on
/// the home screen shows exactly the apps chosen, in their order; an app
/// installed later is not in the choice, so it waits in Settings until the
/// viewer adds it.
class AppChoiceStore {
  const AppChoiceStore(this.preferences, this.catalog);

  static const shownKey = 'simple_tv.apps.shown';
  static const googleTvPackage = 'com.google.android.apps.tv.launcherx';

  final SharedPreferences preferences;
  final ServiceCatalog catalog;

  /// The saved choice, by package, in order; null before the first.
  List<String>? get saved => preferences.getStringList(shownKey);

  Future<void> save(List<String> packageNames) =>
      preferences.setStringList(shownKey, packageNames);

  /// The packages whose rows New shows, in the home screen's order: the
  /// saved choice, or every package the known services go by. Google TV's
  /// own home is never one: New has only ever read the services' rows.
  List<String> packagesInOrder() => [
        for (final packageName in saved ?? catalog.configuredPackages)
          if (packageName != googleTvPackage) packageName,
      ];
}

/// The TV's apps as the home screen shows them: the viewer's choice (see
/// [AppChoiceStore]), each named as the TV names it and drawn with its own
/// icon ([AndroidAppIconSource]).
class AndroidInstalledAppsRepository
    implements InstalledAppsRepository, AppChoiceRepository {
  const AndroidInstalledAppsRepository(this.bridge, this.catalog, this.store);

  static const googleTvPackage = AppChoiceStore.googleTvPackage;

  final AndroidPlatformBridge bridge;
  final ServiceCatalog catalog;
  final AppChoiceStore store;

  /// The colours of the circles drawn when an app's icon is missing.
  static const _accents = [
    0xFFE50914,
    0xFF1399E5,
    0xFF4556FF,
    0xFF35D26F,
    0xFFF2F2F2,
    0xFFF2C94C,
    0xFFFF3B30,
    0xFF2778B9,
    0xFFE52B34,
    0xFF328ED8,
    0xFF1ED760,
  ];

  /// The apps shown; none when the TV does not list its apps.
  @override
  Future<List<InstalledApp>> loadApprovedApps() async {
    try {
      return (await loadChoice()).shown;
    } on PlatformException {
      return const [];
    }
  }

  /// Every app on the TV, shown and not. Throws when the TV does not list
  /// its apps, so Settings can say so rather than show an empty choice.
  @override
  Future<AppChoice> loadChoice() async {
    final rows = await bridge.getLaunchableApps();
    final listed = <String, Map<String, Object?>>{};
    for (final row in rows) {
      final packageName = row['packageName'];
      if (packageName is String && packageName.isNotEmpty) {
        listed.putIfAbsent(packageName, () => row);
      }
    }
    // A known service's id (which the cards' where-to-watch marks look its
    // app up by) goes to the first of its package names the TV has, the
    // main one before the others; any other app goes by its package.
    final serviceIds = <String, String>{
      for (final service in catalog.services)
        if (service.packageNames.where(listed.containsKey).firstOrNull
            case final packageName?)
          packageName: service.id,
    };
    final installed = <String, InstalledApp>{
      for (final entry in listed.entries)
        entry.key: _app(entry.key, entry.value, serviceIds[entry.key]),
    };
    var chosen = store.saved;
    if (chosen == null) {
      chosen = _firstChoice(installed);
      // Saved now, so an app installed later waits instead of joining the
      // home screen by itself, as Settings tells the viewer.
      await store.save(chosen);
    }
    final shown = <InstalledApp>[];
    for (final packageName in chosen) {
      final app = installed.remove(packageName);
      if (app != null) shown.add(app);
    }
    final others = installed.values.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return AppChoice(
      shown: List.unmodifiable(shown),
      others: List.unmodifiable(others),
    );
  }

  @override
  Future<void> saveShown(List<String> packageNames) =>
      store.save(List.of(packageNames));

  /// Before any choice: each known service this TV has, by the first of
  /// its package names the TV has, then Google TV.
  List<String> _firstChoice(Map<String, InstalledApp> installed) => [
        for (final service in catalog.services)
          if (service.packageNames.where(installed.containsKey).firstOrNull
              case final packageName?)
            packageName,
        if (installed.containsKey(googleTvPackage)) googleTvPackage,
      ];

  InstalledApp _app(
    String packageName,
    Map<String, Object?> row,
    String? serviceId,
  ) {
    final updatedAt = AndroidPlatformBridge.integer(row['updatedAt']) ?? 0;
    if (packageName == googleTvPackage) {
      return InstalledApp(
        id: 'google-tv',
        label: 'Google TV',
        packageName: packageName,
        accentColor: 0xFF4285F4,
        updatedAt: updatedAt,
      );
    }
    final service = catalog.serviceFor(packageName);
    final index = service == null ? -1 : catalog.services.indexOf(service);
    final label = (row['label'] as String?)?.trim();
    return InstalledApp(
      id: serviceId ?? packageName,
      label: label == null || label.isEmpty
          ? (service?.label ?? packageName)
          : label,
      packageName: packageName,
      accentColor: index >= 0
          ? _accents[index % _accents.length]
          : _accents[_stableHash(packageName) % _accents.length],
      updatedAt: updatedAt,
    );
  }

  /// A hash that is the same on every start, unlike String.hashCode.
  static int _stableHash(String text) {
    var hash = 0;
    for (final unit in text.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }
}

/// The apps' own icons, each drawn once by the TV and kept for the life of
/// the process: a few kilobytes each, redrawn when an app is updated.
class AndroidAppIconSource implements AppIconSource {
  AndroidAppIconSource(this.bridge);

  /// Square pixels asked for: the biggest circle is drawn at about 190.
  static const size = 256;

  final AndroidPlatformBridge bridge;
  final Map<String, Uint8List?> _icons = {};
  final Map<String, Future<Uint8List?>> _loading = {};

  String _key(InstalledApp app) => '${app.packageName}@${app.updatedAt}';

  @override
  Uint8List? cached(InstalledApp app) => _icons[_key(app)];

  @override
  Future<Uint8List?> load(InstalledApp app) {
    final packageName = app.packageName;
    if (packageName == null) return Future.value();
    final key = _key(app);
    if (_icons.containsKey(key)) return Future.value(_icons[key]);
    return _loading[key] ??= () async {
      try {
        final bytes = await bridge.getAppIcon(packageName, size: size);
        _icons[key] = bytes;
        return bytes;
      } on PlatformException {
        // Asked again the next time the circle is drawn.
        return null;
      } finally {
        _loading.remove(key);
      }
    }();
  }
}
