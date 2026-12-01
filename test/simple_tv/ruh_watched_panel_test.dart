// WHAT: Continue Watching on a linked TV: a card whose show is in the
// account's lists carries the Ruh dot and its row says "On Ruh"; holding it
// opens the title panel for the show, with Rate and Lists (asking Ruh by the
// list title's id) and the move, no Watch, focus on Rate and Down to the
// move; a card Ruh cannot place has no dot, no Rate or Lists, and a note on
// how to get them.
// WHY: Continue Watching and Finished connect to Ruh (lists and ratings)
// only for titles the TV can match to the account's titles, which carry a
// small dot to say so.
// USED BY: lib/simple_tv/presentation/home_screen.dart (_showWatchedPanel),
// lib/simple_tv/presentation/pages/for_you_page.dart,
// lib/simple_tv/presentation/home_controller.dart (ruhTitleFor),
// lib/simple_tv/presentation/ruh_panel.dart.

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/ruh_panel.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/compact_shelf.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  const coastline = ValueKey('continue-continue-coastline');
  const orbit = ValueKey('continue-continue-orbit');
  Finder inPanel(String text) =>
      find.descendant(of: find.byKey(ruhPanelKey), matching: find.text(text));
  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<FakeRuhClient> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore()
      ..values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final feed = CatalogFeed.fromJson({
      ...sampleFeedJson(),
      'titles': [
        {
          'entry_id': 'entry-coast',
          'kind': 'show',
          'title': 'Edge of the Coast',
          'year': '2023',
        },
      ],
    })!;
    final client = FakeRuhClient()
      ..feedAnswer = ((_, __) => FeedUpdated(feed))
      ..titleAnswer = ((id) => TitleStateLoaded(
            RuhTitleState(entryId: id, score: null, lists: const []),
          ));
    final ruh = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: InMemoryKeyValueStore(),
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
          systemServices: FixtureSystemServices(),
          ruhShelves: ruh,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return client;
  }

  Future<void> hold(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'a show in the account\'s lists gets the dot and Rate and Lists; one '
      'Ruh cannot place gets neither, and a note', (tester) async {
    final client = await pumpShell(tester);
    expect(
      find.descendant(
          of: find.byKey(coastline), matching: find.byKey(ruhCardDotKey)),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: find.byKey(orbit), matching: find.byKey(ruhCardDotKey)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('shelf-continue-watching')),
        matching: find.text('On Ruh'),
      ),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(), 'for-you-continue-continue-coastline');
    await hold(tester);
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(inPanel('CONTINUE WATCHING · RUH'), findsOneWidget);
    expect(inPanel('Edge of the Coast'), findsOneWidget);
    expect(find.byKey(ruhRateButtonKey), findsOneWidget);
    expect(find.byKey(ruhListsButtonKey), findsOneWidget);
    expect(find.byKey(ruhMoveButtonKey), findsOneWidget);
    expect(find.byKey(ruhWatchButtonKey), findsNothing);
    expect(client.calls.last, 'title:secret-1:entry-coast',
        reason: 'Rate and Lists ask Ruh about the list title');
    expect(focused(), 'ruh-rate');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(), 'ruh-move');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(), 'ruh-rate');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focused(), 'for-you-continue-continue-orbit');
    await hold(tester);
    expect(inPanel('CONTINUE WATCHING'), findsOneWidget);
    expect(find.byKey(ruhRateButtonKey), findsNothing);
    expect(find.byKey(ruhMoveButtonKey), findsOneWidget);
    expect(find.byKey(ruhPanelNoteKey), findsOneWidget);
    expect(
      inPanel('Not in your Ruh lists. Add it to a list on your phone, and '
          'Rate and Lists will show up here.'),
      findsOneWidget,
    );
    expect(focused(), 'ruh-move');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
