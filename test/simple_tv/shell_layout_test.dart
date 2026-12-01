import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/fully_visible_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> setViewport(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  Future<void> pumpShell(WidgetTester tester, Size size) async {
    await setViewport(tester, size);
    await tester.pumpWidget(
      SimpleTvApp(dependencies: createFixtureDependencies()),
    );
    await tester.pumpAndSettle();
  }

  void expectSeparated(WidgetTester tester, Key a, Key b) {
    final first = tester.getRect(find.byKey(a));
    final second = tester.getRect(find.byKey(b));
    expect(first.overlaps(second), isFalse, reason: '$a overlaps $b');
  }

  for (final size in const [Size(1920, 1080), Size(1280, 720)]) {
    testWidgets('top navigation stays clear at ${size.width.toInt()}p',
        (tester) async {
      await pumpShell(tester, size);

      expectSeparated(tester, clockPanelKey, settingsButtonKey);
      expectSeparated(tester, clockPanelKey, primaryNavigationKey);
      expectSeparated(tester, settingsButtonKey, primaryNavigationKey);
      expectSeparated(tester, quickSettingsButtonKey, primaryNavigationKey);
      expectSeparated(tester, quickSettingsButtonKey, settingsButtonKey);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'New stage stays clear and keeps a 16:9 fixture frame at '
        '${size.width.toInt()}p', (tester) async {
      await pumpShell(tester, size);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(find.byKey(newDetailStageKey), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(find.byKey(newDetailStageKey), findsOneWidget);
      expect(
        find.byKey(const Key('preview-available-arrival-coastline')),
        findsOneWidget,
      );
      expect(find.text('PREVIEW IN 2s'), findsOneWidget);
      expectSeparated(tester, clockPanelKey, newDetailStageKey);
      expectSeparated(tester, settingsButtonKey, newDetailStageKey);
      expectSeparated(tester, newDetailStageKey, primaryNavigationKey);

      final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
      expect(frame.width / frame.height, closeTo(16 / 9, 0.001));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('D-pad focus changes tabs without Select and Back returns',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-content')), findsOneWidget);
    expect(find.byKey(newDetailStageKey), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apps-content')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('for-you-content')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Down enters first card and vertical movement remembers columns',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-continue-coastline',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-continue-table',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-apps-fixture-prime-video',
    );
  });

  testWidgets('holding Left resets a shelf but repeated taps remain ordinary',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    for (var index = 0; index < 6; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-apps-fixture-apple-tv',
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-apps-fixture-hulu',
    );
    await tester.pump(const Duration(milliseconds: 760));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-apps-fixture-netflix',
    );
  });

  testWidgets('restored and reset horizontal focus is always onscreen',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    for (var index = 0; index < 6; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-continue-return',
    );
    var card = tester.getRect(
      find.byKey(const ValueKey('continue-continue-return')),
    );
    expect(card.left, greaterThanOrEqualTo(72));
    expect(card.right, lessThanOrEqualTo(1848));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 760));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-continue-coastline',
    );
    card = tester.getRect(
      find.byKey(const ValueKey('continue-continue-coastline')),
    );
    expect(card.left, greaterThanOrEqualTo(72));
    expect(card.right, lessThanOrEqualTo(1848));
  });

  testWidgets('holding Up returns to the current destination in the top bar',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 760));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'nav-forYou',
    );
    expect(find.byKey(const Key('for-you-content')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-newArrivals');
    expect(find.byKey(const Key('new-content')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    expect(find.byKey(const Key('for-you-content')), findsOneWidget);
  });

  testWidgets('New shows one complete shelf under the hero and the next peeks',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    final first = tester.renderObject<RenderFullyVisibleShelf>(
      find.byKey(const Key('whole-shelf-new-hulu-spotlight')),
    );
    final secondFinder =
        find.byKey(const Key('whole-shelf-new-apple-first-look'));
    final second = tester.renderObject<RenderFullyVisibleShelf>(secondFinder);
    final secondRect = tester.getRect(secondFinder);
    // The page is a lazy list: a shelf past the screen is built within the
    // cache extent but offstage, so the finder must look there.
    final third = tester.renderObject<RenderFullyVisibleShelf>(
      find.byKey(
        const Key('whole-shelf-new-disney-recommended'),
        skipOffstage: false,
      ),
    );

    // The hero takes the top of the screen; the focused shelf is whole and
    // the one after it is cut by the bottom edge, as designed.
    expect(first.isFullyVisible, isTrue);
    expect(second.isFullyVisible, isFalse);
    expect(second.isVisibleForPainting, isTrue);
    expect(secondRect.top, lessThan(1080));
    expect(secondRect.bottom, greaterThan(1080));
    expect(third.isVisibleForPainting, isFalse);
  });

  testWidgets('New anchors every focused shelf in the same vertical slot',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    // Offstage included: a shelf scrolled above the slot stays built but
    // out of view.
    final firstShelf = find.byKey(
      const Key('new-channel-hulu-spotlight'),
      skipOffstage: false,
    );
    final secondShelf = find.byKey(
      const Key('new-channel-apple-first-look'),
      skipOffstage: false,
    );
    final slot = tester.getTopLeft(firstShelf).dy;
    expect(
      tester.getTopLeft(secondShelf).dy,
      greaterThan(tester.getBottomLeft(firstShelf).dy),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(secondShelf).dy, closeTo(slot, 1));
    expect(tester.getBottomLeft(firstShelf).dy, lessThanOrEqualTo(606));
    expect(
      tester
          .renderObject<RenderFullyVisibleShelf>(
            find.byKey(
              const Key('whole-shelf-new-hulu-spotlight'),
              skipOffstage: false,
            ),
          )
          .isFullyVisible,
      isFalse,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(firstShelf).dy, closeTo(slot, 1));
  });

  testWidgets('For You re-anchors rows in one stable vertical slot',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    final continueShelf = find.byKey(const Key('shelf-continue-watching'));
    final appsShelf = find.byKey(const Key('shelf-for-you-apps'));
    final historyShelf = find.byKey(const Key('shelf-history'));
    final slot = tester.getTopLeft(continueShelf).dy;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(appsShelf).dy, closeTo(slot, 1));
    expect(
      tester
          .renderObject<RenderFullyVisibleShelf>(
            find.byKey(const Key('whole-shelf-for-you-continue')),
          )
          .isFullyVisible,
      isFalse,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(historyShelf).dy, closeTo(slot, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(appsShelf).dy, closeTo(slot, 1));
  });

  testWidgets('Apps uses complete six-circle rows', (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    final first = tester.getRect(
      find.byKey(const ValueKey('app-fixture-netflix')),
    );
    final sixth = tester.getRect(
      find.byKey(const ValueKey('app-fixture-peacock')),
    );
    final seventh = tester.getRect(
      find.byKey(const ValueKey('app-fixture-youtube')),
    );
    expect(first.top, closeTo(sixth.top, 0.1));
    expect(seventh.top, greaterThan(first.bottom));
  });

  testWidgets('Apps keeps Right focus on its final tile', (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    for (var press = 0; press < 4; press++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pumpAndSettle();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'apps-grid-1-fixture-spotify',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'apps-grid-1-fixture-spotify',
    );
  });

  testWidgets('Apps keeps its grid still while every row fits the screen',
      (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('app-fixture-netflix'));
    final second = find.byKey(const ValueKey('app-fixture-youtube'));
    final firstTop = tester.getTopLeft(first).dy;
    final secondTop = tester.getTopLeft(second).dy;
    expect(firstTop, closeTo(190, 1), reason: 'the grid starts at 190');
    expect(tester.getBottomLeft(second).dy, lessThan(1080),
        reason: 'eleven apps fit in two rows');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        'apps-grid-1-fixture-youtube');
    expect(tester.getTopLeft(first).dy, closeTo(firstTop, 1));
    expect(tester.getTopLeft(second).dy, closeTo(secondTop, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, closeTo(firstTop, 1));
  });

  testWidgets('the clock stays top left across a resume', (tester) async {
    await pumpShell(tester, const Size(1920, 1080));
    final initialTop = tester.getTopLeft(find.byKey(clockPanelKey)).dy;
    expect(initialTop, closeTo(46, 1));
    expect(tester.getTopLeft(find.byKey(clockPanelKey)).dx, closeTo(72, 1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byKey(clockPanelKey)).dy, initialTop);
  });
  // Resume and Home-button behaviour is covered by return_behaviour_test.dart.
}
