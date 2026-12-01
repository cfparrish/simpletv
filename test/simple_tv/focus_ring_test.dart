// WHAT: TvFocusSurface's focus look: a focused card grows to its focus
// scale and draws a ring of ink just outside its edge; an unfocused card
// draws neither; a surface with the ring turned off (a tab, a button) never
// draws one.
// WHY: the restyle replaced the cream glow and blurred shadows with this
// ring, and a ring that fails to paint leaves the viewer with no idea where
// the remote is.
// USED BY: lib/simple_tv/presentation/widgets/tv_focus_surface.dart, through
// every card, tile, tab and button.

import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/tv_focus_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Finder ring() => find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox) return false;
        final decoration = widget.decoration;
        return decoration is BoxDecoration &&
            decoration.border?.top.color == TvColors.focus &&
            decoration.border?.top.width == 4;
      });

  Future<void> pump(WidgetTester tester, {double ringWidth = 4}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  key: const Key('first'),
                  width: 300,
                  height: 169,
                  child: TvFocusSurface(
                    autofocus: true,
                    borderRadius: BorderRadius.circular(14),
                    focusRingWidth: ringWidth,
                    onPressed: () {},
                    child: const ColoredBox(color: Colors.blue),
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  key: const Key('second'),
                  width: 300,
                  height: 169,
                  child: TvFocusSurface(
                    borderRadius: BorderRadius.circular(14),
                    focusRingWidth: ringWidth,
                    onPressed: () {},
                    child: const ColoredBox(color: Colors.red),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a focused surface scales up and draws the ink ring',
      (tester) async {
    await pump(tester);

    expect(ring(), findsOneWidget);
    final ringRect = tester.getRect(ring());
    final first = tester.getRect(find.byKey(const Key('first')));
    expect(ringRect.width, closeTo(308 * 1.07, 0.5),
        reason: 'the ring sits 4 px outside a card scaled by 1.07');
    expect(ringRect.center.dx, closeTo(first.center.dx, 0.5));

    final scale = tester.widget<AnimatedScale>(
      find.descendant(
        of: find.byKey(const Key('first')),
        matching: find.byType(AnimatedScale),
      ),
    );
    expect(scale.scale, 1.07);
    final unfocused = tester.widget<AnimatedScale>(
      find.descendant(
        of: find.byKey(const Key('second')),
        matching: find.byType(AnimatedScale),
      ),
    );
    expect(unfocused.scale, 1);
  });

  testWidgets('a surface with the ring turned off draws none', (tester) async {
    await pump(tester, ringWidth: 0);
    expect(ring(), findsNothing);
    expect(FocusManager.instance.primaryFocus, isNotNull);
  });

  testWidgets(
      'a surface rebuilt in a new place under its focused node starts focused',
      (tester) async {
    final node = FocusNode(debugLabel: 'card');
    addTearDown(node.dispose);
    final focusChanges = <bool>[];
    Widget surface(Key placement) => KeyedSubtree(
          key: placement,
          child: SizedBox(
            width: 300,
            height: 169,
            child: TvFocusSurface(
              focusNode: node,
              autofocus: true,
              borderRadius: BorderRadius.circular(14),
              onFocusChanged: focusChanges.add,
              onPressed: () {},
              child: const ColoredBox(color: Colors.blue),
            ),
          ),
        );
    Widget app(Widget child) => MaterialApp(home: Scaffold(body: child));

    await tester.pumpWidget(app(surface(const Key('first-place'))));
    await tester.pumpAndSettle();
    expect(node.hasPrimaryFocus, isTrue);
    expect(ring(), findsOneWidget);
    expect(focusChanges, [true]);

    // A new placement key tears the old element down and builds a new one
    // around the same, still focused, node.
    await tester.pumpWidget(app(surface(const Key('second-place'))));
    await tester.pumpAndSettle();
    expect(node.hasPrimaryFocus, isTrue);
    expect(ring(), findsOneWidget, reason: 'the new surface must look focused');
    expect(focusChanges, [true, true],
        reason: 'and tell its owner it holds the focus');
  });
}
