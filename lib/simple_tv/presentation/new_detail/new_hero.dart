/* Simple TV - GPL-3.0-or-later */

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../tv_design.dart';
import '../widgets/art_shape.dart';
import '../widgets/artwork.dart';
import '../widgets/card_art.dart';
import '../widgets/compact_shelf.dart';
import 'hero_content.dart';
import 'preview_controller.dart';

/// The hero's text block (title, details, hint).
const newDetailStageKey = Key('new-detail-stage');

/// The hero's picture: the billboard region or the framed art.
const newDetailMediaFrameKey = Key('new-detail-media-frame');

/// New's hero for the focused card, laid out by the shape of its art: wide
/// art is a full-bleed billboard behind the text; square or portrait art,
/// and wide art too small for the billboard, sits framed on the right over
/// a wash of its own colours; no art leaves the painting behind the text. A provider preview, once it plays, takes
/// the art's place in the same region.
class NewHero extends StatelessWidget {
  const NewHero({
    super.key,
    required this.content,
    required this.metrics,
    required this.player,
    required this.previewFailed,
  });

  final HeroContent content;
  final TvMetrics metrics;
  final VideoPlayerController? player;
  final bool previewFailed;

  /// Where the shelves start under the hero, in design pixels; the home
  /// screen puts the page here.
  static const shelfTop = 606.0;

  /// The text block's top, and the line its bottom never passes: ten pixels
  /// above the shelves, whose first title sits twelve further down.
  static const textTop = 168.0;
  static const textBottom = 596.0;

  /// The title's sizes, biggest first: the design size, then the steps a
  /// title that wraps comes down through to stay clear of the shelves.
  static const titleSizes = [100.0, 84.0, 72.0];

  /// The synopsis at most; it gives up lines before the block would reach
  /// the shelves, and goes last.
  static const synopsisLines = 3;

  /// The frame for wide art too small for the billboard: 16:9, as wide as
  /// it can be and still end 54 px short of the text block.
  static const smallWideFrame = Size(720, 405);

