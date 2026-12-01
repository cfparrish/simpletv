/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';
import 'provider_rows.dart';
import 'service_catalog.dart';

/// New's provider rows: a New seasons for you row from Watch Next
/// and every non-empty preview channel of the home screen's video apps,
/// merged, de-duplicated and ordered as the home screen orders the
/// apps: the viewer's choice when [packagesInOrder] is given, else
/// the service list.
class AndroidNewArrivalsRepository implements NewArrivalsRepository {
  AndroidNewArrivalsRepository(
    this.bridge,
    this.catalog, {
    this.packagesInOrder,
  });

  static const _spotifyPackage = 'com.spotify.tv.android';
  static const _youtubePackage = youTubePackage;
  static const _newSeasonLimit = 20;

  final AndroidPlatformBridge bridge;
  final ServiceCatalog catalog;

  /// The home screen's apps by package, in order, read at every load.
  final List<String> Function()? packagesInOrder;

  List<String> _packages() =>
      packagesInOrder?.call() ?? catalog.configuredPackages;

  /// Why the last load returned fewer rows than the TV holds, for
  /// Diagnostics. New shows its empty state either way; this says whether
  /// the providers published nothing or the read itself failed.
  String? lastError;

  @override
  Future<List<ArrivalChannel>> loadChannels() async {
    lastError = null;
    final packages = _packages();
    int orderOf(String packageName) {
      final index = packages.indexOf(packageName);
      return index < 0 ? packages.length : index;
    }

    final results = await Future.wait([
      _loadWatchNext(packages),
      _loadDynamicChannels(packages),
    ]);
    try {
      final allowedPackages = packages.toSet()..remove(_spotifyPackage);
      final channels = <ArrivalChannel>[
        if (_newSeasons(results[0], allowedPackages) case final seasons?)
          seasons,
      ];
      final merged = <String, _MergedArrivalChannel>{};
      for (final row in results[1]) {
        final packageName = row['packageName'] as String?;
        if (packageName == null || !allowedPackages.contains(packageName)) {
          continue;
        }
        final providerName = textOr(row['providerName'], packageName);
        final channelTitle = textOr(row['title'], providerName);
        // Android's public Watchlist/My List preview channels have not mapped
        // to the viewer's real in-app lists on the TVs tested. Do not present
        // those promotional rows as a personal watchlist.
        if (_isWatchlistChannelTitle(channelTitle)) continue;
        // YouTube's Trending shelf has little to do with what the viewer
        // watches, so it is left out.
        if (packageName == _youtubePackage &&
            _isTrendingChannelTitle(channelTitle)) {
          continue;
        }
        // A channel's browsable bit belongs to Google's own home-screen
        // preference. It does not make the provider-owned programs invalid
        // for this launcher, and some TVs report valid dynamic channels as
        // non-browsable here.
        final key = '$packageName:${normalizedLabel(channelTitle)}';
        final channel = merged.putIfAbsent(
          key,
          () => _MergedArrivalChannel(
            id: 'dynamic:$key',
            providerName: providerName,
            title: channelTitle,
          ),
        );
        for (final program in AndroidPlatformBridge.maps(row['programs'])) {
          final item = _arrivalFromPreviewProgram(
            program,
            packageName: packageName,
            providerName: providerName,
            channelTitle: channelTitle,
          );
          if (item != null) channel.add(item, program);
        }
      }
      final candidateChannels = merged.values
          .where((channel) => channel.items.isNotEmpty)
          .map((channel) => channel.build())
          .toList(growable: false)
        ..sort(
          (left, right) {
            final providerOrder =
                orderOf(left.items.first.providerPackageName ?? '').compareTo(
              orderOf(right.items.first.providerPackageName ?? ''),
            );
            if (providerOrder != 0) return providerOrder;
            return _dynamicChannelRank(left.title).compareTo(
              _dynamicChannelRank(right.title),
            );
          },
        );
      final preferredTrendOrTop = <String, ArrivalChannel>{};
      for (final channel in candidateChannels) {
        if (!_isTrendingChannelTitle(channel.title) &&
            !_isTopTenChannelTitle(channel.title)) {
          continue;
        }
        final packageName = channel.items.first.providerPackageName ?? '';
        final current = preferredTrendOrTop[packageName];
        if (current == null ||
            (_isTrendingChannelTitle(channel.title) &&
                !_isTrendingChannelTitle(current.title))) {
          preferredTrendOrTop[packageName] = channel;
        }
      }
      final providerChannels = candidateChannels.where((channel) {
        if (!_isTrendingChannelTitle(channel.title) &&
            !_isTopTenChannelTitle(channel.title)) {
          return true;
        }
        final packageName = channel.items.first.providerPackageName ?? '';
        return identical(preferredTrendOrTop[packageName], channel);
      }).toList(growable: false);
      // Some providers (notably Apple TV) publish multiple
      // channel records for the same shelf. Title merging above handles
      // repeated names; the content fingerprint catches the same shelf under
      // different names without suppressing genuinely different rows.
      final seenProviderRows = <String>{};
      for (final channel in providerChannels) {
        final packageName = channel.items.first.providerPackageName ?? '';
        final fingerprint = _channelContentFingerprint(channel);
        if (!seenProviderRows.add('$packageName:$fingerprint')) continue;
        channels.add(channel);
      }
      return _youTubeRecommendationsFirst(channels);
    } on Object catch (error) {
      lastError = _describeError(error);
      return const [];
    }
  }

