// WHAT: the week's trending titles on the TV. On New, "Trending on your
// services" is the first row and "Trending to buy" the second, before the
// account's lists; both are marked "This week" rather than Ruh, and the hero
// names the row without the Ruh mark. On For You the services row sits
// between Continue Watching and the apps, and Select on one of its cards
// opens the title panel; Back returns to the card.
// WHY: the trending rows have set places: right under Continue Watching on
// For You (the app row may sit lower), at the top of New, and the buy row
// right before the Ruh rows.
// USED BY: lib/simple_tv/presentation/home_controller.dart (trendingRows,
// newCatalogShelves), pages/new_page.dart, pages/for_you_page.dart,
// new_detail/hero_content.dart.

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/ruh_panel.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_link_controller.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: fixtures.newArrivals,
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
          systemServices: FixtureSystemServices(),
          ruhShelves: _Ruh(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('New: trending on your services, trending to buy, then the lists',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'ruh-trending-services-tmdb-movie-1');
    expect(find.text('Trending on your services'), findsOneWidget,
        reason: 'the row');
    expect(find.text('TRENDING ON YOUR SERVICES'), findsOneWidget,
        reason: 'the hero names the row, without the Ruh mark');
    expect(find.text('TRENDING ON YOUR SERVICES · RUH'), findsNothing);
    expect(find.text('This week'), findsWidgets);

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'ruh-trending-buy-tmdb-movie-2');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'ruh-up-next-e1');
    expect(find.text('UP NEXT · RUH'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'For You: the services row under Continue Watching, the apps below',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), startsWith('for-you-continue-'));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'for-you-trending-tmdb-movie-1');
    expect(find.text('Trending to buy'), findsNothing,
        reason: 'the buy row is on New only');

    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    final inPanel = find.descendant(
      of: find.byKey(ruhPanelKey),
      matching: find.text('TRENDING ON YOUR SERVICES'),
    );
    expect(inPanel, findsOneWidget,
        reason: 'the panel names the row, without the Ruh mark');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(focused(), 'for-you-trending-tmdb-movie-1');

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), startsWith('for-you-apps-'));
    expect(tester.takeException(), isNull);
  });
}

/// One list and the week's trending titles: one on Netflix (installed),
/// one only to rent on Amazon Video (Prime Video is installed), one on a
/// service this TV lacks with nothing to buy (left out).
class _Ruh extends ChangeNotifier implements RuhShelvesRepository {
  @override
  List<RuhKnownTitle> get titles => const [];

  @override
  List<CatalogShelf> shelves = const [
    CatalogShelf(
      listId: 'up-next',
      title: 'Up next',
      kind: CatalogShelfKind.upNext,
      items: [
        CatalogTitle(entryId: 'e1', title: 'Listed One'),
        CatalogTitle(entryId: 'e2', title: 'Listed Two'),
      ],
    ),
    CatalogShelf(
      listId: 'trending',
      title: 'Trending this week',
      kind: CatalogShelfKind.trending,
      items: [
        CatalogTitle(
          entryId: 'tmdb-movie-1',
          title: 'On Netflix',
          watch:
              WatchAvailability(stream: [WatchOffer(providerName: 'Netflix')]),
        ),
        CatalogTitle(
          entryId: 'tmdb-movie-2',
          title: 'To Rent',
          watch: WatchAvailability(
              rent: [WatchOffer(providerName: 'Amazon Video')]),
        ),
        CatalogTitle(
          entryId: 'tmdb-tv-3',
          title: 'Elsewhere',
          watch:
              WatchAvailability(stream: [WatchOffer(providerName: 'Tubi TV')]),
        ),
      ],
    ),
  ];

  @override
  bool get isLinked => true;

  @override
  String? get tvName => 'Stub';

  @override
  DateTime? get lastFetchAt => null;

  @override
  RuhDiagnostics get diagnostics => const RuhDiagnostics(linked: true);

  @override
  Future<List<CatalogShelf>> loadCached() async => shelves;

  @override
  Future<List<CatalogShelf>> refresh({bool force = false}) async => shelves;

  @override
  RuhLinkController startLink() => throw UnimplementedError();

  @override
  Future<void> disconnect() async {}
}
