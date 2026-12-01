// WHAT: New's hero lays itself out by the shape of the focused title's art:
// wide art is a full-bleed 16:9 billboard at the top right; portrait art a
// 300 x 450 frame and square art a 450 x 450 frame, both at the right over
// a wash of the picture; wide art under 1200 px is framed 720 x 405 the
// same way, unless a bigger copy is on its way; no art leaves only the
// text over the painting. The
// text block (eyebrow, title, details, where to watch, hint) sits in the
// left column, and a provider program counting down to its preview
// says so instead of the hint. Where to watch is said in the hero's words.
// A long title steps the title down in size, and the synopsis gives up
// lines, so the block never reaches the first shelf.
// WHY: the hero is the biggest thing on New; the ratio rule and the frame
// sizes are the design's, and the keys the layout tests measure live here.
// USED BY: lib/simple_tv/presentation/new_detail/new_hero.dart,
// lib/simple_tv/presentation/new_detail/hero_content.dart.

import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/hero_content.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/new_hero.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/widgets/card_art.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final bytes = Uint8List.fromList(const [1, 2, 3]);
  ArtworkReference art(double? ratio) => ArtworkReference(
        primaryUri: Uri.parse('https://image.example/a.jpg'),
        primaryBytes: bytes,
        intrinsicAspectRatio: ratio,
      );

  HeroContent content({
    ArtworkReference artwork = const ArtworkReference(),
    bool largerArtworkComing = false,
    ArrivalItem? arrival,
    String? hint = 'Select for Watch and Trailer',
    String title = 'Villa Sorrel',
    List<AvailabilitySegment> availability = const [
      AvailabilitySegment('Streaming on', 'HBO Max'),
      AvailabilitySegment('Rent or buy on', 'Prime Video'),
    ],
    String? synopsis = 'Three siblings inherit a crumbling villa.',
  }) =>
      HeroContent(
        key: 'test',
        eyebrow: 'Up next · Ruh',
        eyebrowDot: true,
        title: title,
        artwork: artwork,
        largerArtworkComing: largerArtworkComing,
        meta: const ['2024', '2 seasons'],
        availability: availability,
        synopsis: synopsis,
        hint: hint,
        arrival: arrival,
      );

  Future<void> pump(
    WidgetTester tester,
    HeroContent content, {
    bool previewFailed = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              NewHero(
                content: content,
                metrics: TvMetrics.fromAvailable(const Size(1920, 1080)),
                player: null,
                previewFailed: previewFailed,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('wide art is a 16:9 billboard across the top right',
      (tester) async {
    await pump(tester, content(artwork: art(16 / 9)));
    final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
    expect(frame.right, closeTo(1920, 0.5));
    expect(frame.top, closeTo(0, 0.5));
    expect(frame.width, closeTo(1560, 0.5));
    expect(frame.width / frame.height, closeTo(16 / 9, 0.001));
    expect(find.byType(ArtWash), findsNothing);
    final text = tester.getRect(find.byKey(newDetailStageKey));
    expect(text.left, closeTo(96, 0.5));
    expect(text.top, closeTo(168, 0.5));
    expect(text.width, closeTo(900, 0.5));
  });

  testWidgets('portrait art is framed 300 x 450 on the right over its wash',
      (tester) async {
    await pump(tester, content(artwork: art(2 / 3)));
    final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
    expect(frame.size.width, closeTo(300, 0.5));
    expect(frame.size.height, closeTo(450, 0.5));
    expect(frame.top, closeTo(128, 0.5));
    expect(frame.right, closeTo(1920 - 150, 0.5));
    expect(find.byType(ArtWash), findsOneWidget);
  });

  testWidgets('square art is framed 450 x 450', (tester) async {
    await pump(tester, content(artwork: art(1)));
    final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
    expect(frame.size.width, closeTo(450, 0.5));
    expect(frame.size.height, closeTo(450, 0.5));
    expect(find.byType(ArtWash), findsOneWidget);
  });

  group('wide art too small for the billboard', () {
    final small = ArtworkReference(
      primaryUri: Uri.parse('https://image.example/small.jpg'),
      primaryBytes: bytes,
      intrinsicAspectRatio: 853 / 480,
      pixelWidth: 853,
      pixelHeight: 480,
    );

    testWidgets('is framed 720 x 405 on the right over its wash',
        (tester) async {
      await pump(tester, content(artwork: small));
      final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
      expect(frame.size, const Size(720, 405));
      expect(frame.top, closeTo(128, 0.5));
      expect(frame.right, closeTo(1920 - 150, 0.5));
      expect(find.byType(ArtWash), findsOneWidget);
      final text = tester.getRect(find.byKey(newDetailStageKey));
      expect(frame.left - text.right, greaterThanOrEqualTo(54),
          reason: 'clear of the text block');
    });

    testWidgets('keeps the billboard while a bigger copy is coming',
        (tester) async {
      await pump(
        tester,
        content(artwork: small, largerArtworkComing: true),
      );
      final frame = tester.getRect(find.byKey(newDetailMediaFrameKey));
      expect(frame.width, closeTo(1560, 0.5));
      expect(find.byType(ArtWash), findsNothing);
    });
  });

  testWidgets('no art keeps the text alone over the page', (tester) async {
    await pump(tester, content());
    expect(find.byKey(newDetailMediaFrameKey), findsNothing);
    expect(find.byType(ArtWash), findsNothing);
    expect(find.byKey(newDetailStageKey), findsOneWidget);
  });

  testWidgets('the text block says what the design says', (tester) async {
    await pump(tester, content(artwork: art(16 / 9)));
    expect(find.text('UP NEXT · RUH'), findsOneWidget);
    expect(find.text('Villa Sorrel'), findsOneWidget);
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2 seasons'), findsOneWidget);
    expect(find.textContaining('Streaming on'), findsOneWidget);
    expect(find.textContaining('HBO Max'), findsOneWidget);
    expect(find.text('Availability from JustWatch'), findsOneWidget);
    expect(
        find.text('Three siblings inherit a crumbling villa.'), findsOneWidget);
    expect(find.text('Select for Watch and Trailer'), findsOneWidget);
  });

  testWidgets('a provider program counting down says so, and a failed one',
      (tester) async {
    final arrival = ArrivalItem(
      id: 'p1',
      providerName: 'Hulu',
      channelTitle: 'Spotlight',
      title: 'Edge of the Coast',
      description: 'A road along the sea.',
      playbackIntent: Uri.parse('fixture-intent://new/coast'),
      artwork: art(16 / 9),
      previewVideoUri: Uri.parse('https://example.com/preview.mp4'),
    );
    await pump(
      tester,
      content(artwork: art(16 / 9), arrival: arrival, hint: 'Select to open'),
    );
    expect(find.text('PREVIEW IN 2s'), findsOneWidget);
    expect(find.text('Select to open'), findsNothing);

    await pump(
      tester,
      content(artwork: art(16 / 9), arrival: arrival, hint: 'Select to open'),
      previewFailed: true,
    );
    expect(find.text('PREVIEW IN 2s'), findsNothing);
    expect(find.text('Select to open'), findsOneWidget);
    expect(find.text('Preview unavailable'), findsOneWidget);
  });

  group('the text block keeps clear of the shelves', () {
    // In the test typeface every glyph is a square, so a title of ten or
    // more characters wraps at 100 px in the 900 px column, as a long real
    // title does on the TV.
    const longTitle = 'The Long Way Home: A True Story';
    const synopsis = 'Three siblings inherit a crumbling villa.';
    double titleSize(WidgetTester tester, String title) =>
        tester.widget<Text>(find.text(title)).style!.fontSize!;
    int? synopsisLines(WidgetTester tester) =>
        tester.widget<Text>(find.text(synopsis)).maxLines;
    void expectAboveShelves(WidgetTester tester) => expect(
          tester.getRect(find.byKey(newDetailStageKey)).bottom,
          lessThanOrEqualTo(NewHero.textBottom),
          reason: 'the block ends above the first shelf',
        );

    testWidgets('a short title keeps the design size and the whole synopsis',
        (tester) async {
      await pump(tester, content(artwork: art(16 / 9), title: 'Dune'));
      expect(titleSize(tester, 'Dune'), NewHero.titleSizes.first);
      expect(synopsisLines(tester), NewHero.synopsisLines);
      expectAboveShelves(tester);
    });

    testWidgets('a long title that fits on two lines is not shrunk',
        (tester) async {
      await pump(
        tester,
        content(artwork: art(16 / 9), title: longTitle, availability: const []),
      );
      expect(titleSize(tester, longTitle), NewHero.titleSizes.first);
      expect(synopsisLines(tester), NewHero.synopsisLines);
      expectAboveShelves(tester);
    });

    testWidgets(
        'a long title with two availability runs steps down, then the '
        'synopsis gives up lines', (tester) async {
      await pump(tester, content(artwork: art(16 / 9), title: longTitle));
      expect(titleSize(tester, longTitle), lessThan(NewHero.titleSizes.first));
      expect(synopsisLines(tester), lessThan(NewHero.synopsisLines));
      expect(find.text(synopsis), findsOneWidget,
          reason: 'the synopsis is shorter, not gone');
      expect(find.text('Select for Watch and Trailer'), findsOneWidget);
      expectAboveShelves(tester);
    });

    testWidgets(
        'with everything long the title ends in an ellipsis and the hint stays',
        (tester) async {
      await pump(
        tester,
        content(
          artwork: art(16 / 9),
          title: longTitle,
          availability: const [
            AvailabilitySegment('Streaming on', 'HBO Max, Netflix and 2 more'),
            AvailabilitySegment('Free on', 'Tubi, Pluto TV'),
            AvailabilitySegment('With ads on', 'Peacock, Paramount+'),
            AvailabilitySegment('Rent or buy on', 'Prime Video, Apple TV'),
          ],
        ),
      );
      expect(titleSize(tester, longTitle), NewHero.titleSizes.last);
      expect(tester.widget<Text>(find.text(longTitle)).maxLines, 1,
          reason: 'last of all the title gives up its second line');
      expect(find.text('Select for Watch and Trailer'), findsOneWidget);
      expect(find.text('Availability from JustWatch'), findsOneWidget);
      expectAboveShelves(tester);
    });

    testWidgets('a provider program with a long title keeps its countdown',
        (tester) async {
      final arrival = ArrivalItem(
        id: 'p2',
        providerName: 'Hulu',
        channelTitle: 'Spotlight',
        title: longTitle,
        description: synopsis,
        playbackIntent: Uri.parse('fixture-intent://new/long'),
        artwork: art(16 / 9),
        previewVideoUri: Uri.parse('https://example.com/preview.mp4'),
      );
      await pump(
        tester,
        content(
          artwork: art(16 / 9),
          title: longTitle,
          availability: const [],
          arrival: arrival,
          hint: 'Select to open',
        ),
      );
      expect(find.text('PREVIEW IN 2s'), findsOneWidget);
      expectAboveShelves(tester);
    });
  });

  group('availabilitySegments', () {
    WatchOffer offer(String name) => WatchOffer(providerName: name);

    test('only the groups with an offer, rent and buy together', () {
      final segments = availabilitySegments(
        WatchAvailability(
          stream: [offer('HBO Max')],
          rent: [offer('Prime Video'), offer('Apple TV')],
          buy: [offer('Apple TV'), offer('YouTube')],
        ),
      );
      expect(segments.map((segment) => segment.label),
          ['Streaming on', 'Rent or buy on']);
      expect(segments.first.services, 'HBO Max');
      expect(segments.last.services, 'Prime Video, Apple TV, YouTube',
          reason: 'a service in both groups is named once');
    });

    test('buy alone is Buy on, rent alone Rent on, both Rent or buy on', () {
      String label(WatchAvailability watch) =>
          availabilitySegments(watch).single.label;
      expect(label(WatchAvailability(buy: [offer('Apple TV')])), 'Buy on');
      expect(label(WatchAvailability(rent: [offer('Apple TV')])), 'Rent on');
      expect(
        label(
          WatchAvailability(
            rent: [offer('Apple TV')],
            buy: [offer('Prime Video')],
          ),
        ),
        'Rent or buy on',
      );
      final scrubs = availabilitySegments(
        WatchAvailability(
          stream: [offer('Hulu')],
          buy: [offer('Amazon Video'), offer('Apple TV Store')],
        ),
      );
      expect(scrubs.map((segment) => segment.label), ['Streaming on', 'Buy on'],
          reason: 'a title sold but not rented says so');
    });

    test('more than three services are counted, not listed', () {
      final segments = availabilitySegments(
        WatchAvailability(
          ads: [offer('A'), offer('B'), offer('C'), offer('D'), offer('E')],
        ),
      );
      expect(segments.single.label, 'Streaming on');
      expect(segments.single.services, 'A, B, C and 2 more');
    });

    test(
        'free and with ads join the streaming line, each service once '
        'whatever its plan', () {
      // Fleabag, Predestination and The Beast in Me, as the catalog lists
      // them.
      final fleabag = availabilitySegments(
        WatchAvailability(
          stream: [
            offer('Amazon Prime Video'),
            offer('Amazon Prime Video with Ads'),
          ],
          free: [offer('Amazon Prime Video')],
          buy: [
            offer('Amazon Video'),
            offer('Apple TV Store'),
            offer('Google Play Movies'),
          ],
        ),
      );
      expect(
        [for (final line in fleabag) '${line.label} ${line.services}'],
        [
          'Streaming on Amazon Prime Video',
          'Buy on Amazon Video, Apple TV Store, Google Play Movies',
        ],
      );
      final predestination = availabilitySegments(
        WatchAvailability(
          stream: [offer('Sony Pictures Core Amazon Channel')],
          free: [offer('Fawesome')],
          ads: [offer('The Roku Channel')],
          rent: [offer('Amazon Video'), offer('Apple TV Store')],
          buy: [offer('Amazon Video'), offer('Apple TV Store')],
        ),
      );
      expect(
        [for (final line in predestination) '${line.label} ${line.services}'],
        [
          'Streaming on Sony Pictures Core, Fawesome, The Roku Channel',
          'Rent or buy on Amazon Video, Apple TV Store',
        ],
      );
      final beast = availabilitySegments(
        WatchAvailability(
          stream: [offer('Netflix'), offer('Netflix Standard with Ads')],
        ),
      );
      expect(beast.single.services, 'Netflix');
    });

    test('nothing known is nothing said', () {
      expect(availabilitySegments(null), isEmpty);
      expect(availabilitySegments(const WatchAvailability()), isEmpty);
    });
  });
}
