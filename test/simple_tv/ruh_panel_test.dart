// WHAT: the Ruh shelves on New and the title panel: linked shelves come
// first in feed order, an empty shelf is not drawn, a focused catalog card
// fills the hero, Select opens the panel with Open focused, Right or Down
// moves to Trailer and Left or Up back, Open opens the app on this TV that
// has the title (a title no app here has gets no Open, and Trailer comes
// first), Trailer plays the YouTube id or, for a title with no usable id,
// searches YouTube for its trailer, an app that will not open is said
// inline,
// where to watch is grouped with the JustWatch line, and Back closes the
// panel with focus back on the card. When a two-line title, every group and
// a notice crowd the panel, the art gives way and the credit and the last
// group are still shown. Nothing of this appears when no
// account is linked. Rate and Lists: the panel reads the account's
// score and lists once when it opens and never while focus moves; Rate
// opens on 7 or on the score, Left and Right choose between 1 and 10,
// Select saves and Back cancels; Lists puts the lists holding the title
// first, adds and removes at once without moving a row and puts a refused
// row back; a long Lists view keeps the focused row in sight; a title Ruh
// does not have, a removed rating and a silent Ruh are said inline; a
// change fetches the feed once the panel closes and the change has landed
// (a rating still out holds Rate until it answers); holding Select on a card
// opens the same panel.
// WHY: these are the viewer-facing rules of the feature; the server never
// supplies a launch, so the panel's two buttons are the only way out.
// USED BY: lib/simple_tv/presentation/home_screen.dart (_buildRuhShelf,
// _showRuhPanel), lib/simple_tv/presentation/ruh_panel.dart,
// lib/simple_tv/presentation/home_controller.dart (ruhShelves,
// ruhTitleActions, refreshRuhAfterChange),
// lib/simple_tv/ruh/ruh_shelves_repository.dart (RuhTitleActions).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/cards/ruh_card.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/ruh_panel.dart';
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

typedef Shell = ({
  FixtureSystemServices services,
  FakeRuhClient client,
  CachedRuhShelvesRepository ruh,
  FixtureContentLauncher launcher,
});

