/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/foundation.dart';

import '../domain/models.dart';

/// Catalog types for the shelves a Ruh account sends to this television.
///
/// Everything here is parsed from the feed JSON. Every optional field is
/// tolerated as missing or null and unknown fields are ignored, so a newer
/// server never breaks an older television.

/// A YouTube video id: eleven characters of the URL-safe alphabet. The Trailer
/// button is hidden for anything else, which also rejects keys that belong to
/// other video sites.
final RegExp youtubeVideoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

enum CatalogTitleKind { movie, show, unknown }

/// One season of a show: each episode's number with the day it comes out
/// (null when not known yet), from the tv-episodes function.
@immutable
class RuhSeason {
  const RuhSeason({
    required this.season,
    required this.airDates,
    this.nextSeasonStart,
  });

  final int season;
  final Map<int, DateTime?> airDates;

  /// The day the following season's first episode comes out, when Ruh knows
  /// that season and its day.
  final DateTime? nextSeasonStart;

  static final _day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static DateTime? _date(Object? day) {
    final match = day is String ? _day.firstMatch(day) : null;
    return match == null
        ? null
        : DateTime(
            int.parse(match.group(1)!),
            int.parse(match.group(2)!),
            int.parse(match.group(3)!),
          );
  }

  static RuhSeason? fromJson(Map<String, Object?> json) {
    final season = json['season'];
    final episodes = json['episodes'];
    if (season is! int || season < 1 || episodes is! List) return null;
    final airDates = <int, DateTime?>{};
    for (final episode in episodes.take(500)) {
      if (episode is! Map) continue;
      final number = episode['number'];
      if (number is! int || number < 1) continue;
      airDates[number] = _date(episode['air_date']);
    }
    final next = json['next_season'];
    return RuhSeason(
      season: season,
      airDates: airDates,
      nextSeasonStart: next is Map && next['number'] == season + 1
          ? _date(next['air_date'])
          : null,
    );
  }
}

/// A shelf's kind: the account's Up next list, another of its lists, or the
/// week's trending titles, which the server sends every TV after the lists
/// and the TV splits by what its own apps can play (ruh_trending.dart).
enum CatalogShelfKind { upNext, user, trending }

/// The pictures a catalog title can have, each fetched on its own: the
/// textless wide picture (or the poster) the hero and the card show, the
/// English art with the title in it that the card prefers, and the title's
/// logo, written on the textless picture when there is no title art.
enum CatalogPicture { hero, card, logo }

/// How the Trailer button opens a title's trailer. Both go to the YouTube
/// app; both are built on the television from validated input only.
sealed class TrailerLaunch {
  const TrailerLaunch();
}

/// The video the feed named, by its validated id.
class TrailerById extends TrailerLaunch {
  const TrailerById(this.videoId);

  final String videoId;
}

/// A search for "<title> trailer", for a title whose feed entry carries no
/// usable YouTube id (none at all, or a key from another video site).
class TrailerBySearch extends TrailerLaunch {
  const TrailerBySearch(this.title);

  final String title;
}

@immutable
class WatchOffer {
  const WatchOffer({required this.providerName, this.providerId});

  final String providerName;
  final int? providerId;

  static WatchOffer? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = _text(json['provider_name']);
    if (name == null) return null;
    return WatchOffer(
      providerName: name,
      providerId: _integer(json['provider_id']),
    );
  }

  Map<String, Object?> toJson() => {
        'provider_id': providerId,
        'provider_name': providerName,
      };
}

/// Where a title can be watched, grouped the way the panel shows it.
@immutable
class WatchAvailability {
  const WatchAvailability({
    this.stream = const [],
    this.free = const [],
    this.ads = const [],
    this.rent = const [],
    this.buy = const [],
    this.checkedAt,
  });

  /// Subscription services (the feed calls this group `flatrate`).
  final List<WatchOffer> stream;
  final List<WatchOffer> free;
  final List<WatchOffer> ads;
  final List<WatchOffer> rent;
  final List<WatchOffer> buy;
  final DateTime? checkedAt;

