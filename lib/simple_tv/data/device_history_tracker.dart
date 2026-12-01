/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'local_history_repository.dart';
import 'provider_rows.dart';

/// Turns Watch Next rows appearing and disappearing into history entries:
/// a movie at ninety percent is finished at once; a row that
/// stays missing through the confirmation window is classified; a bulk
/// disappearance is held as a likely profile or provider reset.
class SharedPreferencesDeviceHistoryTracker implements DeviceHistoryTracker {
  SharedPreferencesDeviceHistoryTracker(
    this.bridge,
    this.preferences,
    this.history, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _observationsKey = 'simple_tv.device_watch_history.v1';
  static const _semanticsMigrationKey =
      'simple_tv.device_watch_history.movie_and_series_v2';
  static const _missingConfirmationDelay = Duration(minutes: 5);
  static const _observationMaxAge = Duration(days: 180);
  static const _observationLimit = 300;
  static const _finishedThreshold = 0.9;
  // How long a bulk disappearance (a profile switch, a provider reset) is
  // given to undo itself before the rows it took are forgotten.
  static const _resetHoldMaxAge = Duration(days: 7);

  final AndroidPlatformBridge bridge;
  final SharedPreferences preferences;
  final LocalHistoryRepository history;
  final DateTime Function() _clock;

  @override
  Future<void> reconcile() async {
    if (preferences.getBool(_semanticsMigrationKey) != true) {
      await history.clearLegacyAutomaticItems();
      await preferences.remove(_observationsKey);
      await preferences.setBool(_semanticsMigrationKey, true);
    }

    final List<Map<String, Object?>> rows;
    try {
      rows = await bridge.getDeviceWatchNextPrograms();
    } on PlatformException {
      return;
    }

    final now = _clock().toUtc();
    final previous = _loadObservations();
    final current = <String, ContinueWatchingItem>{};
    for (final row in rows) {
      final item = watchNextItemFromRow(row);
      if (item == null ||
          item.kind == WatchNextKind.watchlist ||
          item.kind == WatchNextKind.unknown) {
        continue;
      }
      current[item.id] = item;
    }

    final completed = (await history.loadItems()).toList(growable: false);
    final selfRemoved = <String>{};
    for (final archived in completed) {
      if (archived.disposition != LocalDisposition.caughtUp) continue;
      final seriesReturned = current.values.any(
        (item) => item.isEpisode && _sameSeries(archived, item),
      );
      if (seriesReturned) {
        await history.remove(archived.id);
        selfRemoved.add(archived.id);
      }
    }
    final completedIds =
        (await history.loadItems()).map((item) => item.id).toSet();
    // Rows the viewer removed from history. Archiving one again while the
    // provider still publishes it would undo the removal on every pass, so
    // such a row is left alone until the provider drops it; a later return
    // of the row is a new viewing. The tracker's own removals above are not
    // the viewer's and must not shadow a row that came back.
    final removedBefore = loadRemovedHistoryIds(preferences);
    final removed = removedBefore.toSet()
      ..removeAll(selfRemoved)
      ..retainWhere(current.containsKey);
    if (removed.length != removedBefore.length) {
      await saveRemovedHistoryIds(preferences, removed);
    }

    final previousProviderCounts = <String, int>{};
    for (final observation in previous.values) {
      final packageName = observation.item.providerPackageName ?? '';
      previousProviderCounts[packageName] =
          (previousProviderCounts[packageName] ?? 0) + 1;
    }
    final currentProviderCounts = <String, int>{};
    for (final item in current.values) {
      final packageName = item.providerPackageName ?? '';
      currentProviderCounts[packageName] =
          (currentProviderCounts[packageName] ?? 0) + 1;
    }

    final next = <String, _ObservedWatchNext>{};
    for (final item in current.values) {
      if (completedIds.contains(item.id) || removed.contains(item.id)) {
        continue;
      }
      if (item.contentType == ProgramContentType.movie &&
          (item.progress ?? 0) >= _finishedThreshold) {
        await history.saveDisposition(
          item,
          LocalDisposition.finished,
          suppressesContinueWatching: false,
          recordedAt: now,
        );
        completedIds.add(item.id);
        continue;
      }
      final old = previous[item.id];
      next[item.id] = _ObservedWatchNext(
        item: item,
        firstSeenAt: old?.firstSeenAt ?? now,
        lastSeenAt: now,
      );
    }

    for (final entry in previous.entries) {
      if (current.containsKey(entry.key) || completedIds.contains(entry.key)) {
        continue;
      }
      final old = entry.value;
      if (old.lastSeenAt.isBefore(now.subtract(_observationMaxAge))) continue;
      final packageName = old.item.providerPackageName ?? '';
      final before = previousProviderCounts[packageName] ?? 0;
      final after = currentProviderCounts[packageName] ?? 0;
      final looksLikeProfileOrProviderReset = before >= 3 && after * 2 < before;
      if (looksLikeProfileOrProviderReset) {
        // Held rows still count towards the provider's previous total, so a
        // hold that never ended kept every later single disappearance for
        // that provider looking like another reset. Rows that have not come
        // back within the grace period are dropped without an archive entry:
        // their fate is unknown.
        final heldSince = old.heldSince ?? now;
        if (now.difference(heldSince) >= _resetHoldMaxAge) continue;
        next[entry.key] = old.withMissingReset(heldSince);
        continue;
      }

      final firstMissingAt = old.firstMissingAt ?? now;
      final confirmed = old.firstMissingAt != null &&
          !now.difference(firstMissingAt).isNegative &&
          now.difference(firstMissingAt) >= _missingConfirmationDelay;
      if (confirmed) {
        final watchedEnough = (old.item.progress ?? 0) >= _finishedThreshold;
        if (old.item.isEpisode) {
          final hasNextEpisode = current.values.any(
            (item) => item.id != old.item.id && _sameSeries(old.item, item),
          );
          if (!hasNextEpisode) {
            await history.saveDisposition(
              old.item,
              watchedEnough
                  ? LocalDisposition.caughtUp
                  : LocalDisposition.gaveUp,
              suppressesContinueWatching: false,
              recordedAt: now,
            );
            completedIds.add(entry.key);
          }
        } else if (old.item.contentType == ProgramContentType.movie) {
          await history.saveDisposition(
            old.item,
            watchedEnough ? LocalDisposition.finished : LocalDisposition.gaveUp,
            suppressesContinueWatching: false,
            recordedAt: now,
          );
          completedIds.add(entry.key);
        }
      } else {
        next[entry.key] = old.copyWithMissing(firstMissingAt);
      }
    }

    final bounded = next.values.toList(growable: false)
      ..sort((left, right) => right.lastSeenAt.compareTo(left.lastSeenAt));
    await preferences.setStringList(
      _observationsKey,
      bounded
          .take(_observationLimit)
          .map(_encodeObservation)
          .toList(growable: false),
    );
  }

  Map<String, _ObservedWatchNext> _loadObservations() => {
        for (final source
            in preferences.getStringList(_observationsKey) ?? const <String>[])
          if (_decodeObservation(source) case final observation?)
            observation.item.id: observation,
      };

  bool _sameSeries(Object archived, ContinueWatchingItem current) {
    final identity = switch (archived) {
      ContinueWatchingItem item => (item.providerPackageName, item.title),
      CompletedItem item => (item.providerPackageName, item.title),
      _ => null,
    };
    if (identity == null) return false;
    return identity.$1 == current.providerPackageName &&
        normalizedLabel(identity.$2) == normalizedLabel(current.title);
  }
}

class _ObservedWatchNext {
  const _ObservedWatchNext({
    required this.item,
    required this.firstSeenAt,
    required this.lastSeenAt,
    this.firstMissingAt,
    this.heldSince,
  });

