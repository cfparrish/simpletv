/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../tv_design.dart';
import 'tv_focus_surface.dart';

/// The pill button used by the state panels and Settings: a quiet fill at
/// rest, solid ink when focused.
class TvActionButton extends StatefulWidget {
  const TvActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.metrics,
    this.autofocus = false,
    this.focusNode,
    this.onKeyEvent,
    this.onFocusChanged,
  });

  final String label;
  final VoidCallback onPressed;
  final TvMetrics metrics;
  final bool autofocus;
  final FocusNode? focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;
  final ValueChanged<bool>? onFocusChanged;

  @override
  State<TvActionButton> createState() => _TvActionButtonState();
}

class _TvActionButtonState extends State<TvActionButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    return SizedBox(
      height: metrics.px(56),
      child: TvFocusSurface(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        onKeyEvent: widget.onKeyEvent,
        onFocusChanged: (focused) {
          setState(() => _focused = focused);
          widget.onFocusChanged?.call(focused);
        },
        borderRadius: BorderRadius.circular(metrics.px(28)),
        focusScale: 1.02,
        focusRingWidth: 0,
        semanticLabel: widget.label,
        onPressed: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: metrics.px(28)),
          color: _focused ? TvColors.ink : TvColors.pill,
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: tvText(
              size: metrics.px(22),
              weight: FontWeight.w600,
              color: _focused ? TvColors.onInk : TvColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}
