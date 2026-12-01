// WHAT: the apps are their own icons in circles. The Apps page has
// six circles to a row, each app named under its circle; For You's row
// holds every app and shows the names only while the row has focus; a
// focused circle grows to 1.1 and wears the ink ring; an app's icon comes
// from the TV, and an app without one is its initial on its colour.
// WHY: every app is drawn with its own icon, in a circle like Google TV's
// apps row, rather than with a tile drawn for it.
// USED BY: lib/simple_tv/presentation/app_tiles.dart (AppIcon,
// AppCircle), lib/simple_tv/presentation/pages/apps_page.dart,
// lib/simple_tv/presentation/pages/for_you_page.dart.

import 'dart:convert';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpShell(
    WidgetTester tester, {
    AppIconSource? icons,
  }) async {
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
          systemServices: fixtures.systemServices,
          appChoice: fixtures.appChoice,
          appIcons: icons,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openApps(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apps-content')), findsOneWidget);
  }

  Finder inCircle(String appId, Finder matching) => find.descendant(
        of: find.byKey(ValueKey('app-fixture-$appId')),
        matching: matching,
      );

  testWidgets('the Apps page has six circles to a row, each named',
      (tester) async {
    await pumpShell(tester);
    await openApps(tester);

    final first =
        tester.getRect(find.byKey(const ValueKey('app-fixture-netflix')));
    final sixth =
        tester.getRect(find.byKey(const ValueKey('app-fixture-peacock')));
    final seventh =
        tester.getRect(find.byKey(const ValueKey('app-fixture-youtube')));
    expect(sixth.top, closeTo(first.top, 0.1));
    expect(seventh.top, greaterThan(first.bottom));
    expect(inCircle('netflix', find.text('Netflix')), findsOneWidget);
    expect(inCircle('spotify', find.text('Spotify')), findsOneWidget);
    expect(find.text('01'), findsNothing, reason: 'no place numbers');
    expect(tester.takeException(), isNull);
  });

  testWidgets("For You's row holds every app and names them while focused",
      (tester) async {
    await pumpShell(tester);
    expect(
      find.byKey(const ValueKey('for-you-app-fixture-spotify'),
          skipOffstage: false),
      findsOneWidget,
      reason: 'all eleven apps, not the first seven',
    );
    expect(find.byKey(const Key('app-name-fixture-netflix')), findsNothing,
        reason: 'no names while the row is not focused');

    // Down into Continue Watching, then down to the apps.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-name-fixture-netflix')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('app-name-fixture-netflix'))).bottom,
      lessThan(
        tester
            .getRect(find.byKey(const Key('whole-shelf-for-you-history')))
            .top,
      ),
      reason: "the names stay clear of the next row's title",
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a focused circle grows to 1.1 inside the ink ring',
      (tester) async {
    await pumpShell(tester);
    await openApps(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'apps-grid-0-fixture-netflix',
    );
    final scale = tester.widget<AnimatedScale>(
      inCircle('netflix', find.byType(AnimatedScale)),
    );
    expect(scale.scale, 1.1);
    expect(tester.takeException(), isNull);
  });

  testWidgets("an app's icon comes from the TV, else its initial",
      (tester) async {
    await pumpShell(tester, icons: _OneIcon('fixture.netflix'));
    await openApps(tester);
    expect(inCircle('netflix', find.byType(Image)), findsOneWidget);
    expect(inCircle('max', find.byType(Image)), findsNothing);
    expect(inCircle('max', find.text('M')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// An icon source with an icon for one package only.
class _OneIcon implements AppIconSource {
  _OneIcon(this.packageName);

  final String packageName;

  // A 1 x 1 PNG.
  static final _png = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  ));

  @override
  Uint8List? cached(InstalledApp app) =>
      app.packageName == packageName ? _png : null;

  @override
  Future<Uint8List?> load(InstalledApp app) async => cached(app);
}
