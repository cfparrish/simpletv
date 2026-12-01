/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'tv_design.dart';
import 'widgets/tv_focus_surface.dart';

const backgroundSettingsPageKey = Key('background-settings-page');
const backgroundPicturesKey = Key('background-pictures');

Key backgroundOptionKey(BackgroundSource source) =>
    Key('background-option-${source.name}');

/// Settings, Background: what the picture behind the home screen
/// shows, and where the viewer's own pictures go. Two choices: the pictures
/// alone (the paintings and the viewer's own, each in turn), or those and,
/// every other time, a picture from Continue Watching. Select chooses; the
/// choice is saved at once. Below them, how many pictures the viewer's
/// folder holds (saying so plainly when it is empty) and where it is on the
/// TV. Up and Down move between the choices, Left returns to Settings' list.
class BackgroundSettingsBody extends StatefulWidget {
  const BackgroundSettingsBody({
    super.key,
    required this.pictures,
    required this.source,
    required this.metrics,
    required this.onLeave,
    required this.onChanged,
  });

  /// The pictures and their folder, read each time the page opens.
  final BackgroundRepository pictures;
  final BackgroundSource source;
  final TvMetrics metrics;

  /// Focus goes back to Settings' list.
  final VoidCallback onLeave;

  /// The viewer chose what the background shows.
  final Future<void> Function(BackgroundSource source) onChanged;

  @override
  State<BackgroundSettingsBody> createState() => BackgroundSettingsBodyState();
}