  bool get hasOffers =>
      stream.isNotEmpty ||
      free.isNotEmpty ||
      ads.isNotEmpty ||
      rent.isNotEmpty ||
      buy.isNotEmpty;

  static WatchAvailability? fromJson(Object? json) {
    if (json is! Map) return null;
    return WatchAvailability(
      stream: _offers(json['flatrate']),
      free: _offers(json['free']),
      ads: _offers(json['ads']),
      rent: _offers(json['rent']),
      buy: _offers(json['buy']),
      checkedAt: _dateTime(json['checked_at']),
    );
  }

  Map<String, Object?> toJson() => {
        'flatrate': [for (final offer in stream) offer.toJson()],
        'free': [for (final offer in free) offer.toJson()],
        'ads': [for (final offer in ads) offer.toJson()],
        'rent': [for (final offer in rent) offer.toJson()],
        'buy': [for (final offer in buy) offer.toJson()],
        'checked_at': checkedAt?.toUtc().toIso8601String(),
      };

  static List<WatchOffer> _offers(Object? json) => json is List
      ? json
          .map(WatchOffer.fromJson)
          .whereType<WatchOffer>()
          .toList(growable: false)
      : const [];
}

@immutable
class CatalogTitle {
  const CatalogTitle({
    required this.entryId,
    required this.title,
    this.kind = CatalogTitleKind.unknown,
    this.year,
    this.overview,
    this.runtime,
    this.seasonCount,
    this.posterUrl,
    this.backdropUrl,
    this.titleArtUrl,
    this.logoUrl,
    this.trailerYoutubeId,
    this.watch,
    this.artwork = const ArtworkReference(),
    this.cardArtwork,
    this.logoArtwork,
  });

  final String entryId;
  final String title;
  final CatalogTitleKind kind;
  final String? year;
  final String? overview;
  final Duration? runtime;
  final int? seasonCount;
  final Uri? posterUrl;
  final Uri? backdropUrl;

  /// TMDB's English wide art, with the title in the picture.
  final Uri? titleArtUrl;

  /// TMDB's English title logo, on transparency.
  final Uri? logoUrl;
  final String? trailerYoutubeId;
  final WatchAvailability? watch;

  /// The backdrop (or, failing that, the poster) as the shelf artwork: the
  /// shelves are landscape and the hero is a billboard, so the wide picture
  /// leads and the poster only stands in when a title has no backdrop. Bytes
  /// are filled in by the same hardened artwork pipeline that serves provider
  /// rows.
  final ArtworkReference artwork;

  /// The card's own picture: the title art, when the feed has it.
  final ArtworkReference? cardArtwork;

  /// The logo, when the feed has one and no title art.
  final ArtworkReference? logoArtwork;

  /// [which] of this title's pictures, when it has that one.
  ArtworkReference? picture(CatalogPicture which) => switch (which) {
        CatalogPicture.hero => artwork,
        CatalogPicture.card => cardArtwork,
        CatalogPicture.logo => logoArtwork,
      };

  bool get hasValidTrailer {
    final id = trailerYoutubeId;
    return id != null && youtubeVideoIdPattern.hasMatch(id);
  }

  /// The id when it is a YouTube id, else a search for the title's trailer.
  TrailerLaunch get trailerLaunch {
    final id = trailerYoutubeId;
    if (id != null && youtubeVideoIdPattern.hasMatch(id)) {
      return TrailerById(id);
    }
    return TrailerBySearch(title);
  }

  CatalogTitle copyWithArtwork(ArtworkReference value) =>
      copyWithPicture(CatalogPicture.hero, value);

