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

enum LocalDisposition { finished, caughtUp, gaveUp, hidden }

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

  bool get isEpisode =>
      contentType == ProgramContentType.tvEpisode ||
      seasonNumber != null ||
      episodeNumber != null;

  double? get progress {
    final total = duration?.inMilliseconds ?? 0;
    final current = position?.inMilliseconds ?? 0;
    if (total <= 0 || current < 0) return null;
    return (current / total).clamp(0, 1).toDouble();
  }

  ContinueWatchingItem copyWithArtwork(ArtworkReference value) =>
      ContinueWatchingItem(
        id: id,
        providerName: providerName,
        title: title,
        playbackIntent: playbackIntent,
        artwork: value,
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
      );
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
    this.suppressesContinueWatching = true,
    this.recordedAt,
    this.contentType = ProgramContentType.unknown,
  });

  final String id;
  final String providerName;
  final String title;
  final Uri playbackIntent;
  final ArtworkReference artwork;
  final LocalDisposition disposition;
  final String? providerPackageName;
  final bool suppressesContinueWatching;
  final DateTime? recordedAt;
  final ProgramContentType contentType;

  CompletedItem copyWithArtwork(ArtworkReference value) => CompletedItem(
        id: id,
        providerName: providerName,
        title: title,
        playbackIntent: playbackIntent,
        artwork: value,
        disposition: disposition,
        providerPackageName: providerPackageName,
        suppressesContinueWatching: suppressesContinueWatching,
        recordedAt: recordedAt,
        contentType: contentType,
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
