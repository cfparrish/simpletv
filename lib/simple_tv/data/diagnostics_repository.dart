/* Simple TV - GPL-3.0-or-later */

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'provider_rows.dart';
import 'service_catalog.dart';

/// The read-only snapshot behind Diagnostics: device,
/// permission, provider access, per-service coverage and the launchable
/// apps Android lists.
class AndroidDiagnosticsRepository implements DiagnosticsRepository {
  const AndroidDiagnosticsRepository(
    this.bridge,
    this.catalog, {
    this.newArrivalsError,
  });

  final AndroidPlatformBridge bridge;
  final ServiceCatalog catalog;

  /// Reads the New repository's last load error at snapshot time.
  final String? Function()? newArrivalsError;

  @override
  Future<DiagnosticsSnapshot> loadSnapshot() async {
    final value = await bridge.getDiagnostics();
    return DiagnosticsSnapshot(
      manufacturer: textOr(value['manufacturer'], 'Unknown'),
      model: textOr(value['model'], 'Unknown'),
      sdk: AndroidPlatformBridge.integer(value['sdk']) ?? 0,
      applicationId: textOr(value['packageName'], 'Unknown'),
      readTvListingsPermission: value['readTvListingsPermission'] == true,
      newArrivalsError: newArrivalsError?.call(),
      watchNext: _providerStatus(value['watchNext']),
      previewChannels: _providerStatus(value['previewChannels']),
      launchableApps: AndroidPlatformBridge.maps(value['launchableApps'])
          .map(
            (app) => DiagnosticApp(
              label: textOr(app['label'], 'Unknown'),
              packageName: textOr(app['packageName'], 'Unknown'),
              hasBanner: app['hasBanner'] == true,
              hasIcon: app['hasIcon'] == true,
            ),
          )
          .toList(growable: false),
      contentCoverage: _contentCoverage(value),
    );
  }

  List<DiagnosticContentCoverage> _contentCoverage(
    Map<String, Object?> value,
  ) {
    final native = <String, Map<String, Object?>>{
      for (final row in AndroidPlatformBridge.maps(value['contentCoverage']))
        if (row['packageName'] case final String packageName) packageName: row,
    };
    return catalog.services
        .where((service) => service.packageNames.isNotEmpty)
        .map((service) {
      // The service's package this TV has, else its main one.
      final packageName = service.packageNames.firstWhere(
        (name) => native[name]?['installed'] == true,
        orElse: () => service.packageNames.first,
      );
      final row = native[packageName];
      return DiagnosticContentCoverage(
        label: service.label,
        packageName: packageName,
        installed: row?['installed'] == true,
        watchNextCount:
            AndroidPlatformBridge.integer(row?['watchNextCount']) ?? 0,
        watchlistCount:
            AndroidPlatformBridge.integer(row?['watchlistCount']) ?? 0,
        previewChannelCount:
            AndroidPlatformBridge.integer(row?['previewChannelCount']) ?? 0,
        previewProgramCount:
            AndroidPlatformBridge.integer(row?['previewProgramCount']) ?? 0,
        previewVideoCount:
            AndroidPlatformBridge.integer(row?['previewVideoCount']) ?? 0,
        missingArtworkCount:
            AndroidPlatformBridge.integer(row?['missingArtworkCount']) ?? 0,
        artworkSchemes: _integerMap(row?['artworkSchemes']),
      );
    }).toList(growable: false);
  }
}

DiagnosticProviderStatus _providerStatus(Object? value) {
  final map = value is Map<Object?, Object?>
      ? value.map((key, item) => MapEntry(key.toString(), item))
      : const <String, Object?>{};
  return DiagnosticProviderStatus(
    readable: map['readable'] == true,
    count: AndroidPlatformBridge.integer(map['count']) ?? 0,
    error: map['error'] as String?,
  );
}

Map<String, int> _integerMap(Object? value) {
  if (value is! Map<Object?, Object?>) return const {};
  return {
    for (final entry in value.entries)
      if (entry.key is String && entry.value is num)
        entry.key as String: (entry.value as num).toInt(),
  };
}
