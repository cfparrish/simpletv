/* Simple TV - GPL-3.0-or-later */

import '../domain/models.dart';
import 'android_platform_bridge.dart';

/// Readers for the rows the Android bridge hands over as maps: the Watch
/// Next and preview-program columns, and the value conversions the
/// repositories share.

ArtworkReference artworkReferenceOf(Map<String, Object?> row) =>
    ArtworkReference(
      primaryUri: rowUri(row['posterUri']),
      thumbnailUri: rowUri(row['thumbnailUri']),
    );

ContinueWatchingItem? watchNextItemFromRow(Map<String, Object?> row) {
  final intent = rowUri(row['intentUri']);
  final packageName = row['packageName'] as String?;
  final title = row['title'] as String?;
  if (intent == null || packageName == null || title == null) return null;
  final contentId = nullableText(row['contentId']);
  final providerId = nullableText(row['internalProviderId']);
  final stableId = '$packageName:${contentId ?? providerId ?? row['id']}';
  final contentType = programContentTypeOf(row['programType']);
  final seasonNumber = AndroidPlatformBridge.integer(row['seasonNumber']) ??
      leadingNumber(row['seasonDisplayNumber']);
  final episodeNumber = AndroidPlatformBridge.integer(row['episodeNumber']) ??
      leadingNumber(row['episodeDisplayNumber']);
  final named = splitEpisodeTitle(
    title,
    row['episodeTitle'] as String?,
    episode: contentType != ProgramContentType.movie &&
        (contentType == ProgramContentType.tvEpisode ||
            seasonNumber != null ||
            episodeNumber != null),
  );
  return ContinueWatchingItem(
    id: stableId,
    providerName: textOr(row['providerName'], packageName),
    providerPackageName: packageName,
    title: named.title,
    episodeTitle: named.episodeTitle,
    playbackIntent: intent,
    artwork: artworkReferenceOf(row),
    position: rowDurationAllowZero(row['positionMillis']),
    duration: rowDuration(row['durationMillis']),
    kind: watchNextKindOf(row['watchNextType']),
    lastEngagementTime: rowDateTime(row['lastEngagementTimeMillis']),
    description: nullableText(row['description']),
    contentId: contentId,
    contentType: contentType,
    seasonNumber: seasonNumber,
    episodeNumber: episodeNumber,
  );
}

Uri? rowUri(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return Uri.tryParse(value);
}

Duration? rowDuration(Object? value) {
  final milliseconds = AndroidPlatformBridge.integer(value);
  return milliseconds == null || milliseconds <= 0
      ? null
      : Duration(milliseconds: milliseconds);
}

Duration? rowDurationAllowZero(Object? value) {
  final milliseconds = AndroidPlatformBridge.integer(value);
  return milliseconds == null || milliseconds < 0
      ? null
      : Duration(milliseconds: milliseconds);
}

/// Epoch milliseconds, as the provider columns carry them.
DateTime? rowDateTime(Object? value) {
  final milliseconds = AndroidPlatformBridge.integer(value);
  return milliseconds == null || milliseconds <= 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
}

WatchNextKind watchNextKindOf(Object? value) =>
    switch (AndroidPlatformBridge.integer(value)) {
      0 => WatchNextKind.continueWatching,
      1 => WatchNextKind.nextEpisode,
      2 => WatchNextKind.newEpisode,
      3 => WatchNextKind.watchlist,
      _ => WatchNextKind.unknown,
    };

ProgramContentType programContentTypeOf(Object? value) =>
    switch (AndroidPlatformBridge.integer(value)) {
      0 => ProgramContentType.movie,
      1 => ProgramContentType.tvSeries,
      2 => ProgramContentType.tvSeason,
      3 => ProgramContentType.tvEpisode,
      4 => ProgramContentType.clip,
      5 => ProgramContentType.event,
      6 => ProgramContentType.channel,
      _ => ProgramContentType.unknown,
    };

List<String> rowGenres(Object? value) => value is String
    ? value
        .split(',')
        .where((item) => nullableText(item) != null)
        .map(humanizeGenre)
        .where((item) => item.isNotEmpty)
        .toList(growable: false)
    : const [];

/// Android publishes canonical genres as codes (`FAMILY_KIDS`,
/// `TECH_SCIENCE`); a code becomes words (`Family Kids`). Anything that is
/// not an all-caps code is shown as the provider wrote it.
String humanizeGenre(String raw) {
  final trimmed = raw.trim();
  if (!RegExp(r'^[A-Z0-9_]+$').hasMatch(trimmed)) return trimmed;
  return trimmed
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => word[0] + word.substring(1).toLowerCase())
      .join(' ');
}

/// The provider's text, trimmed, or null when it gave none. Some apps write
/// a missing value as the word "null" (Peacock did, as a release date the
/// hero then showed), which is no value either.
String? nullableText(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty || text.toLowerCase() == 'null' ? null : text;
}

String textOr(Object? value, String fallback) =>
    nullableText(value) == null ? fallback : value as String;

bool startsNewSeason(Map<String, Object?> row) {
  final season = AndroidPlatformBridge.integer(row['seasonNumber']) ??
      leadingNumber(row['seasonDisplayNumber']);
  final episode = AndroidPlatformBridge.integer(row['episodeNumber']) ??
      leadingNumber(row['episodeDisplayNumber']);
  return season != null && season > 1 && episode == 1;
}

int? leadingNumber(Object? value) {
  if (value is! String) return null;
  final match = RegExp(
    r'^\s*(?:(?:season|episode|s|e)\s*)?0*(\d+)',
    caseSensitive: false,
  ).firstMatch(value);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Under this, a movie or a show's first episode is a short start.
const shortStartLimit = Duration(minutes: 2);

/// A movie or a show's first episode played for under [shortStartLimit]:
/// a look or a slip. Continue Watching leaves it out, and a week later it
/// counts as moved on.
bool isShortStart(ContinueWatchingItem item) {
  final position = item.position;
  if (item.kind != WatchNextKind.continueWatching ||
      position == null ||
      position >= shortStartLimit) {
    return false;
  }
  if (item.contentType == ProgramContentType.movie) return true;
  return item.isEpisode && item.seasonNumber == 1 && item.episodeNumber == 1;
}

String normalizedLabel(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// An ISO 8601 text, as the launcher's own stores write it.
DateTime? parsedDateTime(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value)?.toUtc();
}
