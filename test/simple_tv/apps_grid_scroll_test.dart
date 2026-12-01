// WHAT: the Apps grid with more rows than fit the screen: Down through the
// rows scrolls the grid so the focused row is whole on the screen, and Up
// brings the first row back.
// WHY: the still grid is the rule only while every row fits; twenty-four
// apps make four rows of six circles, and the fourth starts below the
// screen.
// USED BY: lib/simple_tv/presentation/pages/apps_page.dart,
// lib/simple_tv/presentation/remote_focus_controller.dart (_anchorRow).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a fourth row scrolls into view on Down and the first on Up',
      (tester) async {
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
          installedApps: _ManyApps(),
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
        FocusManager.instance.primaryFocus?.debugLabel, 'apps-grid-0-many-0');

    final first = find.byKey(const ValueKey('app-many-0'), skipOffstage: false);
    final last = find.byKey(const ValueKey('app-many-18'), skipOffstage: false);
    final firstTop = tester.getTopLeft(first).dy;
    expect(tester.getRect(last).bottom, greaterThan(1080),
        reason: 'the fourth row runs off the bottom of the screen');

    for (var row = 1; row <= 3; row++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'apps-grid-3-many-18',
    );
    final lastRect = tester.getRect(last);
    expect(lastRect.top, greaterThanOrEqualTo(178 - 1),
        reason: 'the focused row sits below the top bar');
    expect(lastRect.bottom, lessThanOrEqualTo(1080),
        reason: 'and is whole on the screen');
    expect(tester.getTopLeft(first).dy, lessThan(firstTop),
        reason: 'the grid scrolled up to make room');

    for (var row = 1; row <= 3; row++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    expect(
        FocusManager.instance.primaryFocus?.debugLabel, 'apps-grid-0-many-0');
    final firstRect = tester.getRect(first);
    expect(firstRect.top, greaterThanOrEqualTo(178 - 1));
    expect(firstRect.bottom, lessThanOrEqualTo(1080));
    expect(tester.takeException(), isNull);
  });
}

class _ManyApps implements InstalledAppsRepository {
  @override
  Future<List<InstalledApp>> loadApprovedApps() async => [
        for (var index = 0; index < 24; index++)
          InstalledApp(
            id: 'many-$index',
            label: 'App $index',
            accentColor: 0xFF203040 + index,
          ),
      ];
}
