/* Simple TV - GPL-3.0-or-later */

import '../domain/models.dart';
import 'ruh_models.dart';

/// Which Ruh title a Continue Watching or Finished card stands for:
/// one of the account's titles from the feed, or one of the week's trending
/// titles. The match is made on the TV, by name, so what someone watches
/// never leaves it. Names are compared once cleaned up (case, punctuation,
/// an app's "(4K UHD)" or "Season 2" aside), an episode or a season counts
/// as its show, and a name that two different titles share matches neither.
class RuhTitleMatcher {
  /// [titles] in order of preference: the account's own first, so a list
  /// title that is also trending is matched as the list's.
  RuhTitleMatcher(Iterable<RuhKnownTitle> titles) {
    for (final title in titles) {
      final key = ruhMatchKey(title.title);
      if (key.isEmpty) continue;
      (_byName['${title.kind.name}|$key'] ??= []).add(title);
    }
  }

  static final empty = RuhTitleMatcher(const []);

  final Map<String, List<RuhKnownTitle>> _byName = {};

  /// Cleaned names by name: the For You page asks again on every rebuild.
  final Map<String, String> _keys = {};

  RuhKnownTitle? match(String name, ProgramContentType type) {
    final key = _keys[name] ??= ruhMatchKey(name);
    if (key.isEmpty) return null;
    final kinds = switch (type) {
      ProgramContentType.movie => const [CatalogTitleKind.movie],
      ProgramContentType.tvSeries ||
      ProgramContentType.tvSeason ||
      ProgramContentType.tvEpisode =>
        const [CatalogTitleKind.show],
      ProgramContentType.unknown => const [
          CatalogTitleKind.movie,
          CatalogTitleKind.show,
        ],
      _ => const <CatalogTitleKind>[],
    };
    final candidates = [
      for (final kind in kinds) ...?_byName['${kind.name}|$key'],
    ];
    if (candidates.isEmpty) return null;
    // A movie and a show of the same name, or two years of it: no telling.
    if (candidates.map((title) => title.kind).toSet().length > 1) return null;
    final years = candidates.map((title) => title.year).whereType<String>();
    if (years.toSet().length > 1) return null;
    return candidates.first;
  }
}

/// The same title from the same app, in whatever row: the row itself, or
/// one with the same app, kind (movie or show) and name, compared the way
/// Ruh matching compares names ("(4K UHD)" or "Season 2" set aside), so an
/// app that publishes a show's next episode as a new row, or a movie again
/// under a new row, keeps one title.
bool sameTitle(
  ({String id, String? package, String title, bool episodic}) one,
  ({String id, String? package, String title, bool episodic}) other,
) {
  if (one.id == other.id) return true;
  if (one.package != other.package || one.episodic != other.episodic) {
    return false;
  }
  final name = ruhMatchKey(one.title);
  return name.isNotEmpty && name == ruhMatchKey(other.title);
}

/// A title's name as matching compares it.
String ruhMatchKey(String name) => name
    .toLowerCase()
    .replaceAll(_bracketed, ' ')
    .replaceAll(_seasonSuffix, ' ')
    .replaceAll('&', ' and ')
    .replaceAll(_apostrophes, '')
    .replaceAll(_separators, ' ')
    .trim();

final _bracketed = RegExp(r'[(\[][^)\]]*[)\]]');
final _seasonSuffix = RegExp(r'\s*[:\-–—]?\s*\b(season|series)\s+\d+\s*$');
final _apostrophes = RegExp("['’‘`]");
final _separators = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
