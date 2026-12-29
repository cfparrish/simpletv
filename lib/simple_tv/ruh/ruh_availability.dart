/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/foundation.dart';

import '../domain/models.dart';
import 'ruh_models.dart';

// Where a catalog title can be watched, as the TV says it. JustWatch lists a
// service once per plan and once per storefront that resells it ("Netflix
// Standard with Ads", "AMC+ Amazon Channel", "AMC Plus Apple TV channel"),
// and the TV names only the service.

/// A storefront that resells a service's subscription: "HBO Max Amazon
/// Channel" is HBO Max.
final RegExp _resoldSuffix = RegExp(
  r'\s+(?:amazon|apple\s+tv|roku\s+premium)\s+channel$',
  caseSensitive: false,
);

/// A plan of a service: "Netflix Standard with Ads" is Netflix, "Peacock
/// Premium Plus" is Peacock.
final RegExp _planSuffix = RegExp(
  r'\s+(?:(?:standard|basic|premium)\s+with\s+ads|with\s+ads|premium\s+plus|'
  r'premium|essential)$',
  caseSensitive: false,
);

/// "AMC Plus" and "AMC+" are one service, written the way its brand is.
final RegExp _plusSuffix = RegExp(r'\s+plus$', caseSensitive: false);

/// Old and new names of one service.
const _aliases = {
  'max': 'HBO Max',
  'apple tv+': 'Apple TV',
};

/// The app on this TV each service (or store) is watched in, by the
/// service's name in lower case: what the cards' chips show, and the app
/// the title panel opens ([watchApp]).
const _appIds = {
  'netflix': 'netflix',
  'amazon prime video': 'prime-video',
  'amazon video': 'prime-video',
  'prime video': 'prime-video',
  'hbo max': 'max',
  'hulu': 'hulu',
  'apple tv': 'apple-tv',
  'apple tv store': 'apple-tv',
  'peacock': 'peacock',
  'youtube': 'youtube',
  'disney+': 'disney-plus',
  'espn': 'espn',
  'espn+': 'espn',
  'paramount+': 'paramount-plus',
};

/// [providerName] as the service alone, without its plan or the storefront
/// that resells it.
String serviceName(String providerName) {
  final name = providerName
      .trim()
      .replaceFirst(_resoldSuffix, '')
      .replaceFirst(_planSuffix, '')
      .replaceFirst(_plusSuffix, '+');
  return _aliases[name.toLowerCase()] ?? name;
}

/// [offers] by service, each service once, in the feed's order.
List<String> serviceNames(Iterable<WatchOffer> offers) {
  final seen = <String>{};
  final names = <String>[];
  for (final offer in offers) {
    final name = serviceName(offer.providerName);
    if (seen.add(name.toLowerCase())) names.add(name);
  }
  return names;
}

/// The services whose price includes the title: JustWatch's subscription,
/// free and with-ads groups, which the TV does not tell apart.
List<String> streamingServices(WatchAvailability watch) =>
    serviceNames([...watch.stream, ...watch.free, ...watch.ads]);

/// The stores that rent or sell the title.
List<String> storeServices(WatchAvailability watch) =>
    serviceNames([...watch.rent, ...watch.buy]);

/// What a catalog card shows about where its title can be watched, before
/// it is focused. At most one of these: a title on an app this TV has never
/// also shows the store.
@immutable
sealed class CardAvailability {
  const CardAvailability();
}

/// Included with apps on this TV: up to [maxApps] of them, in the feed's
/// order.
class OnTheseApps extends CardAvailability {
  const OnTheseApps(this.apps);

  static const maxApps = 2;

  final List<InstalledApp> apps;
}

/// Included with a service, but not one this TV has: a service to add.
class OnOtherServices extends CardAvailability {
  const OnOtherServices();
}

/// Included nowhere, but a store app on this TV rents or sells it (a movie
/// just out of theaters).
class ToBuy extends CardAvailability {
  const ToBuy();
}

/// Nothing to show: no data yet, or nowhere to watch it.
class Unavailable extends CardAvailability {
  const Unavailable();
}

/// The app on this TV that [service] (or store) is watched in, if any.
InstalledApp? _appFor(String service, List<InstalledApp> apps) {
  final id = _appIds[service.toLowerCase()];
  if (id == null) return null;
  for (final app in apps) {
    if (app.id.replaceFirst('fixture-', '') == id) return app;
  }
  return null;
}

/// The app on this TV the title panel opens [watch]'s title in: the first
/// service in the feed's order that includes it, else the first store that
/// rents or sells it; null when no app on this TV has it.
InstalledApp? watchApp(WatchAvailability? watch, List<InstalledApp> apps) {
  if (watch == null) return null;
  for (final service in [...streamingServices(watch), ...storeServices(watch)]) {
    if (_appFor(service, apps) case final app?) return app;
  }
  return null;
}

/// True when a store app on this TV rents or sells [watch]'s title.
bool buyableHere(WatchAvailability? watch, List<InstalledApp> apps) =>
    watch != null &&
    storeServices(watch).any((store) => _appFor(store, apps) != null);

/// Where [watch]'s title can be watched, against the apps on this TV.
CardAvailability cardAvailability(
  WatchAvailability? watch,
  List<InstalledApp> apps,
) {
  if (watch == null) return const Unavailable();
  InstalledApp? appFor(String service) => _appFor(service, apps);

  final included = streamingServices(watch);
  final onThisTv = <InstalledApp>[];
  for (final service in included) {
    final app = appFor(service);
    if (app != null && !onThisTv.contains(app)) onThisTv.add(app);
  }
  if (onThisTv.isNotEmpty) {
    return OnTheseApps(
      List.unmodifiable(onThisTv.take(OnTheseApps.maxApps)),
    );
  }
  if (included.isNotEmpty) return const OnOtherServices();
  if (storeServices(watch).any((store) => appFor(store) != null)) {
    return const ToBuy();
  }
  return const Unavailable();
}
