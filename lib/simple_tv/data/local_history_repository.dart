/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'provider_rows.dart';

/// Finished or moved on, kept in SharedPreferences: the viewer's own moves
/// without bound, automatic entries capped by count and age. The
/// TV keeps no rating of its own: Rate is Ruh's.
class SharedPreferencesLocalHistoryRepository
    implements LocalHistoryRepository {
  SharedPreferencesLocalHistoryRepository(this.preferences);

  static const _key = 'simple_tv.local_history.v1';
  static const _automaticLimit = 100;
  static const _automaticMaxAge = Duration(days: 180);
  final SharedPreferences preferences;

  @override
  Future<List<CompletedItem>> loadItems() async =>
      preferences
          .getStringList(_key)
          ?.map(_decodeHistory)
          .whereType<CompletedItem>()
          .toList(growable: false) ??
      const [];

  @override
  Future<void> saveDisposition(
    ContinueWatchingItem item,
    LocalDisposition disposition, {
    bool suppressesContinueWatching = true,
    DateTime? recordedAt,
  }) async {
    // A hidden item is stored like any other disposition so the hide survives
    // the next provider refresh; the controller keeps it off every shelf.
    final items = (await loadItems()).toList()
      ..removeWhere((candidate) => candidate.id == item.id)
      ..insert(
        0,
        CompletedItem(
          id: item.id,
          providerName: item.providerName,
          providerPackageName: item.providerPackageName,
          title: item.title,
          playbackIntent: item.playbackIntent,
          artwork: item.artwork,
          disposition: disposition,
          suppressesContinueWatching: suppressesContinueWatching,
          recordedAt: recordedAt,
          contentType: item.contentType,
        ),
      );
    await _save(items);
  }

  @override
  Future<void> remove(String id) async {
    final items = (await loadItems())
        .where((item) => item.id != id)
        .toList(growable: false);
    await _save(items);
    // Remembered so the device tracker does not archive the same provider
    // row again on its next pass; see SharedPreferencesDeviceHistoryTracker.
    await saveRemovedHistoryIds(preferences, [
      id,
      ...loadRemovedHistoryIds(preferences).where((other) => other != id),
    ]);
  }

  @override
  Future<void> clearLegacyAutomaticItems() async {
    final items = (await loadItems())
        .where((item) => item.suppressesContinueWatching)
        .toList(growable: false);
    await _save(items);
  }

  Future<void> _save(List<CompletedItem> items) {
    final cutoff = DateTime.now().toUtc().subtract(_automaticMaxAge);
    var automaticKept = 0;
    final bounded = <CompletedItem>[];
    for (final item in items) {
      // Only automatic entries are bounded; the viewer's own moves are kept
      // (clearLegacyAutomaticItems draws the same line).
      if (item.suppressesContinueWatching) {
        bounded.add(item);
        continue;
      }
      final recordedAt = item.recordedAt;
      if (recordedAt != null && recordedAt.isBefore(cutoff)) continue;
      if (automaticKept >= _automaticLimit) continue;
      automaticKept++;
      bounded.add(item);
    }
    return preferences.setStringList(
      _key,
      bounded.map(_encodeHistory).toList(growable: false),
    );
  }
}

// Ids the viewer removed from history, most recent first. Written by
// SharedPreferencesLocalHistoryRepository.remove and consumed by
// SharedPreferencesDeviceHistoryTracker.reconcile, which drops an id once the
// provider no longer publishes its row.
const _removedHistoryKey = 'simple_tv.local_history_removed.v1';
const _removedHistoryLimit = 200;

Set<String> loadRemovedHistoryIds(SharedPreferences preferences) =>
    (preferences.getStringList(_removedHistoryKey) ?? const <String>[]).toSet();

Future<void> saveRemovedHistoryIds(
  SharedPreferences preferences,
  Iterable<String> ids,
) =>
    preferences.setStringList(
      _removedHistoryKey,
      ids.take(_removedHistoryLimit).toList(growable: false),
    );

String _encodeHistory(CompletedItem item) => jsonEncode({
      'id': item.id,
      'providerName': item.providerName,
      'providerPackageName': item.providerPackageName,
      'title': item.title,
      'intent': item.playbackIntent.toString(),
      'poster': item.artwork.primaryUri?.toString(),
      'thumbnail': item.artwork.thumbnailUri?.toString(),
      'ratio': item.artwork.intrinsicAspectRatio,
      'disposition': item.disposition.name,
      'suppressesContinueWatching': item.suppressesContinueWatching,
      'recordedAt': item.recordedAt?.toUtc().toIso8601String(),
      'contentType': item.contentType.name,
    });

CompletedItem? _decodeHistory(String source) {
  try {
    final value = jsonDecode(source) as Map<String, Object?>;
    final intent = rowUri(value['intent']);
    final id = value['id'] as String?;
    final title = value['title'] as String?;
    if (intent == null || id == null || title == null) return null;
    return CompletedItem(
      id: id,
      providerName: textOr(value['providerName'], 'Unknown provider'),
      providerPackageName: value['providerPackageName'] as String?,
      title: title,
      playbackIntent: intent,
      artwork: ArtworkReference(
        primaryUri: rowUri(value['poster']),
        thumbnailUri: rowUri(value['thumbnail']),
        intrinsicAspectRatio: (value['ratio'] as num?)?.toDouble(),
      ),
      disposition: LocalDisposition.values.firstWhere(
        (candidate) => candidate.name == value['disposition'],
        orElse: () => LocalDisposition.finished,
      ),
      suppressesContinueWatching:
          value['suppressesContinueWatching'] as bool? ?? true,
      recordedAt: parsedDateTime(value['recordedAt']),
      contentType: ProgramContentType.values.firstWhere(
        (candidate) => candidate.name == value['contentType'],
        orElse: () => ProgramContentType.unknown,
      ),
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}
