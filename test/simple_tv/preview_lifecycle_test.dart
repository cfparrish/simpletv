// WHAT: the New destination's motion preview and the app lifecycle: the
// two-second dwell that starts a preview is cancelled when Select opens an app
// from the launcher and when the launcher leaves the front, so no preview
// starts under the app that is now playing.
// WHY: reproduced on the TV: pressing Select on a New card within the dwell
// opened the app and, two seconds later, the launcher's preview started with
// sound underneath it.
// USED BY: lib/simple_tv/presentation/home_screen.dart
// (_NewDetailExperienceState, _launch).
//
// How a started preview is observed: the test host has no video_player
// implementation, so a preview that does start fails to initialize and the
// stage shows "Preview unavailable" on its next build. The first test proves
// that signal appears when nothing cancels the dwell; the others prove it does
// not after a launch or a pause.

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const unavailable = 'Preview unavailable';

  late SimpleTvDependencies dependencies;

  Future<void> pumpShell(WidgetTester tester) =>
      tester.pumpWidget(SimpleTvApp(dependencies: dependencies));

  Future<void> focusPreviewCard(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    dependencies = SimpleTvDependencies(
      continueWatching: fixtures.continueWatching,
      newArrivals: fixtures.newArrivals,
      installedApps: fixtures.installedApps,
      localHistory: fixtures.localHistory,
      deviceHistory: fixtures.deviceHistory,
      artwork: fixtures.artwork,
      background: fixtures.background,
      settings: _PreviewSettingsRepository(),
      launcher: fixtures.launcher,
      diagnostics: fixtures.diagnostics,
    );
    await pumpShell(tester);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    expect(
      find.byKey(const Key('preview-available-arrival-coastline')),
      findsOneWidget,
    );
    expect(find.text(unavailable), findsNothing);
  }

  // Lets the dwell elapse, then rebuilds the shell so the stage reflects
  // whatever the preview did meanwhile.
  Future<void> elapseDwellAndRebuild(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await pumpShell(tester);
    await tester.pump();
  }

  testWidgets('an undisturbed dwell starts the preview', (tester) async {
    await focusPreviewCard(tester);

    await elapseDwellAndRebuild(tester);

    expect(find.text(unavailable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Select opening an app cancels the dwell', (tester) async {
    await focusPreviewCard(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await elapseDwellAndRebuild(tester);

    expect(find.text(unavailable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the launcher leaving the front cancels the dwell',
      (tester) async {
    await focusPreviewCard(tester);
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await elapseDwellAndRebuild(tester);

    expect(find.text(unavailable), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _PreviewSettingsRepository implements SettingsRepository {
  @override
  Future<void> saveSessionTurn(int turn) async {}

  @override
  Future<void> saveBackgroundSource(BackgroundSource source) async {}

  @override
  Future<void> saveLastPicture(String key) async {}

  @override
  Future<LauncherSettings> loadSettings() async => const LauncherSettings(
        motionPreviewsEnabled: true,
        approvedServiceIds: [],
      );
}
