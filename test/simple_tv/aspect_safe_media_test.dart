import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('portrait media is contained without changing its ratio',
      (tester) async {
    const frameKey = Key('portrait-frame');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              height: 300,
              child: AspectSafeMedia(
                aspectRatio: 2 / 3,
                frameKey: frameKey,
                child: ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
      ),
    );

    final frame = tester.getRect(find.byKey(frameKey));
    expect(frame.width, closeTo(200, 0.01));
    expect(frame.height, closeTo(300, 0.01));
    expect(frame.width / frame.height, closeTo(2 / 3, 0.001));
  });

  testWidgets('extra-wide media is letterboxed rather than stretched',
      (tester) async {
    const frameKey = Key('wide-frame');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              height: 300,
              child: AspectSafeMedia(
                aspectRatio: 12 / 5,
                frameKey: frameKey,
                child: ColoredBox(color: Colors.blue),
              ),
            ),
          ),
        ),
      ),
    );

    final frame = tester.getRect(find.byKey(frameKey));
    expect(frame.width, closeTo(600, 0.01));
    expect(frame.height, closeTo(250, 0.01));
    expect(frame.width / frame.height, closeTo(12 / 5, 0.001));
  });

  testWidgets('missing artwork has an offline fallback', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 360,
            child: ArtworkSurface(
              artwork: ArtworkReference(),
              showMissingLabel: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('MEDIA'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
