// WHAT: on New, a Down or Up that targets a row always ends with focus in
// that row: walking eight provider rows down, back up and down again lands
// in each row in turn, and Down from the top bar reaches the first row after
// the page was left far down. A row that is not built is scrolled into the
// page first, and a card that is not built is scrolled into its row first.
// WHY: New builds only the rows near the screen, and a row's cards only near
// its viewport. A card built once and later dropped keeps a stale context on
// its focus node, and a request on that node was silently deferred while the
// key counted as handled: the press did nothing, and every press after it.
// That is the stuck Down seen in the provider rows on the TV.
// USED BY: lib/simple_tv/presentation/remote_focus_controller.dart
// (focusRowItem, rowScrollController).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: _ManyChannels(),
          installedApps: fixtures.installedApps,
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
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  void expectInRow(int row, String step) => expect(
        focused(),
        startsWith('new-c$row-'),
        reason: '$step should land in row $row',
      );

  testWidgets('every Down and Up on New lands in the row it targets',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expectInRow(0, 'Down from the top bar');

    for (var row = 1; row < rowsInFixture; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      expectInRow(row, 'Down');
    }
    for (var row = rowsInFixture - 2; row >= 0; row--) {
      await press(tester, LogicalKeyboardKey.arrowUp);
      expectInRow(row, 'Up');
    }
    for (var row = 1; row < rowsInFixture; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      expectInRow(row, 'Down again');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Down from the top bar reaches the first row from far down',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    for (var row = 0; row < 7; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expectInRow(6, 'the walk down');

    // Holding Up returns to the top bar and leaves the page where it was.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 760));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(), 'nav-newArrivals');

    await press(tester, LogicalKeyboardKey.arrowDown);
    expectInRow(0, 'Down from the top bar');
    expect(tester.takeException(), isNull);
  });
}

class _ManyChannels implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => [
        for (var row = 0; row < rowsInFixture; row++)
          ArrivalChannel(
            id: 'c$row',
            providerName: 'Provider $row',
            title: 'Channel $row',
            items: [
              for (var item = 0; item < itemsInFixture; item++)
                ArrivalItem(
                  id: 'r${row}i$item',
                  providerName: 'Provider $row',
                  channelTitle: 'Channel $row',
                  title: 'Program $row.$item',
                  description: 'A program.',
                  playbackIntent:
                      Uri.parse('fixture-intent://new/r${row}i$item'),
                  artwork: const ArtworkReference(),
                ),
            ],
          ),
      ];
}

const rowsInFixture = 8;
const itemsInFixture = 12;
