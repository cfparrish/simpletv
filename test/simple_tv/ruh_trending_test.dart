// WHAT: the week's trending titles split for this TV: a title an installed
// app includes, plays free or plays with ads is "Trending on your services";
// one no installed app includes, but a store app here rents or sells, is
// "Trending to buy"; one this TV can do neither with is left out. Both rows
// keep TMDB's order and stop at their limit, and a row with no titles is
// absent. The feed's "trending" kind survives a parse and a save.
// WHY: one trending row is for titles on the viewer's services and another
// for titles to buy; a title in the wrong row, or one the viewer cannot
// watch at all, would make both rows wrong.
// USED BY: lib/simple_tv/ruh/ruh_trending.dart,
// lib/simple_tv/ruh/ruh_models.dart (CatalogShelfKind.trending),
// lib/simple_tv/ruh/ruh_availability.dart (buyableHere).

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_trending.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  WatchOffer offer(String name) => WatchOffer(providerName: name);
  InstalledApp app(String id) =>
      InstalledApp(id: id, label: id, accentColor: 0xFF000000);
  final apps = [app('netflix'), app('prime-video'), app('apple-tv')];

  CatalogTitle title(String id, WatchAvailability? watch) =>
      CatalogTitle(entryId: id, title: id, watch: watch);

  CatalogShelf trending(List<CatalogTitle> items) => CatalogShelf(
        listId: 'trending',
        title: 'Trending this week',
        kind: CatalogShelfKind.trending,
        items: items,
      );

  test('each title goes to the row this TV can offer it in, or to none', () {
    final rows = splitTrending(
      trending([
        title('on-netflix', WatchAvailability(stream: [offer('Netflix')])),
        title(
            'hulu-or-buy',
            WatchAvailability(
              stream: [offer('Hulu')],
              buy: [offer('Apple TV Store')],
            )),
        title('rent-only', WatchAvailability(rent: [offer('Amazon Video')])),
        title('hulu-only', WatchAvailability(stream: [offer('Hulu')])),
        title('free-on-prime',
            WatchAvailability(ads: [offer('Amazon Prime Video with Ads')])),
        title('nothing-known', null),
        title('free-elsewhere', WatchAvailability(free: [offer('Tubi TV')])),
      ]),
      apps,
    );
    expect(rows.services?.items.map((t) => t.entryId),
        ['on-netflix', 'free-on-prime']);
    expect(
        rows.toBuy?.items.map((t) => t.entryId), ['hulu-or-buy', 'rent-only']);
    expect(rows.services?.title, 'Trending on your services');
    expect(rows.toBuy?.title, 'Trending to buy');
    expect(rows.services?.listId, trendingServicesListId);
    expect(rows.toBuy?.listId, trendingToBuyListId);
    expect(rows.services?.kind, CatalogShelfKind.trending);
  });

  test(
      'each row keeps TMDB order and stops at its limit; empty rows are absent',
      () {
    final rows = splitTrending(
      trending([
        for (var i = 0; i < 5; i++)
          title('n$i', WatchAvailability(stream: [offer('Netflix')])),
      ]),
      apps,
      limit: 3,
    );
    expect(rows.services?.items.map((t) => t.entryId), ['n0', 'n1', 'n2']);
    expect(rows.toBuy, isNull);
    expect(splitTrending(trending(const []), apps).services, isNull);
  });

  test('the feed\'s trending kind survives a parse and a save', () {
    final shelf = CatalogShelf.fromJson({
      'list_id': 'trending',
      'title': 'Trending this week',
      'kind': 'trending',
      'items': const [],
    });
    expect(shelf?.kind, CatalogShelfKind.trending);
    expect(shelf?.toJson()['kind'], 'trending');
    expect(
      CatalogShelf.fromJson({'list_id': 'x', 'kind': 'something new'})?.kind,
      CatalogShelfKind.user,
    );
  });
}
