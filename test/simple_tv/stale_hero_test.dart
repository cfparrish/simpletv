// WHAT: New's hero when the card it follows disappears with a refresh (the
// account unlinked, so every Ruh shelf goes): the hero goes with it and the
// shelves move up into its room at once, not on the next card focus, and the
// remote still reaches a card afterwards.
// WHY: the hero follows a notifier set by card focus; a refresh that removes
// the focused card used to leave the shelves under an empty band.
// USED BY: lib/simple_tv/presentation/home_screen.dart (_refresh),
// lib/simple_tv/presentation/new_detail/hero_content.dart.

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/new_hero.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  testWidgets('the hero goes with its card when the account is unlinked',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final secure = InMemoryKeyValueStore();
    secure.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    final client = FakeRuhClient();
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

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'ruh-list-up-next-entry-dune',
    );
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    final hulu = find.byKey(
      const Key('new-channel-hulu-spotlight'),
      skipOffstage: false,
    );
    final underHero = tester.getTopLeft(hulu).dy;
    expect(underHero, greaterThanOrEqualTo(NewHero.shelfTop));

    // The server says the TV is no longer linked: the Ruh shelves go, and
    // the focused card with them.
    client.feedAnswer = (_, __) => const FeedUnlinked();
    await ruh.refresh(force: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ruh-shelf-list-up-next')), findsNothing);
    expect(find.byKey(newDetailStageKey), findsNothing);
    expect(
      tester.getTopLeft(hulu).dy,
      lessThan(NewHero.shelfTop),
      reason: 'the shelves take the hero\'s room as soon as it goes',
    );
    expect(tester.takeException(), isNull);

    // The remote still works: Down reaches a provider card, whose hero
    // returns and moves the shelves back down.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      startsWith('new-hulu-spotlight-'),
    );
    expect(tester.takeException(), isNull);
  });
}
