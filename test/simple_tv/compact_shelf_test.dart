import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/compact_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a keyed card keeps its element when an item before it goes',
      (tester) async {
    final metrics = TvMetrics.fromAvailable(const Size(1920, 1080));
    Widget shelf(List<String> ids) => MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1920,
              height: 300,
              child: CompactShelf(
                title: 'Shelf',
                cardHeight: 120,
                metrics: metrics,
                items: [
                  for (final id in ids)
                    SizedBox(
                      key: ValueKey(id),
                      width: 220,
                      height: 120,
                      child: _Counter(id: id),
                    ),
                ],
              ),
            ),
          ),
        );

    Finder counterB() => find.descendant(
          of: find.byKey(const ValueKey('b')),
          matching: find.byType(_Counter),
        );
    await tester.pumpWidget(shelf(['a', 'b', 'c']));
    final before = tester.state<_CounterState>(counterB());
    await tester.pumpWidget(shelf(['b', 'c']));
    final after = tester.state<_CounterState>(counterB());
    expect(identical(before, after), isTrue,
        reason: 'the card moved from index 1 to 0 without being rebuilt');
  });

  testWidgets('shelves keep a compact content-driven vertical rhythm',
      (tester) async {
    final metrics = TvMetrics.fromAvailable(const Size(1920, 1080));
    const firstCardKey = Key('first-card');
    const secondTitle = 'Second shelf';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1920,
            height: 1080,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompactShelf(
                  title: 'First shelf',
                  cardHeight: 120,
                  metrics: metrics,
                  items: const [
                    SizedBox(
                      key: firstCardKey,
                      width: 220,
                      height: 120,
                      child: ColoredBox(color: Colors.red),
                    ),
                  ],
                ),
                SizedBox(height: metrics.shelfGap),
                CompactShelf(
                  title: secondTitle,
                  cardHeight: 120,
                  metrics: metrics,
                  items: const [
                    SizedBox(
                      width: 220,
                      height: 120,
                      child: ColoredBox(color: Colors.blue),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final firstTitleRect = tester.getRect(find.text('First shelf'));
    final firstCardRect = tester.getRect(find.byKey(firstCardKey));
    final secondTitleRect = tester.getRect(find.text(secondTitle));

    // The restyle's rhythm: a title sits 30 design pixels above its cards and
    // the next shelf's title about 30 below the cards.
    expect(firstCardRect.top - firstTitleRect.bottom, lessThanOrEqualTo(34));
    expect(firstCardRect.top - firstTitleRect.bottom, greaterThanOrEqualTo(26));
    expect(secondTitleRect.top - firstCardRect.bottom, lessThanOrEqualTo(36));
    expect(
        secondTitleRect.top - firstCardRect.bottom, greaterThanOrEqualTo(24));
  });
}

class _Counter extends StatefulWidget {
  const _Counter({required this.id});

  final String id;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) => Text(widget.id);
}
