// WHAT: the art-shape rule and the card that follows it: 1.5 and up is wide,
// 0.9 to 1.5 square, under 0.9 portrait, nothing is none; a wide picture
// fills the card, a portrait or square one is framed and centred on a wash
// of itself, a pending picture shows the neutral placeholder, and a title
// with no art at all is written on the card.
// WHY: the same rule chooses New's hero and every card's look, so its
// thresholds and its handling of unknown sizes are pinned here.
// USED BY: lib/simple_tv/presentation/widgets/art_shape.dart,
// lib/simple_tv/presentation/widgets/card_art.dart.

import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/art_shape.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/card_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final bytes = Uint8List.fromList(const [1, 2, 3]);
  ArtworkReference withRatio(double ratio) => ArtworkReference(
        primaryUri: Uri.parse('https://image.example/a.jpg'),
        primaryBytes: bytes,
        intrinsicAspectRatio: ratio,
      );

  group('artShapeOf', () {
    test('thresholds at 1.5 and 0.9', () {
      expect(artShapeOf(withRatio(16 / 9)), ArtShape.wide);
      expect(artShapeOf(withRatio(1.5)), ArtShape.wide);
      expect(artShapeOf(withRatio(1.49)), ArtShape.square);
      expect(artShapeOf(withRatio(1)), ArtShape.square);
      expect(artShapeOf(withRatio(0.9)), ArtShape.square);
      expect(artShapeOf(withRatio(0.89)), ArtShape.portrait);
      expect(artShapeOf(withRatio(2 / 3)), ArtShape.portrait);
    });

    test('a decoded size stands in for a missing ratio', () {
      final poster = ArtworkReference(
        primaryBytes: bytes,
        pixelWidth: 500,
        pixelHeight: 750,
      );
      expect(artworkRatio(poster), closeTo(2 / 3, 0.001));
      expect(artShapeOf(poster), ArtShape.portrait);
      expect(artShapeOf(ArtworkReference(primaryBytes: bytes)), ArtShape.wide,
          reason: 'an unknown size is treated as the usual 16:9');
    });

    test('nothing to draw is none, pending or not', () {
      const missing = ArtworkReference();
      expect(artShapeOf(missing), ArtShape.none);
      expect(artworkPending(missing), isFalse);

      final pending = ArtworkReference(
        primaryUri: Uri.parse('https://image.example/late.jpg'),
      );
      expect(artShapeOf(pending), ArtShape.none);
      expect(artworkPending(pending), isTrue);
    });

    test('a bundled fixture counts as art at its ratio', () {
      final fixture = ArtworkReference(
        primaryUri: Uri.parse('fixture://program/1'),
        intrinsicAspectRatio: 16 / 9,
      );
      expect(hasArtwork(fixture), isTrue);
      expect(artShapeOf(fixture), ArtShape.wide);
    });
  });

  group('CardArt', () {
    Future<void> pump(WidgetTester tester, ArtworkReference artwork) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  height: 169,
                  child: CardArt(
                    artwork: artwork,
                    title: 'Villa Sorrel',
                    metrics: TvMetrics.fromAvailable(const Size(1920, 1080)),
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('a portrait poster is framed and centred on its wash',
        (tester) async {
      await pump(tester, withRatio(2 / 3));
      expect(find.byKey(cardArtWashKey), findsOneWidget);
      final frame = tester.getRect(find.byKey(cardArtFrameKey));
      expect(frame.height, closeTo(169 - 24, 0.5),
          reason: '12 above and below');
      expect(frame.width / frame.height, closeTo(2 / 3, 0.01));
      final card = tester.getRect(find.byType(CardArt));
      expect(frame.center.dx, closeTo(card.center.dx, 0.5));
      expect(frame.center.dy, closeTo(card.center.dy, 0.5));
      expect(find.byKey(cardArtTitleKey), findsNothing);
    });

    testWidgets('square art is framed square', (tester) async {
      await pump(tester, withRatio(1));
      final frame = tester.getRect(find.byKey(cardArtFrameKey));
      expect(frame.width, closeTo(frame.height, 0.5));
    });

    testWidgets('wide art fills the card with no frame', (tester) async {
      await pump(tester, withRatio(16 / 9));
      expect(find.byKey(cardArtFrameKey), findsNothing);
      expect(find.byKey(cardArtWashKey), findsNothing);
      expect(find.byKey(cardArtTitleKey), findsNothing);
    });

    testWidgets('no art at all writes the title on the card', (tester) async {
      await pump(tester, const ArtworkReference());
      expect(find.byKey(cardArtTitleKey), findsOneWidget);
      expect(find.text('Villa Sorrel'), findsOneWidget);
    });

    testWidgets('art still on its way shows the placeholder, not the title',
        (tester) async {
      await pump(
        tester,
        ArtworkReference(primaryUri: Uri.parse('https://image.example/x.jpg')),
      );
      expect(find.byKey(cardArtTitleKey), findsNothing);
      expect(find.byKey(cardArtFrameKey), findsNothing);
    });
  });
}
