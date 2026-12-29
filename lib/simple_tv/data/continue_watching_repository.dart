/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'provider_rows.dart';
import 'service_catalog.dart';

/// Continue Watching from Android's Watch Next rows, plus the cards Simple
/// TV holds after their apps dropped them ([kept]), ranked by meaningful
/// recency: the newest of the provider's engagement time and a
/// bounded, launcher-local record of real activity.
class AndroidContinueWatchingRepository implements ContinueWatchingRepository {
  AndroidContinueWatchingRepository(
    this.bridge,
    this.catalog, {
    this.preferences,
    this.kept,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _activityKey = 'simple_tv.continue_activity.v1';
  static const _activityLimit = 160;
  static const _meaningfulAdvance = Duration(seconds: 5);

  final AndroidPlatformBridge bridge;
  final ServiceCatalog catalog;
  final SharedPreferences? preferences;
  final KeptCards? kept;
  final DateTime Function() _clock;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async {
    try {
      final rows = await bridge.getWatchNextPrograms(
        catalog.configuredPackages,
      );
      final listed = <ContinueWatchingItem>[];
      final seen = <String>{};
      for (final row in rows) {
        final item = watchNextItemFromRow(row);
        if (item == null ||
            item.kind == WatchNextKind.watchlist ||
            item.kind == WatchNextKind.unknown) {
          continue;
        }
        if (seen.add(item.id)) listed.add(item);
      }
      final keptCards = await kept?.keptCards(listed) ?? KeptCardsView.empty;
      final items = <ContinueWatchingItem>[
        for (final item in listed)
          if (!isShortStart(item) || keptCards.showAnyway.contains(item.id))
            switch (keptCards.waiting[item.id]) {
              final next? => item.withNextEpisode(next),
              null => item,
            },
        for (final item in keptCards.items)
          if (seen.add(item.id)) item,
      ];
      final activity = _loadActivity();
      final now = _clock().toUtc();
      var activityChanged = false;
      for (final item in items) {
        final previous = activity[item.id];
        final position = item.position?.inMilliseconds;
        final advanced = position != null &&
            previous?.positionMillis != null &&
            position - previous!.positionMillis! >=
                _meaningfulAdvance.inMilliseconds;
        final episodeChanged = previous != null &&
            (previous.seasonNumber != item.seasonNumber ||
                previous.episodeNumber != item.episodeNumber);
        final kindChanged = previous != null && previous.kind != item.kind;
        if (previous == null || advanced || episodeChanged || kindChanged) {
          activity[item.id] = _ContinueActivity(
            id: item.id,
            positionMillis: position,
            kind: item.kind,
            seasonNumber: item.seasonNumber,
            episodeNumber: item.episodeNumber,
            activityAt: now,
          );
          activityChanged = true;
        } else if (position != null &&
            previous.positionMillis != null &&
            position < previous.positionMillis!) {
          activity[item.id] = previous.copyWithPosition(position);
          activityChanged = true;
        }
      }
      items.sort(
        (left, right) {
          final byActivity =
              _sortTime(right, activity).compareTo(_sortTime(left, activity));
          if (byActivity != 0) return byActivity;
          return (right.lastEngagementTime ?? DateTime(1970)).compareTo(
            left.lastEngagementTime ?? DateTime(1970),
          );
        },
      );
      // A card waiting for an episode not out yet is never first: the card
      // the row opens on always plays.
      if (items.isNotEmpty && items.first.waitingAt(now)) {
        final playable = items.indexWhere((item) => !item.waitingAt(now));
        if (playable > 0) items.insert(0, items.removeAt(playable));
      }
      if (activityChanged) await _saveActivity(activity);
      return items;
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {
    if (preferences == null) return;
    final activity = _loadActivity();
    activity[item.id] = _ContinueActivity(
      id: item.id,
      positionMillis: item.position?.inMilliseconds,
      kind: item.kind,
      seasonNumber: item.seasonNumber,
      episodeNumber: item.episodeNumber,
      activityAt: _clock().toUtc(),
    );
    await _saveActivity(activity);
  }

  DateTime _sortTime(
    ContinueWatchingItem item,
    Map<String, _ContinueActivity> activity,
  ) {
    final provider = item.lastEngagementTime ?? DateTime(1970);
    final local = activity[item.id]?.activityAt ?? DateTime(1970);
    return local.isAfter(provider) ? local : provider;
  }

  Map<String, _ContinueActivity> _loadActivity() {
    final values = preferences?.getStringList(_activityKey) ?? const <String>[];
    return {
      for (final value in values)
        if (_ContinueActivity.decode(value) case final activity?)
          activity.id: activity,
    };
  }

  Future<void> _saveActivity(Map<String, _ContinueActivity> activity) async {
    final store = preferences;
    if (store == null) return;
    final values = activity.values.toList(growable: false)
      ..sort((left, right) => right.activityAt.compareTo(left.activityAt));
    await store.setStringList(
      _activityKey,
      values
          .take(_activityLimit)
          .map((entry) => entry.encode())
          .toList(growable: false),
    );
  }
}

class _ContinueActivity {
  const _ContinueActivity({
    required this.id,
    required this.positionMillis,
    required this.kind,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.activityAt,
  });

  final String id;
  final int? positionMillis;
  final WatchNextKind kind;
  final int? seasonNumber;
  final int? episodeNumber;
  final DateTime activityAt;

  _ContinueActivity copyWithPosition(int? value) => _ContinueActivity(
        id: id,
        positionMillis: value,
        kind: kind,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        activityAt: activityAt,
      );

  String encode() => jsonEncode({
        'id': id,
        'positionMillis': positionMillis,
        'kind': kind.name,
        'seasonNumber': seasonNumber,
        'episodeNumber': episodeNumber,
        'activityAt': activityAt.toIso8601String(),
      });

  static _ContinueActivity? decode(String source) {
    try {
      final value = jsonDecode(source) as Map<String, Object?>;
      final id = value['id'] as String?;
      final activityAt = parsedDateTime(value['activityAt']);
      if (id == null || activityAt == null) return null;
      return _ContinueActivity(
        id: id,
        positionMillis: AndroidPlatformBridge.integer(value['positionMillis']),
        kind: WatchNextKind.values.firstWhere(
          (candidate) => candidate.name == value['kind'],
          orElse: () => WatchNextKind.unknown,
        ),
        seasonNumber: AndroidPlatformBridge.integer(value['seasonNumber']),
        episodeNumber: AndroidPlatformBridge.integer(value['episodeNumber']),
        activityAt: activityAt,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
