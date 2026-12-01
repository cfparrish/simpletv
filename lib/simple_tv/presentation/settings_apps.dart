/* Simple TV - GPL-3.0-or-later */

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'app_tiles.dart';
import 'tv_design.dart';
import 'widgets/tv_focus_surface.dart';

const appsSettingsPageKey = Key('apps-settings-page');

Key shownAppRowKey(InstalledApp app) => Key('shown-app-${app.id}');

Key otherAppRowKey(InstalledApp app) => Key('other-app-${app.id}');

/// Settings, Apps: which of this TV's apps the home screen shows,
/// and in what order. Two lists side by side: on the left the apps shown,
/// numbered in order; on the right the rest of the TV's apps, by name.
/// Select moves an app to the other list (a shown app to the right, any
/// other to the end of the left). Holding Select on a shown app picks it
/// up: Up and Down move it, and Select, or Back, puts it down. Each change
/// is saved at once and the home screen follows. Left and Right move
/// between the lists, and Left from the left one returns to Settings' list.
class AppsSettingsBody extends StatefulWidget {
  const AppsSettingsBody({
    super.key,
    required this.repository,
    required this.metrics,
    required this.onLeave,
    this.onChanged,
  });

  final AppChoiceRepository repository;
  final TvMetrics metrics;

  /// Focus goes back to Settings' list.
  final VoidCallback onLeave;

  /// The choice was saved.
  final Future<void> Function()? onChanged;

  @override
  State<AppsSettingsBody> createState() => AppsSettingsBodyState();
}

class AppsSettingsBodyState extends State<AppsSettingsBody> {
  List<InstalledApp>? _shown;
  List<InstalledApp> _others = const [];
  bool _failed = false;

  /// The app picked up to move, by [_keyOf].
  String? _moving;
  final Map<String, FocusNode> _nodes = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    // Settings closing (Home, the screen going off) with an app still
    // picked up keeps the order the viewer was looking at.
    if (_moving != null) {
      _moving = null;
      unawaited(_save());
    }
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final choice = await widget.repository.loadChoice();
      if (!mounted) return;
      setState(() {
        _shown = List.of(choice.shown);
        _others = List.of(choice.others);
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// An app's identity here: its package, or its id where it has none.
  static String _keyOf(InstalledApp app) => app.packageName ?? app.id;

  FocusNode _node(bool shown, InstalledApp app) => _nodes.putIfAbsent(
        '${shown ? 'shown' : 'other'}:${_keyOf(app)}',
        () => FocusNode(
          debugLabel: 'apps-settings-${shown ? 'shown' : 'other'}-${app.id}',
        ),
      );

  /// Moves focus into the lists from Settings' list: the first app shown,
  /// or the first of the others when none is. False while loading.
  bool focusFirst() {
    final shown = _shown;
    if (shown == null) return false;
    if (shown.isNotEmpty) {
      _focus(true, shown.first);
    } else if (_others.isNotEmpty) {
      _focus(false, _others.first);
    } else {
      return false;
    }
    return true;
  }

  /// Back while an app is picked up puts it down; true when it did.
  bool dropIfMoving() {
    if (_moving == null) return false;
    _drop();
    return true;
  }

  /// Moves focus to [app]'s row, which is on the screen already.
  void _focusNow(bool shown, InstalledApp app) {
    final node = _node(shown, app);
    node.requestFocus();
    _reveal(node);
  }

  /// Focuses [app]'s row once it is built: after the frame a change
  /// schedules, or the next one, asked for here when nothing else has.
  void _focus(bool shown, InstalledApp app) {
    final node = _node(shown, app);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        node.requestFocus();
        _reveal(node);
      })
      ..ensureVisualUpdate();
  }

