// WHAT: a card on a Ruh list shows the title's English title art when the
// feed has it, else writes the title's logo or name over a shade on its
// wide picture (and before the picture arrives), is a narrow poster card
// when the title has only a poster, and says in its corner where the title
// can be watched: the apps on this TV that include it, a plus, a price tag,
// or nothing. A row that mixes the two shapes still takes focus to the card
// it remembers when it was scrolled away and comes back.
// WHY: the server's wide pictures carry no title, so a row of them could not
// be read; a poster stretched to a landscape card wasted the card; and a
// row's scroll estimate assumed one card width.
// USED BY: lib/simple_tv/presentation/cards/ruh_card.dart,
// lib/simple_tv/presentation/pages/new_page.dart,
// lib/simple_tv/presentation/remote_focus_controller.dart (itemStarts).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/app_tiles.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/cards/ruh_card.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/card_art.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  final metrics = TvMetrics.fromAvailable(const Size(1920, 1080));
  final bytes = Uint8List.fromList(const [1, 2, 3]);
  const backdrop = 'https://image.tmdb.org/t/p/w1280/wide.jpg';
  const poster = 'https://image.tmdb.org/t/p/w500/tall.jpg';
  InstalledApp app(String id, String label) =>
      InstalledApp(id: id, label: label, accentColor: 0xFF000000);
  final apps = [
    app('netflix', 'Netflix'),
    app('prime-video', 'Prime Video'),
    app('hulu', 'Hulu'),
  ];

  const titleArt = 'https://image.tmdb.org/t/p/w780/titled.jpg';
  const logo = 'https://image.tmdb.org/t/p/w500/logo.png';

  CatalogTitle title({
    String? backdropUrl = backdrop,
    String? posterUrl = poster,
    String? titleArtUrl,
    String? logoUrl,
    Map<String, Object?>? watch,
    ArtworkReference? artwork,
  }) {
    final parsed = CatalogTitle.fromJson({
      ...sampleItemJson(
        title: 'Fleabag',
        backdropUrl: backdropUrl,
        posterUrl: posterUrl,
        watch: watch,
      ),
      'title_art_url': titleArtUrl,
      'logo_url': logoUrl,
    })!;
    return artwork == null ? parsed : parsed.copyWithArtwork(artwork);
  }

  ArtworkReference fetched(String url, double ratio) => ArtworkReference(
        primaryUri: Uri.parse(url),
        primaryBytes: bytes,
        intrinsicAspectRatio: ratio,
      );

  Future<void> pump(WidgetTester tester, CatalogTitle value) async {
    final height = metrics.px(169);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: RuhCard.widthFor(
                value,
                height: height,
                wideWidth: metrics.px(300),
              ),
              height: height,
              child: RuhCard(
                title: value,
                shelfTitle: 'Next show',
                apps: apps,
                metrics: metrics,
                onFocus: () {},
                onPressed: () {},
                focusNode: FocusNode(),
                onFocusChanged: (_) {},
                onKeyEvent: (_, __) => KeyEventResult.ignored,
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('the picture', () {
    testWidgets('wide art carries the name over a shade at its foot',
        (tester) async {
      await pump(
        tester,
        title(
          artwork: ArtworkReference(
            primaryUri: Uri.parse(backdrop),
            primaryBytes: bytes,
            intrinsicAspectRatio: 16 / 9,
          ),
        ),
      );
      final card = tester.getRect(find.byType(RuhCard));
      expect(card.size, const Size(300, 169));
      final name = tester.getRect(find.byKey(ruhCardNameKey));
      expect(name.left - card.left, closeTo(18, 0.5));
      expect(card.bottom - name.bottom, closeTo(14, 0.5));
      expect(find.byKey(ruhCardPosterKey), findsNothing);
    });

    testWidgets('the name is there before the picture arrives', (tester) async {
      await pump(tester, title());
      expect(find.byKey(ruhCardNameKey), findsOneWidget);
      expect(tester.getSize(find.byType(RuhCard)), const Size(300, 169));
    });

    testWidgets('a poster-only title is a poster card at the row height',
        (tester) async {
      final value = title(backdropUrl: null);
      expect(RuhCard.showsPoster(value), isTrue);
      await pump(tester, value);
      final size = tester.getSize(find.byType(RuhCard));
      expect(size.height, 169);
      expect(size.width, closeTo(169 * 2 / 3, 0.01));
      expect(find.byKey(ruhCardPosterKey), findsOneWidget);
      expect(find.byKey(ruhCardNameKey), findsNothing,
          reason: 'a poster carries its own name');
    });

    testWidgets('a backdrop that failed and left the poster becomes a poster',
        (tester) async {
      final value = title(
        artwork: ArtworkReference(
          primaryUri: Uri.parse(backdrop),
          thumbnailUri: Uri.parse(poster),
          thumbnailBytes: bytes,
          intrinsicAspectRatio: 2 / 3,
        ),
      );
      expect(RuhCard.showsPoster(value), isTrue);
      await pump(tester, value);
      expect(find.byKey(ruhCardPosterKey), findsOneWidget);
      expect(find.byKey(ruhCardNameKey), findsNothing);
    });

    testWidgets('title art, once it arrives, is the whole card',
        (tester) async {
      final value = title(titleArtUrl: titleArt, logoUrl: logo)
          .copyWithArtwork(fetched(backdrop, 16 / 9))
          .copyWithPicture(CatalogPicture.card, fetched(titleArt, 16 / 9));
      await pump(tester, value);
      expect(find.byKey(ruhCardTitleArtKey), findsOneWidget);
      expect(find.byKey(ruhCardNameKey), findsNothing,
          reason: 'the title is in the picture');
      expect(find.byKey(ruhCardLogoKey), findsNothing);
      expect(tester.getSize(find.byType(RuhCard)), const Size(300, 169));
    });

    testWidgets('until the title art arrives, the name on the textless picture',
        (tester) async {
      await pump(
        tester,
        title(titleArtUrl: titleArt).copyWithArtwork(fetched(backdrop, 16 / 9)),
      );
      expect(find.byKey(ruhCardTitleArtKey), findsNothing);
      expect(find.byKey(ruhCardNameKey), findsOneWidget);
    });

    testWidgets('a logo is drawn on the textless picture in place of the name',
        (tester) async {
      final value = title(logoUrl: logo)
          .copyWithArtwork(fetched(backdrop, 16 / 9))
          .copyWithPicture(CatalogPicture.logo, fetched(logo, 3));
      await pump(tester, value);
      expect(find.byKey(ruhCardLogoKey), findsOneWidget);
      final card = tester.getRect(find.byType(RuhCard));
      final box = tester.getRect(find.byKey(ruhCardLogoKey));
      expect(box.left - card.left, closeTo(16, 0.5));
      expect(card.bottom - box.bottom, closeTo(14, 0.5));
      expect(box.width, lessThanOrEqualTo(card.width * 0.6 + 0.5));
      expect(box.height, lessThanOrEqualTo(card.height * 0.42 + 0.5));
    });

    testWidgets('title art with no backdrop is still a landscape card',
        (tester) async {
      final value = title(backdropUrl: null, titleArtUrl: titleArt);
      expect(RuhCard.showsPoster(value), isFalse);
      await pump(tester, value);
      expect(tester.getSize(find.byType(RuhCard)), const Size(300, 169));
    });

    testWidgets('no picture at all writes the name once', (tester) async {
      await pump(tester, title(backdropUrl: null, posterUrl: null));
      expect(find.byKey(cardArtTitleKey), findsOneWidget);
      expect(find.byKey(ruhCardNameKey), findsNothing);
      expect(find.text('Fleabag'), findsOneWidget);
    });
  });

  group('the corner', () {
    Map<String, Object?> watch({
      List<String> flatrate = const [],
      List<String> buy = const [],
    }) =>
        {
          'flatrate': [
            for (final name in flatrate) {'provider_name': name},
          ],
          'buy': [
            for (final name in buy) {'provider_name': name},
          ],
        };

    testWidgets('apps this TV has: their chips, and no price tag',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        title(
          watch: watch(
            flatrate: ['Hulu', 'Amazon Prime Video with Ads', 'Netflix'],
            buy: ['Amazon Video'],
          ),
        ),
      );
      expect(find.byType(AppChip), findsNWidgets(2));
      expect(find.byKey(appChipKey(apps[2])), findsOneWidget);
      expect(find.byKey(appChipKey(apps[1])), findsOneWidget);
      expect(find.byKey(toBuyGlyphKey), findsNothing);
      final badge = tester.getRect(find.byKey(availabilityBadgeKey));
      final card = tester.getRect(find.byType(RuhCard));
      expect(card.right - badge.right, closeTo(10, 0.5));
      expect(badge.top - card.top, closeTo(10, 0.5));
      expect(
        tester.getSemantics(find.byType(RuhCard)).label,
        contains('Fleabag, Next show, on Hulu and Prime Video'),
      );
      semantics.dispose();
    });

    testWidgets('a poster card has room for one chip', (tester) async {
      await pump(
        tester,
        title(
          backdropUrl: null,
          watch: watch(flatrate: ['Hulu', 'Netflix']),
        ),
      );
      expect(find.byType(AppChip), findsOneWidget);
      expect(find.byKey(appChipKey(apps[2])), findsOneWidget);
    });

    testWidgets('only services this TV lacks: a plus', (tester) async {
      await pump(
        tester,
        title(watch: watch(flatrate: ['AMC+'], buy: ['Amazon Video'])),
      );
      expect(find.byKey(otherServicesGlyphKey), findsOneWidget);
      expect(find.byKey(toBuyGlyphKey), findsNothing);
      expect(find.byType(AppChip), findsNothing);
    });

    testWidgets('only for rent or sale: the price tag, with no word',
        (tester) async {
      await pump(tester, title(watch: watch(buy: ['Apple TV Store'])));
      expect(find.byKey(toBuyGlyphKey), findsNothing,
          reason: 'Apple TV is not among these apps');
      await pump(tester, title(watch: watch(buy: ['Amazon Video'])));
      expect(find.byKey(toBuyGlyphKey), findsOneWidget);
      expect(find.text('Buy'), findsNothing);
    });

    testWidgets('nothing known: nothing in the corner', (tester) async {
      await pump(tester, title(watch: null));
      expect(find.byKey(availabilityBadgeKey), findsNothing);
    });
  });

  testWidgets(
      'a row of posters and landscape cards scrolls back to the card it '
      'remembers', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore()
      ..values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final client = FakeRuhClient()
      ..feedAnswer = (_, __) => FeedUpdated(
            sampleFeed(
              shelves: [
                sampleShelfJson(
                  listId: 'mixed',
                  title: 'Mixed',
                  items: [
                    // Long enough that a jump estimated at one card width
                    // per title would land past card 24, not at the end.
                    for (var index = 0; index < 60; index++)
                      sampleItemJson(
                        entryId: 'e$index',
                        title: 'Title $index',
                        // Every other title has only a poster.
                        backdropUrl: index.isOdd ? null : backdrop,
                      ),
                  ],
                ),
                for (final list in ['second', 'third', 'fourth', 'fifth'])
                  sampleShelfJson(listId: list, title: list, kind: 'user'),
              ],
            ),
          );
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
          ruhShelves: CachedRuhShelvesRepository(
            client: client,
            secureStore: secure,
            privateStore: InMemoryKeyValueStore(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'ruh-mixed-e0');
    for (var step = 0; step < 24; step++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    expect(focused(), 'ruh-mixed-e24');

    // Far enough down that the mixed row leaves the page, then back up.
    for (var step = 0; step < 4; step++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(focused(), 'ruh-fifth-entry-dune');
    expect(find.byKey(const ValueKey('ruh-title-mixed-e24')), findsNothing,
        reason: 'the row is no longer built');
    for (var step = 0; step < 4; step++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    expect(focused(), 'ruh-mixed-e24');
    expect(tester.takeException(), isNull);
  });
}
