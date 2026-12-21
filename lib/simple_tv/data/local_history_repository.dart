/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'provider_rows.dart';

/// Finished or moved on, kept in SharedPreferences: the viewer's own moves
/// without bound, automatic entries capped by count and age. The
/// TV keeps no rating of its own: Rate is Ruh's.
class SharedPreferencesLocalHistoryRepository
    implements LocalHistoryRepository {
  SharedPreferencesLocalHistoryRepository(
    this.preferences, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _key = 'simple_tv.local_history.v1';
  static const _automaticLimit = 100;
  static const _automaticMaxAge = Duration(days: 180);
  final SharedPreferences preferences;
  final DateTime Function() _clock;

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
    bool byViewer = true,
    DateTime? recordedAt,
    bool listed = true,
    List<String> seenEpisodes = const [],
  }) async {
    final items = (await loadItems()).toList()
      ..removeWhere((candidate) => candidate.id == item.id)
      ..insert(
        0,
        completedFrom(
          item,
          disposition,
          byViewer: byViewer,
          recordedAt: recordedAt,
          listed: listed,
          seenEpisodes: seenEpisodes,
        ),
      );
    await _save(items);
  }

  @override
  Future<void> saveItems(List<CompletedItem> items) => _save(items);

  @override
  Future<void> remove(String id) async {
    final items = (await loadItems())
        .where((item) => item.id != id)
        .toList(growable: false);
    await _save(items);
  }

  @override
  Future<void> hide(String id) async {
    // Stored like any other entry, so the row stays off Continue Watching
    // while its app keeps listing it; the tracker forgets it once the app
    // stops, or brings it back when the app lists something new.
    final items = [
      for (final item in await loadItems())
        item.id == id
            ? item.copyWith(
                disposition: LocalDisposition.hidden,
                byViewer: true,
              )
            : item,
    ];
    await _save(items);
  }

  @override
  Future<void> clearLegacyAutomaticItems() async {
    final items = (await loadItems())
        .where((item) => item.byViewer)
        .toList(growable: false);
    await _save(items);
  }

  Future<void> _save(List<CompletedItem> items) {
    final cutoff = _clock().toUtc().subtract(_automaticMaxAge);
    var automaticKept = 0;
    final bounded = <CompletedItem>[];
    for (final item in items) {
      // Only automatic entries are bounded; the viewer's own moves are kept
      // (clearLegacyAutomaticItems draws the same line).
      if (item.byViewer) {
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

/// [item] as a Finished or moved on entry, keeping the whole row.
CompletedItem completedFrom(
  ContinueWatchingItem item,
  LocalDisposition disposition, {
  required bool byViewer,
  DateTime? recordedAt,
  required bool listed,
  List<String> seenEpisodes = const [],
}) =>
    CompletedItem(
      id: item.id,
      providerName: item.providerName,
      providerPackageName: item.providerPackageName,
      title: item.title,
      playbackIntent: item.playbackIntent,
      artwork: ArtworkReference(
        primaryUri: item.artwork.primaryUri,
        thumbnailUri: item.artwork.thumbnailUri,
        intrinsicAspectRatio: item.artwork.intrinsicAspectRatio,
      ),
      disposition: disposition,
      byViewer: byViewer,
      recordedAt: recordedAt,
      contentType: item.contentType,
      episodeTitle: item.episodeTitle,
      seasonNumber: item.seasonNumber,
      episodeNumber: item.episodeNumber,
      position: item.position,
      duration: item.duration,
      description: item.description,
      contentId: item.contentId,
      lastEngagementTime: item.lastEngagementTime,
      listed: listed,
      seenEpisodes: {item.episodeKey, ...seenEpisodes}.toList(growable: false),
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
      'byViewer': item.byViewer,
      'recordedAt': item.recordedAt?.toUtc().toIso8601String(),
      'contentType': item.contentType.name,
      'episodeTitle': item.episodeTitle,
      'seasonNumber': item.seasonNumber,
      'episodeNumber': item.episodeNumber,
      'positionMillis': item.position?.inMilliseconds,
      'durationMillis': item.duration?.inMilliseconds,
      'description': item.description,
      'contentId': item.contentId,
      'lastEngagementTime': item.lastEngagementTime?.toUtc().toIso8601String(),
      'listed': item.listed,
      'seenEpisodes': item.seenEpisodes,
    });

CompletedItem? _decodeHistory(String source) {
  try {
    final value = jsonDecode(source) as Map<String, Object?>;
    final intent = rowUri(value['intent']);
    final id = value['id'] as String?;
    final title = value['title'] as String?;
    if (intent == null || id == null || title == null) return null;
    final contentType = ProgramContentType.values.firstWhere(
      (candidate) => candidate.name == value['contentType'],
      orElse: () => ProgramContentType.unknown,
    );
    final seasonNumber = AndroidPlatformBridge.integer(value['seasonNumber']);
    final episodeNumber = AndroidPlatformBridge.integer(value['episodeNumber']);
    // An entry stored before "Show - Episode" rows were split is read the
    // way its row would be read now.
    final named = splitEpisodeTitle(
      title,
      value['episodeTitle'] as String?,
      episode: contentType != ProgramContentType.movie &&
          (contentType == ProgramContentType.tvEpisode ||
              seasonNumber != null ||
              episodeNumber != null),
    );
    return CompletedItem(
      id: id,
      providerName: textOr(value['providerName'], 'Unknown provider'),
      providerPackageName: value['providerPackageName'] as String?,
      title: named.title,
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
      // Entries from before byViewer was named carry the same meaning as
      // suppressesContinueWatching.
      byViewer: value['byViewer'] as bool? ??
          value['suppressesContinueWatching'] as bool? ??
          true,
      recordedAt: parsedDateTime(value['recordedAt']),
      contentType: contentType,
      episodeTitle: named.episodeTitle,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      position: rowDurationAllowZero(value['positionMillis']),
      duration: rowDuration(value['durationMillis']),
      description: value['description'] as String?,
      contentId: value['contentId'] as String?,
      lastEngagementTime: parsedDateTime(value['lastEngagementTime']),
      listed: value['listed'] as bool?,
      seenEpisodes: [
        for (final key in value['seenEpisodes'] as List<Object?>? ?? const [])
          if (key is String) key,
      ],
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}
