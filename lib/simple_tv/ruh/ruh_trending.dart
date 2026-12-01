/* Simple TV - GPL-3.0-or-later */

import '../domain/models.dart';
import 'ruh_availability.dart';
import 'ruh_models.dart';

/// The trending row of titles an app on this TV includes or plays free.
const trendingServicesListId = 'trending-services';

/// The trending row of titles this TV could rent or buy instead.
const trendingToBuyListId = 'trending-buy';

/// The week's trending titles as this TV's two rows: those an installed app
/// includes or plays free ("Trending on your services"), and apart from them
/// those a store app here rents or sells ("Trending to buy"). Each keeps
/// TMDB's order and at most [limit] titles; a title neither row can offer
/// is left out. A row with no titles is null.
({CatalogShelf? services, CatalogShelf? toBuy}) splitTrending(
  CatalogShelf trending,
  List<InstalledApp> apps, {
  int limit = 20,
}) {
  final services = <CatalogTitle>[];
  final toBuy = <CatalogTitle>[];
  for (final title in trending.items) {
    if (cardAvailability(title.watch, apps) is OnTheseApps) {
      if (services.length < limit) services.add(title);
    } else if (buyableHere(title.watch, apps)) {
      if (toBuy.length < limit) toBuy.add(title);
    }
  }
  CatalogShelf? shelf(String listId, String title, List<CatalogTitle> items) =>
      items.isEmpty
          ? null
          : CatalogShelf(
              listId: listId,
              title: title,
              kind: CatalogShelfKind.trending,
              items: List.unmodifiable(items),
            );
  return (
    services: shelf(
      trendingServicesListId,
      'Trending on your services',
      services,
    ),
    toBuy: shelf(trendingToBuyListId, 'Trending to buy', toBuy),
  );
}