  /// This title with [which] of its pictures replaced, once fetched.
  CatalogTitle copyWithPicture(CatalogPicture which, ArtworkReference value) =>
      CatalogTitle(
        entryId: entryId,
        title: title,
        kind: kind,
        year: year,
        overview: overview,
        runtime: runtime,
        seasonCount: seasonCount,
        posterUrl: posterUrl,
        backdropUrl: backdropUrl,
        titleArtUrl: titleArtUrl,
        logoUrl: logoUrl,
        trailerYoutubeId: trailerYoutubeId,
        watch: watch,
        artwork: which == CatalogPicture.hero ? value : artwork,
        cardArtwork: which == CatalogPicture.card ? value : cardArtwork,
        logoArtwork: which == CatalogPicture.logo ? value : logoArtwork,
      );

  /// Null when the item has no usable id or title; such an item is skipped
  /// rather than failing the whole shelf.
  static CatalogTitle? fromJson(Object? json) {
    if (json is! Map) return null;
    final entryId = _text(json['entry_id']);
    final title = _text(json['title']);
    if (entryId == null || title == null) return null;
    final poster = _httpsUri(json['poster_url']);
    final backdrop = _httpsUri(json['backdrop_url']);
    final titleArt = _httpsUri(json['title_art_url']);
    final logo = _httpsUri(json['logo_url']);
    final runtimeMinutes = _integer(json['runtime_minutes']);
    return CatalogTitle(
      entryId: entryId,
      title: title,
      kind: switch (_text(json['kind'])) {
        'movie' => CatalogTitleKind.movie,
        'show' => CatalogTitleKind.show,
        _ => CatalogTitleKind.unknown,
      },
      year: _yearText(json['year']),
      overview: _text(json['overview']),
      runtime: runtimeMinutes != null && runtimeMinutes > 0
          ? Duration(minutes: runtimeMinutes)
          : null,
      seasonCount: _integer(json['season_count']),
      posterUrl: poster,
      backdropUrl: backdrop,
      titleArtUrl: titleArt,
      logoUrl: logo,
      trailerYoutubeId: _text(json['trailer_youtube_id']),
      watch: WatchAvailability.fromJson(json['watch']),
      // Picked here from the URLs, so a feed restored from disk (which keeps
      // them all, see toJson) picks the same way.
      artwork: ArtworkReference(
        primaryUri: backdrop ?? poster,
        thumbnailUri: backdrop == null ? null : poster,
      ),
      cardArtwork:
          titleArt == null ? null : ArtworkReference(primaryUri: titleArt),
      // A card with title art never shows the logo, so it is not fetched.
      logoArtwork: logo == null || titleArt != null
          ? null
          : ArtworkReference(primaryUri: logo),
    );
  }

  Map<String, Object?> toJson() => {
        'entry_id': entryId,
        'kind': switch (kind) {
          CatalogTitleKind.movie => 'movie',
          CatalogTitleKind.show => 'show',
          CatalogTitleKind.unknown => null,
        },
        'title': title,
        'year': year,
        'overview': overview,
        'runtime_minutes': runtime?.inMinutes,
        'season_count': seasonCount,
        'poster_url': posterUrl?.toString(),
        'backdrop_url': backdropUrl?.toString(),
        'title_art_url': titleArtUrl?.toString(),
        'logo_url': logoUrl?.toString(),
        'trailer_youtube_id': trailerYoutubeId,
        'watch': watch?.toJson(),
      };
}

@immutable
class CatalogShelf {
  const CatalogShelf({
    required this.listId,
    required this.title,
    required this.items,
    this.kind = CatalogShelfKind.user,
  });

  final String listId;
  final String title;
  final CatalogShelfKind kind;
  final List<CatalogTitle> items;

  CatalogShelf copyWithItems(List<CatalogTitle> value) => CatalogShelf(
        listId: listId,
        title: title,
        kind: kind,
        items: value,
      );