  @override
  Widget build(BuildContext context) {
    final shape = artShapeOf(content.artwork);
    // A picture that will stay small is framed; one whose bigger copy is
    // on its way keeps the billboard it will fill.
    final framed = shape != ArtShape.wide ||
        (!content.largerArtworkComing && tooSmallForBillboard(content.artwork));
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            child: Stack(
              key: ValueKey(content.key),
              fit: StackFit.expand,
              children: [
                ..._art(shape, framed: framed),
                _TextBlock(
                  content: content,
                  metrics: metrics,
                  previewCountingDown: content.arrival != null &&
                      canPlayPreview(content.arrival!.previewVideoUri) &&
                      player == null &&
                      !previewFailed,
                  previewFailed: previewFailed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _art(ArtShape shape, {required bool framed}) {
    final px = metrics.px;
    final video = player;
    switch (shape) {
      case ArtShape.wide when !framed:
        return [
          const ColoredBox(color: TvColors.base),
          Positioned(
            top: 0,
            right: 0,
            width: px(1560),
            height: px(877.5),
            child: SizedBox(
              key: newDetailMediaFrameKey,
              child: video == null
                  ? ArtworkSurface(
                      artwork: content.artwork,
                      alignment: const Alignment(0.2, -0.2),
                    )
                  : AspectSafeMedia(
                      aspectRatio: video.value.aspectRatio,
                      matteColor: TvColors.base,
                      child: VideoPlayer(video),
                    ),
            ),
          ),
          const _BillboardScrim(),
        ];
      case ArtShape.wide:
      case ArtShape.square:
      case ArtShape.portrait:
        final frame = switch (shape) {
          ArtShape.square => const Size(450, 450),
          ArtShape.portrait => const Size(300, 450),
          _ => smallWideFrame,
        };
        return [
          const ColoredBox(color: TvColors.base),
          Positioned(
            left: 0,
            top: 0,
            width: px(1920),
            height: px(900),
            child: ArtWash(
              artwork: content.artwork,
              alignment: const Alignment(0.4, 0),
            ),
          ),
          const _WashScrim(),
          Positioned(
            top: px(128),
            right: px(150),
            width: px(frame.width),
            height: px(frame.height),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(px(16)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x8C000000),
                    blurRadius: 40,
                    offset: Offset(0, 20),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(px(16)),
                child: Stack(
                  key: newDetailMediaFrameKey,
                  fit: StackFit.expand,
                  children: [
                    if (video == null)
                      ArtworkSurface(artwork: content.artwork)
                    else
                      AspectSafeMedia(
                        aspectRatio: video.value.aspectRatio,
                        child: VideoPlayer(video),
                      ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(px(16)),
                          border: Border.all(color: const Color(0x1FFFFFFF)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
      case ArtShape.none:
        return [
          const _TextScrim(),
          if (video != null)
            Positioned(
              top: px(128),
              right: px(150),
              width: px(800),
              height: px(450),
              child: ClipRRect(
                key: newDetailMediaFrameKey,
                borderRadius: BorderRadius.circular(px(16)),
                child: AspectSafeMedia(
                  aspectRatio: video.value.aspectRatio,
                  child: VideoPlayer(video),
                ),
              ),
            ),
        ];
    }
  }
}

class _TextBlock extends StatelessWidget {
  const _TextBlock({
    required this.content,
    required this.metrics,
    required this.previewCountingDown,
    required this.previewFailed,
  });

  final HeroContent content;
  final TvMetrics metrics;
  final bool previewCountingDown;
  final bool previewFailed;

  static const _width = 900.0;
  static const _synopsisWidth = 760.0;
  static const _eyebrowDot = 9.0;
  static const _eyebrowGap = 10.0;
  static const _hintGlyph = 26.0;
  static const _previewIcon = 24.0;
  static const _credit = 'Availability from JustWatch';
  static const _previewLabel = 'PREVIEW IN 2s';
  static const _failedLabel = 'Preview unavailable';

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final styles = _TextStyles(px);
    final plan = _plan(context, styles);
    return Positioned(
      left: px(96),
      top: px(NewHero.textTop),
      width: px(_width),
      child: Column(
        key: newDetailStageKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (content.eyebrowDot) ...[
                RuhDot(size: px(_eyebrowDot)),
                SizedBox(width: px(_eyebrowGap)),
              ],
              Flexible(
                child: Text(
                  content.eyebrow.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: styles.eyebrow,
                ),
              ),
            ],
          ),
          SizedBox(height: px(14)),
          Text(
            content.title,
            maxLines: plan.titleLines,
            overflow: TextOverflow.ellipsis,
            style: styles.title(plan.titleSize),
          ),
          if (content.meta.isNotEmpty) ...[
            SizedBox(height: px(14)),
            _DottedLine(
              metrics: metrics,
              style: styles.muted,
              maxWidth: px(_width),
              pieces: _metaPieces,
            ),
          ],
          if (content.availability.isNotEmpty) ...[
            SizedBox(height: px(14)),
            _DottedLine(
              metrics: metrics,
              style: styles.muted,
              maxWidth: px(_width),
              pieces: _availabilityPieces(styles),
            ),
          ],
          if (content.synopsis case final synopsis?
              when plan.synopsisLines > 0) ...[
            SizedBox(height: px(16)),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: px(_synopsisWidth)),
              child: Text(
                synopsis,
                maxLines: plan.synopsisLines,
                overflow: TextOverflow.ellipsis,
                style: styles.synopsis,
              ),
            ),
          ],
          SizedBox(height: px(18)),
          if (previewCountingDown)
            Row(
              children: [
                Icon(
                  Icons.play_arrow_rounded,
                  color: TvColors.ink,
                  size: px(_previewIcon),
                ),
                SizedBox(width: px(8)),
                Text(_previewLabel, style: styles.preview),
              ],
            )
          else if (content.hint case final hint?)
            Row(
              children: [
                _KeyGlyph(size: px(_hintGlyph)),
                SizedBox(width: px(12)),
                Text(hint, style: styles.hint),
              ],
            ),
          if (previewFailed) ...[
            SizedBox(height: px(10)),
            Text(_failedLabel, style: styles.failed),
          ],
        ],
      ),
    );
  }

  List<InlineSpan> get _metaPieces => [
        for (final item in content.meta) TextSpan(text: item),
      ];

  /// Each group as "Streaming on HBO Max", the services in the stronger
  /// weight, then the JustWatch credit.
  List<InlineSpan> _availabilityPieces(_TextStyles styles) => [
        for (final segment in content.availability)
          TextSpan(
            text: '${segment.label} ',
            children: [
              TextSpan(text: segment.services, style: styles.services),
            ],
          ),
        TextSpan(text: _credit, style: styles.credit),
      ];

  /// The title size and the synopsis lines that keep the block above
  /// [NewHero.textBottom]: the title at the first of [NewHero.titleSizes]
  /// that holds it on one line (or the smallest), then the synopsis at three
  /// lines, two, one or none, and last the title on one line with an
  /// ellipsis: the first that fits. Every part is measured in
  /// the style it is drawn in and stacked as the column stacks them, so the
  /// sum is the block's real height; the widget tests check the drawn block
  /// against the same line.
  ({double titleSize, int titleLines, int synopsisLines}) _plan(
    BuildContext context,
    _TextStyles styles,
  ) {
    final px = metrics.px;
    final width = px(_width);
    final scaler = MediaQuery.textScalerOf(context);
    // Text merges its style into the ambient one; so must the measurement.
    final base = DefaultTextStyle.of(context).style;
    final budget = px(NewHero.textBottom - NewHero.textTop) + 0.5;

    ({Size size, int lines}) measure(
      InlineSpan span, {
      double maxWidth = double.infinity,
      int? maxLines,
    }) {
      final painter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
      )..layout(maxWidth: maxWidth);
      final result = (
        size: painter.size,
        lines: painter.computeLineMetrics().length,
      );
      painter.dispose();
      return result;
    }

    double text(
      String text,
      TextStyle style, {
      double maxWidth = double.infinity,
      int? maxLines,
    }) =>
        measure(
          TextSpan(text: text, style: base.merge(style)),
          maxWidth: maxWidth,
          maxLines: maxLines,
        ).size.height;

    // The parts around the title and the synopsis, top to bottom.
    var fixed = math.max(
      content.eyebrowDot ? px(_eyebrowDot) : 0.0,
      text(
        content.eyebrow.toUpperCase(),
        styles.eyebrow,
        maxWidth:
            width - (content.eyebrowDot ? px(_eyebrowDot + _eyebrowGap) : 0),
        maxLines: 1,
      ),
    );
    fixed += px(14);
    if (content.meta.isNotEmpty) {
      fixed += px(14) +
          _DottedLine.layOut(context, metrics, _metaPieces, styles.muted, width)
              .height;
    }
    if (content.availability.isNotEmpty) {
      fixed += px(14) +
          _DottedLine.layOut(
            context,
            metrics,
            _availabilityPieces(styles),
            styles.muted,
            width,
          ).height;
    }
    fixed += px(18);
    if (previewCountingDown) {
      fixed += math.max(px(_previewIcon), text(_previewLabel, styles.preview));
    } else if (content.hint case final hint?) {
      fixed += math.max(px(_hintGlyph), text(hint, styles.hint));
    }
    if (previewFailed) fixed += px(10) + text(_failedLabel, styles.failed);

    // The title at each size, until one holds it on a line.
    final titles = <(double, double)>[];
    for (final size in NewHero.titleSizes) {
      final title = measure(
        TextSpan(text: content.title, style: base.merge(styles.title(size))),
        maxWidth: width,
        maxLines: 2,
      );
      titles.add((size, title.size.height));
      if (title.lines <= 1) break;
    }
    double synopsis(int lines) {
      final value = content.synopsis;
      if (value == null || lines == 0) return 0;
      return px(16) +
          text(
            value,
            styles.synopsis,
            maxWidth: px(_synopsisWidth),
            maxLines: lines,
          );
    }

    bool fits(double titleHeight, int lines) =>
        fixed + titleHeight + synopsis(lines) <= budget;

    for (final (size, height) in titles) {
      if (fits(height, NewHero.synopsisLines)) {
        return (
          titleSize: size,
          titleLines: 2,
          synopsisLines: NewHero.synopsisLines,
        );
      }
    }
    final (size, height) = titles.last;
    for (var lines = NewHero.synopsisLines - 1; lines >= 0; lines--) {
      if (fits(height, lines)) {
        return (titleSize: size, titleLines: 2, synopsisLines: lines);
      }
    }
    // Last of all the title gives up its second line to an ellipsis, which
    // may leave room for some of the synopsis again.
    final oneLine = measure(
      TextSpan(text: content.title, style: base.merge(styles.title(size))),
      maxWidth: width,
      maxLines: 1,
    ).size.height;
    for (var lines = NewHero.synopsisLines; lines > 0; lines--) {
      if (fits(oneLine, lines)) {
        return (titleSize: size, titleLines: 1, synopsisLines: lines);
      }
    }
    return (titleSize: size, titleLines: 1, synopsisLines: 0);
  }
}

/// The text block's styles, built once per build and shared by the drawing
/// and the measuring.
class _TextStyles {
  _TextStyles(this.px)
      : eyebrow = tvText(
          size: px(17),
          weight: FontWeight.w700,
          color: TvColors.accent,
          letterSpacing: px(2.7),
        ),
        muted = tvText(
          size: px(24),
          weight: FontWeight.w500,
          color: TvColors.muted,
        ),
        services = tvText(size: px(24), weight: FontWeight.w600),
        credit = tvText(size: px(18), color: TvColors.faint),
        synopsis = tvText(size: px(24), height: 1.45, color: TvColors.muted),
        preview = tvText(
          size: px(15),
          weight: FontWeight.w800,
          color: TvColors.muted,
          letterSpacing: px(1.8),
        ),
        hint = tvText(
          size: px(19),
          weight: FontWeight.w600,
          color: TvColors.faint,
        ),
        failed = tvText(
          size: px(15),
          weight: FontWeight.w500,
          color: TvColors.faint,
        );

  final double Function(double) px;
  final TextStyle eyebrow;
  final TextStyle muted;
  final TextStyle services;
  final TextStyle credit;
  final TextStyle synopsis;
  final TextStyle preview;
  final TextStyle hint;
  final TextStyle failed;

  /// The title at [size] design pixels; its tracking scales with it.
  TextStyle title(double size) => tvText(
        size: px(size),
        weight: FontWeight.w800,
        height: 0.98,
        letterSpacing: px(-0.025 * size),
      );
}

/// Short pieces of text laid out line by line with a small dot between
/// neighbours: the pieces are packed greedily, a dot goes only between two
/// pieces that share a line, so no line starts or ends with one, and a piece
/// too wide for a line has the line to itself and wraps there.
class _DottedLine extends StatelessWidget {
  const _DottedLine({
    required this.metrics,
    required this.pieces,
    required this.style,
    required this.maxWidth,
  });

  final TvMetrics metrics;
  final List<InlineSpan> pieces;

  /// The style the pieces start from; a piece's own style goes on top.
  final TextStyle style;
  final double maxWidth;

  /// Which pieces share each line, and the height of the whole. The text
  /// block plans its height with this, so what it plans is what is drawn.
  static ({List<List<int>> lines, double height}) layOut(
    BuildContext context,
    TvMetrics metrics,
    List<InlineSpan> pieces,
    TextStyle style,
    double maxWidth,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final sizes = <Size>[];
    for (final piece in pieces) {
      final painter = TextPainter(
        text: TextSpan(style: style, children: [piece]),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth);
      // Rounded up, so that a line packed to the limit cannot overflow.
      sizes.add(Size(painter.width.ceilToDouble(), painter.height));
      painter.dispose();
    }
    final separator = metrics.px(14) * 2 + metrics.px(5);
    final lines = <List<int>>[];
    var lineWidth = 0.0;
    for (var index = 0; index < sizes.length; index++) {
      final width = sizes[index].width;
      if (lines.isNotEmpty && lineWidth + separator + width <= maxWidth) {
        lines.last.add(index);
        lineWidth += separator + width;
      } else {
        lines.add([index]);
        lineWidth = width;
      }
    }
    var height = metrics.px(8) * math.max(0, lines.length - 1);
    for (final line in lines) {
      var lineHeight = line.length > 1 ? metrics.px(5) : 0.0;
      for (final index in line) {
        lineHeight = math.max(lineHeight, sizes[index].height);
      }
      height += lineHeight;
    }
    return (lines: lines, height: height);
  }

  @override
  Widget build(BuildContext context) {
    final lines = layOut(context, metrics, pieces, style, maxWidth).lines;
    final gap = SizedBox(width: metrics.px(14));
    final dot = SizedBox.square(
      dimension: metrics.px(5),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: TvColors.faint,
          shape: BoxShape.circle,
        ),
      ),
    );
    return DefaultTextStyle(
      style: style,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var line = 0; line < lines.length; line++) ...[
            if (line > 0) SizedBox(height: metrics.px(8)),
            if (lines[line].length == 1)
              Text.rich(pieces[lines[line].single])
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var at = 0; at < lines[line].length; at++) ...[
                    if (at > 0) ...[gap, dot, gap],
                    Text.rich(pieces[lines[line][at]]),
                  ],
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// The remote's Select key, as a ring with a dot.
class _KeyGlyph extends StatelessWidget {
  const _KeyGlyph({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: TvColors.faint, width: 2),
          ),
          child: Center(
            child: SizedBox.square(
              dimension: size * 8 / 26,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: TvColors.faint,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      );
}

/// Three gradients over the billboard: a fade from the left for the text, a
/// fade from the bottom into the shelves, and a touch of shade at the top
/// for the clock and tabs.
class _BillboardScrim extends StatelessWidget {
  const _BillboardScrim();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0, 0.2, 0.38, 0.58, 0.7],
                  colors: [
                    TvColors.base,
                    Color(0xF20A0D12),
                    Color(0x9E0A0D12),
                    Color(0x1F0A0D12),
                    Color(0x000A0D12),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.26, 0.42, 0.62],
                  colors: [
                    TvColors.base,
                    TvColors.base,
                    Color(0xB80A0D12),
                    Color(0x000A0D12),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.16],
                  colors: [Color(0x8C0A0D12), Color(0x000A0D12)],
                ),
              ),
            ),
          ],
        ),
      );
}

