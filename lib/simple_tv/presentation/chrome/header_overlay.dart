/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/material.dart';

import '../tv_design.dart';
import '../widgets/tv_focus_surface.dart';

const clockPanelKey = Key('clock-panel');
const settingsButtonKey = Key('settings-button');
const quickSettingsButtonKey = Key('quick-settings-button');

/// The clock and the two glyphs, top right (the TV's quick settings, then
/// the launcher's Settings), painted over the page in their own repaint
/// boundary so a ticking clock never repaints the shelves.
class HeaderOverlay extends StatelessWidget {
  const HeaderOverlay({
    super.key,
    required this.metrics,
    required this.fixedNow,
    required this.onSettings,
    required this.settingsFocusNode,
    required this.onSettingsKeyEvent,
    required this.onSettingsFocusChanged,
    required this.onQuickSettings,
    required this.quickSettingsFocusNode,
    required this.onQuickSettingsKeyEvent,
  });

  final TvMetrics metrics;
  final DateTime? fixedNow;
  final VoidCallback onSettings;
  final FocusNode settingsFocusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onSettingsKeyEvent;

  /// Focus on either glyph, which is not a destination.
  final ValueChanged<bool> onSettingsFocusChanged;
  final VoidCallback onQuickSettings;
  final FocusNode quickSettingsFocusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onQuickSettingsKeyEvent;

  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClockPanel(metrics: metrics, fixedNow: fixedNow),
              _GlyphButton(
                buttonKey: quickSettingsButtonKey,
                slot: 1,
                icon: Icons.settings_rounded,
                semanticLabel: 'Open TV quick settings',
                metrics: metrics,
                onPressed: onQuickSettings,
                focusNode: quickSettingsFocusNode,
                onKeyEvent: onQuickSettingsKeyEvent,
                onFocusChanged: onSettingsFocusChanged,
              ),
              _GlyphButton(
                buttonKey: settingsButtonKey,
                slot: 0,
                icon: Icons.tune_rounded,
                semanticLabel: 'Open settings',
                metrics: metrics,
                onPressed: onSettings,
                focusNode: settingsFocusNode,
                onKeyEvent: onSettingsKeyEvent,
                onFocusChanged: onSettingsFocusChanged,
              ),
            ],
          ),
        ),
      );
}

/// The time and date, top left, on every screen.
class ClockPanel extends StatefulWidget {
  const ClockPanel({super.key, required this.metrics, this.fixedNow});

  final TvMetrics metrics;
  final DateTime? fixedNow;

  @override
  State<ClockPanel> createState() => _ClockPanelState();
}

class _ClockPanelState extends State<ClockPanel> {
  Timer? _timer;
  late DateTime _now;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _now = widget.fixedNow ?? DateTime.now();
    if (widget.fixedNow == null) {
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final hour = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final minute = _now.minute.toString().padLeft(2, '0');
    final date =
        '${_weekdays[_now.weekday - 1]}, ${_months[_now.month - 1]} ${_now.day}';
    return Positioned(
      left: metrics.safeX,
      top: metrics.px(46),
      child: SizedBox(
        key: clockPanelKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$hour:$minute',
              style: tvText(
                size: metrics.px(44),
                height: 1,
                letterSpacing: metrics.px(-0.88),
                tabularFigures: true,
              ),
            ),
            SizedBox(height: metrics.px(4)),
            Text(
              date,
              maxLines: 1,
              style: tvText(
                size: metrics.px(18),
                weight: FontWeight.w500,
                color: TvColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round glyph at the top right: the launcher's Settings (sliders) or,
/// left of it, the TV's quick settings (a gear, as Google TV draws its
/// own). [active] is the ink fill it shows while focused on the home
/// screen and, for Settings, while Settings is open.
class SettingsGlyph extends StatelessWidget {
  const SettingsGlyph({
    super.key,
    required this.metrics,
    this.active = false,
    this.icon = Icons.tune_rounded,
  });

  final TvMetrics metrics;
  final bool active;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: metrics.px(60),
        height: metrics.px(60),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? TvColors.ink : TvColors.glass,
          border: Border.all(
            color: active ? Colors.transparent : TvColors.hairline,
          ),
        ),
        child: Icon(
          icon,
          size: metrics.px(26),
          color: active ? TvColors.onInk : TvColors.muted,
        ),
      );
}

/// Where a glyph sits on every screen: slot 0, Settings, at the right
/// edge; slot 1, the TV's quick settings, to its left.
class SettingsGlyphSlot extends StatelessWidget {
  const SettingsGlyphSlot({
    super.key,
    required this.metrics,
    required this.child,
    this.slot = 0,
  });

  final TvMetrics metrics;
  final Widget child;
  final int slot;

  /// The space between two glyphs.
  static const gap = 16.0;

  @override
  Widget build(BuildContext context) => Positioned(
        right: metrics.safeX + slot * metrics.px(60 + gap),
        top: metrics.px(48),
        width: metrics.px(60),
        height: metrics.px(60),
        child: child,
      );
}

/// A header glyph as a button. Up from the top bar reaches Settings
/// (Diagnostics lives inside it), and Left from there the TV's quick
/// settings.
class _GlyphButton extends StatefulWidget {
  const _GlyphButton({
    required this.buttonKey,
    required this.slot,
    required this.icon,
    required this.semanticLabel,
    required this.metrics,
    required this.onPressed,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onFocusChanged,
  });

  final TvMetrics metrics;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final ValueChanged<bool> onFocusChanged;
  final Key buttonKey;
  final int slot;
  final IconData icon;
  final String semanticLabel;

  @override
  State<_GlyphButton> createState() => _GlyphButtonState();
}

class _GlyphButtonState extends State<_GlyphButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => SettingsGlyphSlot(
        metrics: widget.metrics,
        slot: widget.slot,
        child: SizedBox(
          key: widget.buttonKey,
          child: TvFocusSurface(
            focusNode: widget.focusNode,
            onKeyEvent: widget.onKeyEvent,
            onFocusChanged: (focused) {
              setState(() => _focused = focused);
              widget.onFocusChanged(focused);
            },
            borderRadius: BorderRadius.circular(widget.metrics.px(30)),
            focusScale: 1,
            focusRingWidth: 0,
            restingBorder: false,
            semanticLabel: widget.semanticLabel,
            onPressed: widget.onPressed,
            child: SettingsGlyph(
              metrics: widget.metrics,
              active: _focused,
              icon: widget.icon,
            ),
          ),
        ),
      );
}
