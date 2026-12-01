/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/foundation.dart';

import '../../domain/models.dart';
import '../../ruh/ruh_availability.dart';
import '../../ruh/ruh_format.dart';
import '../../ruh/ruh_models.dart';
import '../home_controller.dart';

/// What New's hero is about: the card that has focus, by identity, so the
/// hero can follow the data as it refreshes.
@immutable
sealed class HeroSubject {
  const HeroSubject();
}

/// A provider program, from one of the preview channels.
class ArrivalSubject extends HeroSubject {
  const ArrivalSubject(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is ArrivalSubject && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A title on one of the linked account's lists.
class CatalogSubject extends HeroSubject {
  const CatalogSubject({required this.listId, required this.entryId});

  final String listId;
  final String entryId;

  @override
  bool operator ==(Object other) =>
      other is CatalogSubject &&
      other.listId == listId &&
      other.entryId == entryId;

  @override
  int get hashCode => Object.hash(listId, entryId);
}

/// One line of where to watch: a label ("Streaming on") and the services.
@immutable
class AvailabilitySegment {
  const AvailabilitySegment(this.label, this.services);

  final String label;
  final String services;
}

/// Everything the hero draws for one subject.
@immutable
class HeroContent {
  const HeroContent({
    required this.key,
    required this.eyebrow,
    required this.title,
    required this.artwork,
    this.largerArtworkComing = false,
    this.eyebrowDot = false,
    this.meta = const [],
    this.availability = const [],
    this.synopsis,
    this.hint,
    this.arrival,
  });

  /// Identifies the subject for the cross-fade between heroes.
  final String key;
  final String eyebrow;

  /// Marks the eyebrow with the Ruh dot.
  final bool eyebrowDot;
  final String title;
  final ArtworkReference artwork;

  /// A bigger copy of [artwork] is on its way: the hero lays the art out as
  /// it will lay out the bigger copy, rather than framing the small one for
  /// a moment.
  final bool largerArtworkComing;

  /// Year, runtime or seasons, genre: shown with dots between.
  final List<String> meta;
  final List<AvailabilitySegment> availability;
  final String? synopsis;

  /// The Select hint; null while a provider preview is counting down, when
  /// the stage says so itself.
  final String? hint;

  /// The provider program behind the hero, for its motion preview.
  final ArrivalItem? arrival;
}

/// The hero for [subject] from the controller's current data, or null when
/// the subject has gone (a refresh removed it).
HeroContent? resolveHeroContent(HeroSubject subject, HomeController home) =>
    switch (subject) {
      ArrivalSubject(:final id) => _arrivalContent(id, home),
      CatalogSubject(:final listId, :final entryId) =>
        _catalogContent(listId, entryId, home),
    };

HeroContent? _arrivalContent(String id, HomeController home) {
  for (final channel in home.arrivalChannels) {
    for (final item in channel.items) {
      if (item.id != id) continue;
      final art = home.heroArtwork(item.artwork);
      return HeroContent(
        key: 'arrival-${item.id}',
        eyebrow: item.providerName,
        title: item.title,
        artwork: art.artwork,
        largerArtworkComing: art.largerComing,
        meta: [
          if (item.runtime case final runtime?) formatRuntime(runtime),
          if (item.canonicalGenres case final genres when genres.isNotEmpty)
            genres.first,
          if (item.releaseDate case final release? when release.isNotEmpty)
            release,
        ],
        synopsis: item.description.isEmpty ? null : item.description,
        hint: 'Select to open in ${item.providerName}',
        arrival: item,
      );
    }
  }
  return null;
}

HeroContent? _catalogContent(
  String listId,
  String entryId,
  HomeController home,
) {
  for (final shelf in home.newCatalogShelves) {
    if (shelf.listId != listId) continue;
    // The trending rows are TMDB's week, not one of the account's lists.
    final trending = shelf.kind == CatalogShelfKind.trending;
    for (final title in shelf.items) {
      if (title.entryId != entryId) continue;
      return HeroContent(
        key: 'catalog-$listId-$entryId',
        eyebrow: trending ? shelf.title : '${shelf.title} · Ruh',
        eyebrowDot: !trending,
        title: title.title,
        artwork: title.artwork,
        meta: [
          if (title.year case final year?) year,
          if (title.runtime case final runtime?)
            formatRuntime(runtime)
          else if (title.seasonCount case final seasons? when seasons > 0)
            formatSeasons(seasons),
        ],
        availability: availabilitySegments(title.watch),
        synopsis: title.overview,
        hint: 'Select for Watch, Trailer, Rate and Lists',
      );
    }
  }
  return null;
}

/// Where to watch as the hero says it: "Streaming on HBO Max, Hulu" for
/// every service whose price includes the title (subscription, free or with
/// ads, each service once whatever its plan), then "Rent or buy on Prime
/// Video, Apple TV" ("Rent on" or "Buy on" when only one of them is
/// offered). Only the lines with an offer, at most three services each.
List<AvailabilitySegment> availabilitySegments(WatchAvailability? watch) {
  if (watch == null || !watch.hasOffers) return const [];
  String names(List<String> services) {
    final shown = services.take(3).join(', ');
    final more = services.length - 3;
    return more > 0 ? '$shown and $more more' : shown;
  }

  final streaming = streamingServices(watch);
  final stores = storeServices(watch);
  return [
    if (streaming.isNotEmpty)
      AvailabilitySegment('Streaming on', names(streaming)),
    if (stores.isNotEmpty)
      AvailabilitySegment(
        switch ((watch.rent.isNotEmpty, watch.buy.isNotEmpty)) {
          (true, true) => 'Rent or buy on',
          (true, false) => 'Rent on',
          _ => 'Buy on',
        },
        names(stores),
      ),
  ];
}