class BackgroundSettingsBodyState extends State<BackgroundSettingsBody> {
  late BackgroundSource _source = widget.source;
  List<BackgroundSelection>? _pictures;
  String? _folder;
  bool _failed = false;
  final Map<BackgroundSource, FocusNode> _nodes = {
    for (final source in BackgroundSource.values)
      source: FocusNode(debugLabel: 'background-option-${source.name}'),
  };

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// Reads the pictures and the folder. After a failed read the page says
  /// so, and the choices still work.
  Future<void> _load() async {
    try {
      final pictures = await widget.pictures.loadPictures();
      final folder = await widget.pictures.picturesFolder();
      if (!mounted) return;
      setState(() {
        _pictures = pictures;
        _folder = folder;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Moves focus into the page from Settings' list: the current choice.
  void focusFirst() => _nodes[_source]!.requestFocus();

  KeyEventResult _optionKey(BackgroundSource source, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    const sources = BackgroundSource.values;
    final index = sources.indexOf(source);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        if (index > 0) _nodes[sources[index - 1]]!.requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        if (index < sources.length - 1) {
          _nodes[sources[index + 1]]!.requestFocus();
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        widget.onLeave();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _choose(BackgroundSource source) {
    if (_source == source) return;
    setState(() => _source = source);
    unawaited(widget.onChanged(source));
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final px = metrics.px;
    return Column(
      key: backgroundSettingsPageKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Background',
          style: tvText(
            size: px(56),
            weight: FontWeight.w800,
            height: 1.05,
            letterSpacing: px(-1.12),
          ),
        ),
        SizedBox(height: px(18)),
        Text(
          'Simple TV shows the next picture each time it opens, so every '
          'picture has its turn before any comes round again.',
          style: tvText(size: px(26), height: 1.4, color: TvColors.muted),
        ),
        SizedBox(height: px(30)),
        for (final source in BackgroundSource.values)
          _OptionRow(
            key: backgroundOptionKey(source),
            title: switch (source) {
              BackgroundSource.pictures => 'Pictures',
              BackgroundSource.picturesAndContinueWatching =>
                'Pictures and Continue Watching',
            },
            detail: switch (source) {
              BackgroundSource.pictures =>
                'The paintings and your own pictures, one after another.',
              BackgroundSource.picturesAndContinueWatching =>
                'Every other time, a picture from a show you are watching, '
                    'when there is a good one.',
            },
            chosen: _source == source,
            metrics: metrics,
            focusNode: _nodes[source]!,
            onKeyEvent: (node, event) => _optionKey(source, event),
            onPressed: () => _choose(source),
          ),
        SizedBox(height: px(30)),
        if (_pictures case final pictures?)
          _picturesNote(pictures)
        else
          Text(
            _failed
                ? 'This TV did not list your pictures.'
                : 'Reading your pictures folder.',
            style: tvText(size: px(22), color: TvColors.faint),
          ),
      ],
    );
  }

  /// How many of the viewer's own pictures there are, and where they go.
  Widget _picturesNote(List<BackgroundSelection> pictures) {
    final px = widget.metrics.px;
    final own = pictures.where((picture) => picture.filePath != null).length;
    final count = pictures.where((picture) => picture.assetPath != null).length;
    final paintings = count == 1 ? 'the painting' : 'the $count paintings';
    final folder = _folder;
    final summary = folder == null
        ? 'This TV has no folder for your pictures, so $paintings take '
            'turns.'
        : own == 0
            ? 'Your pictures folder is empty. Until you add some, '
                '$paintings take turns.'
            : own == 1
                ? '1 picture from your folder takes turns with $paintings.'
                : '$own pictures from your folder take turns with '
                    '$paintings.';
    return Column(
      key: backgroundPicturesKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR PICTURES · $own',
          style: tvText(
            size: px(16),
            weight: FontWeight.w700,
            color: TvColors.faint,
            letterSpacing: px(2.56),
          ),
        ),
        SizedBox(height: px(14)),
        Text(
          summary,
          style: tvText(size: px(22), height: 1.4, weight: FontWeight.w600),
        ),
        if (folder != null) ...[
          SizedBox(height: px(18)),
          Text(
            'Folder on this TV',
            style: tvText(size: px(18), color: TvColors.faint),
          ),
          SizedBox(height: px(6)),
          Text(
            folder,
            style: tvText(size: px(22), weight: FontWeight.w600),
          ),
          SizedBox(height: px(14)),
          Text(
            'JPEG, PNG or WebP, up to 30 MB each; pictures 1920 pixels wide '
            "or more look sharpest. Copy them in with ADB, as Simple TV's "
            'setup guide explains. New ones join the next time Simple TV opens.',
            style: tvText(size: px(20), height: 1.4, color: TvColors.faint),
          ),
        ],
      ],
    );
  }
}

/// One choice: a radio mark, its name and what it shows. Focus fills it in
/// ink; the current choice is marked and tinted.
class _OptionRow extends StatefulWidget {
  const _OptionRow({
    super.key,
    required this.title,
    required this.detail,
    required this.chosen,
    required this.metrics,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final bool chosen;
  final TvMetrics metrics;
  final FocusNode focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final VoidCallback onPressed;

  @override
  State<_OptionRow> createState() => _OptionRowState();
}

class _OptionRowState extends State<_OptionRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final px = widget.metrics.px;
    final foreground = _focused ? TvColors.onInk : TvColors.ink;
    return Padding(
      padding: EdgeInsets.only(bottom: px(10)),
      child: SizedBox(
        height: px(96),
        child: TvFocusSurface(
          focusNode: widget.focusNode,
          borderRadius: BorderRadius.circular(px(16)),
          focusScale: 1,
          focusRingWidth: 0,
          restingBorder: false,
          semanticLabel: widget.title,
          onFocusChanged: (focused) => setState(() => _focused = focused),
          onKeyEvent: widget.onKeyEvent,
          onPressed: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: _focused
                  ? TvColors.ink
                  : widget.chosen
                      ? TvColors.glassCurrent
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(px(16)),
            ),
            padding: EdgeInsets.symmetric(horizontal: px(24)),
            child: Row(
              children: [
                Icon(
                  widget.chosen
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: px(30),
                  color: _focused
                      ? TvColors.onInk
                      : widget.chosen
                          ? TvColors.accent
                          : TvColors.faint,
                ),
                SizedBox(width: px(20)),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tvText(
                          size: px(24),
                          weight: FontWeight.w700,
                          color: foreground,
                        ),
                      ),
                      SizedBox(height: px(6)),
                      Text(
                        widget.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tvText(
                          size: px(20),
                          color: _focused
                              ? const Color(0x8C0E1116)
                              : TvColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
