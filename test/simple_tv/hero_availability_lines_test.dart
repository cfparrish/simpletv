// WHAT: where to watch in the hero is laid out as lines of pieces with a dot
// only between two pieces that share a line: no line starts or ends with a
// dot, and the JustWatch credit follows the last piece on its line when it
// fits there. Measured in Figtree, with the five groups the TV showed for
// one title (stream, free, with ads, rent and buy), which the hero says as
// a streaming line and a rent or buy line.
// WHY: a wrapping row of pieces and dots broke after a dot, so lines ended
// with a stray separator ("Free on Fawesome  •").
// USED BY: lib/simple_tv/presentation/new_detail/new_hero.dart
// (_DottedLine and the text block's measuring).

import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/hero_content.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/new_hero.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  const credit = 'Availability from JustWatch';
  WatchOffer offer(String name) => WatchOffer(providerName: name);

  Future<void> pump(WidgetTester tester, WatchAvailability watch) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await loadFigtree(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTvTheme(),
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              NewHero(
                content: HeroContent(
                  key: 'test',
                  eyebrow: 'Next movie · Ruh',
                  eyebrowDot: true,
                  title: 'Predestination',
                  artwork: ArtworkReference(
                    primaryUri: Uri.parse('https://image.example/a.jpg'),
                    primaryBytes: Uint8List.fromList(const [1, 2, 3]),
                    intrinsicAspectRatio: 16 / 9,
                  ),
                  meta: const ['2014', '1 h 38 min'],
                  availability: availabilitySegments(watch),
                  synopsis: 'Predestination chronicles the life of a '
                      'Temporal Agent sent on an intricate series of '
                      'time-travel journeys.',
                  hint: 'Select for Watch and Trailer',
                ),
                metrics: TvMetrics.fromAvailable(const Size(1920, 1080)),
                player: null,
                previewFailed: false,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect rectOf(Element element) {
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// The separator dots in the text block: 5 px circles in the faint ink.
  List<Rect> dots() => [
        for (final element in find
            .descendant(
              of: find.byKey(newDetailStageKey),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration as BoxDecoration).shape ==
                        BoxShape.circle &&
                    (widget.decoration as BoxDecoration).color ==
                        TvColors.faint,
              ),
            )
            .evaluate())
          if (rectOf(element).size == const Size.square(5)) rectOf(element),
      ];

  List<Rect> pieces() => [
        for (final element in find
            .descendant(
              of: find.byKey(newDetailStageKey),
              matching: find.byType(RichText),
            )
            .evaluate())
          rectOf(element),
      ];

  /// Every dot has a piece just before it and just after it on its line.
  void expectDotsBetweenPieces() {
    final texts = pieces();
    final separators = dots();
    expect(separators, isNotEmpty);
    for (final dot in separators) {
      bool sameLine(Rect piece) =>
          piece.top < dot.center.dy && piece.bottom > dot.center.dy;
      expect(
        texts.any((piece) =>
            sameLine(piece) &&
            piece.right <= dot.left + 0.5 &&
            dot.left - piece.right < 20),
        isTrue,
        reason: 'a dot at $dot starts a line',
      );
      expect(
        texts.any((piece) =>
            sameLine(piece) &&
            piece.left >= dot.right - 0.5 &&
            piece.left - dot.right < 20),
        isTrue,
        reason: 'a dot at $dot ends a line',
      );
    }
  }

  Rect pieceRect(WidgetTester tester, String text) =>
      tester.getRect(find.textContaining(text));

  testWidgets('five groups: no line starts or ends with a dot', (tester) async {
    await pump(
      tester,
      WatchAvailability(
        stream: [offer('Sony Pictures Core Amazon Channel')],
        free: [offer('Fawesome')],
        ads: [offer('The Roku Channel')],
        rent: [
          offer('Amazon Video'),
          offer('Apple TV Store'),
          offer('Google Play Movies'),
          offer('Fandango At Home'),
        ],
        buy: [
          offer('Amazon Video'),
          offer('Apple TV Store'),
          offer('Google Play Movies'),
          offer('Fandango At Home'),
          offer('Microsoft Store'),
        ],
      ),
    );
    expect(find.textContaining('and 2 more'), findsOneWidget);
    expectDotsBetweenPieces();

    // One streaming line for the three services, the stores below it.
    final streaming = pieceRect(tester, 'Streaming on');
    expect(
      find.textContaining('Sony Pictures Core, Fawesome, The Roku Channel'),
      findsOneWidget,
    );
    expect(find.textContaining('Free on'), findsNothing);
    expect(find.textContaining('With ads on'), findsNothing);
    expect(pieceRect(tester, 'Rent or buy on').top,
        greaterThanOrEqualTo(streaming.top));
    expect(tester.getRect(find.byKey(newDetailStageKey)).bottom,
        lessThanOrEqualTo(NewHero.textBottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the credit follows the last piece on its line when it fits',
      (tester) async {
    await pump(tester, WatchAvailability(stream: [offer('Hulu')]));
    expectDotsBetweenPieces();
    final streaming = pieceRect(tester, 'Streaming on');
    final justWatch = tester.getRect(find.text(credit));
    expect(justWatch.center.dy, closeTo(streaming.center.dy, 1),
        reason: 'one short group and the credit share a line');
    expect(
      dots().where(
          (dot) => dot.left >= streaming.right && dot.right <= justWatch.left),
      hasLength(1),
      reason: 'with one dot between them',
    );
    expect(tester.takeException(), isNull);
  });
}
