// WHAT: where the launcher is after it comes back: a lifecycle resume keeps
// the destination, row and card (and the page's scroll) the viewer left; the
// platform's "already home" signal (Home pressed while the launcher is in
// front) and its "opened" signal (the launcher brought to the front from
// outside, or after the screen went off or the screensaver ran, rather than
// returned to from something it started) both land on For You at the top
// with the destination focused and close anything open over the page; a
// resume refresh that removes the focused card puts focus on the row's
// remembered position, or on the destination when the row itself is gone.
// WHY: coming back from Netflix must land on the card that opened it, while
// Home on the home screen, opening the launcher from outside and waking the
// television must mean "For You, at the top".
// USED BY: lib/simple_tv/presentation/home_screen.dart (_resumeInPlace,
// _returnToForYouTop, _recoverLostFocus),
// android/app/src/main/java/io/github/cfparrish/simpletv/MainActivity.java
// (onNewIntent and onResume emit the signals) and Landing.java (the rule).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<StreamController<String>> pumpShell(
    WidgetTester tester, {
    ContinueWatchingRepository? continueWatching,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final homeIntents = StreamController<String>();
    addTearDown(homeIntents.close);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: continueWatching ?? fixtures.continueWatching,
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
          homeIntents: homeIntents.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return homeIntents;
  }

  void resume(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  // Focus changes apply between frames, so each key gets its own settle.
  Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('a resume keeps the New destination, row and card',
      (tester) async {
    await pumpShell(tester);
    await press(tester, [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
    ]);
    const card = 'new-apple-first-look-arrival-archive';
    expect(FocusManager.instance.primaryFocus?.debugLabel, card);
    expect(find.byKey(newDetailStageKey), findsOneWidget);

    resume(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('new-content')), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, card);
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a resume keeps the For You row and its scroll position',
      (tester) async {
    await pumpShell(tester);
    final continueShelf = find.byKey(const Key('shelf-continue-watching'));
    final initialTop = tester.getTopLeft(continueShelf).dy;
    for (var step = 0; step < 3; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.pumpAndSettle();
    const card = 'for-you-history-history-alpine';
    expect(FocusManager.instance.primaryFocus?.debugLabel, card);
    final scrolledTop = tester.getTopLeft(continueShelf).dy;
    expect(scrolledTop, lessThan(initialTop));

    resume(tester);
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus?.debugLabel, card);
    expect(tester.getTopLeft(continueShelf).dy, closeTo(scrolledTop, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '"already home" returns to For You at the top and closes Settings',
      (tester) async {
    final homeIntents = await pumpShell(tester);
    final continueShelf = find.byKey(const Key('shelf-continue-watching'));
    final initialTop = tester.getTopLeft(continueShelf).dy;

    await press(tester, [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]);
    expect(find.byKey(const Key('new-content')), findsOneWidget);

    // Open Settings from the content: hold Up to the top bar, Up again to
    // the glyph, Select.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 760));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-newArrivals');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(settingsScreenKey), findsOneWidget);

    homeIntents.add('alreadyHome');
    await tester.pumpAndSettle();

    expect(find.byKey(settingsScreenKey), findsNothing);
    expect(find.byKey(const Key('for-you-content')), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    expect(tester.getTopLeft(continueShelf).dy, closeTo(initialTop, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'opened from outside (or after the screen went off) lands on For You '
      'at the top', (tester) async {
    final homeIntents = await pumpShell(tester);
    final continueShelf = find.byKey(const Key('shelf-continue-watching'));
    final initialTop = tester.getTopLeft(continueShelf).dy;
    await press(tester, [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
    ]);
    expect(find.byKey(const Key('new-content')), findsOneWidget);

    // The platform resumes the launcher and says it was opened rather than
    // returned to: nothing it started is what the viewer is coming back
    // from.
    resume(tester);
    homeIntents.add('opened');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('for-you-content')), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    expect(tester.getTopLeft(continueShelf).dy, closeTo(initialTop, 1));
    expect(find.byKey(newDetailStageKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a refresh that removes the focused card keeps the row focused',
      (tester) async {
    final repository = _ShrinkingContinueWatchingRepository();
    await pumpShell(tester, continueWatching: repository);
    await press(tester, [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
    ]);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-item-b',
    );

    repository.items = ['item-a', 'item-c'];
    resume(tester);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-item-c',
      reason: 'the row\'s remembered column, clamped to what is left',
    );

    repository.items = const [];
    resume(tester);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou',
        reason: 'the whole row went away');
    expect(tester.takeException(), isNull);
  });
}

class _ShrinkingContinueWatchingRepository
    implements ContinueWatchingRepository {
  List<String> items = const ['item-a', 'item-b', 'item-c'];

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        for (final id in items)
          ContinueWatchingItem(
            id: id,
            providerName: 'Provider',
            providerPackageName: 'provider.package',
            title: 'Title $id',
            playbackIntent: Uri.parse('fixture-intent://continue/$id'),
            artwork: const ArtworkReference(),
          ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}