  void _reveal(FocusNode node) {
    final context = node.context;
    if (context == null) return;
    unawaited(
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 120),
      ),
    );
  }

  KeyEventResult _rowKey(bool inShown, int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final shown = _shown!;
    final list = inShown ? shown : _others;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        if (_moving != null) {
          _shift(-1);
        } else if (index > 0) {
          _focusNow(inShown, list[index - 1]);
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        if (_moving != null) {
          _shift(1);
        } else if (index < list.length - 1) {
          _focusNow(inShown, list[index + 1]);
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        if (_moving != null) return KeyEventResult.handled;
        if (!inShown && shown.isNotEmpty) {
          _focusNow(true, shown[math.min(index, shown.length - 1)]);
        } else {
          widget.onLeave();
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        if (_moving == null && inShown && _others.isNotEmpty) {
          _focusNow(false, _others[math.min(index, _others.length - 1)]);
        }
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Select on a shown app: put down the app being moved, or move the app
  /// to the other list.
  void _pressShown(InstalledApp app) {
    if (_moving != null) {
      _drop();
      return;
    }
    final shown = List.of(_shown!);
    final index = shown.indexOf(app);
    if (index < 0) return;
    shown.removeAt(index);
    final others = [..._others, app]..sort(_byName);
    setState(() {
      _shown = shown;
      _others = others;
    });
    unawaited(_save());
    if (shown.isNotEmpty) {
      _focus(true, shown[math.min(index, shown.length - 1)]);
    } else {
      _focus(false, app);
    }
  }

  /// Select on another app: it goes to the end of the shown list.
  void _pressOther(InstalledApp app) {
    final others = List.of(_others);
    final index = others.indexOf(app);
    if (index < 0) return;
    others.removeAt(index);
    final shown = [..._shown!, app];
    setState(() {
      _shown = shown;
      _others = others;
    });
    unawaited(_save());
    if (others.isNotEmpty) {
      _focus(false, others[math.min(index, others.length - 1)]);
    } else {
      _focus(true, app);
    }
  }

  void _pickUp(InstalledApp app) {
    if (_moving != null) {
      _drop();
      return;
    }
    setState(() => _moving = _keyOf(app));
  }

  void _shift(int delta) {
    final moving = _moving;
    final shown = List.of(_shown!);
    final index = shown.indexWhere((app) => _keyOf(app) == moving);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= shown.length) return;
    final app = shown.removeAt(index);
    shown.insert(target, app);
    setState(() => _shown = shown);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(_node(true, app));
    });
  }

  void _drop() {
    setState(() => _moving = null);
    unawaited(_save());
  }

  Future<void> _save() async {
    final shown = _shown;
    if (shown == null) return;
    await widget.repository.saveShown([for (final app in shown) _keyOf(app)]);
    await widget.onChanged?.call();
  }

  static int _byName(InstalledApp a, InstalledApp b) =>
      a.label.toLowerCase().compareTo(b.label.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final px = metrics.px;
    final shown = _shown;
    final movingApp = shown?.where((app) => _keyOf(app) == _moving).firstOrNull;
    return Column(
      key: appsSettingsPageKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Apps',
          style: tvText(
            size: px(56),
            weight: FontWeight.w800,
            height: 1.05,
            letterSpacing: px(-1.12),
          ),
        ),
        SizedBox(height: px(18)),
        Text(
          "Choose which of this TV's apps Simple TV shows, and their order.",
          style: tvText(size: px(26), height: 1.4, color: TvColors.muted),
        ),
        SizedBox(height: px(10)),
        _Hint(
          metrics: metrics,
          parts: movingApp != null
              ? [
                  ('Up', ' and '),
                  ('Down', ' move ${movingApp.label}'),
                  ('Select', ' puts it down'),
                ]
              : const [
                  ('Select', ' moves an app to the other list'),
                  ('Hold Select', ' on a shown app to change its place'),
                ],
        ),
        SizedBox(height: px(30)),
        Expanded(
          child: shown == null
              ? Text(
                  _failed
                      ? 'This TV did not list its apps.'
                      : "Reading this TV's apps.",
                  style: tvText(size: px(22), color: TvColors.faint),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 11,
                      child: _column(
                        label: 'ON YOUR HOME SCREEN · ${shown.length}',
                        empty: 'Nothing yet. Select an app on the right '
                            'to add it.',
                        rows: [
                          for (var index = 0; index < shown.length; index++)
                            _AppRow(
                              key: shownAppRowKey(shown[index]),
                              app: shown[index],
                              number: index + 1,
                              moving: _keyOf(shown[index]) == _moving,
                              metrics: metrics,
                              focusNode: _node(true, shown[index]),
                              onKeyEvent: (node, event) =>
                                  _rowKey(true, index, event),
                              onPressed: () => _pressShown(shown[index]),
                              onLongPressed: () => _pickUp(shown[index]),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: px(56)),
                    Expanded(
                      flex: 10,
                      child: _column(
                        label: 'ALSO ON THIS TV · ${_others.length}',
                        empty: 'Every app on this TV is on your home screen.',
                        note: 'Apps you install later start here, so '
                            'nothing lands on your home screen by itself.',
                        rows: [
                          for (var index = 0; index < _others.length; index++)
                            _AppRow(
                              key: otherAppRowKey(_others[index]),
                              app: _others[index],
                              metrics: metrics,
                              focusNode: _node(false, _others[index]),
                              onKeyEvent: (node, event) =>
                                  _rowKey(false, index, event),
                              onPressed: () => _pressOther(_others[index]),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _column({
    required String label,
    required String empty,
    required List<Widget> rows,
    String? note,
  }) {
    final px = widget.metrics.px;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: tvText(
            size: px(16),
            weight: FontWeight.w700,
            color: TvColors.faint,
            letterSpacing: px(2.56),
          ),
        ),
        SizedBox(height: px(14)),
        Expanded(
          child: SingleChildScrollView(
            clipBehavior: Clip.hardEdge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rows.isEmpty)
                  Text(
                    empty,
                    style: tvText(
                      size: px(20),
                      height: 1.4,
                      color: TvColors.muted,
                    ),
                  ),
                // The rows themselves, keyed, so each keeps its state when an
                // app above it moves away.
                ...rows,
                if (note != null) ...[
                  SizedBox(height: px(14)),
                  Text(
                    note,
                    style: tvText(
                      size: px(20),
                      height: 1.4,
                      color: TvColors.faint,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A line of key hints: each part is the key, in bold, and what it does.
class _Hint extends StatelessWidget {
  const _Hint({required this.metrics, required this.parts});

  final TvMetrics metrics;
  final List<(String, String)> parts;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final spans = <InlineSpan>[];
    for (var index = 0; index < parts.length; index++) {
      final (key, does) = parts[index];
      // "Up and Down move it" reads as one hint; the others are separate.
      final joined = index > 0 && parts[index - 1].$2 == ' and ';
      if (index > 0 && !joined) {
        spans.add(WidgetSpan(child: SizedBox(width: px(30))));
      }
      spans
        ..add(
          TextSpan(
            text: key,
            style: tvText(
              size: px(20),
              weight: FontWeight.w700,
              color: TvColors.ink,
            ),
          ),
        )
        ..add(TextSpan(text: does));
    }
    return Text.rich(
      TextSpan(
        style: tvText(size: px(20), color: TvColors.muted),
        children: spans,
      ),
    );
  }
}

/// One app in a list: its place (in the shown list), its circle and its
/// name. Focus fills it in ink; picked up, it also shows that Up and Down
/// move it.
class _AppRow extends StatefulWidget {
  const _AppRow({
    super.key,
    required this.app,
    required this.metrics,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onPressed,
    this.onLongPressed,
    this.number,
    this.moving = false,
  });

  final InstalledApp app;
  final TvMetrics metrics;
  final FocusNode focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final VoidCallback onPressed;
  final VoidCallback? onLongPressed;
  final int? number;
  final bool moving;

  @override
  State<_AppRow> createState() => _AppRowState();
}

class _AppRowState extends State<_AppRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final px = widget.metrics.px;
    final lit = _focused || widget.moving;
    final foreground = lit ? TvColors.onInk : TvColors.ink;
    return Padding(
      padding: EdgeInsets.only(bottom: px(6)),
      child: SizedBox(
        height: px(58),
        child: TvFocusSurface(
          focusNode: widget.focusNode,
          borderRadius: BorderRadius.circular(px(14)),
          focusScale: 1,
          focusRingWidth: 0,
          restingBorder: false,
          semanticLabel: widget.app.label,
          onFocusChanged: (focused) => setState(() => _focused = focused),
          onKeyEvent: widget.onKeyEvent,
          onPressed: widget.onPressed,
          onLongPressed: widget.onLongPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: lit ? TvColors.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(px(14)),
              boxShadow: widget.moving
                  ? [
                      BoxShadow(
                        color: const Color(0x8C000000),
                        blurRadius: px(30),
                        offset: Offset(0, px(12)),
                      ),
                    ]
                  : null,
            ),
            padding: EdgeInsets.symmetric(horizontal: px(16)),
            child: Row(
              children: [
                if (widget.number case final number?)
                  SizedBox(
                    width: px(38),
                    child: Text(
                      number.toString().padLeft(2, '0'),
                      style: tvText(
                        size: px(19),
                        weight: FontWeight.w600,
                        color: lit ? const Color(0x8C0E1116) : TvColors.faint,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                AppIcon(app: widget.app, size: px(40)),
                SizedBox(width: px(16)),
                Expanded(
                  child: Text(
                    widget.app.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tvText(
                      size: px(24),
                      weight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ),
                if (widget.moving)
                  Icon(
                    Icons.unfold_more_rounded,
                    size: px(28),
                    color: TvColors.onInk,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
