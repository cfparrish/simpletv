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
                    _dispositionLabel(item.disposition),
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

  static String _dispositionLabel(LocalDisposition disposition) =>
      switch (disposition) {
        LocalDisposition.finished => 'Finished',
        LocalDisposition.caughtUp => 'Caught up',
        LocalDisposition.gaveUp => 'Moved on',
        LocalDisposition.hidden => 'Hidden',
      };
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