  static CatalogShelf? fromJson(Object? json) {
    if (json is! Map) return null;
    final listId = _text(json['list_id']);
    if (listId == null) return null;
    final seen = <String>{};
    final items = <CatalogTitle>[];
    if (json['items'] case final List rawItems) {
      for (final raw in rawItems) {
        final item = CatalogTitle.fromJson(raw);
        // A list can only hold an entry once; a repeated id would also give
        // two cards the same focus key.
        if (item != null && seen.add(item.entryId)) items.add(item);
      }
    }
    return CatalogShelf(
      listId: listId,
      title: _text(json['title']) ?? 'Untitled list',
      kind: switch (_text(json['kind'])) {
        'up_next' => CatalogShelfKind.upNext,
        'trending' => CatalogShelfKind.trending,
        _ => CatalogShelfKind.user,
      },
      items: List.unmodifiable(items),
    );
  }

  Map<String, Object?> toJson() => {
        'list_id': listId,
        'title': title,
        'kind': switch (kind) {
          CatalogShelfKind.upNext => 'up_next',
          CatalogShelfKind.trending => 'trending',
          CatalogShelfKind.user => 'user',
        },
        'items': [for (final item in items) item.toJson()],
      };
}

/// A movie or show in one of the account's lists, from the feed's `titles`
/// (any list the account owns or edits, not only the ones on the TV): what
/// the TV matches its Continue Watching and Finished cards against, by name,
/// on the TV.
@immutable
class RuhKnownTitle {
  const RuhKnownTitle({
    required this.entryId,
    required this.kind,
    required this.title,
    this.year,
  });

  final String entryId;
  final CatalogTitleKind kind;
  final String title;
  final String? year;

  static RuhKnownTitle? fromJson(Object? json) {
    if (json is! Map) return null;
    final entryId = _text(json['entry_id']);
    final title = _text(json['title']);
    final kind = switch (json['kind']) {
      'movie' => CatalogTitleKind.movie,
      'show' => CatalogTitleKind.show,
      _ => null,
    };
    if (entryId == null || title == null || kind == null) return null;
    return RuhKnownTitle(
      entryId: entryId,
      kind: kind,
      title: title,
      year: _yearText(json['year']),
    );
  }

  Map<String, Object?> toJson() => {
        'entry_id': entryId,
        'kind': kind == CatalogTitleKind.movie ? 'movie' : 'show',
        'title': title,
        'year': year,
      };
}

@immutable
class CatalogFeed {
  const CatalogFeed({
    required this.version,
    required this.shelves,
    this.refreshAfter = defaultRefreshAfter,
    this.titles = const [],
  });

  static const defaultRefreshAfter = Duration(minutes: 5);
  static const minimumRefreshAfter = Duration(seconds: 30);

  final String version;
  final Duration refreshAfter;
  final List<CatalogShelf> shelves;

  /// Every movie and show in the account's lists.
  final List<RuhKnownTitle> titles;

  int get itemCount =>
      shelves.fold(0, (count, shelf) => count + shelf.items.length);

  /// Parses a full feed object. Returns null when the object has no shelf
  /// list at all, which is how the callers tell a feed from a status answer.
  static CatalogFeed? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawShelves = json['shelves'];
    if (rawShelves is! List) return null;
    final refreshSeconds = _integer(json['refresh_after_seconds']);
    final refreshAfter = refreshSeconds == null || refreshSeconds <= 0
        ? defaultRefreshAfter
        : Duration(seconds: refreshSeconds);
    // A list id names a row and its focus nodes, so a repeated one keeps
    // only its first shelf, as a repeated entry keeps its first card.
    final seen = <String>{};
    final shelves = <CatalogShelf>[];
    for (final raw in rawShelves) {
      final shelf = CatalogShelf.fromJson(raw);
      if (shelf != null && seen.add(shelf.listId)) shelves.add(shelf);
    }
    final rawTitles = json['titles'];
    return CatalogFeed(
      version: _text(json['version']) ?? '',
      refreshAfter: refreshAfter < minimumRefreshAfter
          ? minimumRefreshAfter
          : refreshAfter,
      shelves: List.unmodifiable(shelves),
      titles: List.unmodifiable([
        if (rawTitles is List)
          for (final raw in rawTitles)
            if (RuhKnownTitle.fromJson(raw) case final title?) title,
      ]),
    );
  }

  Map<String, Object?> toJson() => {
        'version': version,
        'refresh_after_seconds': refreshAfter.inSeconds,
        'shelves': [for (final shelf in shelves) shelf.toJson()],
        'titles': [for (final title in titles) title.toJson()],
      };
}

