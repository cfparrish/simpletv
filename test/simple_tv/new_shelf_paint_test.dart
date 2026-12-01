// WHAT: a shelf that scrolls back into view from above is painted. Every
// FullyVisibleShelf on New, For You and Apps reaches its page's viewport
// with no repaint boundary in between, so each scroll frame repaints it and
// it decides again whether it is whole on the screen. Two ways a New shelf
// came back blank on the TV are replayed and the screen's layers are read
// back: a long way down and back up (the shelves far above are rebuilt and
// first painted while crossing the top edge), and a list renamed while it
// was above the screen.
// WHY: FullyVisibleShelf hides a shelf that crosses the viewport's edge, and
// decides that when it paints. Inside a per-row repaint boundary, a row
// painted while crossing the edge kept an empty layer that later scroll
// frames only moved, so it stayed blank under the hero.
// USED BY: lib/simple_tv/presentation/pages/new_page.dart (the list's
// addRepaintBoundaries), lib/simple_tv/presentation/widgets/
// fully_visible_shelf.dart.

import 'dart:ui' as ui;

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/fully_visible_shelf.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  const size = Size(1920, 1080);

  Map<String, Object?> shelf(String id, String title) => sampleShelfJson(
        listId: 'list-$id',
        title: title,
        kind: 'user',
        items: [
          for (var index = 0; index < 3; index++)
            sampleItemJson(entryId: 'entry-$id-$index', title: '$title $index'),
        ],
      );

  List<Map<String, Object?>> threeShelves({String second = 'Next show'}) => [
        shelf('up-next', 'Up next'),
        shelf('next-show', second),
        shelf('next-movie', 'Next movie'),
      ];

  // Three Ruh shelves above the fixtures' three provider channels: six rows.
  Future<({FakeRuhClient client, CachedRuhShelvesRepository ruh})> pumpShell(
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore();
    secure.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final client = FakeRuhClient()
      ..feedAnswer =
          (_, __) => FeedUpdated(sampleFeed(shelves: threeShelves()));
    final ruh = CachedRuhShelvesRepository(
      client: client,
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
    return (client: client, ruh: ruh);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  /// The share of the pixels in [rect] that are near white, read back from
  /// the layers the screen holds now rather than from a fresh paint: a shelf
  /// whose layer was recorded empty reads as dark. In the test typeface every
  /// glyph is a solid block, so a painted shelf title is mostly ink.
  Future<double> inkShare(WidgetTester tester, Rect rect) async {
    RenderObject root = tester.renderObject(find.byType(SimpleTvScreen));
    while (root.parent != null) {
      root = root.parent!;
    }
    final layer = root.debugLayer! as OffsetLayer;
    final bytes = await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!;
    });
    var ink = 0;
    var total = 0;
    for (var y = rect.top.ceil(); y < rect.bottom.floor(); y++) {
      for (var x = rect.left.ceil(); x < rect.right.floor(); x++) {
        final offset = (y * size.width.toInt() + x) * 4;
        total++;
        if (bytes!.getUint8(offset) > 200 &&
            bytes.getUint8(offset + 1) > 200 &&
            bytes.getUint8(offset + 2) > 200) {
          ink++;
        }
      }
    }
    return ink / total;
  }

  Finder shelfTitle(String listId, String title) => find.descendant(
        of: find.byKey(Key('ruh-shelf-list-$listId')),
        matching: find.text(title),
      );

  void expectNoBoundaryAboveShelves(WidgetTester tester, String page) {
    final shelves = tester.renderObjectList<RenderFullyVisibleShelf>(
      find.byType(FullyVisibleShelf, skipOffstage: false),
    );
    expect(shelves, isNotEmpty, reason: '$page has shelves');
    for (final shelf in shelves) {
      RenderObject? node = shelf.parent;
      while (node != null && node is! RenderAbstractViewport) {
        expect(
          node.isRepaintBoundary,
          isFalse,
          reason: 'on $page a ${node.runtimeType} between a shelf and its '
              'viewport keeps the shelf from repainting as the page scrolls',
        );
        node = node.parent;
      }
      expect(node, isNotNull, reason: 'every shelf on $page sits in a page');
    }
  }

  testWidgets('no repaint boundary between a shelf and its page viewport',
      (tester) async {
    await pumpShell(tester);
    expectNoBoundaryAboveShelves(tester, 'For You');

    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    expectNoBoundaryAboveShelves(tester, 'New');

    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.byKey(const Key('apps-content')), findsOneWidget);
    expectNoBoundaryAboveShelves(tester, 'Apps');
  });

  testWidgets('a shelf that comes back from far above is painted',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    // Down to the fifth row: the first two leave the list's cache and are
    // rebuilt on the way back up.
    for (var row = 0; row < 5; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      startsWith('new-apple-first-look-'),
    );
    for (var row = 0; row < 3; row++) {
      await press(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-next-show-entry-next-show-0',
    );

    final title = shelfTitle('next-show', 'Next show');
    expect(
      tester.getTopLeft(title).dy,
      greaterThanOrEqualTo(606 - 0.5),
      reason: 'the shelf is back in its slot under the hero',
    );
    expect(await inkShare(tester, tester.getRect(title)), greaterThan(0.25),
        reason: 'and its title is on the screen, not an empty layer');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a shelf renamed while above the screen is painted on return',
      (tester) async {
    final shell = await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    for (var row = 0; row < 3; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-next-movie-entry-next-movie-0',
    );

    // The list above is renamed on the phone while it is off the screen.
    shell.client.feedAnswer = (_, __) => FeedUpdated(
          sampleFeed(
            version: 'v2',
            shelves: threeShelves(second: 'Next shows'),
          ),
        );
    await shell.ruh.refresh(force: true);
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-next-show-entry-next-show-0',
    );
    final title = shelfTitle('next-show', 'Next shows');
    expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(606 - 0.5));
    expect(await inkShare(tester, tester.getRect(title)), greaterThan(0.25),
        reason: 'the renamed shelf is painted, not an empty layer');
    expect(tester.takeException(), isNull);
  });
}
