/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:flutter/services.dart';

/// The services the launcher knows and their exact package names,
/// read from the bundled service list: the home screen's first
/// apps before the viewer chooses, and the apps the cards' where-
/// to-watch marks can name.
class ServiceCatalog {
  const ServiceCatalog(this.services);

  final List<ConfiguredService> services;

  /// Every package name of every service, in the services' order.
  List<String> get configuredPackages => [
        for (final service in services) ...service.packageNames,
      ];

  int orderOf(String packageName) {
    final index = services.indexWhere(
      (service) => service.packageNames.contains(packageName),
    );
    return index < 0 ? services.length : index;
  }

  /// The service whose app [packageName] is, or null.
  ConfiguredService? serviceFor(String packageName) {
    for (final service in services) {
      if (service.packageNames.contains(packageName)) return service;
    }
    return null;
  }

  static Future<ServiceCatalog> load() async {
    final source = await rootBundle.loadString(
      'assets/simple_tv/service-packages.json',
    );
    final root = jsonDecode(source) as Map<String, Object?>;
    final values = root['services'] as List<Object?>? ?? const [];
    return ServiceCatalog(
      values
          .whereType<Map<String, Object?>>()
          .map(ConfiguredService.fromJson)
          .toList(growable: false),
    );
  }
}

class ConfiguredService {
  const ConfiguredService({
    required this.id,
    required this.label,
    this.packageName,
    this.otherPackageNames = const [],
  });

  factory ConfiguredService.fromJson(Map<String, Object?> json) =>
      ConfiguredService(
        id: json['id'] as String,
        label: json['label'] as String,
        packageName: json['packageName'] as String?,
        otherPackageNames: [
          for (final value
              in json['otherPackageNames'] as List<Object?>? ?? const [])
            if (value is String && value.isNotEmpty) value,
        ],
      );

  final String id;
  final String label;

  /// The service's main package name, the one looked for first.
  final String? packageName;

  /// The same app built for other TVs (Apple TV has one build for Sony and
  /// another for the rest).
  final List<String> otherPackageNames;

  /// Every package name the service's app goes by, the main one first.
  List<String> get packageNames => [
        if (packageName case final name? when name.isNotEmpty) name,
        ...otherPackageNames,
      ];
}
