/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';
import '../widgets/card_art.dart';
import '../widgets/compact_shelf.dart';
import '../widgets/tv_focus_surface.dart';

/// A Finished or moved on card: artwork, title and the local disposition,
/// with the Ruh dot when the title is on Ruh.
class HistoryCard extends StatelessWidget {
  const HistoryCard({
    super.key,
    required this.item,
    required this.metrics,
    required this.onPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
    this.onRuh = false,
  });

  final CompletedItem item;
  final bool onRuh;
  final TvMetrics metrics;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  @override
  Widget build(BuildContext context) => TvFocusSurface(
        ensureVisibleOnFocus: false,
        focusNode: focusNode,
        onFocusChanged: onFocusChanged,
        onKeyEvent: onKeyEvent,
        borderRadius: BorderRadius.circular(metrics.cornerRadius),
        semanticLabel: item.title,
        onPressed: onPressed,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CardArt(
              artwork: item.artwork,
              title: item.title,
              metrics: metrics,
              fallbackLabel: item.providerName,
            ),
            const _CardScrim(),
            if (onRuh)
              Positioned(
                top: metrics.px(14),
                right: metrics.px(14),
                child: RuhCardDot(metrics: metrics),
              ),
            Positioned(
              left: metrics.px(16),
              right: metrics.px(16),
              bottom: metrics.px(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        tvText(size: metrics.px(20), weight: FontWeight.w700),
                  ),
                  SizedBox(height: metrics.px(2)),
                  Text(
                    label(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tvText(
                      size: metrics.px(15),
                      weight: FontWeight.w500,
                      color: TvColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  /// The line under the card's title: how it got here, and for one its app
  /// dropped before the end, where it stopped.
  static String label(CompletedItem item) {
    final episode = item.isEpisodic
        ? episodeLabel(
            seasonNumber: item.seasonNumber,
            episodeNumber: item.episodeNumber,
            episodeTitle: item.episodeTitle,
          )
        : null;
    return switch (item.disposition) {
      LocalDisposition.finished => 'Finished',
      LocalDisposition.caughtUp => 'Caught up',
      LocalDisposition.gaveUp =>
        episode == null ? 'Moved on' : 'Moved on at $episode',
      LocalDisposition.stopped => switch ((episode, _timeLeft(item))) {
          (final episode?, _) => 'Stopped at $episode',
          (null, final left?) => 'Stopped with $left left',
          (null, null) => 'Stopped partway',
        },
      LocalDisposition.hidden => 'Hidden',
    };
  }

  static String? _timeLeft(CompletedItem item) {
    final position = item.position;
    final duration = item.duration;
    if (position == null || duration == null || duration <= position) {
      return null;
    }
    final minutes = (duration - position).inMinutes;
    if (minutes <= 0) return null;
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }
}

class _CardScrim extends StatelessWidget {
  const _CardScrim();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.2, 0.58, 1],
            colors: [Colors.transparent, Color(0x28000000), Color(0xE8000000)],
          ),
        ),
      );
}
