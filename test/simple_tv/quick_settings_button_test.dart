// WHAT: the header's TV quick settings glyph sits left of Settings, the
// same size and on the same line. Up from the top bar reaches Settings,
// Left moves to the TV glyph and Right back, Down returns to the current
// destination, and Up or Left on the TV glyph stay put. Select asks the
// platform for the TV's quick settings, and a TV that cannot open them
// says so.
// WHY: the TV's own picture, sound and input settings one press from the
// home screen, next to the launcher's own Settings.
// USED BY: lib/simple_tv/presentation/chrome/header_overlay.dart,
// lib/simple_tv/presentation/remote_focus_controller.dart
// (handleQuickSettingsKey, handleSettingsKey),
// lib/simple_tv/presentation/home_screen.dart.

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/chrome/header_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<FixtureSystemServices> pumpShell(
    WidgetTester tester, {
    bool available = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    final services = FixtureSystemServices(settingsAvailable: available);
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
          systemServices: services,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  // Focus changes apply between frames, so each key gets its own settle.
  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('sits left of Settings on the same line', (tester) async {
    await pumpShell(tester);
    final quick = tester.getRect(find.byKey(quickSettingsButtonKey));
    final settings = tester.getRect(find.byKey(settingsButtonKey));
    expect(quick.size, settings.size);
    expect(quick.top, settings.top);
    expect(settings.left - quick.right, closeTo(SettingsGlyphSlot.gap, 0.5));
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the remote reaches it from Settings and leaves it',
      (tester) async {
    await pumpShell(tester);
    expect(focused(), 'nav-forYou');
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'settings-button');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'quick-settings-button');
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'quick-settings-button', reason: 'Up and Left stay');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'settings-button');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'nav-forYou');
  });

  testWidgets('Select opens the TV quick settings', (tester) async {
    final services = await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.select);
    expect(services.quickSettingsOpened, 1);
    expect(services.settingsOpened, 0);
  });

  testWidgets('a TV that cannot open them says so', (tester) async {
    await pumpShell(tester, available: false);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.select);
    expect(
      find.text('Could not open TV settings on this television.'),
      findsOneWidget,
    );
  });
}
