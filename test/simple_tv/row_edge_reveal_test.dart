// WHAT: walking a ten-card row Right past its edge and back Left, the
// focused card's ring (the card scaled about its centre by the focus scale,
// then grown by the ring's width) stays inside the row's viewport at every
// step. A card revealed toward an edge keeps the row's own content padding
// between itself and that edge, the room the last card has when the row is
// scrolled to its end.
// WHY: the reveal used to put the card's unscaled box flush with the edge,
// where the page clips; the 1.07 scale and the 4 px ring hung over it and
// the ring's outer side was cut off on the TV.
// USED BY: lib/simple_tv/presentation/remote_focus_controller.dart
// (_revealRowItem), lib/simple_tv/presentation/widgets/compact_shelf.dart
// (the row's content padding).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  // TvFocusSurface's defaults for a card.
  const focusScale = 1.07;
  const ringWidth = 4.0;
  const cards = 10;

  testWidgets('the ring stays inside the row, Right to the end and back',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore();
    secure.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final ruh = CachedRuhShelvesRepository(
      client: FakeRuhClient()
        ..feedAnswer = (_, __) => FeedUpdated(
              sampleFeed(
                shelves: [
                  sampleShelfJson(
                    listId: 'list-ten',
                    title: 'Ten',
                    kind: 'user',
                    items: [
                      for (var index = 0; index < cards; index++)
                        sampleItemJson(
                          entryId: 'entry-$index',
                          title: 'Title $index',
                        ),
                    ],
                  ),
                ],
              ),
            ),
      secureStore: secure,
      privateStore: InMemoryKeyValueStore(),
    );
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
          systemServices: FixtureSystemServices(),
          ruhShelves: ruh,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.descendant(
      of: find.byKey(const Key('ruh-shelf-list-ten')),
      matching: find.byType(Scrollable),
    );

    void expectRingInside(int index, String step) {
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'ruh-list-ten-entry-$index',
        reason: step,
      );
      final viewport = tester.getRect(row);
      final card = tester.getRect(
        find.byKey(ValueKey('ruh-title-list-ten-entry-$index')),
      );
      final ring = Rect.fromCenter(
        center: card.center,
        width: card.width * focusScale,
        height: card.height * focusScale,
      ).inflate(ringWidth);
      expect(ring.left, greaterThanOrEqualTo(viewport.left - 0.5),
          reason: '$step: card $index ring left of the row');
      expect(ring.right, lessThanOrEqualTo(viewport.right + 0.5),
          reason: '$step: card $index ring right of the row');
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expectRingInside(0, 'first card');

    for (var index = 1; index < cards; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expectRingInside(index, 'Right');
    }
    for (var index = cards - 2; index >= 0; index--) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expectRingInside(index, 'Left');
    }
    expect(tester.takeException(), isNull);
  });
}
