// WHAT: Settings driven by the remote, as the design lays it out: Up from the
// top bar reaches the header's Settings glyph, Select opens Settings with
// the list on the left and the focused row's body on the right, Up and Down
// move between rows (Background among them), Select or Right enters
// the body's button and Left or
// Back returns to the list, the Ruh account connects in the body (code,
// steps, waiting, then the name and Done) and disconnects with an inline
// confirm, Diagnostics opens its dialog with a Ruh section, TV settings
// asks the platform and says when it cannot open, About shows the credits
// in two columns, and Back from the list closes Settings onto the glyph. A
// build without Ruh configuration has no Ruh row and no Ruh diagnostics.
// WHY: the screen replaces the old Diagnostics button and is the only place
// the viewer links or unlinks the television; every step must work with a
// D-pad.
// USED BY: lib/simple_tv/presentation/settings_screen.dart,
// lib/simple_tv/presentation/home_screen.dart (_showSettings, the glyph).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_background.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_screen.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  Future<void> pumpShell(
    WidgetTester tester, {
    RuhShelvesRepository? ruh,
    FixtureSystemServices? services,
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
          systemServices: services ?? FixtureSystemServices(),
          ruhShelves: ruh,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ({
    CachedRuhShelvesRepository ruh,
    FakeRuhClient client,
    InMemoryKeyValueStore secure,
  }) repository({bool linked = false, String? name}) {
    final secure = InMemoryKeyValueStore();
    final files = InMemoryKeyValueStore();
    if (linked) {
      secure.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
      if (name != null) {
        files.values[CachedRuhShelvesRepository.linkFile] = '{"name":"$name"}';
      }
    }
    final client = FakeRuhClient();
    return (
      ruh: CachedRuhShelvesRepository(
        client: client,
        secureStore: secure,
        privateStore: files,
      ),
      client: client,
      secure: secure,
    );
  }

  Future<void> openSettings(WidgetTester tester) async {
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-button');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(settingsScreenKey), findsOneWidget);
  }

  // Focus changes apply between frames, so each key gets its own settle.
  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('Up reaches Settings, About shows the credits, Back closes it',
      (tester) async {
    await pumpShell(tester, ruh: repository().ruh);
    await openSettings(tester);
    expect(find.text('Ruh account'), findsNWidgets(2),
        reason: 'the row and the body title');
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.text('Diagnostics'), findsOneWidget);
    expect(find.text('TV settings'), findsOneWidget);
    expect(find.text('About and credits'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-ruh');

    // Down walks the list; the body follows the focused row.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.byKey(backgroundSettingsPageKey), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text('Select to open'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text("Opens this television's own settings."), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(
        FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-about');
    expect(find.byKey(aboutPageKey), findsOneWidget);
    expect(find.text('Simple TV 0.1.0'), findsOneWidget);
    expect(find.text(tmdbNotice), findsOneWidget);
    expect(find.image(const AssetImage(tmdbLogoAsset)), findsOneWidget);
    expect(find.text(justWatchCredit), findsOneWidget);
    expect(find.text(copyrightNotice), findsOneWidget);
    expect(copyrightNotice, contains('ABSOLUTELY NO WARRANTY'));
    expect(find.text(licenseNotice), findsOneWidget);
    expect(licenseNotice, contains('github.com/cfparrish/simpletv'));
    expect(
      find.text(
        'Based on FLauncher by Étienne Fesser and LTvLauncher by LeanBitLab',
      ),
      findsOneWidget,
    );
    // Each body line says what the section heading above it does not.
    expect(find.text('BACKGROUND'), findsOneWidget);
    expect(
      find.text('Albert Bierstadt and J. M. W. Turner, public domain'),
      findsOneWidget,
    );
    expect(find.textContaining('Background:'), findsNothing);
    expect(find.text('TYPEFACE'), findsOneWidget);
    expect(find.text(figtreeCredit), findsOneWidget);
    expect(figtreeCredit, startsWith('Figtree. Copyright 2022'));
    expect(figtreeCredit, contains('SIL Open Font License'));
    expect(find.textContaining('Typeface:'), findsNothing);
    expect(find.text('Shelves marked Ruh come from your Ruh account.'),
        findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-about',
        reason: 'the last row is the end of the list');

    // Back from the list closes Settings onto the glyph.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(settingsScreenKey), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-button');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    expect(find.byKey(const Key('for-you-content')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Connect shows the code, waits for the phone, then the name',
      (tester) async {
    final harness = repository();
    harness.client.pollAnswers.addAll([
      () => const LinkPending(),
      () => const LinkApproved('Living room'),
    ]);
    await pumpShell(tester, ruh: harness.ruh);
    await openSettings(tester);

    // Select on the row moves into the body's Connect button.
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byKey(ruhAccountPageKey), findsOneWidget);
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.byKey(ruhConnectButtonKey), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-body');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    // The link body animates while it waits, so settle by hand from here on.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(ruhLinkPageKey), findsOneWidget);
    expect(find.text('Connect Ruh'), findsOneWidget);
    expect(find.byKey(ruhLinkCodeKey), findsOneWidget);
    expect(find.text('ABCD-EFGH'), findsOneWidget);
    expect(find.text('Waiting for your phone'), findsOneWidget);
    expect(find.textContaining('Code expires in'), findsOneWidget);
    expect(find.text('Open Ruh on your phone'), findsOneWidget);
    expect(find.text('Go to Me, open the menu, then TV'), findsOneWidget);
    expect(find.text('Choose Connect a TV and enter the code'), findsOneWidget);
    expect(find.text('Back to cancel'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-link',
        reason: 'the body holds the remote while it waits');

    // Arrows do nothing while waiting; the list does not take the remote.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-link');

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('ABCD-EFGH'), findsOneWidget,
        reason: 'still pending after the first poll');
    expect(harness.ruh.isLinked, isFalse);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    expect(find.text('Connected'), findsNWidgets(2),
        reason: 'the body title and the status line');
    expect(find.text('Living room'), findsOneWidget);
    expect(find.text('Waiting for your phone'), findsNothing);
    expect(harness.ruh.isLinked, isTrue);
    expect(harness.secure.values[CachedRuhShelvesRepository.secretKey],
        'secret-1');
    expect(find.text('Back to return'), findsOneWidget);

    // Done is focused; it returns to the account body, now connected, with
    // the Disconnect button focused.
    expect(find.byKey(ruhLinkDoneButtonKey), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ruh-link-button');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(ruhLinkPageKey), findsNothing);
    expect(find.byKey(ruhAccountPageKey), findsOneWidget);
    expect(find.text('Living room'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.textContaining('Lists updated'), findsOneWidget,
        reason: 'the link fetched the feed at once');
    expect(find.byKey(ruhDisconnectButtonKey), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-body');

    // Disconnect asks first, then forgets the link.
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Disconnect this TV?'), findsOneWidget);
    expect(find.byKey(ruhConfirmDisconnectButtonKey), findsOneWidget);
    expect(find.byKey(ruhKeepButtonKey), findsOneWidget);
    expect(harness.ruh.isLinked, isTrue);

    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Not connected'), findsOneWidget);
    expect(harness.ruh.isLinked, isFalse);
    expect(harness.secure.values, isEmpty);

    // Back from the body returns to the list; Settings stays.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(settingsScreenKey), findsOneWidget);
    expect(find.text('Not connected'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-ruh');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the link body stops polling while the launcher is away',
      (tester) async {
    final harness = repository();
    await pumpShell(tester, ruh: harness.ruh);
    await openSettings(tester);
    await press(tester, LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(ruhLinkPageKey), findsOneWidget);
    expect(harness.client.calls, ['start']);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(harness.client.calls, ['start'],
        reason: 'nothing is polled while another app is in front');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(harness.client.calls, ['start', 'poll:secret-1'],
        reason: 'coming back polls at once');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(harness.client.calls, hasLength(3),
        reason: 'and the regular interval continues');
    expect(find.text('ABCD-EFGH'), findsOneWidget);

    // Back cancels the link and returns to the account body.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(ruhLinkPageKey), findsNothing);
    expect(find.byKey(ruhAccountPageKey), findsOneWidget);
    expect(find.byKey(settingsScreenKey), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-ruh');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Keep leaves a linked TV connected', (tester) async {
    final harness = repository(linked: true, name: 'Den');
    await pumpShell(tester, ruh: harness.ruh);
    await openSettings(tester);
    expect(find.text('Den'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.select);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-body');
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Disconnect this TV?'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-keep');
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Disconnect this TV?'), findsNothing);
    expect(find.byKey(ruhDisconnectButtonKey), findsOneWidget);
    expect(harness.ruh.isLinked, isTrue);

    // Left from the button returns to the list.
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-row-ruh');
  });

  testWidgets('Diagnostics inside Settings carries the Ruh section',
      (tester) async {
    final harness = repository(linked: true, name: 'Den');
    await pumpShell(tester, ruh: harness.ruh);
    await openSettings(tester);

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Read-only TV diagnostics'), findsOneWidget);
    expect(find.text('connected as Den'), findsOneWidget);
    expect(find.text('1 shelf(s), 2 item(s)'), findsOneWidget);
    expect(find.text('none'), findsOneWidget, reason: 'no error so far');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Read-only TV diagnostics'), findsNothing);
    expect(find.byKey(settingsScreenKey), findsOneWidget);
  });

  testWidgets('without Ruh configuration there is no Ruh row anywhere',
      (tester) async {
    final services = FixtureSystemServices(settingsAvailable: false);
    await pumpShell(tester, services: services);
    await openSettings(tester);
    expect(find.text('Ruh account'), findsNothing);
    expect(find.byKey(settingsRowKey('ruh')), findsNothing);
    expect(find.text('Shelves marked Ruh come from your Ruh account.'),
        findsNothing);

    // Background is the first row and holds focus; Diagnostics follows.
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        'settings-row-background');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        'settings-row-diagnostics');
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(services.settingsOpened, 1);
    expect(find.text('Settings are not available on this TV'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text('Read-only TV diagnostics'), findsOneWidget);
    expect(find.text('Connection'), findsNothing);
    expect(find.text('OEM EPG read'), findsNothing);
  });
}
