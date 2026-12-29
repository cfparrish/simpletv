/*
 * Simple TV
 * Copyright (C) 2026 the Simple TV contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flutter/foundation.dart';

enum HomeDestination { forYou, newArrivals, apps }

enum LoadState { loading, ready, empty, error }

/// Where a card in Finished or moved on came from. Stored by name.
/// - [finished]: a movie seen at its end.
/// - [caughtUp]: a show whose last episode was seen at its end, and no
///   other episode followed.
/// - [gaveUp]: moved on, by the viewer's own move, or a short start a
///   week old.
/// - [hidden]: removed by the viewer; on no row until its app lists
///   something new for it.
/// - [stopped]: its app stopped listing it before the end.
enum LocalDisposition { finished, caughtUp, gaveUp, hidden, stopped }

enum ProgramContentType {
  movie,
  tvSeries,
  tvSeason,
  tvEpisode,
  clip,
  event,
  channel,
  unknown,
}

enum WatchNextKind {
  continueWatching,
  nextEpisode,
  newEpisode,
  watchlist,
  unknown,
}

@immutable
class ArtworkReference {
  const ArtworkReference({
    this.primaryUri,
    this.thumbnailUri,
    this.intrinsicAspectRatio,
    this.pixelWidth,
    this.pixelHeight,
    this.primaryBytes,
    this.thumbnailBytes,
  });

  final Uri? primaryUri;
  final Uri? thumbnailUri;
  final double? intrinsicAspectRatio;
  final int? pixelWidth;
  final int? pixelHeight;
  final Uint8List? primaryBytes;
  final Uint8List? thumbnailBytes;

  bool get isMissing =>
      primaryUri == null &&
      thumbnailUri == null &&
      primaryBytes == null &&
      thumbnailBytes == null;
}

@immutable
class ContinueWatchingItem {
  const ContinueWatchingItem({
    required this.id,
    required this.providerName,
    required this.title,
    required this.playbackIntent,
    required this.artwork,
    this.episodeTitle,
    this.position,
    this.duration,
    this.providerPackageName,
    this.kind = WatchNextKind.continueWatching,
    this.lastEngagementTime,
    this.description,
    this.contentId,
    this.contentType = ProgramContentType.unknown,
    this.seasonNumber,
    this.episodeNumber,
    this.kept = false,
    this.nextEpisode,
  });

  final String id;
  final String providerName;
  final String title;
  final String? episodeTitle;
  final Uri playbackIntent;
  final ArtworkReference artwork;
  final Duration? position;
  final Duration? duration;
  final String? providerPackageName;
  final WatchNextKind kind;
  final DateTime? lastEngagementTime;
  final String? description;
  final String? contentId;
  final ProgramContentType contentType;
  final int? seasonNumber;
  final int? episodeNumber;

  /// Simple TV holds this card although its app no longer lists it: the
  /// app dropped it less than a day ago, or the viewer brought it back
  /// from Finished. It plays the link the app last gave.
  final bool kept;

  /// A held card for a show the viewer is caught up on whose next episode
  /// is still to come (with Ruh linked): it shows dimmed, with the day,
  /// until that episode is out.
  final NextEpisode? nextEpisode;

  /// A waiting card whose episode is not out yet: dimmed, and never the
  /// first card in the row.
  bool waitingAt(DateTime now) =>
      nextEpisode != null && !nextEpisode!.isOut(now);

  /// An episode: so typed, or numbered (some apps number a movie's row
  /// season 0, so a row typed as a movie never is one).
  bool get isEpisode =>
      contentType != ProgramContentType.movie &&
      (contentType == ProgramContentType.tvEpisode ||
          seasonNumber != null ||
          episodeNumber != null);

  /// A row for a show: an episode, or a season or series row.
  bool get isEpisodic =>
      isEpisode ||
      contentType == ProgramContentType.tvSeason ||
      contentType == ProgramContentType.tvSeries;

  /// Which title this is, for [sameTitle] in the data layer.
  ({String id, String? package, String title, bool episodic}) get identity =>
      (
        id: id,
        package: providerPackageName,
        title: title,
        episodic: isEpisodic,
      );

  /// Which episode of its show this row is; see [episodeKeyOf].
  String get episodeKey => episodeKeyOf(
        id: id,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        episodeTitle: episodeTitle,
      );

  double? get progress {
    final total = duration?.inMilliseconds ?? 0;
    final current = position?.inMilliseconds ?? 0;
    if (total <= 0 || current < 0) return null;
    return (current / total).clamp(0, 1).toDouble();
  }

  ContinueWatchingItem copyWithArtwork(ArtworkReference value) =>
      _copy(artwork: value);

  /// This card as one Simple TV holds; see [kept].
  ContinueWatchingItem asKept() => _copy(kept: true);

  /// This card held for its show's next episode; see [nextEpisode].
  ContinueWatchingItem asWaiting(NextEpisode next) =>
      _copy(kept: true, nextEpisode: next);

  /// This row, which its app still lists, waiting for its show's next
  /// episode.
  ContinueWatchingItem withNextEpisode(NextEpisode next) =>
      _copy(nextEpisode: next);

  ContinueWatchingItem _copy({
    ArtworkReference? artwork,
    bool? kept,
    NextEpisode? nextEpisode,
  }) =>
      ContinueWatchingItem(
        id: id,
        providerName: providerName,
        title: title,
        playbackIntent: playbackIntent,
        artwork: artwork ?? this.artwork,
        episodeTitle: episodeTitle,
        position: position,
        duration: duration,
        providerPackageName: providerPackageName,
        kind: kind,
        lastEngagementTime: lastEngagementTime,
        description: description,
        contentId: contentId,
        contentType: contentType,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        kept: kept ?? this.kept,
        nextEpisode: nextEpisode ?? this.nextEpisode,
      );
}

/// A show's next episode, from the viewer's linked Ruh account: its
/// numbers and the day it comes out.
class NextEpisode {
  const NextEpisode({
    required this.season,
    required this.episode,
    required this.airDate,
  });

  final int season;
  final int episode;

  /// The day it comes out, as a calendar date (its time is midnight).
  final DateTime airDate;

  /// Out from the day after its date: the dates are the shows' broadcast
  /// days, and an app can list an episode up to a day later.
  bool isOut(DateTime now) => !calendarDay(now).isBefore(
        DateTime(airDate.year, airDate.month, airDate.day + 1),
      );

  /// Whole days from [now]'s day to the air date: 0 on the day itself,
  /// negative once it has passed.
  int daysUntil(DateTime now) {
    final from = calendarDay(now);
    final to = DateTime.utc(airDate.year, airDate.month, airDate.day);
    return to.difference(DateTime.utc(from.year, from.month, from.day)).inDays;
  }

  /// [moment]'s calendar day on the TV's clock.
  static DateTime calendarDay(DateTime moment) {
    final local = moment.toLocal();
    return DateTime(local.year, local.month, local.day);
  }
}

/// The show's name and the episode's for an episode row. Read as some apps
/// write them, every episode would look like another show: some put the
/// episode's number at the end of the show's name ("The Traitors S5 E3"),
/// which is set aside; some name the row "Show - Episode" and leave the
/// episode's name empty, which is split at the first " - ".
({String title, String? episodeTitle}) splitEpisodeTitle(
  String title,
  String? episodeTitle, {
  required bool episode,
}) {
  if (!episode) return (title: title, episodeTitle: episodeTitle);
  var show = title;
  final numbered = _episodeNumberSuffix.firstMatch(show);
  if (numbered != null && numbered.start > 0) {
    show = show.substring(0, numbered.start).trim();
  }
  final named = episodeTitle?.trim() ?? '';
  final at = show.indexOf(' - ');
  if (named.isNotEmpty || at <= 0) {
    return (title: show, episodeTitle: episodeTitle);
  }
  final name = show.substring(0, at).trim();
  final rest = show.substring(at + 3).trim();
  if (name.isEmpty || rest.isEmpty) {
    return (title: show, episodeTitle: episodeTitle);
  }
  return (title: name, episodeTitle: rest);
}

final _episodeNumberSuffix =
    RegExp(r'\s+S\d+\s*E\d+$', caseSensitive: false);

/// `S2 · E5`, or the episode's name when the app gives no numbers; null when
/// neither is known.
String? episodeLabel({
  int? seasonNumber,
  int? episodeNumber,
  String? episodeTitle,
}) {
  if (seasonNumber != null && episodeNumber != null) {
    return 'S$seasonNumber · E$episodeNumber';
  }
  final name = episodeTitle?.trim();
  return name == null || name.isEmpty ? null : name;
}

/// Which episode of its show a row is: its season and episode numbers, else
/// its episode's name, else (an app that names neither) the row itself.
String episodeKeyOf({
  required String id,
  int? seasonNumber,
  int? episodeNumber,
  String? episodeTitle,
}) {
  if (seasonNumber != null || episodeNumber != null) {
    return 's${seasonNumber ?? 0}e${episodeNumber ?? 0}';
  }
  final name = episodeTitle
      ?.toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  if (name != null && name.isNotEmpty) return 'name:$name';
  return 'row:$id';
}

@immutable
class ArrivalItem {
  const ArrivalItem({
    required this.id,
    required this.providerName,
    required this.channelTitle,
    required this.title,
    required this.description,
    required this.playbackIntent,
    required this.artwork,
    this.runtime,
    this.previewVideoUri,
    this.providerPackageName,
    this.contentId,
    this.canonicalGenres = const [],
    this.weight = 0,
    this.releaseDate,
  });

  final String id;
  final String providerName;
  final String channelTitle;
  final String title;
  final String description;
  final Uri playbackIntent;
  final ArtworkReference artwork;
  final Duration? runtime;
  final Uri? previewVideoUri;
  final String? providerPackageName;
  final String? contentId;
  final List<String> canonicalGenres;
  final int weight;
  final String? releaseDate;

  ArrivalItem copyWithArtwork(ArtworkReference value) => ArrivalItem(
        id: id,
        providerName: providerName,
        channelTitle: channelTitle,
        title: title,
        description: description,
        playbackIntent: playbackIntent,
        artwork: value,
        runtime: runtime,
        previewVideoUri: previewVideoUri,
        providerPackageName: providerPackageName,
        contentId: contentId,
        canonicalGenres: canonicalGenres,
        weight: weight,
        releaseDate: releaseDate,
      );
}

/// YouTube's Android TV app, whose rows New draws as video rows.
const youTubePackage = 'com.google.android.youtube.tv';

@immutable
class ArrivalChannel {
  const ArrivalChannel({
    required this.id,
    required this.providerName,
    required this.title,
    required this.items,
  });

  final String id;
  final String providerName;
  final String title;
  final List<ArrivalItem> items;

  /// One of YouTube's rows: videos, drawn large with their titles under
  /// them and no hero.
  bool get isVideoRow =>
      items.isNotEmpty && items.first.providerPackageName == youTubePackage;
}

@immutable
class InstalledApp {
  const InstalledApp({
    required this.id,
    required this.label,
    required this.accentColor,
    this.packageName,
    this.updatedAt = 0,
  });

  final String id;

  /// The name the TV gives the app.
  final String label;

  /// The colour of the circle drawn when the app's own icon is missing.
  final int accentColor;
  final String? packageName;

  /// When the app was last installed or updated (Android's time), so its
  /// icon is drawn again after an update.
  final int updatedAt;
}

/// The apps on this TV that Simple TV can open: the ones the
/// viewer shows, in their order, and the rest, by name.
@immutable
class AppChoice {
  const AppChoice({required this.shown, required this.others});

  final List<InstalledApp> shown;
  final List<InstalledApp> others;
}

/// A card in Finished or moved on. It keeps the row as its app last listed
/// it (the episode, where it stopped, the app's link), so it can be played
/// from there and brought back to Continue Watching as it was. Entries
/// stored before the row was kept have only the name, the link and the art.
@immutable
class CompletedItem {
  const CompletedItem({
    required this.id,
    required this.providerName,
    required this.title,
    required this.playbackIntent,
    required this.artwork,
    required this.disposition,
    this.providerPackageName,
    this.byViewer = true,
    this.recordedAt,
    this.contentType = ProgramContentType.unknown,
    this.episodeTitle,
    this.seasonNumber,
    this.episodeNumber,
    this.position,
    this.duration,
    this.description,
    this.contentId,
    this.lastEngagementTime,
    this.listed,
    this.seenEpisodes = const [],
  });

  final String id;
  final String providerName;
  final String title;
  final Uri playbackIntent;
  final ArtworkReference artwork;
  final LocalDisposition disposition;
  final String? providerPackageName;

  /// The viewer moved it here (or removed it); otherwise Simple TV did,
  /// and the entry counts towards the bound on automatic entries.
  final bool byViewer;
  final DateTime? recordedAt;
  final ProgramContentType contentType;
  final String? episodeTitle;
  final int? seasonNumber;
  final int? episodeNumber;
  final Duration? position;
  final Duration? duration;
  final String? description;
  final String? contentId;
  final DateTime? lastEngagementTime;

  /// Whether its app still listed the row when last looked at: true when
  /// the card moved while the app listed it, false once the app has
  /// dropped it. Null for an entry stored before this was kept.
  final bool? listed;

  /// The episodes of the show its app listed when the card moved; another
  /// one showing up is something new, and brings the card back.
  final List<String> seenEpisodes;

  bool get isEpisodic =>
      contentType != ProgramContentType.movie &&
      (contentType == ProgramContentType.tvEpisode ||
          contentType == ProgramContentType.tvSeason ||
          contentType == ProgramContentType.tvSeries ||
          seasonNumber != null ||
          episodeNumber != null);

  /// Which title this is, for [sameTitle] in the data layer.
  ({String id, String? package, String title, bool episodic}) get identity =>
      (
        id: id,
        package: providerPackageName,
        title: title,
        episodic: isEpisodic,
      );

  String get episodeKey => episodeKeyOf(
        id: id,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        episodeTitle: episodeTitle,
      );

  /// The card it was in Continue Watching, for the move back.
  ContinueWatchingItem asContinueItem() => ContinueWatchingItem(
        id: id,
        providerName: providerName,
        providerPackageName: providerPackageName,
        title: title,
        episodeTitle: episodeTitle,
        playbackIntent: playbackIntent,
        artwork: artwork,
        position: position,
        duration: duration,
        lastEngagementTime: lastEngagementTime,
        description: description,
        contentId: contentId,
        contentType: contentType,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      );

  CompletedItem copyWithArtwork(ArtworkReference value) =>
      copyWith(artwork: value);

  CompletedItem copyWith({
    ArtworkReference? artwork,
    LocalDisposition? disposition,
    bool? byViewer,
    bool? listed,
    List<String>? seenEpisodes,
    Duration? position,
    Duration? duration,
  }) =>
      CompletedItem(
        id: id,
        providerName: providerName,
        title: title,
        playbackIntent: playbackIntent,
        artwork: artwork ?? this.artwork,
        disposition: disposition ?? this.disposition,
        providerPackageName: providerPackageName,
        byViewer: byViewer ?? this.byViewer,
        recordedAt: recordedAt,
        contentType: contentType,
        episodeTitle: episodeTitle,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        description: description,
        contentId: contentId,
        lastEngagementTime: lastEngagementTime,
        listed: listed ?? this.listed,
        seenEpisodes: seenEpisodes ?? this.seenEpisodes,
      );
}

@immutable
class DiagnosticProviderStatus {
  const DiagnosticProviderStatus({
    required this.readable,
    required this.count,
    this.error,
  });

  final bool readable;
  final int count;
  final String? error;
}

@immutable
class DiagnosticApp {
  const DiagnosticApp({
    required this.label,
    required this.packageName,
    required this.hasBanner,
    required this.hasIcon,
  });

  final String label;
  final String packageName;
  final bool hasBanner;
  final bool hasIcon;
}

@immutable
class DiagnosticContentCoverage {
  const DiagnosticContentCoverage({
    required this.label,
    required this.packageName,
    required this.installed,
    required this.watchNextCount,
    required this.watchlistCount,
    required this.previewChannelCount,
    required this.previewProgramCount,
    this.previewVideoCount = 0,
    this.missingArtworkCount = 0,
    this.artworkSchemes = const {},
  });

  final String label;
  final String packageName;
  final bool installed;
  final int watchNextCount;
  final int watchlistCount;
  final int previewChannelCount;
  final int previewProgramCount;
  final int previewVideoCount;
  final int missingArtworkCount;
  final Map<String, int> artworkSchemes;
}

@immutable
class DiagnosticsSnapshot {
  const DiagnosticsSnapshot({
    required this.manufacturer,
    required this.model,
    required this.sdk,
    required this.applicationId,
    required this.readTvListingsPermission,
    required this.watchNext,
    required this.previewChannels,
    required this.launchableApps,
    this.contentCoverage = const [],
    this.newArrivalsError,
  });

  final String manufacturer;
  final String model;
  final int sdk;
  final String applicationId;
  final bool readTvListingsPermission;
  final DiagnosticProviderStatus watchNext;
  final DiagnosticProviderStatus previewChannels;
  final List<DiagnosticApp> launchableApps;
  final List<DiagnosticContentCoverage> contentCoverage;

  /// Why the last load of New's provider channels failed, if it did. The
  /// shelves show an empty state in that case; this says what went wrong.
  final String? newArrivalsError;
}

@immutable
class BackgroundSelection {
  const BackgroundSelection({
    this.assetPath,
    this.artwork,
    this.filePath,
    required this.description,
  }) : assert(assetPath != null || artwork != null || filePath != null);

  final String? assetPath;
  final ArtworkReference? artwork;

  /// One of the viewer's own pictures, in Simple TV's folder on the TV.
  final String? filePath;
  final String description;
}

/// What the background shows: the pictures alone (the paintings
/// and the viewer's own, each in turn), or those and, every other session,
/// a picture from Continue Watching.
enum BackgroundSource { pictures, picturesAndContinueWatching }

@immutable
class LauncherSettings {
  const LauncherSettings({
    required this.motionPreviewsEnabled,
    required this.approvedServiceIds,
    this.sessionTurn = 0,
    this.backgroundSource = BackgroundSource.pictures,
    this.lastPicture,
  });

  final bool motionPreviewsEnabled;
  final List<String> approvedServiceIds;

  /// How many sessions the launcher has had: one for each start of its
  /// process and each time it opens fresh. Each session has its own
  /// background.
  final int sessionTurn;

  /// What the background shows: the pictures alone until the viewer
  /// chooses otherwise in Settings.
  final BackgroundSource backgroundSource;

  /// The picture the background showed last, by its key in the rotation:
  /// the next session shows the one after it, however often the launcher
  /// restarts.
  final String? lastPicture;
}
