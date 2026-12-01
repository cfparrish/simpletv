/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tv_design.dart';

/// The keys a TV remote or keyboard sends for "Select".
bool isTvSelectKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.numpadEnter ||
    key == LogicalKeyboardKey.select;

/// A focusable, pressable surface. Focus is a ring of ink just outside the
/// edge and a small scale; nothing blurs or glows, which older TVs repay in
/// smooth motion. Chrome that fills itself when focused (a tab, a button)
/// turns the ring off and reads the focus from [onFocusChanged].
class TvFocusSurface extends StatefulWidget {
  const TvFocusSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    this.onPressed,
    this.onLongPressed,
    this.onFocusChanged,
    this.focusNode,
    this.onKeyEvent,
    this.autofocus = false,
    this.focusScale = 1.07,
    this.focusRingWidth = 4,
    this.focusRingColor = TvColors.focus,
    this.restingBorder = true,
    this.semanticLabel,
    this.ensureVisibleOnFocus = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPressed;
  final ValueChanged<bool>? onFocusChanged;
  final FocusNode? focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;
  final bool autofocus;
  final double focusScale;

  /// The ring's width in logical pixels; zero draws no ring.
  final double focusRingWidth;
  final Color focusRingColor;

  /// The one-pixel edge drawn inside the surface while it is not focused.
  final bool restingBorder;
  final String? semanticLabel;
  final bool ensureVisibleOnFocus;

  @override
  State<TvFocusSurface> createState() => _TvFocusSurfaceState();
}

class _TvFocusSurfaceState extends State<TvFocusSurface> {
  FocusNode? _ownedFocusNode;
  Timer? _holdTimer;
  bool _focused = false;
  // A Select press this surface saw go down and has not yet seen come up.
  // Only such a press may activate the surface: the key-up of a press that
  // started elsewhere (on a dialog button that closed and handed focus back
  // here) is a stray and is ignored.
  bool _selectPressed = false;
  bool _longPressTriggered = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    // A surface created under a node that already has focus (a card
    // rebuilt in a new place while its node kept the focus) never hears a
    // focus change, so it starts focused and tells its owner once built.
    if (_focusNode.hasFocus) {
      _focused = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focusNode.hasFocus) widget.onFocusChanged?.call(true);
      });
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final delegated = widget.onKeyEvent?.call(node, event);
    if (delegated != null && delegated != KeyEventResult.ignored) {
      return delegated;
    }
    if (event.logicalKey == LogicalKeyboardKey.contextMenu &&
        event is KeyDownEvent) {
      widget.onLongPressed?.call();
      return KeyEventResult.handled;
    }

    if (!isTvSelectKey(event.logicalKey)) return KeyEventResult.ignored;

    if (event is KeyDownEvent) {
      _selectPressed = true;
      _longPressTriggered = false;
      _holdTimer?.cancel();
      if (widget.onLongPressed != null) {
        // The hold only arms the long press. Opening a menu here, while the
        // key is still down, let the remote's key repeats and the final
        // key-up land on the menu's autofocused button.
        _holdTimer = Timer(const Duration(milliseconds: 620), () {
          _longPressTriggered = true;
        });
      }
      return KeyEventResult.handled;
    }

    if (event is KeyUpEvent) {
      if (!_selectPressed) return KeyEventResult.ignored;
      _selectPressed = false;
      _holdTimer?.cancel();
      final longPress = _longPressTriggered;
      _longPressTriggered = false;
      if (longPress) {
        widget.onLongPressed?.call();
      } else {
        widget.onPressed?.call();
      }
      return KeyEventResult.handled;
    }

    // Repeats of a held Select stay here instead of reaching whatever is
    // underneath or inside a dialog.
    return KeyEventResult.handled;
  }

  void _cancelPress() {
    _holdTimer?.cancel();
    _selectPressed = false;
    _longPressTriggered = false;
  }

  void _handleFocus(bool focused) {
    // A press cannot complete on a surface that lost focus in the middle of
    // it; the key-up will reach whatever took the focus and be ignored there.
    if (!focused) _cancelPress();
    setState(() => _focused = focused);
    widget.onFocusChanged?.call(focused);
    if (focused && widget.ensureVisibleOnFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final scrollable = Scrollable.maybeOf(context);
        final renderObject = context.findRenderObject();
        if (scrollable == null || renderObject == null) return;
        // Move only the nearest viewport. Scrollable.ensureVisible walks every
        // ancestor viewport, which made a horizontal card reveal also nudge
        // the page's vertical scroll position and leave clipped shelf slivers.
        scrollable.position.ensureVisible(
          renderObject,
          duration: const Duration(milliseconds: 210),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      });
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget.focusRingWidth;
    return Semantics(
      button: widget.onPressed != null,
      focusable: true,
      focused: _focused,
      label: widget.semanticLabel,
      child: Focus(
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        onFocusChange: _handleFocus,
        onKeyEvent: _handleKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => _focusNode.requestFocus(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            onLongPress: widget.onLongPressed,
            child: AnimatedScale(
              scale: _focused ? widget.focusScale : 1,
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.passthrough,
                children: [
                  ClipRRect(
                    borderRadius: widget.borderRadius,
                    child: Stack(
                      fit: StackFit.passthrough,
                      children: [
                        widget.child,
                        if (widget.restingBorder)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: widget.borderRadius,
                                  border: Border.all(color: TvColors.hairline),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_focused && ring > 0)
                    Positioned(
                      left: -ring,
                      top: -ring,
                      right: -ring,
                      bottom: -ring,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: widget.borderRadius +
                                BorderRadius.circular(ring),
                            border: Border.all(
                              color: widget.focusRingColor,
                              width: ring,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
