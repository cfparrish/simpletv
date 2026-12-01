// WHAT: TvFocusSurface's handling of a remote's Select key: a tap fires on
// key-up, a hold arms the long press and fires it on key-up, the repeats of a
// held key never activate anything, and a key-up whose key-down went elsewhere
// is ignored.
// WHY: an Android TV remote repeats a held key, and the launcher's card menus
// open on that hold. Opening the menu while the key was still down let the
// repeats and the final key-up land on the menu's autofocused button (a long
// press on a Continue Watching card marked it Finished with one star), and a
// dialog button's key-up, arriving after the dialog closed and handed focus
// back, pressed the card under it.
// USED BY: lib/simple_tv/presentation/widgets/tv_focus_surface.dart, through
// every card, navigation item and button in
// lib/simple_tv/presentation/home_screen.dart.

import 'package:simple_tv_launcher/simple_tv/presentation/widgets/tv_focus_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<({List<String> events})> pumpSurface(
    WidgetTester tester, {
    FocusNode? focusNode,
    bool autofocus = true,
    Widget? above,
  }) async {
    final events = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              if (above != null) above,
              SizedBox(
                width: 200,
                height: 100,
                child: TvFocusSurface(
                  focusNode: focusNode,
                  autofocus: autofocus,
                  borderRadius: BorderRadius.circular(8),
                  onPressed: () => events.add('pressed'),
                  onLongPressed: () => events.add('long-pressed'),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (events: events);
  }

  testWidgets('a tap fires once, on key-up', (tester) async {
    final surface = await pumpSurface(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 100));
    expect(surface.events, isEmpty);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(surface.events, ['pressed']);
  });

  testWidgets(
      'a hold opens the long press on release and its repeats do nothing',
      (tester) async {
    final surface = await pumpSurface(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    for (var repeat = 0; repeat < 4; repeat++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(surface.events, isEmpty,
        reason: 'nothing may fire while the key is still held');

    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(surface.events, ['long-pressed']);
  });

  testWidgets('a key-up whose key-down went to a dialog button is ignored',
      (tester) async {
    // A dialog button fires on key-down, closes, and focus returns to the
    // card before the viewer lets go. This button plays the dialog's part.
    final cardNode = FocusNode(debugLabel: 'card');
    addTearDown(cardNode.dispose);
    final surface = await pumpSurface(
      tester,
      focusNode: cardNode,
      autofocus: false,
      above: TextButton(
        autofocus: true,
        onPressed: cardNode.requestFocus,
        child: const Text('Dialog choice'),
      ),
    );
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('card'));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, cardNode);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(surface.events, isEmpty);

    // A press that starts on the card still works afterwards.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(surface.events, ['pressed']);
  });

  testWidgets('Enter behaves like Select and the menu key opens the long press',
      (tester) async {
    final surface = await pumpSurface(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(surface.events, ['pressed']);

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pump();
    expect(surface.events, ['pressed', 'long-pressed']);
  });
}
