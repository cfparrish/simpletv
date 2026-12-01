/* Simple TV - GPL-3.0-or-later */

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'tv_design.dart';
import 'widgets/tv_focus_surface.dart';

/// Where the circles find the apps' icons. It sits above the app, so the
/// home screen and Settings (a route of its own) share one source.
class AppIconScope extends InheritedWidget {
  const AppIconScope({super.key, required this.source, required super.child});

  final AppIconSource? source;

  static AppIconSource? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppIconScope>()?.source;

  @override
  bool updateShouldNotify(AppIconScope oldWidget) => oldWidget.source != source;
}

/// An app's own icon in a circle, as Google TV's apps row draws it.
/// Until the icon arrives, and for an app with none, the circle is
/// the app's colour with its initial.
class AppIcon extends StatefulWidget {
  const AppIcon({super.key, required this.app, required this.size});

  final InstalledApp app;
  final double size;

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  AppIconSource? _source;
  Uint8List? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _source = AppIconScope.of(context);
    _resolve();
  }

  @override
  void didUpdateWidget(AppIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app.packageName != widget.app.packageName ||
        oldWidget.app.updatedAt != widget.app.updatedAt) {
      _resolve();
    }
  }

  void _resolve() {
    final source = _source;
    final app = widget.app;
    _bytes = source?.cached(app);
    if (source == null || _bytes != null) return;
    source.load(app).then<void>(
      (bytes) {
        if (!mounted || bytes == null) return;
        if (widget.app.packageName != app.packageName ||
            widget.app.updatedAt != app.updatedAt) {
          return;
        }
        setState(() => _bytes = bytes);
      },
      // Any failure leaves the initial; a circle drawn later asks again.
      onError: (Object _) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return SizedBox.square(
      dimension: widget.size,
      child: ClipOval(
        child: bytes != null
            ? Image.memory(
                bytes,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => _Initial(app: widget.app),
              )
            : _Initial(app: widget.app),
      ),
    );
  }
}

/// The circle without an icon: the app's initial on its colour.
class _Initial extends StatelessWidget {
  const _Initial({required this.app});

  final InstalledApp app;

  @override
  Widget build(BuildContext context) {
    final color = Color(app.accentColor);
    final light = color.computeLuminance() > 0.45;
    final initial = app.label.trim().isEmpty
        ? '?'
        : app.label.trim().characters.first.toUpperCase();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.08)!,
            Color.lerp(color, Colors.black, 0.45)!,
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: Text(
            initial,
            style: tvText(
              size: constraints.maxWidth * 0.42,
              weight: FontWeight.w800,
              color: light ? TvColors.onInk : TvColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// An app on For You's row and the Apps page: its icon in a circle with
/// the TV's name for it underneath. The focused circle grows and
/// wears the ink ring, and its name brightens. The widget is the circle's
/// size; the name hangs below it, [nameWidth] wide, in room the parent
/// leaves ([nameHeight]) or in the gap under For You's row, which shows the
/// names only while it has focus ([showName]), as Google TV's apps row does.
class AppCircle extends StatefulWidget {
  const AppCircle({
    super.key,
    required this.app,
    required this.metrics,
    required this.diameter,
    required this.nameWidth,
    required this.onPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
    this.showName = true,
  });

  final InstalledApp app;
  final TvMetrics metrics;
  final double diameter;
  final double nameWidth;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final bool showName;

  /// The room the name takes under the circle.
  static double nameHeight(TvMetrics metrics) => metrics.px(50);

  @override
  State<AppCircle> createState() => _AppCircleState();
}

class _AppCircleState extends State<AppCircle> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final px = widget.metrics.px;
    final diameter = widget.diameter;
    final overhang = (widget.nameWidth - diameter) / 2;
    return SizedBox.square(
      dimension: diameter,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: TvFocusSurface(
              ensureVisibleOnFocus: false,
              focusNode: widget.focusNode,
              onFocusChanged: (focused) {
                setState(() => _focused = focused);
                widget.onFocusChanged(focused);
              },
              onKeyEvent: widget.onKeyEvent,
              borderRadius: BorderRadius.circular(diameter / 2),
              focusScale: 1.1,
              semanticLabel: widget.app.label,
              onPressed: widget.onPressed,
              child: AppIcon(app: widget.app, size: diameter),
            ),
          ),
          if (widget.showName)
            Positioned(
              left: -overhang,
              right: -overhang,
              top: diameter + px(_focused ? 20 : 14),
              child: Text(
                widget.app.label,
                key: appNameKey(widget.app),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: tvText(
                  size: px(_focused ? 23 : 21),
                  weight: _focused ? FontWeight.w700 : FontWeight.w600,
                  color: _focused ? TvColors.ink : TvColors.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The name under an app's circle, for tests.
Key appNameKey(InstalledApp app) => Key('app-name-${app.id}');

/// An app as a small circle, for the corner of a catalog card: the same
/// icon as its circle on the home screen, with a dark edge so it reads over
/// any picture.
class AppChip extends StatelessWidget {
  const AppChip({super.key, required this.app, required this.metrics});

  final InstalledApp app;
  final TvMetrics metrics;

  /// The chip's width and height.
  static double sizeFor(TvMetrics metrics) => metrics.px(30);

  @override
  Widget build(BuildContext context) {
    final size = sizeFor(metrics);
    return Container(
      key: appChipKey(app),
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0x59080A0E),
          width: metrics.px(1),
        ),
      ),
      child: AppIcon(app: app, size: size),
    );
  }
}

Key appChipKey(InstalledApp app) => Key('app-chip-${app.id}');