/// Over the wash behind framed art.
class _WashScrim extends StatelessWidget {
  const _WashScrim();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0, 0.4, 0.7, 1],
                  colors: [
                    Color(0xE00A0D12),
                    Color(0x990A0D12),
                    Color(0x330A0D12),
                    Color(0x1A0A0D12),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.26, 0.44, 0.64],
                  colors: [
                    TvColors.base,
                    TvColors.base,
                    Color(0x990A0D12),
                    Color(0x000A0D12),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

/// The preview once it has filled the screen: the video, aspect
/// safe, and a hint that any direction returns to the page.
class FullScreenPreview extends StatelessWidget {
  const FullScreenPreview({
    super.key,
    required this.player,
    required this.metrics,
  });

  final VideoPlayerController player;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: player.value.aspectRatio > 0
                    ? player.value.aspectRatio
                    : 16 / 9,
                child: VideoPlayer(player),
              ),
            ),
            Positioned(
              left: metrics.safeX,
              bottom: metrics.safeY,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0x99000000),
                  borderRadius: BorderRadius.circular(metrics.px(18)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: metrics.px(16),
                    vertical: metrics.px(9),
                  ),
                  child: Text(
                    'Press a direction to return',
                    style: tvText(
                      size: metrics.px(19),
                      weight: FontWeight.w600,
                      color: TvColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Over the painting when a title has no art: just enough shade for the
/// text to read.
class _TextScrim extends StatelessWidget {
  const _TextScrim();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0, 0.42, 0.72],
                  colors: [
                    Color(0xDB0A0D12),
                    Color(0x800A0D12),
                    Color(0x1A0A0D12),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.26, 0.44, 0.64],
                  colors: [
                    TvColors.base,
                    TvColors.base,
                    Color(0xB30A0D12),
                    Color(0x260A0D12),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}
