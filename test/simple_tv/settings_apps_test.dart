// WHAT: Settings, Apps with the remote. Right from Settings' list
// enters the shown apps; Select moves a shown app to the other list and an
// other app to the end of the shown list, saving each change and telling
// the home screen; Left and Right cross between the lists and Left from the
// shown list returns to Settings' list; holding Select picks a shown app
// up, Up and Down move it, and Select or Back puts it down and saves the
// new order, as does Settings closing while it is picked up.
// WHY: Settings is where the viewer picks which of the TV's apps Simple TV
// shows, and in what order.
// USED BY: lib/simple_tv/presentation/settings_apps.dart,
// lib/simple_tv/presentation/settings_screen.dart (the Apps row).

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_apps.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FixtureInstalledAppsRepository apps;
  late int saves;

  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    apps = FixtureInstalledAppsRepository();
    saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTvTheme(),
        home: SettingsScreen(
          ruh: null,
          systemServices: FixtureSystemServices(),
          onShowDiagnostics: () async {},
          appChoice: apps,
          onAppsChanged: () async => saves++,
          fixedNow: DateTime(2026, 11, 18, 21, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(appsSettingsPageKey), findsOneWidget,
        reason: 'Apps is the first row without Ruh');
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<List<String>> shownIds() async =>
      [for (final app in await apps.loadApprovedApps()) app.id];

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> hold(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
  }

  testWidgets('Select moves apps between the lists and saves at once',
      (tester) async {
    await pumpSettings(tester);
    expect(find.text('ON YOUR HOME SCREEN · 11'), findsOneWidget);
    expect(find.text('ALSO ON THIS TV · 3'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'apps-settings-shown-fixture-netflix');

    await press(tester, LogicalKeyboardKey.select);
    expect(await shownIds(), isNot(contains('fixture-netflix')));
    expect(find.byKey(const Key('other-app-fixture-netflix')), findsOneWidget);
    expect(focused(), 'apps-settings-shown-fixture-prime-video',
        reason: 'focus stays in place, on the next app');
    expect(saves, 1);

    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'apps-settings-other-fixture-crunchyroll');
    await press(tester, LogicalKeyboardKey.select);
    expect((await shownIds()).last, 'fixture-crunchyroll',
        reason: 'an added app goes to the end');
    expect(focused(), 'apps-settings-other-fixture-netflix');
    expect(saves, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Left from the shown apps returns to Settings\' list',
      (tester) async {
    await pumpSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'apps-settings-shown-fixture-prime-video');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'settings-row-apps');
  });

  testWidgets('holding Select picks an app up, Up and Down move it',
      (tester) async {
    await pumpSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await hold(tester);
    expect(find.textContaining('move Netflix'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'apps-settings-shown-fixture-netflix',
        reason: 'focus travels with the app');
    expect(saves, 0, reason: 'nothing saved while it moves');

    await press(tester, LogicalKeyboardKey.select);
    expect((await shownIds()).take(3),
        ['fixture-prime-video', 'fixture-max', 'fixture-netflix']);
    expect(saves, 1);
    expect(find.textContaining('move Netflix'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back puts a moving app down and keeps Settings open',
      (tester) async {
    await pumpSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await hold(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(appsSettingsPageKey), findsOneWidget);
    expect(find.textContaining('move Netflix'), findsNothing);
    expect(
        (await shownIds()).take(2), ['fixture-prime-video', 'fixture-netflix']);
    expect(saves, 1);
  });

  testWidgets('closing Settings with an app picked up keeps its new place',
      (tester) async {
    await pumpSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await hold(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);

    // Home, or the screen going off, takes Settings away mid-move.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(
        (await shownIds()).take(2), ['fixture-prime-video', 'fixture-netflix']);
    expect(saves, 1);
  });
}
