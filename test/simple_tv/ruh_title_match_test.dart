// WHAT: matching a Continue Watching or Finished card to a Ruh title by name
// (RuhTitleMatcher): names compare once cleaned up (case, punctuation,
// "&", an app's "(4K UHD)" or "[Dubbed]", a trailing "Season 2"), an episode
// or season matches its show and a movie only a movie, an unknown type
// matches either kind when only one has the name, the account's own title
// wins over the same title from trending, and a name two different titles
// share (two years, or a movie and a show) matches nothing; clips, events
// and channels never match.
// WHY: a wrong match would put Rate and Lists for one title on another's
// card; the TV makes the match itself, so what someone watches never
// leaves it.
// USED BY: lib/simple_tv/ruh/ruh_title_match.dart,
// lib/simple_tv/presentation/home_controller.dart (ruhTitleFor).

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_title_match.dart';
import 'package:flutter_test/flutter_test.dart';

RuhKnownTitle show(String id, String title, [String? year]) => RuhKnownTitle(
    entryId: id, kind: CatalogTitleKind.show, title: title, year: year);
RuhKnownTitle movie(String id, String title, [String? year]) => RuhKnownTitle(
    entryId: id, kind: CatalogTitleKind.movie, title: title, year: year);

void main() {
  test('names compare once cleaned up', () {
    expect(ruhMatchKey('Fleabag (4K UHD)'), 'fleabag');
    expect(ruhMatchKey('Fleabag - Season 2'), 'fleabag');
    expect(ruhMatchKey('Fleabag: Season 2'), 'fleabag');
    expect(ruhMatchKey("Grey’s Anatomy [Dubbed]"), 'greys anatomy');
    expect(ruhMatchKey('Law & Order: SVU'), 'law and order svu');
    expect(ruhMatchKey('  Amélie  '), 'amélie');
    expect(ruhMatchKey('(4K)'), '');
  });

  test('an episode or season matches its show, a movie only a movie', () {
    final matcher = RuhTitleMatcher([
      show('s-fleabag', 'Fleabag', '2016'),
      movie('m-dune', 'Dune', '2021'),
    ]);
    expect(
      matcher.match('Fleabag (4K UHD)', ProgramContentType.tvEpisode)?.entryId,
      's-fleabag',
    );
    expect(matcher.match('fleabag', ProgramContentType.tvSeason)?.entryId,
        's-fleabag');
    expect(matcher.match('Fleabag', ProgramContentType.movie), isNull);
    expect(matcher.match('Dune', ProgramContentType.movie)?.entryId, 'm-dune');
    expect(matcher.match('Dune', ProgramContentType.tvSeries), isNull);
    expect(
        matcher.match('Dune', ProgramContentType.unknown)?.entryId, 'm-dune');
    expect(matcher.match('Dune', ProgramContentType.clip), isNull);
    expect(matcher.match('Dune', ProgramContentType.channel), isNull);
    expect(matcher.match('Dune: Part Two', ProgramContentType.movie), isNull,
        reason: 'only the exact name');
  });

  test("the account's own title wins over the same one from trending", () {
    final matcher = RuhTitleMatcher([
      show('entry-severance', 'Severance', '2022'),
      show('tmdb-tv-95396', 'Severance', '2022'),
      show('tmdb-tv-1', 'VisionQuest', '2026'),
    ]);
    expect(matcher.match('Severance', ProgramContentType.tvEpisode)?.entryId,
        'entry-severance');
    expect(matcher.match('VisionQuest', ProgramContentType.tvEpisode)?.entryId,
        'tmdb-tv-1');
  });

  test('a name two different titles share matches nothing', () {
    final matcher = RuhTitleMatcher([
      show('s-office-us', 'The Office', '2005'),
      show('s-office-uk', 'The Office', '2001'),
      movie('m-fargo', 'Fargo', '1996'),
      show('s-fargo', 'Fargo', '2014'),
    ]);
    expect(matcher.match('The Office', ProgramContentType.tvEpisode), isNull);
    expect(matcher.match('Fargo', ProgramContentType.unknown), isNull);
    expect(
        matcher.match('Fargo', ProgramContentType.movie)?.entryId, 'm-fargo');
    expect(matcher.match('Fargo', ProgramContentType.tvEpisode)?.entryId,
        's-fargo');
    expect(
        RuhTitleMatcher.empty.match('Fargo', ProgramContentType.movie), isNull);
  });
}
