// WHAT: how the launcher's rows first appear. Starting up, no loading box
// shows and the rows are laid out but dark; they come on together once the
// painting shows and the first two rows have their pictures, or once they
// have waited FirstLook.waitLimit, with the warm-up (a line opening into
// the picture) that leaves no clip behind; dark rows take no focus; the
// wait is for pictures of cards on screen still on their way, not for one
// further along or one that could not be had; the rows keep their state
// through the warm-up; with animations off they fade in instead.
// WHY: a cold start showed a box saying the room was getting ready, then
// rows on black, then the painting, then the pictures one by one.
// USED BY: lib/simple_tv/presentation/chrome/first_look.dart,
// lib/simple_tv/presentation/home_screen.dart (warmUp),
// lib/simple_tv/presentation/home_controller.dart (firstRowsReady),
// lib/simple_tv/presentation/chrome/home_background.dart (onShown).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/chrome/first_look.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';

void main() {
  Future<void> start(
    WidgetTester tester, {
    BackgroundRepository? background,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        warmUp: true,
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: fixtures.newArrivals,
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: background ?? fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
          systemServices: fixtures.systemServices,
        ),
      ),
    );
    // The data loads; pictures in a test never finish decoding, so the
    // painting does not report itself shown.
    await tester.pump();
    await tester.pump();
  }

  final rows = find.byKey(const Key('for-you-content'));
  bool dark(WidgetTester tester) => find
      .ancestor(
        of: rows,
        matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0),
      )
      .evaluate()
      .isNotEmpty;
  final warmingUp = find.byWidgetPredicate(
    (w) => w is ClipRect && w.clipper.runtimeType.toString() == '_Band',
  );

  testWidgets('no loading box; the rows stay dark until the wait is over, '
      'then warm up and leave nothing behind', (tester) async {
    await start(tester);
    expect(find.byKey(const Key('loading-state')), findsNothing);
    expect(rows, findsOneWidget);
    expect(dark(tester), isTrue);

    await tester.pump(FirstLook.waitLimit - const Duration(milliseconds: 100));
    expect(dark(tester), isTrue, reason: 'still waiting for the painting');

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(dark(tester), isFalse);
    expect(warmingUp, findsWidgets);

    await tester.pump(FirstLook.warmUp);
    expect(warmingUp, findsNothing);
    expect(dark(tester), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with no picture to wait for and every card picture in, the '
      'rows come on well before the limit', (tester) async {
    await start(tester, background: _NoPictures());
    expect(dark(tester), isTrue);
    await tester.pump(FirstLook.settle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(dark(tester), isFalse);
    expect(warmingUp, findsWidgets);
    await tester.pumpAndSettle();
    expect(warmingUp, findsNothing);
  });

  testWidgets('dark rows take no focus: Down from the top bar stays there',
      (tester) async {
    await start(tester);
    expect(dark(tester), isTrue);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav-forYou');
    await tester.pump(FirstLook.waitLimit);
    await tester.pumpAndSettle();
  });

  group('firstRowsReady', () {
    ContinueWatchingItem card(int i) => ContinueWatchingItem(
          id: 'row-$i',
          providerName: 'App',
          title: 'Show $i',
          playbackIntent: Uri.parse('https://example.com/play/$i'),
          artwork: ArtworkReference(
            primaryUri: Uri.parse('https://example.com/art/$i.jpg'),
          ),
        );

    Future<HomeController> loaded(
      List<ContinueWatchingItem> items,
      ArtworkRepository artwork,
    ) async {
      final fixtures = createFixtureDependencies();
      final controller = HomeController(
        SimpleTvDependencies(
          continueWatching: _Rows(items),
          newArrivals: fixtures.newArrivals,
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
        ),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await pumpEventQueue();
      return controller;
    }

    test('waits for a card on screen whose picture is on its way, not for '
        'one further along the row', () async {
      final slow = _Pictures(answer: (i) => i == 5 ? null : 'bytes');
      final controller = await loaded(
        [for (var i = 0; i < 7; i++) card(i)],
        slow,
      );
      expect(controller.firstRowsReady, isTrue,
          reason: 'only the sixth card is still loading');

      final onScreen = _Pictures(answer: (i) => i == 2 ? null : 'bytes');
      expect((await loaded([for (var i = 0; i < 7; i++) card(i)], onScreen))
          .firstRowsReady, isFalse);
    });

    test('a picture that could not be had is not waited for', () async {
      final controller = await loaded(
        [for (var i = 0; i < 3; i++) card(i)],
        _Pictures(answer: (i) => i == 1 ? 'none' : 'bytes'),
      );
      expect(controller.firstRowsReady, isTrue);
    });
  });

  group('FirstLook', () {
    Widget host({required bool revealed, bool reduced = false}) =>
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: FirstLook(revealed: revealed, child: const _Counter()),
          ),
        );

    testWidgets('the rows keep their state through the warm-up',
        (tester) async {
      _Counter.created = 0;
      await tester.pumpWidget(host(revealed: false));
      await tester.pumpWidget(host(revealed: true));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(_Counter.created, 1);
      expect(find.text('shown'), findsOneWidget);
    });

    testWidgets('with animations off the rows fade in, unclipped',
        (tester) async {
      await tester.pumpWidget(host(revealed: false, reduced: true));
      await tester.pumpWidget(host(revealed: true, reduced: true));
      await tester.pump(const Duration(milliseconds: 300));
      expect(warmingUp, findsNothing);
      final fade = tester.widget<Opacity>(
        find.ancestor(of: find.text('shown'), matching: find.byType(Opacity)),
      );
      expect(fade.opacity, inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(
        find.ancestor(of: find.text('shown'), matching: find.byType(Opacity)),
        findsNothing,
      );
    });
  });
}

class _Rows implements ContinueWatchingRepository {
  _Rows(this.items);

  final List<ContinueWatchingItem> items;

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => items;

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

/// Card pictures by card number: 'bytes' arrive, 'none' comes back
/// without any, and null never arrives.
class _Pictures implements ArtworkRepository {
  _Pictures({required this.answer});

  final String? Function(int card) answer;

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) {
    final name = artwork.primaryUri!.pathSegments.last;
    final card = int.parse(name.split('.').first);
    return switch (answer(card)) {
      'bytes' => Future.value(
          ArtworkReference(
            primaryUri: artwork.primaryUri,
            primaryBytes: Uint8List.fromList(const [1, 2, 3]),
          ),
        ),
      'none' => Future.value(artwork),
      _ => Completer<ArtworkReference>().future,
    };
  }
}

class _NoPictures implements BackgroundRepository {
  @override
  Future<List<BackgroundSelection>> loadPictures() async => const [];

  @override
  Future<String?> picturesFolder() async => null;
}

class _Counter extends StatefulWidget {
  const _Counter();

  static int created = 0;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  void initState() {
    super.initState();
    _Counter.created++;
  }

  @override
  Widget build(BuildContext context) => const Text('shown');
}
