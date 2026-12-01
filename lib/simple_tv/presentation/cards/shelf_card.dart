/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../new_detail/preview_controller.dart';
import '../tv_design.dart';
import '../widgets/card_art.dart';
import '../widgets/tv_focus_surface.dart';

/// The landscape New card: provider programs and catalog titles alike. The
/// hero above the shelves names the focused title, so the card itself is
/// artwork only (by its shape, see CardArt), with a play glyph when a
/// provider preview exists.
class ShelfCard extends StatelessWidget {
  const ShelfCard({
    super.key,
    required this.artwork,
    required this.title,
    required this.semanticLabel,
    required this.fallbackLabel,
    required this.metrics,
    required this.onFocus,
    required this.onPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
    this.previewVideoUri,
    this.previewBadgeKey,
  });

  final ArtworkReference artwork;
  final String title;
  final String semanticLabel;
  final String? fallbackLabel;
  final TvMetrics metrics;
  final VoidCallback onFocus;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final Uri? previewVideoUri;
  final Key? previewBadgeKey;

  @override
  Widget build(BuildContext context) => TvFocusSurface(
        ensureVisibleOnFocus: false,
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(metrics.cornerRadius),
        semanticLabel: semanticLabel,
        onFocusChanged: (focused) {
          onFocusChanged(focused);
          if (focused) onFocus();
        },
        onKeyEvent: onKeyEvent,
        onPressed: onPressed,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CardArt(
              artwork: artwork,
              title: title,
              metrics: metrics,
              fallbackLabel: fallbackLabel,
            ),
            if (canPlayPreview(previewVideoUri))
              Positioned(
                key: previewBadgeKey,
                top: metrics.px(12),
                right: metrics.px(12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xB20A0D12),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xB8FFFFFF)),
                  ),
                  child: SizedBox.square(
                    dimension: metrics.px(32),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: metrics.px(20),
                      color: TvColors.ink,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
