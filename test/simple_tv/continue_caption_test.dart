// WHAT: the focused Continue card's caption is two lines, the title (22/700)
// and under it the episode and time left (18/500), as one block that may run
// past the card, up to two card slots, while it stays inside the row: from
// the card's left edge when there is room to the right, else from its right
// edge, extending left with both lines aligned right. Each line ends in its
// own ellipsis. The row stays short enough that For You at rest shows the
// whole app rail. Measured in Figtree, the typeface the TV draws.
// WHY: the caption used to share one line between the title and the time
// left, squeezed into the card; two lines read better and keep the title
// whole.
// USED BY: lib/simple_tv/presentation/cards/continue_card.dart,
// lib/simple_tv/presentation/pages/for_you_page.dart (the row height).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/fully_visible_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  const episode = 'S1 · E1 · 12 min left';
  const long = 'The Great British Baking Show: The Professionals';

  Future<void> pumpShell(WidgetTester tester, List<String> titles) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await loadFigtree(tester);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: _Episodes(titles),
          newArrivals: fixtures.newArrivals,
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

  Finder row() => find.descendant(
        of: find.byKey(const Key('shelf-continue-watching')),
        matching: find.byType(Scrollable),
      );

  /// [text] on card [index]: every card lays its caption out, focused or
  /// not, and the episode line reads the same on each.
  Finder onCard(int index, String text) => find.descendant(
        of: find.byKey(ValueKey('continue-episode-$index')),
        matching: find.text(text),
      );

  Rect card(WidgetTester tester, int index) =>
      tester.getRect(find.byKey(ValueKey('continue-episode-$index')));

  bool isCut(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(text).didExceedMaxLines;

  void expectInsideRow(WidgetTester tester, Finder text) {
    final rect = tester.getRect(text);
    final viewport = tester.getRect(row());
    expect(rect.left, greaterThanOrEqualTo(viewport.left - 0.5));
    expect(rect.right, lessThanOrEqualTo(viewport.right + 0.5));
  }

  /// The episode line sits under the title line, not beside it.
  void expectTwoLines(WidgetTester tester, Finder title, Finder time) {
    expect(tester.getRect(time).top,
        greaterThanOrEqualTo(tester.getRect(title).bottom - 0.5),
        reason: 'the time left is on its own line under the title');
  }

  Future<void> focus(WidgetTester tester, int index) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    for (var step = 0; step < index; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'for-you-continue-episode-$index',
    );
  }

  testWidgets('the first card shows title and time on two lines',
      (tester) async {
    await pumpShell(tester, ["Workin' Moms", 'The Gentlemen', 'Tires']);
    await focus(tester, 0);

    final title = onCard(0, "Workin' Moms");
    final time = onCard(0, episode);
    expect(isCut(tester, title), isFalse);
    expect(isCut(tester, time), isFalse);
    expectTwoLines(tester, title, time);
    expect(tester.getRect(title).left, closeTo(card(tester, 0).left, 1));
    expect(tester.getRect(time).left, closeTo(card(tester, 0).left, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long title runs past the card from its left edge',
      (tester) async {
    await pumpShell(tester, [long, 'The Gentlemen', 'Tires']);
    await focus(tester, 0);

    final title = onCard(0, long);
    expect(isCut(tester, title), isFalse, reason: 'the title is whole');
    expect(tester.getRect(title).left, closeTo(card(tester, 0).left, 1));
    expect(tester.getRect(title).right, greaterThan(card(tester, 0).right),
        reason: 'and runs past the card rather than being cut at its edge');
    expectTwoLines(tester, title, onCard(0, episode));
    expectInsideRow(tester, title);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card at the right edge aligns both lines to its right edge',
      (tester) async {
    // Wider than the room to the right of the last card (414 px), so the
    // block has to hang from the card's right edge.
    const longer = 'The Great British Baking Show: Holiday Specials';
    await pumpShell(tester, [
      "Workin' Moms",
      'The Gentlemen',
      'Tires',
      'Fleabag',
      'American Dad',
      'Severance',
      longer,
    ]);
    await focus(tester, 6);

    final title = onCard(6, longer);
    final time = onCard(6, episode);
    expect(isCut(tester, title), isFalse);
    expect(isCut(tester, time), isFalse);
    expectTwoLines(tester, title, time);
    final edge = card(tester, 6).right;
    expect(tester.getRect(title).right, closeTo(edge, 1),
        reason: 'no room to the right: the title ends at the card');
    expect(tester.getRect(time).right, closeTo(edge, 1),
        reason: 'and so does the time left, under it');
    expect(tester.getRect(title).left, lessThan(card(tester, 6).left),
        reason: 'the title extends left past the card');
    expectInsideRow(tester, title);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each line ends in its own ellipsis', (tester) async {
    const endless = 'The Great British Baking Show: The Professionals, '
        'the Holiday Specials and Every Extra Episode';
    await pumpShell(tester, [endless, 'Tires']);
    await focus(tester, 0);

    final title = onCard(0, endless);
    final time = onCard(0, episode);
    expect(isCut(tester, title), isTrue,
        reason: 'a title wider than two card slots ends in an ellipsis');
    expect(isCut(tester, time), isFalse,
        reason: 'while the time left on its own line stays whole');
    expectTwoLines(tester, title, time);
    expect(tester.getRect(title).width, closeTo(804, 1),
        reason: 'two card slots at most');
    expect(tester.takeException(), isNull);
  });

  testWidgets('For You at rest still shows the whole app rail', (tester) async {
    await pumpShell(tester, ["Workin' Moms", 'Tires']);
    final rail = tester.renderObject<RenderFullyVisibleShelf>(
      find.byKey(const Key('whole-shelf-for-you-apps')),
    );
    expect(rail.isFullyVisible, isTrue);
    expect(
      tester.getRect(find.byKey(const Key('whole-shelf-for-you-apps'))).bottom,
      lessThanOrEqualTo(1080),
    );
    expect(tester.takeException(), isNull);
  });
}

/// One episode per title, each with 12 minutes left, and artwork still on
/// its way so no title is also written on a card.
class _Episodes implements ContinueWatchingRepository {
  _Episodes(this.titles);

  final List<String> titles;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        for (var index = 0; index < titles.length; index++)
          ContinueWatchingItem(
            id: 'episode-$index',
            providerName: 'Provider',
            providerPackageName: 'provider.package',
            title: titles[index],
            playbackIntent: Uri.parse('fixture-intent://episode/$index'),
            artwork: ArtworkReference(
              primaryUri: Uri.parse('https://provider.example/$index.jpg'),
            ),
            seasonNumber: 1,
            episodeNumber: 1,
            position: const Duration(minutes: 30),
            duration: const Duration(minutes: 42),
          ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}
