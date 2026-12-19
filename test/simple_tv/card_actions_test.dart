// WHAT: the shell's card panels for Continue Watching and Finished or moved
// on, driven by a remote: holding Select on a Continue Watching card
// opens the title panel only when the key is released, and the hold presses
// nothing in it; the panel's one move takes the card to Finished or moved
// on and closes; there, Select opens the panel with Play first and Move back
// beside Remove: Move back puts the card back in Continue Watching, also one
// its app no longer lists (Simple TV then holds it, first in the row);
// Remove clears it from Finished without putting it in Continue Watching;
// Play opens the app's link and says so when nothing opened. There is no
// rating of the TV's own (Rate is Ruh's, and needs a linked TV: none here),
// and moving a card that has focus never throws.
// WHY: these were reproduced on the TV: a long press marked a card Finished
// with one star, a dialog reopened itself from the choice's key-up, and the
// reveal of a card that had just been removed threw in debug builds; and a
// card in Finished could be neither played nor brought back once its app
// had dropped it.
// USED BY: lib/simple_tv/presentation/home_screen.dart
// (_showContinueActions, _showHistoryActions, _showWatchedPanel),
// lib/simple_tv/presentation/home_controller.dart (moveToFinished,
// moveBackToContinue, removeFromFinished, playFinished),
// lib/simple_tv/presentation/ruh_panel.dart,
// lib/simple_tv/presentation/widgets/tv_focus_surface.dart.

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/ruh_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const coastlineCard = ValueKey('continue-continue-coastline');
  const coastlineHistory = ValueKey('history-continue-coastline');

  const alpineHistory = ValueKey('history-history-alpine');
  const alpineKept = ValueKey('continue-history-alpine');
  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<StreamController<String>> pumpShell(
    WidgetTester tester, {
    FixtureContentLauncher? launcher,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final changes = StreamController<String>();
    addTearDown(changes.close);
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
          launcher: launcher ?? fixtures.launcher,
          diagnostics: fixtures.diagnostics,
          contentChanges: changes.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return changes;
  }

  Future<void> holdSelect(WidgetTester tester, {int repeats = 3}) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    for (var repeat = 0; repeat < repeats; repeat++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
      'holding Select on a Continue card opens its panel on release, and the '
      'hold presses nothing in it', (tester) async {
    await pumpShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-continue-coastline',
    );

    await holdSelect(tester);
    expect(find.byKey(ruhPanelKey), findsNothing,
        reason: 'the panel waits for the key to be released');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsOneWidget);
    expect(find.byKey(ruhMoveButtonKey), findsOneWidget);
    expect(find.text('Move to Finished'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-move');
    expect(find.byKey(ruhWatchButtonKey), findsNothing,
        reason: 'the card plays itself');
    expect(find.byKey(ruhRateButtonKey), findsNothing,
        reason: 'no linked TV, no Rate');
    expect(find.text('Hide from home screen'), findsNothing);
    expect(find.byKey(coastlineCard), findsOneWidget,
        reason: 'the release pressed nothing');

    // The viewer presses the move and keeps holding: the move happens once,
    // on the release, and the panel closes with the card gone.
    await holdSelect(tester);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(find.byKey(coastlineCard), findsNothing);
    expect(find.byKey(coastlineHistory), findsOneWidget);
    expect(tester.takeException(), isNull,
        reason: 'revealing the removed card must not throw');
  });

  /// Down from the top of For You to Finished or moved on.
  Future<void> downToFinished(WidgetTester tester) async {
    for (var step = 0; step < 4; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      if (focused()?.startsWith('for-you-history-') ?? false) return;
    }
  }

  testWidgets(
      'Move back puts a moved card back in Continue Watching, and one its app '
      'no longer lists comes back first, held by Simple TV', (tester) async {
    await pumpShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await holdSelect(tester, repeats: 0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(coastlineHistory), findsOneWidget);

    await downToFinished(tester);
    expect(focused(), 'for-you-history-continue-coastline');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPlayButtonKey), findsOneWidget);
    expect(find.text('Opens The Long Way Home in Hulu'), findsOneWidget);
    expect(find.text('Move back'), findsOneWidget);
    expect(find.text('Puts it back in Continue Watching'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(focused(), 'ruh-play', reason: 'Play comes first');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(), 'ruh-move');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(find.byKey(coastlineHistory), findsNothing);
    expect(find.byKey(coastlineCard), findsOneWidget,
        reason: 'its app still lists it, so it is back');

    // The row's other card takes the focus: the fixture's own Finished card,
    // whose app lists no such row. It comes back all the same.
    expect(focused(), 'for-you-history-history-alpine');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(find.byKey(alpineHistory), findsNothing);
    expect(find.byKey(alpineKept), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(alpineKept)).dx,
      lessThan(tester.getTopLeft(find.byKey(coastlineCard)).dx),
      reason: 'first in Continue Watching',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Remove clears a card from Finished without putting it in Continue '
      'Watching; Play says so when nothing opened', (tester) async {
    final launcher = FixtureContentLauncher()..acceptsLinks = false;
    await pumpShell(tester, launcher: launcher);
    await downToFinished(tester);
    expect(focused(), 'for-you-history-history-alpine');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(launcher.launched, [Uri.parse('fixture-intent://history/alpine')]);
    expect(find.byKey(ruhPanelKey), findsOneWidget,
        reason: 'the app refused, and this TV has no search');
    expect(find.text('Could not open it on this TV'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(), 'ruh-move-2');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhPanelKey), findsNothing);
    expect(find.byKey(alpineHistory), findsNothing);
    expect(find.byKey(alpineKept), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
