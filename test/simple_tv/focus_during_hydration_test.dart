// WHAT: a focused card keeps its focus look (the ring and the scale) while
// artwork keeps arriving and the page keeps rebuilding underneath it, on For
// You and on a Ruh shelf alike.
// WHY: on the TV a card focused a second after launch showed no ring until
// the next focus change; every artwork arrival rebuilt the page, and the
// focus surface's own state has to survive that.
// USED BY: lib/simple_tv/presentation/widgets/tv_focus_surface.dart,
// lib/simple_tv/presentation/pages/for_you_page.dart,
// lib/simple_tv/presentation/pages/new_page.dart,
// lib/simple_tv/presentation/home_controller.dart (the hydration pipeline).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  Future<_SlowArtwork> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final artwork = _SlowArtwork();
    final secure = InMemoryKeyValueStore()
      ..values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final ruh = CachedRuhShelvesRepository(
      client: FakeRuhClient(),
      secureStore: secure,
      privateStore: InMemoryKeyValueStore(),
    );
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: _RemoteArtContinueWatching(),
          newArrivals: fixtures.newArrivals,
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
          systemServices: FixtureSystemServices(),
          ruhShelves: ruh,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return artwork;
  }

  double focusedScale(WidgetTester tester, Key cardKey) => tester
      .widget<AnimatedScale>(
        find.descendant(
          of: find.byKey(cardKey),
          matching: find.byType(AnimatedScale),
        ),
      )
      .scale;

  testWidgets('a focused Continue card keeps its ring while artwork arrives',
      (tester) async {
    final artwork = await pumpShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    const card = ValueKey('continue-slow-0');
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        'for-you-continue-slow-0');
    expect(focusedScale(tester, card), 1.07);

    for (var round = 0; round < 12; round++) {
      artwork.completeOne();
      await tester.pump(const Duration(milliseconds: 60));
      expect(FocusManager.instance.primaryFocus?.debugLabel,
          'for-you-continue-slow-0',
          reason: 'round $round: focus must stay on the card');
      expect(focusedScale(tester, card), 1.07,
          reason: 'round $round: the card must still look focused');
    }
    expect(find.text('Slow 0'), findsOneWidget,
        reason: 'the caption under the focused card');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a focused Ruh card keeps its ring while artwork arrives',
      (tester) async {
    final artwork = await pumpShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    const card = ValueKey('ruh-title-list-up-next-entry-dune');
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        'ruh-list-up-next-entry-dune');
    expect(focusedScale(tester, card), 1.07);

    for (var round = 0; round < 12; round++) {
      artwork.completeOne();
      await tester.pump(const Duration(milliseconds: 60));
      expect(FocusManager.instance.primaryFocus?.debugLabel,
          'ruh-list-up-next-entry-dune',
          reason: 'round $round: focus must stay on the card');
      expect(focusedScale(tester, card), 1.07,
          reason: 'round $round: the card must still look focused');
    }
    expect(tester.takeException(), isNull);
  });
}

/// Six Continue rows whose artwork is remote, so each goes through the
/// artwork pipeline.
class _RemoteArtContinueWatching implements ContinueWatchingRepository {
  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        for (var index = 0; index < 6; index++)
          ContinueWatchingItem(
            id: 'slow-$index',
            providerName: 'Provider',
            providerPackageName: 'provider.package',
            title: 'Slow $index',
            playbackIntent: Uri.parse('fixture-intent://slow/$index'),
            artwork: ArtworkReference(
              primaryUri: Uri.parse('https://provider.example/slow-$index.jpg'),
            ),
            position: const Duration(minutes: 10),
            duration: const Duration(minutes: 40),
          ),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

/// Resolves one pending request each time the test says so.
class _SlowArtwork implements ArtworkRepository {
  final List<(ArtworkReference, Completer<ArtworkReference>)> pending = [];

  void completeOne() {
    if (pending.isEmpty) return;
    final (artwork, completer) = pending.removeAt(0);
    completer.complete(
      ArtworkReference(
        primaryUri: artwork.primaryUri,
        thumbnailUri: artwork.thumbnailUri,
        primaryBytes: Uint8List.fromList(const [1, 2, 3]),
        intrinsicAspectRatio: 16 / 9,
      ),
    );
  }

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) {
    final completer = Completer<ArtworkReference>();
    pending.add((artwork, completer));
    return completer.future;
  }
}