  /// YouTube's recommendations come first among the provider rows, right
  /// after the account's own lists: the row the viewer reaches for most.
  /// Every other row keeps its place.
  static List<ArrivalChannel> _youTubeRecommendationsFirst(
    List<ArrivalChannel> channels,
  ) {
    final index = channels.indexWhere(
      (channel) =>
          channel.items.first.providerPackageName == _youtubePackage &&
          normalizedLabel(channel.title).contains('recommended'),
    );
    if (index <= 0) return channels;
    return [
      channels[index],
      ...channels.take(index),
      ...channels.skip(index + 1),
    ];
  }

  Future<List<Map<String, Object?>>> _loadWatchNext(
    List<String> packages,
  ) async {
    try {
      return await bridge.getWatchNextPrograms(packages);
    } on PlatformException catch (error) {
      lastError = _describeError(error);
      return const [];
    }
  }

  Future<List<Map<String, Object?>>> _loadDynamicChannels(
    List<String> packages,
  ) async {
    try {
      return await bridge.getPreviewChannels(packages);
    } on PlatformException catch (error) {
      lastError = _describeError(error);
      return const [];
    }
  }

  static String _describeError(Object error) {
    final text = error is PlatformException
        ? '${error.code} ${error.message ?? ''}'.trim()
        : '${error.runtimeType}: $error';
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }

  ArrivalChannel? _newSeasons(
    List<Map<String, Object?>> watchNextRows,
    Set<String> allowedPackages,
  ) {
    final seasons = <String, _DatedArrivalItem>{};
    var providerOrder = 0;
    for (final row in watchNextRows) {
      final packageName = row['packageName'] as String?;
      if (packageName == null ||
          !allowedPackages.contains(packageName) ||
          watchNextKindOf(row['watchNextType']) != WatchNextKind.newEpisode ||
          !startsNewSeason(row)) {
        continue;
      }
      final intent = rowUri(row['intentUri']);
      final title = nullableText(row['title']);
      if (intent == null || title == null) continue;
      final providerName = textOr(row['providerName'], packageName);
      final contentId = nullableText(row['contentId']);
      final providerId = nullableText(row['internalProviderId']);
      final identity = contentId ?? providerId ?? row['id'].toString();
      final stableId = '$packageName:$identity';
      final candidate = _DatedArrivalItem(
        item: ArrivalItem(
          id: 'new-season:$stableId',
          providerName: providerName,
          providerPackageName: packageName,
          channelTitle: 'New seasons for you',
          title: title,
          description: textOr(
            row['description'],
            'A new season is ready on $providerName.',
          ),
          playbackIntent: intent,
          artwork: artworkReferenceOf(row),
          runtime: rowDuration(row['durationMillis']),
          previewVideoUri: rowUri(row['previewVideoUri']),
          contentId: contentId,
          canonicalGenres: rowGenres(row['canonicalGenres']),
        ),
        // Android defines this value as the release time for NEW rows.
        savedAt: rowDateTime(row['lastEngagementTimeMillis']),
        providerOrder: providerOrder++,
      );
      final current = seasons[stableId];
      if (current == null || candidate.isNewerThan(current)) {
        seasons[stableId] = candidate;
      }
    }
    if (seasons.isEmpty) return null;
    final ordered = seasons.values.toList(growable: false)
      ..sort((left, right) {
        final leftDate = left.savedAt;
        final rightDate = right.savedAt;
        if (leftDate != null && rightDate != null) {
          return rightDate.compareTo(leftDate);
        }
        if (leftDate != null) return -1;
        if (rightDate != null) return 1;
        return left.providerOrder.compareTo(right.providerOrder);
      });
    return ArrivalChannel(
      id: 'new-seasons',
      providerName: '',
      title: 'New seasons for you',
      items: ordered
          .take(_newSeasonLimit)
          .map((entry) => entry.item)
          .toList(growable: false),
    );
  }
}