/// One of the account's lists, as the panel's Lists view offers it: the
/// account owns it or edits it, and it can hold the title's kind.
@immutable
class RuhListChoice {
  const RuhListChoice({
    required this.listId,
    required this.title,
    required this.isUpNext,
    required this.view,
    required this.items,
    required this.hasTitle,
  });

  final String listId;
  final String title;
  final bool isUpNext;

  /// The list's current view: 'ranked', 'traditional' or 's_tier'.
  final String view;
  final int items;
  final bool hasTitle;

  /// The same list after the title was added or taken off.
  RuhListChoice holding(bool value) => RuhListChoice(
        listId: listId,
        title: title,
        isUpNext: isUpNext,
        view: view,
        items: value == hasTitle ? items : items + (value ? 1 : -1),
        hasTitle: value,
      );

  static RuhListChoice? fromJson(Object? json) {
    if (json is! Map) return null;
    final listId = _text(json['list_id']);
    final title = _text(json['title']);
    if (listId == null || title == null) return null;
    return RuhListChoice(
      listId: listId,
      title: title,
      isUpNext: json['kind'] == 'up_next',
      view: _text(json['view']) ?? 'traditional',
      items: _integer(json['items']) ?? 0,
      hasTitle: json['has_title'] == true,
    );
  }
}

/// What the panel shows under Rate and Lists for one title: the account's
/// score (1 to 10, or none) and its lists, the ones holding the title first.
@immutable
class RuhTitleState {
  const RuhTitleState({
    required this.entryId,
    required this.score,
    required this.lists,
  });

  final String entryId;
  final int? score;
  final List<RuhListChoice> lists;

  int get listsHolding => lists.where((list) => list.hasTitle).length;

  /// The state once the account rated the title. A first score finishes
  /// the title, so Ruh takes it off Up next, as the app does; a changed
  /// score leaves Up next as it was.
  RuhTitleState rated(int value) => RuhTitleState(
        entryId: entryId,
        score: value,
        lists: [
          for (final list in lists)
            score == null && list.isUpNext ? list.holding(false) : list,
        ],
      );

  RuhTitleState withList(String listId, bool holds) => RuhTitleState(
        entryId: entryId,
        score: score,
        lists: [
          for (final list in lists)
            list.listId == listId ? list.holding(holds) : list,
        ],
      );

  static RuhTitleState? fromJson(Map<String, Object?> json) {
    final entryId = _text(json['entry_id']);
    if (entryId == null) return null;
    final score = _integer(json['score']);
    final lists = json['lists'];
    // A list named twice is shown once: each row is keyed by its id.
    final seen = <String>{};
    return RuhTitleState(
      entryId: entryId,
      score: score != null && score >= 1 && score <= 10 ? score : null,
      lists: [
        if (lists is List)
          for (final list in lists)
            if (RuhListChoice.fromJson(list) case final choice?
                when seen.add(choice.listId))
              choice,
      ],
    );
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _integer(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

DateTime? _dateTime(Object? value) =>
    value is String ? DateTime.tryParse(value.trim()) : null;

/// The feed sends the year as text, but a number is read the same way.
String? _yearText(Object? value) {
  if (value is int) return value.toString();
  if (value is num && value.isFinite) return value.toInt().toString();
  return _text(value);
}

/// Only https image addresses are kept; the artwork reader refuses anything
/// else anyway, and dropping them here keeps a card from waiting on it.
Uri? _httpsUri(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}
