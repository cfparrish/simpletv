/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../home_controller.dart';
import '../tv_design.dart';
import 'hero_content.dart';
import 'new_hero.dart';
import 'preview_controller.dart';

/// New's hero for the focused card, with its motion preview. It follows
/// [selection] by itself, so a D-pad move between cards redraws the hero
/// and nothing else; the data behind the hero comes from [controller], whose
/// notifications rebuild the screen. The home screen reaches the state
/// through a GlobalKey to leave a full-screen preview and to stop a preview
/// before an app opens.
class NewDetailExperience extends StatefulWidget {
  const NewDetailExperience({
    super.key,
    required this.selection,
    required this.controller,
    required this.metrics,
    required this.previewsEnabled,
  });

  final ValueListenable<HeroSubject?> selection;
  final HomeController controller;
  final TvMetrics metrics;
  final bool previewsEnabled;

  @override
  State<NewDetailExperience> createState() => NewDetailExperienceState();
}

class NewDetailExperienceState extends State<NewDetailExperience>
    with WidgetsBindingObserver {
  final PreviewController _preview = PreviewController();
  HeroContent? _content;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _preview.addListener(_rebuild);
    widget.selection.addListener(_handleSelection);
    _resolve();
    _prepareNeighbours();
  }

  @override
  void didUpdateWidget(covariant NewDetailExperience oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.selection, widget.selection)) {
      oldWidget.selection.removeListener(_handleSelection);
      widget.selection.addListener(_handleSelection);
    }
    // The screen rebuilt: the subject's data may have changed (its artwork
    // arrived, a refresh renamed it). Same subject, same preview.
    _resolve();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _preview.handleLifecycle(state);
  }

  /// Leaves a full-screen preview; true when there was one to leave.
  bool exitFullScreen() => _preview.exitFullScreen();

  /// Stops the preview, counting down or playing, until the item changes or
  /// the launcher comes back to the front.
  void suspendPreview() => _preview.suspend();

  void _handleSelection() {
    if (!mounted) return;
    setState(_resolve);
    _prepareNeighbours();
  }

  /// A provider program took the hero: its neighbours' bigger pictures are
  /// fetched now, so a move along the row finds them ready.
  void _prepareNeighbours() {
    if (widget.selection.value case ArrivalSubject(:final id)) {
      widget.controller.prepareHeroArtwork(id);
    }
  }

  void _resolve() {
    final subject = widget.selection.value;
    _content =
        subject == null ? null : resolveHeroContent(subject, widget.controller);
    _preview.show(_content?.arrival, previewsEnabled: widget.previewsEnabled);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.selection.removeListener(_handleSelection);
    _preview
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    if (content == null) return const SizedBox.shrink();
    final fullScreen = _preview.fullScreenPlayer;
    if (fullScreen != null) {
      return Positioned.fill(
        child: FullScreenPreview(player: fullScreen, metrics: widget.metrics),
      );
    }
    return NewHero(
      content: content,
      metrics: widget.metrics,
      player: _preview.stagePlayer,
      previewFailed: _preview.previewFailed,
    );
  }
}
