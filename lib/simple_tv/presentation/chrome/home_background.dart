/* Simple TV - GPL-3.0-or-later */

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';

/// The scenic painting, one of the viewer's own pictures, or the
/// provider artwork a session may put in its place.
class HomeBackground extends StatelessWidget {
  const HomeBackground({
    super.key,
    required this.selection,
    required this.metrics,
  });

  final BackgroundSelection? selection;
  final TvMetrics metrics;

  static const _plain = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF506273), Color(0xFF171D24)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (selection == null) return _plain;
    if (selection!.filePath case final path?) {
      // Decoded at the screen's width however big the file, and the plain
      // ground if the file has gone or will not decode.
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        cacheWidth: math.min(
          1920,
          math.max(1280, metrics.canvasSize.width.round()),
        ),
        filterQuality: FilterQuality.medium,
        semanticLabel: selection!.description,
        errorBuilder: (_, __, ___) => _plain,
      );
    }
    final artwork = selection!.artwork;
    final bytes = artwork?.primaryBytes ?? artwork?.thumbnailBytes;
    if (bytes != null && bytes.isNotEmpty) {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 650),
        child: Image.memory(
          bytes,
          key: ValueKey(selection!.description),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          cacheWidth: math.min(
            1920,
            math.max(1280, metrics.canvasSize.width.round()),
          ),
          filterQuality: FilterQuality.medium,
          semanticLabel: selection!.description,
        ),
      );
    }
    return Image.asset(
      selection!.assetPath!,
      fit: BoxFit.cover,
      cacheWidth: math.min(
        1920,
        math.max(1280, metrics.canvasSize.width.round()),
      ),
      filterQuality: FilterQuality.medium,
      semanticLabel: selection!.description,
    );
  }
}

/// Darkens the lower half so shelf titles and cards read over the painting.
class ReadabilityScrim extends StatelessWidget {
  const ReadabilityScrim({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // Darkening from 404 px down to 544, ahead of For You's first
            // row at 506 and all its cards.
            stops: [0, 0.374, 0.504, 1],
            colors: [
              Color(0x7D05070A),
              Color(0x2505070A),
              Color(0x9805070A),
              Color(0xF205070A),
            ],
          ),
        ),
      );
}