void main() {
  Future<Shell> pumpShell(
    WidgetTester tester, {
    bool linked = true,
    bool appsOpen = true,
    bool youtubeAvailable = true,
    FeedResult Function(String secret, String? knownVersion)? feedAnswer,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore();
    if (linked) {
      secure.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    }
    final client = FakeRuhClient()..feedAnswer = feedAnswer;
    final ruh = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: InMemoryKeyValueStore(),
    );
    final services = FixtureSystemServices(youtubeAvailable: youtubeAvailable);
    final launcher = FixtureContentLauncher()..opensApps = appsOpen;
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
          launcher: launcher,
          diagnostics: fixtures.diagnostics,
          systemServices: services,
          ruhShelves: ruh,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (services: services, client: client, ruh: ruh, launcher: launcher);
  }

  const upNextShelf = Key('ruh-shelf-list-up-next');
  const duneCard = 'ruh-list-up-next-entry-dune';
  // The hero above the shelves repeats a title's details, so the panel's
  // own text is looked for inside the panel.
  Finder inPanel(String text) =>
      find.descendant(of: find.byKey(ruhPanelKey), matching: find.text(text));

  testWidgets(
      'linked shelves come first on New and Select opens the panel on Open',
      (tester) async {
    final shell = await pumpShell(tester);
    expect(shell.client.calls, ['feed:secret-1:null']);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(upNextShelf), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(upNextShelf)).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const Key('new-channel-hulu-spotlight')))
            .dy,
      ),
      reason: 'the account\'s lists sit above the provider channels',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, duneCard);
    expect(find.byKey(newDetailStageKey), findsOneWidget,
        reason: 'the hero names the focused title');
    expect(
      find.descendant(
        of: find.byKey(newDetailStageKey),
        matching: find.text('Dune: Part Two'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ruh-title-list-up-next-entry-dune')),
        matching: find.byKey(ruhCardNameKey),
      ),
      findsOneWidget,
      reason: 'and the card writes it on its picture',
    );
    expect(find.text('UP NEXT · RUH'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(inPanel('UP NEXT · RUH'), findsOneWidget);
    expect(inPanel('2024'), findsOneWidget);
    expect(inPanel('2 h 46 min'), findsOneWidget);
    expect(inPanel('Plays in YouTube'), findsOneWidget);
    expect(inPanel('Stream'), findsOneWidget);
    expect(inPanel('HBO Max'), findsOneWidget);
    expect(inPanel('Rent'), findsOneWidget);
    expect(inPanel('Apple TV, Google Play Movies'), findsOneWidget);
    expect(inPanel('Buy'), findsNothing, reason: 'empty groups are skipped');
    expect(
      inPanel('Streaming availability from JustWatch · checked 3 Oct 2026'),
      findsOneWidget,
    );
    expect(inPanel('Back to close'), findsOneWidget);
    expect(find.byKey(ruhWatchButtonKey), findsOneWidget);
    expect(inPanel('Open Max'), findsOneWidget,
        reason: 'the app this TV has for the first service that streams it');
    expect(inPanel('In the app, search for Dune: Part Two'), findsOneWidget);
    expect(find.byKey(ruhTrailerButtonKey), findsOneWidget);

    // Open holds focus: Select opens the app and the panel stays.
    List<String> opened() => [for (final app in shell.launcher.opened) app.label];
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(opened(), ['Max']);
    expect(shell.services.trailers, isEmpty);
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(find.byKey(ruhPanelNoticeKey), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(shell.services.trailers, ['Way9Dexny3w']);
    expect(opened(), hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(opened(), hasLength(2), reason: 'Left returns to Open');

    // The buttons are stacked, so Down and Up move between them too.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(shell.services.trailers, hasLength(2),
        reason: 'Down reaches Trailer');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(opened(), hasLength(3), reason: 'Up returns to Open');
    expect(shell.services.trailerSearches, isEmpty,
        reason: 'a title with a YouTube id never searches');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, duneCard);
    expect(find.byKey(const Key('new-content')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a non-YouTube key makes Trailer a search and a missing search is said '
      'inline', (tester) async {
    // Measured in Figtree, as on the TV: the art's place depends on it.
    await loadFigtree(tester);
    final shell = await pumpShell(tester, appsOpen: false);
    // Focus changes apply between frames, so each key gets its own settle.
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-up-next-entry-severance',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(inPanel('2022'), findsOneWidget);
    expect(inPanel('2 seasons'), findsOneWidget);
    expect(find.byKey(ruhTrailerButtonKey), findsOneWidget,
        reason: 'every title offers Trailer; this one as a search');
    expect(inPanel('Searches YouTube'), findsOneWidget);
    expect(inPanel('Apple TV'), findsOneWidget,
        reason: "the feed says Apple TV+, the service's old name");
    expect(inPanel('Streaming availability from JustWatch'), findsOneWidget,
        reason: 'no check date when the feed has none');
    expect(
      tester.getSize(find.descendant(
        of: find.byKey(ruhPanelKey),
        matching: find.byType(CardArt),
      )),
      const Size(320, 180),
      reason: 'the art has its place while everything fits',
    );

    // Open is focused first; the app does not open, which is said inline.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect([for (final app in shell.launcher.opened) app.label], ['Apple TV']);
    expect(find.byKey(ruhPanelNoticeKey), findsOneWidget);
    expect(inPanel('Could not open Apple TV on this TV'), findsOneWidget);
    expect(find.byKey(ruhPanelKey), findsOneWidget);

    // Trailer searches YouTube for the title and never sends the foreign key.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(shell.services.trailerSearches, ['Severance']);
    expect(shell.services.trailers, isEmpty);
    expect(find.byKey(ruhPanelNoticeKey), findsNothing,
        reason: 'the YouTube search opened, so the notice is gone');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a title no app on this TV has gets no Open; Trailer is first',
      (tester) async {
    final shell = await pumpShell(
      tester,
      feedAnswer: (_, __) => FeedUpdated(
        sampleFeed(
          shelves: [
            sampleShelfJson(
              items: [
                sampleItemJson(
                  title: 'Perfect Days',
                  watch: const {
                    'flatrate': [
                      {'provider_id': 11, 'provider_name': 'MUBI'},
                    ],
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(find.byKey(ruhWatchButtonKey), findsNothing);
    expect(inPanel('MUBI'), findsOneWidget, reason: 'where to watch still says');
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-trailer');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-trailer',
        reason: 'nothing above Trailer');
    expect(shell.launcher.opened, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back from the panel never leaves the page without focus',
      (tester) async {
    final shell = await pumpShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, duneCard);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);

    // While the panel is open the feed drops the card that opened it.
    shell.client.feedAnswer = (_, __) => FeedUpdated(
          sampleFeed(
            version: 'v2',
            shelves: [
              sampleShelfJson(
                items: [
                  sampleItemJson(
                    entryId: 'entry-severance',
                    title: 'Severance',
                    kind: 'show',
                  ),
                ],
              ),
            ],
          ),
        );
    await shell.ruh.refresh(force: true);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-up-next-entry-severance',
      reason: 'the row\'s remaining card takes the focus the gone card held',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget,
        reason: 'the remote still works');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty shelf is not drawn and the next one takes its place',
      (tester) async {
    await pumpShell(
      tester,
      feedAnswer: (_, __) => FeedUpdated(
        sampleFeed(
          shelves: [
            sampleShelfJson(items: []),
            sampleShelfJson(
              listId: 'list-movies',
              title: 'Movie night',
              kind: 'user',
              items: [sampleItemJson()],
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(upNextShelf), findsNothing);
    expect(find.text('Up next'), findsNothing);
    expect(find.byKey(const Key('ruh-shelf-list-movies')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-movies-entry-dune',
    );
  });

  testWidgets('with nothing linked New is as before and nothing is fetched',
      (tester) async {
    final shell = await pumpShell(tester, linked: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byKey(upNextShelf), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'new-hulu-spotlight-arrival-coastline',
    );
    expect(shell.client.calls, isEmpty);
  });

  testWidgets(
      'a two-line title, every group and a notice still show the credit and '
      'the last group; free and with ads are part of Stream', (tester) async {
    // Measured in Figtree: the panel on the TV, not the test font's squares.
    await loadFigtree(tester);
    const title = 'Mission: Impossible - The Final Reckoning';
    await pumpShell(
      tester,
      appsOpen: false,
      feedAnswer: (_, __) => FeedUpdated(
        sampleFeed(
          shelves: [
            sampleShelfJson(
              items: [
                sampleItemJson(
                  title: title,
                  watch: const {
                    'flatrate': [
                      {'provider_id': 1899, 'provider_name': 'HBO Max'},
                    ],
                    'free': [
                      {'provider_id': 73, 'provider_name': 'Tubi'},
                    ],
                    'ads': [
                      {'provider_id': 386, 'provider_name': 'Peacock'},
                    ],
                    'rent': [
                      {'provider_id': 2, 'provider_name': 'Apple TV'},
                      {'provider_id': 3, 'provider_name': 'Google Play Movies'},
                    ],
                    'buy': [
                      {'provider_id': 10, 'provider_name': 'Amazon Video'},
                    ],
                    'checked_at': '2026-10-03T00:00:00+00:00',
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    // Open is focused; the app does not open, so the notice appears too.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelNoticeKey), findsOneWidget);

    final panel = tester.getRect(find.byKey(ruhPanelKey));
    final titleText = tester.widget<Text>(inPanel(title));
    expect(titleText.maxLines, 2);
    expect(tester.getSize(inPanel(title)).height, closeTo(120, 1),
        reason: 'the title takes its two lines at 60 px');

    final list = find.descendant(
      of: find.byKey(ruhPanelKey),
      matching: find.byType(SingleChildScrollView),
    );
    final credit = find.byKey(ruhPanelCreditKey);
    final back = inPanel('Back to close');
    expect(inPanel('HBO Max, Tubi, Peacock'), findsOneWidget);
    expect(inPanel('Free'), findsNothing);
    expect(inPanel('With ads'), findsNothing);
    for (final group in ['Stream', 'Rent', 'Buy']) {
      expect(inPanel(group), findsOneWidget);
      expect(
        tester.getRect(inPanel(group)).bottom,
        lessThanOrEqualTo(tester.getRect(list).bottom + 0.5),
        reason: '$group is inside the list, not cut off',
      );
    }
    expect(inPanel('Amazon Video'), findsOneWidget);
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(panel.bottom));
    expect(
      tester.getRect(list).bottom,
      lessThanOrEqualTo(tester.getRect(credit).top),
      reason: 'the credit sits in the footer under the list',
    );
    expect(
      inPanel('Streaming availability from JustWatch · checked 3 Oct 2026'),
      findsOneWidget,
    );
    expect(
      tester.getRect(credit).bottom,
      lessThanOrEqualTo(tester.getRect(back).top),
    );
    expect(tester.getRect(back).bottom, lessThanOrEqualTo(panel.bottom - 59));
    expect(
      tester.getSize(find.descendant(
        of: find.byKey(ruhPanelKey),
        matching: find.byType(CardArt),
      )),
      Size.zero,
      reason: 'the art gave its room to the list',
    );
    expect(tester.takeException(), isNull);
  });

  // Rate and Lists (the hold menu). The fake answers the panel's one read;
  // the default answer is a title Ruh does not have.
  RuhTitleState duneState(String entryId, {int? score}) => RuhTitleState(
        entryId: entryId,
        score: score,
        lists: const [
          RuhListChoice(
            listId: 'list-up-next',
            title: 'Up next',
            isUpNext: true,
            view: 'traditional',
            items: 2,
            hasTitle: true,
          ),
          RuhListChoice(
            listId: 'list-favourites',
            title: 'Favourites',
            isUpNext: false,
            view: 'ranked',
            items: 9,
            hasTitle: false,
          ),
          RuhListChoice(
            listId: 'list-sci-fi',
            title: 'Sci-fi',
            isUpNext: false,
            view: 's_tier',
            items: 1,
            hasTitle: false,
          ),
        ],
      );

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> openDune(WidgetTester tester) async {
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, duneCard);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhPanelKey), findsOneWidget);
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Color? cell(WidgetTester tester, int value) {
    final box = tester.widget<AnimatedContainer>(
      find.byKey(ValueKey('ruh-rate-$value')),
    );
    return (box.decoration as BoxDecoration?)?.color;
  }

  testWidgets(
      'Rate opens on 7, Left and Right choose, Select saves, and the feed is '
      'fetched once the panel closes', (tester) async {
    final shell = await pumpShell(tester);
    shell.client.titleAnswer = (id) => TitleStateLoaded(duneState(id));
    await openDune(tester);
    expect(
        shell.client.calls, ['feed:secret-1:null', 'title:secret-1:entry-dune'],
        reason: 'one read when the panel opens, none while focus moves');
    expect(inPanel('Not rated yet'), findsOneWidget);
    expect(inPanel('In 1 of your lists'), findsOneWidget);

    // Open, then Trailer, then Rate under them.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'ruh-rate');
    expect(tester.getRect(find.byKey(ruhRateButtonKey)).top,
        greaterThan(tester.getRect(find.byKey(ruhTrailerButtonKey)).bottom));
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhRaterKey), findsOneWidget);
    expect(find.byKey(ruhWatchButtonKey), findsNothing,
        reason: 'the rater takes the buttons\' place');
    expect(inPanel('YOUR RATING'), findsOneWidget);
    expect(inPanel('Back to cancel'), findsOneWidget);
    expect(inPanel('Saved to Ruh as your rating'), findsOneWidget);
    expect(cell(tester, 7), const Color(0xFFE8C81E), reason: 'it opens on 7');
    expect(cell(tester, 8), TvColors.pill);

    for (var i = 0; i < 8; i++) {
      await press(tester, LogicalKeyboardKey.arrowLeft);
    }
    expect(cell(tester, 1), const Color(0xFFE83A1E), reason: 'it stops at 1');
    for (var i = 0; i < 10; i++) {
      await press(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(cell(tester, 10), const Color(0xFF1EE87B), reason: 'and at 10');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(cell(tester, 8), const Color(0xFF1EE87B));
    expect(shell.client.calls, hasLength(2), reason: 'choosing calls nothing');

    await press(tester, LogicalKeyboardKey.select);
    expect(shell.client.calls.last, 'rate:secret-1:entry-dune:8');
    expect(find.byKey(ruhRaterKey), findsNothing);
    expect(focused(), 'ruh-rate', reason: 'back on the buttons, on Rate');
    expect(inPanel('You gave it 8'), findsOneWidget);
    expect(inPanel('Not in your lists'), findsOneWidget,
        reason: 'a first score takes the title off Up next, as the app does');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(shell.client.feedCount, 2, reason: 'the changed feed is fetched');
    expect(focused(), duneCard);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Back in the rater saves nothing and returns to Rate; Back again closes '
      'without a fetch', (tester) async {
    final shell = await pumpShell(tester);
    shell.client.titleAnswer =
        (id) => TitleStateLoaded(duneState(id, score: 6));
    await openDune(tester);
    expect(inPanel('You gave it 6'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(cell(tester, 6), const Color(0xFFE8C81E),
        reason: 'a rated title opens on its score');
    await press(tester, LogicalKeyboardKey.arrowRight);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhRaterKey), findsNothing);
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(focused(), 'ruh-rate');
    expect(inPanel('You gave it 6'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(
        shell.client.calls.where((call) => call.startsWith('rate:')), isEmpty);
    expect(shell.client.feedCount, 1);
  });

  testWidgets(
      'Lists: the holders first, Select adds and removes at once, and a '
      'refusal puts the row back', (tester) async {
    final shell = await pumpShell(tester);
    shell.client.titleAnswer = (id) => TitleStateLoaded(duneState(id));
    shell.client.writeAnswer = (call) => call.contains('list-sci-fi')
        ? const TitleWriteRefused('no_list')
        : const TitleWriteSaved();
    await openDune(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'ruh-lists');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'ruh-rate', reason: 'Left goes back to Rate');
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhListsViewKey), findsOneWidget);
    expect(inPanel('Back when done'), findsOneWidget);
    expect(inPanel('IN 1 OF YOUR LISTS'), findsOneWidget);
    expect(inPanel('ADD TO'), findsOneWidget);
    expect(inPanel('2 titles'), findsOneWidget);
    expect(inPanel('Ranked · 9 titles'), findsOneWidget);
    expect(inPanel('Tier · 1 title'), findsOneWidget);
    double top(String text) => tester.getRect(inPanel(text)).top;
    expect(top('Up next'), lessThan(top('ADD TO')),
        reason: 'the list holding it sits at the top');
    expect(top('ADD TO'), lessThan(top('Favourites')));
    expect(top('Favourites'), lessThan(top('Sci-fi')));

    // Up next is focused: Select takes the title off it, in place.
    final upNextTop = top('Up next');
    await press(tester, LogicalKeyboardKey.select);
    expect(
        shell.client.calls.last, 'list:secret-1:entry-dune:list-up-next:false');
    expect(inPanel('NOT IN YOUR LISTS'), findsOneWidget);
    expect(inPanel('1 title'), findsOneWidget);
    expect(top('Up next'), upNextTop, reason: 'a change never moves a row');

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(shell.client.calls.last,
        'list:secret-1:entry-dune:list-favourites:true');
    expect(inPanel('IN 1 OF YOUR LISTS'), findsOneWidget);
    expect(inPanel('Ranked · 10 titles'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(
        shell.client.calls.last, 'list:secret-1:entry-dune:list-sci-fi:true');
    expect(inPanel('Could not change Sci-fi. Try again.'), findsOneWidget);
    expect(inPanel('Tier · 1 title'), findsOneWidget,
        reason: 'the refused row is put back');
    await press(tester, LogicalKeyboardKey.arrowDown);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhListsViewKey), findsNothing);
    expect(focused(), 'ruh-lists');
    expect(inPanel('In 1 of your lists'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shell.client.feedCount, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long Lists view keeps the focused row whole and in sight',
      (tester) async {
    await loadFigtree(tester);
    final shell = await pumpShell(tester);
    shell.client.titleAnswer = (id) => TitleStateLoaded(
          RuhTitleState(
            entryId: id,
            score: null,
            lists: [
              for (var i = 1; i <= 14; i++)
                RuhListChoice(
                  listId: 'list-$i',
                  title: 'List $i',
                  isUpNext: false,
                  view: 'traditional',
                  items: i,
                  hasTitle: i <= 2,
                ),
            ],
          ),
        );
    await openDune(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    final view = tester.getRect(find.byKey(ruhListsViewKey));
    for (var i = 2; i <= 14; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      final row = tester.getRect(inPanel('List $i'));
      expect(row.top, greaterThanOrEqualTo(view.top - 0.5));
      expect(row.bottom, lessThanOrEqualTo(view.bottom + 0.5),
          reason: 'List $i is in sight');
      if (i < 14) {
        expect(row.bottom, lessThanOrEqualTo(view.bottom - 30),
            reason: 'and clear of the faded edge while more follow');
      }
    }
    expect(tester.getRect(inPanel('List 1')).bottom, lessThan(view.top),
        reason: 'the top scrolled away');
    for (var i = 0; i < 13; i++) {
      await press(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(tester.getRect(inPanel('IN 2 OF YOUR LISTS')).top,
        greaterThanOrEqualTo(view.top - 0.5),
        reason: 'back at the top, the heading shows again');
    expect(
        shell.client.calls.where((call) => call.startsWith('list:')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a title Ruh does not have says so; a removed rating and a silent Ruh '
      'are said inline', (tester) async {
    final shell = await pumpShell(tester);
    await openDune(tester);
    expect(inPanel('Not on Ruh yet'), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhRaterKey), findsNothing);
    expect(inPanel('Ruh does not have this title yet'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhListsViewKey), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    shell.client.titleAnswer =
        (id) => TitleStateLoaded(duneState(id, score: 4));
    shell.client.writeAnswer = (_) => const TitleWriteRefused('removed');
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.select);
    expect(shell.client.calls.last, 'rate:secret-1:entry-dune:4');
    expect(inPanel('This rating was removed and cannot be changed here'),
        findsOneWidget);
    expect(find.byKey(ruhRaterKey), findsOneWidget, reason: 'nothing changed');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(inPanel('You gave it 4'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shell.client.feedCount, 1, reason: 'nothing changed, no fetch');

    shell.client.titleAnswer = (_) => const TitleStateUnavailable();
    await press(tester, LogicalKeyboardKey.select);
    expect(inPanel('Not available now'), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(inPanel('Ruh is not answering right now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('holding Select on a card opens the same panel on Open',
      (tester) async {
    final shell = await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(focused(), 'ruh-watch');
    expect(shell.launcher.opened, isEmpty,
        reason: 'the release does not press Open');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Back while a rating is saving: it still lands, Rate waits for it, and '
      'the feed is fetched once it has', (tester) async {
    final shell = await pumpShell(tester);
    shell.client.titleAnswer = (id) => TitleStateLoaded(duneState(id));
    final reply = Completer<TitleWriteResult>();
    shell.client.writeAnswer = (_) => reply.future;
    await openDune(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(shell.client.calls.last, 'rate:secret-1:entry-dune:8');
    expect(inPanel('Saving'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhRaterKey), findsNothing);
    expect(focused(), 'ruh-rate');
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhRaterKey), findsNothing,
        reason: 'no second rating while the first is out');
    expect(inPanel('Saving your rating'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(shell.client.feedCount, 1,
        reason: 'nothing is fetched while the rating is out');
    reply.complete(const TitleWriteSaved());
    await tester.pumpAndSettle();
    expect(shell.client.feedCount, 2, reason: 'fetched once it landed');
    expect(
      shell.client.calls.where((call) => call.startsWith('rate:')),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });
}
