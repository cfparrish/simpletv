import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> capture(
    WidgetTester tester,
    HomeDestination destination,
    String golden, {
    bool enterContent = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: createFixtureDependencies(),
        initialDestination: destination,
        fixedNow: DateTime(2026, 10, 20, 19, 42),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    if (enterContent) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    } else if (destination == HomeDestination.newArrivals) {
      // Exercise one content round-trip so asynchronous asset image streams
      // have produced their first frame while leaving the nav selected.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    // Asset pictures load through real I/O, off the test's fake clock. Let
    // it run in short real-time steps until no picture is still loading and
    // no frame is pending, then paint once more, so the picture the last key
    // asked for (the hero's) is in the capture. Bounded, so a picture that
    // never arrives fails the golden instead of hanging the test.
    for (var step = 0;
        step < 100 &&
            (imageCache.pendingImageCount > 0 ||
                tester.binding.hasScheduledFrame);
        step++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(imageCache.pendingImageCount, 0,
        reason: 'every picture on the screen has arrived');

    await expectLater(
      find.byType(SimpleTvScreen),
      matchesGoldenFile('goldens/$golden.png'),
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('New focused detail composition', (tester) async {
    await capture(
      tester,
      HomeDestination.newArrivals,
      'new_1920x1080',
      enterContent: true,
    );
  });

  testWidgets('New TV landing composition', (tester) async {
    await capture(
      tester,
      HomeDestination.newArrivals,
      'new_landing_1920x1080',
    );
  });

  testWidgets('For You TV composition', (tester) async {
    await capture(tester, HomeDestination.forYou, 'for_you_1920x1080');
  });

  testWidgets('Apps complete-row composition', (tester) async {
    await capture(
      tester,
      HomeDestination.apps,
      'apps_1920x1080',
      enterContent: true,
    );
  });
}