class _DatedArrivalItem {
  const _DatedArrivalItem({
    required this.item,
    required this.savedAt,
    required this.providerOrder,
  });

  final ArrivalItem item;
  final DateTime? savedAt;
  final int providerOrder;

  bool isNewerThan(_DatedArrivalItem other) {
    if (savedAt == null) return false;
    if (other.savedAt == null) return true;
    return savedAt!.isAfter(other.savedAt!);
  }
}

class _MergedArrivalChannel {
  _MergedArrivalChannel({
    required this.id,
    required this.providerName,
    required this.title,
  });

  final String id;
  final String providerName;
  final String title;
  final Map<String, ArrivalItem> _items = {};

  Iterable<ArrivalItem> get items => _items.values;

  void add(ArrivalItem item, Map<String, Object?> raw) {
    final providerId = nullableText(raw['internalProviderId']);
    final identity =
        item.contentId ?? providerId ?? item.playbackIntent.toString();
    final current = _items[identity];
    if (current == null || item.weight > current.weight) {
      _items[identity] = item;
    }
  }

  ArrivalChannel build() {
    final ordered = _items.values.toList(growable: false)
      ..sort((left, right) => right.weight.compareTo(left.weight));
    return ArrivalChannel(
      id: id,
      providerName: providerName,
      title: title,
      items: ordered.take(20).toList(growable: false),
    );
  }
}

ArrivalItem? _arrivalFromPreviewProgram(
  Map<String, Object?> program, {
  required String packageName,
  required String providerName,
  required String channelTitle,
}) {
  final intent = rowUri(program['intentUri']);
  final title = program['title'] as String?;
  if (intent == null || title == null) return null;
  return ArrivalItem(
    id: '$packageName:${program['id']}',
    providerName: providerName,
    providerPackageName: packageName,
    channelTitle: channelTitle,
    title: title,
    // Empty when the app gives none: the hero then shows no synopsis.
    description: nullableText(program['description']) ?? '',
    playbackIntent: intent,
    artwork: artworkReferenceOf(program),
    runtime: rowDuration(program['durationMillis']),
    previewVideoUri: rowUri(program['previewVideoUri']),
    contentId: nullableText(program['contentId']),
    canonicalGenres: rowGenres(program['canonicalGenres']),
    weight: AndroidPlatformBridge.integer(program['weight']) ?? 0,
    releaseDate: nullableText(program['releaseDate']),
  );
}

const _watchlistChannelPhrases = [
  'watchlist',
  'my list',
  'my stuff',
  'saved',
  'saved for later',
];

bool _isWatchlistChannelTitle(String title) {
  final normalized = normalizedLabel(title);
  return _watchlistChannelPhrases.any(
    (phrase) =>
        RegExp('(^| )${RegExp.escape(phrase)}( |\$)').hasMatch(normalized),
  );
}

bool _isTrendingChannelTitle(String title) =>
    normalizedLabel(title).contains(RegExp(r'(^| )trending( |$)'));

bool _isTopTenChannelTitle(String title) => RegExp(
      r'(^| )top (10|ten)( |$)',
    ).hasMatch(normalizedLabel(title));

String _channelContentFingerprint(ArrivalChannel channel) {
  final identities = channel.items
      .map(
        (item) =>
            item.contentId ??
            '${normalizedLabel(item.title)}|${item.playbackIntent}',
      )
      .toSet()
      .toList(growable: false)
    ..sort();
  return identities.join('\u001f');
}

int _dynamicChannelRank(String title) {
  final normalized = normalizedLabel(title);
  if (normalized.contains('recommended') ||
      normalized.contains('for you') ||
      normalized.contains('because you watched') ||
      normalized.contains('based on your watching')) {
    return 0;
  }
  if (_isTrendingChannelTitle(title)) return 1;
  if (_isTopTenChannelTitle(title)) return 2;
  if (normalized.contains(RegExp(r'(^| )live( |$)'))) return 3;
  return 4;
}
