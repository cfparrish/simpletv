/* Simple TV - GPL-3.0-or-later */

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../domain/models.dart';
import '../tv_design.dart';
import '../widgets/card_art.dart';
import '../widgets/compact_shelf.dart';
import '../widgets/tv_focus_surface.dart';

/// A Continue Watching card: the provider's artwork with its playback
/// progress, and under the card while it is focused, the title on one line
/// and the episode and time left on the next. The Ruh dot marks a title on
/// Ruh, whose panel has Rate and Lists.
class ContinueCard extends StatefulWidget {
  const ContinueCard({
    super.key,
    required this.item,
    required this.metrics,
    required this.mediaHeight,
    required this.onPressed,
    required this.onLongPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
    this.onRuh = false,
  });

  final ContinueWatchingItem item;
  final bool onRuh;
  final TvMetrics metrics;
  final double mediaHeight;
  final VoidCallback onPressed;
  final VoidCallback onLongPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  /// `S2 · E4 · 21 min left`, or the episode title when the provider gives
  /// no numbers; null when nothing beyond the title is known.
  static String? caption(ContinueWatchingItem item) {
    final parts = <String>[];
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    if (season != null && episode != null) {
      parts.add('S$season · E$episode');
    } else if (item.episodeTitle case final title?) {
      parts.add(title);
    }
    final position = item.position;
    final duration = item.duration;
    if (position != null && duration != null && duration > position) {
      final left = (duration - position).inMinutes;
      if (left > 0) parts.add('$left min left');
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  State<ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<ContinueCard> {
  bool _focused = false;

  /// Where the caption sits, measured once the focused card's place in its
  /// row is laid out; null until the card has had focus.
  _CaptionPlacement? _placement;

  /// The row's scroll position while the card has focus: the caption is
  /// placed again as the row moves under it.
  ScrollPosition? _rowPosition;
  bool _placementScheduled = false;

  TextStyle get _titleStyle => tvText(
        size: widget.metrics.px(22),
        weight: FontWeight.w700,
        height: 1.2,
      );

  TextStyle get _episodeStyle => tvText(
        size: widget.metrics.px(18),
        weight: FontWeight.w500,
        color: TvColors.muted,
        height: 1.2,
      );

  @override
  void didUpdateWidget(covariant ContinueCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A refresh can rename the item or move the card within its row.
    if (_focused) _schedulePlacement();
  }

  @override
  void dispose() {
    _rowPosition?.removeListener(_schedulePlacement);
    super.dispose();
  }

  void _handleFocus(bool focused) {
    setState(() => _focused = focused);
    widget.onFocusChanged(focused);
    _rowPosition?.removeListener(_schedulePlacement);
    _rowPosition = null;
    if (!focused) return;
    _rowPosition = Scrollable.maybeOf(context)?.position;
    _rowPosition?.addListener(_schedulePlacement);
    _schedulePlacement();
  }

  /// Places the caption after the frame in progress is laid out, when the
  /// card's place in the row is known.
  void _schedulePlacement() {
    if (_placementScheduled) return;
    _placementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _placementScheduled = false;
      _placeCaption();
    });
  }

  /// The caption is two lines (the title, then the episode and time left)
  /// that may run past the card, up to two card slots, as long as they stay
  /// inside the row: from the card's left edge when there is room to the
  /// right, else from its right edge, extending left and aligned right
  /// (moving Right walks focus to the row's edge before the row scrolls).
  /// The lines' natural widths are measured in the styles they are drawn
  /// in; the block is as wide as the longer one.
  void _placeCaption() {
    if (!mounted || !_focused) return;
    final row = Scrollable.maybeOf(context)?.context.findRenderObject();
    final card = context.findRenderObject();
    if (row is! RenderBox ||
        card is! RenderBox ||
        !row.hasSize ||
        !card.hasSize) {
      return;
    }
    final left = card.localToGlobal(Offset.zero, ancestor: row).dx;
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double natural(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: base.merge(style)),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width.ceilToDouble();
      painter.dispose();
      return width;
    }

    final episode = ContinueCard.caption(widget.item);
    final placement = _CaptionPlacement.fit(
      natural: math.max(
        natural(widget.item.title, _titleStyle),
        episode == null ? 0.0 : natural(episode, _episodeStyle),
      ),
      maxWidth: widget.metrics.px(TvCard.width * 2 + TvCard.gap),
      roomRight: row.size.width - left,
      roomLeft: left + card.size.width,
    );
    if (placement != _placement) setState(() => _placement = placement);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: widget.mediaHeight,
          child: TvFocusSurface(
            ensureVisibleOnFocus: false,
            focusNode: widget.focusNode,
            onFocusChanged: _handleFocus,
            onKeyEvent: widget.onKeyEvent,
            borderRadius: BorderRadius.circular(metrics.cornerRadius),
            semanticLabel: '${widget.item.title}, ${widget.item.providerName}',
            onPressed: widget.onPressed,
            onLongPressed: widget.onLongPressed,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CardArt(
                  artwork: widget.item.artwork,
                  title: widget.item.title,
                  metrics: metrics,
                  fallbackLabel: widget.item.providerName,
                ),
                if (widget.onRuh)
                  Positioned(
                    top: metrics.px(14),
                    right: metrics.px(14),
                    child: RuhCardDot(metrics: metrics),
                  ),
                if (widget.item.progress case final progress?)
                  Positioned(
                    left: metrics.px(14),
                    right: metrics.px(14),
                    bottom: metrics.px(12),
                    height: metrics.px(5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(metrics.px(3)),
                      child: LinearProgressIndicator(
                        value: progress,
                        backgroundColor: const Color(0x47FFFFFF),
                        color: TvColors.ink,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        // Clear of the focused card's scale and ring, which hang about ten
        // pixels below the art.
        SizedBox(height: metrics.px(11)),
        AnimatedOpacity(
          opacity: _focused ? 1 : 0,
          // A caption may run over its neighbours' slots, so the one being
          // left goes at once instead of fading across the next one.
          duration:
              _focused ? const Duration(milliseconds: 140) : Duration.zero,
          child: _caption(),
        ),
      ],
    );
  }

  Widget _caption() {
    final episode = ContinueCard.caption(widget.item);
    final placement = _placement;
    // Each line ends in its own ellipsis when the block cannot hold it.
    final lines = [
      Text(
        widget.item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _titleStyle,
      ),
      if (episode != null)
        Text(
          episode,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _episodeStyle,
        ),
    ];
    if (placement == null) {
      // Not placed yet (the card has not had focus, and the caption is not
      // showing): within the card.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: lines,
      );
    }
    // The card's own width, with the block hung from its left or right edge
    // and allowed past it; the row's height is unchanged.
    return SizedBox(
      width: double.infinity,
      child: OverflowBox(
        alignment: placement.fromRight ? Alignment.topRight : Alignment.topLeft,
        minWidth: placement.width,
        maxWidth: placement.width,
        fit: OverflowBoxFit.deferToChild,
        child: Column(
          crossAxisAlignment: placement.fromRight
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: lines,
        ),
      ),
    );
  }
}

/// The caption block's width, and the card edge it hangs from.
@immutable
class _CaptionPlacement {
  const _CaptionPlacement({required this.width, required this.fromRight});

  /// Lays out a block whose longer line is [natural] wide: its whole width
  /// up to [maxWidth], from the card's left edge when [roomRight] holds it,
  /// else from the card's right edge when [roomLeft] does, else on the
  /// roomier side at that side's width, where the lines are cut.
  factory _CaptionPlacement.fit({
    required double natural,
    required double maxWidth,
    required double roomRight,
    required double roomLeft,
  }) {
    final wanted = math.min(natural, maxWidth);
    if (wanted <= roomRight) {
      return _CaptionPlacement(width: wanted, fromRight: false);
    }
    if (wanted <= roomLeft) {
      return _CaptionPlacement(width: wanted, fromRight: true);
    }
    return roomRight >= roomLeft
        ? _CaptionPlacement(width: math.max(0.0, roomRight), fromRight: false)
        : _CaptionPlacement(width: math.max(0.0, roomLeft), fromRight: true);
  }

  final double width;

  /// Hangs from the card's right edge, extends left and aligns right.
  final bool fromRight;

  @override
  bool operator ==(Object other) =>
      other is _CaptionPlacement &&
      other.width == width &&
      other.fromRight == fromRight;

  @override
  int get hashCode => Object.hash(width, fromRight);
}