  final ContinueWatchingItem item;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;
  final DateTime? firstMissingAt;

  /// When the row started being held through a bulk disappearance; null
  /// while it is seen or missing on its own.
  final DateTime? heldSince;

  _ObservedWatchNext copyWithMissing(DateTime value) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        firstMissingAt: value,
      );

  _ObservedWatchNext withMissingReset(DateTime heldSince) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        heldSince: heldSince,
      );
}

String _encodeObservation(_ObservedWatchNext observation) => jsonEncode({
      'id': observation.item.id,
      'providerName': observation.item.providerName,
      'providerPackageName': observation.item.providerPackageName,
      'title': observation.item.title,
      'episodeTitle': observation.item.episodeTitle,
      'intent': observation.item.playbackIntent.toString(),
      'poster': observation.item.artwork.primaryUri?.toString(),
      'thumbnail': observation.item.artwork.thumbnailUri?.toString(),
      'ratio': observation.item.artwork.intrinsicAspectRatio,
      'positionMillis': observation.item.position?.inMilliseconds,
      'durationMillis': observation.item.duration?.inMilliseconds,
      'kind': observation.item.kind.name,
      'lastEngagementTime':
          observation.item.lastEngagementTime?.toUtc().toIso8601String(),
      'description': observation.item.description,
      'contentId': observation.item.contentId,
      'contentType': observation.item.contentType.name,
      'seasonNumber': observation.item.seasonNumber,
      'episodeNumber': observation.item.episodeNumber,
      'firstSeenAt': observation.firstSeenAt.toUtc().toIso8601String(),
      'lastSeenAt': observation.lastSeenAt.toUtc().toIso8601String(),
      'firstMissingAt': observation.firstMissingAt?.toUtc().toIso8601String(),
      'heldSince': observation.heldSince?.toUtc().toIso8601String(),
    });

