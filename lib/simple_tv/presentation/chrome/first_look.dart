/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

/// The rows' first appearance after the launcher starts. Until [revealed]
/// they are laid out but not drawn, so their pictures decode while the
/// painting shows; then they come on together the way an old set warms
/// up: a bright line across the middle opens into the picture, which
/// settles from a glow. Afterwards the rows are drawn as they are, with no
/// clip or overlay left behind.
class FirstLook extends StatefulWidget {
  const FirstLook({super.key, required this.revealed, required this.child});

  final bool revealed;
  final Widget child;

  /// The longest the rows wait for their pictures: past it they come on
  /// with whatever has arrived, and late pictures appear in their cards.
  static const waitLimit = Duration(milliseconds: 2500);

  /// A moment after the last picture arrives, for it to finish decoding.
  static const settle = Duration(milliseconds: 150);

  static const warmUp = Duration(milliseconds: 640);

  @override
  State<FirstLook> createState() => _FirstLookState();
}

class _FirstLookState extends State<FirstLook>
    with SingleTickerProviderStateMixin {
  // The rows keep their state (focus, scroll, decoded pictures) while the
  // wrappers around them come and go.
  final GlobalKey _content = GlobalKey();

  late final AnimationController _warm = AnimationController(
    vsync: this,
    duration: FirstLook.warmUp,
    value: widget.revealed ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant FirstLook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revealed && !oldWidget.revealed) _warm.forward(from: 0);
  }

  @override
  void dispose() {
    _warm.dispose();
    super.dispose();
  }

  // The line opens into the full picture over the first part.
  static const _open = Interval(0, 0.38, curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    // Dark rows take no focus: Down from the top bar stays where it is.
    final content = KeyedSubtree(
      key: _content,
      child: ExcludeFocus(excluding: !widget.revealed, child: widget.child),
    );
    if (!widget.revealed) return Opacity(opacity: 0, child: content);
    return AnimatedBuilder(
      animation: _warm,
      child: content,
      builder: (context, child) {
        final t = _warm.value;
        if (_warm.isCompleted) return child!;
        if (MediaQuery.disableAnimationsOf(context)) {
          return Opacity(opacity: t, child: child);
        }
        final open = 0.006 + 0.994 * _open.transform(t);
        // Bright as it opens, settling to the picture's own light.
        final glow = 0.55 * (1 - Curves.easeOut.transform(t));
        final line = t < 0.18 ? t / 0.18 : (1 - (t - 0.18) / 0.4).clamp(0.0, 1.0);
        final reach = t < 0.18 ? 0.15 + 0.85 * (t / 0.18) : 1.0;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            ClipRect(clipper: _Band(open), child: child),
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  clipper: _Band(open),
                  child: ColoredBox(
                    color: const Color(0xFFE6F1FF).withOpacity(glow),
                  ),
                ),
              ),
            ),
            if (line > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: reach,
                      // Faded through its colours rather than an opacity
                      // layer, which its wide glow would make costly.
                      child: Container(
                        height: 2 + 10 * (1 - line) * (t < 0.18 ? 0 : 1),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(line),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFE1F0FF)
                                  .withOpacity(0.65 * line),
                              blurRadius: 18,
                              spreadRadius: 6,
                            ),
                            BoxShadow(
                              color: const Color(0xFFB9D9F3)
                                  .withOpacity(0.35 * line),
                              blurRadius: 60,
                              spreadRadius: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The middle [fraction] of the area's height.
class _Band extends CustomClipper<Rect> {
  const _Band(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) {
    final height = size.height * fraction;
    return Rect.fromLTWH(0, (size.height - height) / 2, size.width, height);
  }

  @override
  bool shouldReclip(_Band oldClipper) => oldClipper.fraction != fraction;
}
