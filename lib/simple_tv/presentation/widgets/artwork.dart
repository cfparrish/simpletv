/* Simple TV - GPL-3.0-or-later */

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';

class AspectSafeMedia extends StatelessWidget {
  const AspectSafeMedia({
    super.key,
    required this.aspectRatio,
    required this.child,
    this.matteColor = TvColors.matte,
    this.frameKey,
  });

  final double aspectRatio;
  final Widget child;
  final Color matteColor;
  final Key? frameKey;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: matteColor,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final safeRatio =
                aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 16 / 9;
            final availableRatio = constraints.maxWidth / constraints.maxHeight;
            final width = safeRatio >= availableRatio
                ? constraints.maxWidth
                : constraints.maxHeight * safeRatio;
            final height = safeRatio >= availableRatio
                ? constraints.maxWidth / safeRatio
                : constraints.maxHeight;
            return Center(
              child: SizedBox(
                key: frameKey,
                width: width,
                height: height,
                child: child,
              ),
            );
          },
        ),
      );
}

class ArtworkSurface extends StatelessWidget {
  const ArtworkSurface({
    super.key,
    required this.artwork,
    this.showMissingLabel = false,
    this.fallbackLabel,
    this.decodeWidth,
    this.filterQuality = FilterQuality.medium,
    this.alignment = Alignment.center,
  });

  final ArtworkReference artwork;
  final bool showMissingLabel;
  final String? fallbackLabel;

  /// The width the bytes are decoded at; a wash asks for a few dozen pixels.
  final int? decodeWidth;
  final FilterQuality filterQuality;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final bytes = artwork.primaryBytes ?? artwork.thumbnailBytes;
    if (bytes != null && bytes.isNotEmpty) {
      if (decodeWidth case final width?) return _image(bytes, width);
      // Decoded at the size it is shown, in device pixels, rounded up to a
      // step so that cards of nearly the same width share one decode.
      return LayoutBuilder(
        builder: (context, constraints) =>
            _image(bytes, decodeWidthFor(context, constraints)),
      );
    }
    final uri = artwork.primaryUri ?? artwork.thumbnailUri;
    if (uri?.scheme == 'fixture' && uri?.host == 'program') {
      final index = int.tryParse(uri!.pathSegments.firstOrNull ?? '') ?? 0;
      return _ContactSheetCell(index: index.clamp(0, 5).toInt());
    }
    return _MissingArtwork(
      showLabel: showMissingLabel,
      label: fallbackLabel,
    );
  }

  Widget _image(Uint8List bytes, int width) => Image.memory(
        bytes,
        fit: BoxFit.cover,
        alignment: alignment,
        gaplessPlayback: true,
        cacheWidth: width,
        filterQuality: filterQuality,
        errorBuilder: (_, __, ___) => _MissingArtwork(
          showLabel: showMissingLabel,
          label: fallbackLabel,
        ),
      );

  /// The widest decode asked for. The native reader brings https artwork
  /// down to this edge (ArtworkReader.ARTWORK_MAX_EDGE), and nothing on the
  /// canvas is drawn wider than the hero's 1560 px billboard.
  static const maxDecodeWidth = 1600;

  /// The decode width for a picture that fills [constraints], in device
  /// pixels; an unbounded width (a scrolling row's child) decodes at 960.
  static int decodeWidthFor(BuildContext context, BoxConstraints constraints) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return decodeStep(
      constraints.hasBoundedWidth ? (constraints.maxWidth * ratio).ceil() : 960,
    );
  }

  /// The decode width for a picture shown [shownWidth] device pixels wide:
  /// steps of 64, never below 64 nor above [maxDecodeWidth].
  static int decodeStep(int shownWidth) {
    final stepped = ((shownWidth + 63) ~/ 64) * 64;
    return stepped.clamp(64, maxDecodeWidth);
  }
}

class _ContactSheetCell extends StatelessWidget {
  const _ContactSheetCell({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final column = index % 3;
          final row = index ~/ 3;
          return ClipRect(
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  left: -column * constraints.maxWidth,
                  top: -row * constraints.maxHeight,
                  width: constraints.maxWidth * 3,
                  height: constraints.maxHeight * 2,
                  child: Image.asset(
                    'assets/simple_tv/program-contact-sheet.png',
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, __, ___) =>
                        const _MissingArtwork(showLabel: false),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _MissingArtwork extends StatelessWidget {
  const _MissingArtwork({required this.showLabel, this.label});

  final bool showLabel;
  final String? label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF34465C), Color(0xFF141B25)],
          ),
        ),
        child: Center(
          child: Transform.translate(
            offset: const Offset(0, -10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.play_circle_outline_rounded,
                  color: Colors.white.withOpacity(0.46),
                ),
                if (label != null || showLabel) ...[
                  const SizedBox(height: 8),
                  Text(
                    label?.toUpperCase() ?? 'MEDIA',
                    style: const TextStyle(
                      color: TvColors.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
