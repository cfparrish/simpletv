/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';
import '../widgets/artwork.dart';
import '../widgets/tv_focus_surface.dart';

const videoCardTitleKey = Key('video-card-title');
const videoCardMetaKey = Key('video-card-meta');
const videoCardDurationKey = Key('video-card-duration');

/// A card on one of YouTube's rows, drawn the way Google TV draws them: a
/// large thumbnail with the video's length in its corner, and the title and
/// the channel line under it. These rows have no hero, so everything the
/// viewer needs is on the card.
class VideoCard extends StatelessWidget {
  const VideoCard({
    super.key,
    required this.item,
    required this.metrics,
    required this.onFocus,
    required this.onPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
  });

  final ArrivalItem item;
  final TvMetrics metrics;
  final VoidCallback onFocus;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  /// The thumbnail's size: three and a quarter fit across a row.
  static const width = 516.0;
  static const artHeight = 290.0;

  /// The thumbnail, the gap under it, two lines of title and a line of
  /// channel and age, each line at 1.2 times its size.
  static const height = artHeight + 20 + 2 * 24 * 1.2 + 6 + 19 * 1.2 + 2;

  /// A slighter lift than the smaller cards': the ring of a card this wide
  /// would otherwise reach past the row's edge.
  static const focusScale = 1.04;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final duration = item.runtime;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: px(width),
          height: px(artHeight),
          child: TvFocusSurface(
            ensureVisibleOnFocus: false,
            focusNode: focusNode,
            focusScale: focusScale,
            borderRadius: BorderRadius.circular(metrics.cornerRadius),
            semanticLabel: [
              item.title,
              if (item.description.isNotEmpty) item.description,
              item.providerName,
            ].join(', '),
            onFocusChanged: (focused) {
              onFocusChanged(focused);
              if (focused) onFocus();
            },
            onKeyEvent: onKeyEvent,
            onPressed: onPressed,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ArtworkSurface(
                  artwork: item.artwork,
                  fallbackLabel: item.providerName,
                ),
                if (duration != null && duration > Duration.zero)
                  Positioned(
                    right: px(12),
                    bottom: px(12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xCC0A0D12),
                        borderRadius: BorderRadius.circular(px(6)),
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: px(8),
                          vertical: px(3),
                        ),
                        child: Text(
                          formatVideoLength(duration),
                          key: videoCardDurationKey,
                          style: tvText(
                            size: px(17),
                            weight: FontWeight.w600,
                            tabularFigures: true,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(height: px(20)),
        SizedBox(
          width: px(width),
          child: Text(
            item.title,
            key: videoCardTitleKey,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tvText(
              size: px(24),
              weight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
        if (item.description.isNotEmpty) ...[
          SizedBox(height: px(6)),
          SizedBox(
            width: px(width),
            child: Text(
              item.description,
              key: videoCardMetaKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tvText(
                size: px(19),
                weight: FontWeight.w500,
                color: TvColors.muted,
                height: 1.2,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A video's length the way YouTube writes it: `1:05:56`, `57:51`, `0:42`.
String formatVideoLength(Duration length) {
  final hours = length.inHours;
  final minutes = length.inMinutes.remainder(60);
  final seconds = length.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
  }
  return '$minutes:$seconds';
}