_ObservedWatchNext? _decodeObservation(String source) {
  try {
    final value = jsonDecode(source) as Map<String, Object?>;
    final id = value['id'] as String?;
    final title = value['title'] as String?;
    final intent = rowUri(value['intent']);
    final firstSeenAt = parsedDateTime(value['firstSeenAt']);
    final lastSeenAt = parsedDateTime(value['lastSeenAt']);
    if (id == null ||
        title == null ||
        intent == null ||
        firstSeenAt == null ||
        lastSeenAt == null) {
      return null;
    }
    return _ObservedWatchNext(
      item: ContinueWatchingItem(
        id: id,
        providerName: textOr(value['providerName'], 'Unknown provider'),
        providerPackageName: value['providerPackageName'] as String?,
        title: title,
        episodeTitle: value['episodeTitle'] as String?,
        playbackIntent: intent,
        artwork: ArtworkReference(
          primaryUri: rowUri(value['poster']),
          thumbnailUri: rowUri(value['thumbnail']),
          intrinsicAspectRatio: (value['ratio'] as num?)?.toDouble(),
        ),
        position: rowDuration(value['positionMillis']),
        duration: rowDuration(value['durationMillis']),
        kind: WatchNextKind.values.firstWhere(
          (candidate) => candidate.name == value['kind'],
          orElse: () => WatchNextKind.unknown,
        ),
        lastEngagementTime: parsedDateTime(value['lastEngagementTime']),
        description: value['description'] as String?,
        contentId: value['contentId'] as String?,
        contentType: ProgramContentType.values.firstWhere(
          (candidate) => candidate.name == value['contentType'],
          orElse: () => ProgramContentType.unknown,
        ),
        seasonNumber: AndroidPlatformBridge.integer(value['seasonNumber']),
        episodeNumber: AndroidPlatformBridge.integer(value['episodeNumber']),
      ),
      firstSeenAt: firstSeenAt,
      lastSeenAt: lastSeenAt,
      firstMissingAt: parsedDateTime(value['firstMissingAt']),
      heldSince: parsedDateTime(value['heldSince']),
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}
