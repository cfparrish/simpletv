/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';
import 'art_shape.dart';
import 'artwork.dart';

const cardArtFrameKey = Key('card-art-frame');
const cardArtWashKey = Key('card-art-wash');
const cardArtTitleKey = Key('card-art-title');

/// A card's picture, by the shape of its art: wide art fills the card;
/// square or portrait art is centred, framed, on a wash of its own colours;
/// a title with no art at all is written on a dark card.
class CardArt extends StatelessWidget {
  const CardArt({
    super.key,
    required this.artwork,
    required this.title,
    required this.metrics,
    this.fallbackLabel,
  });

  final ArtworkReference artwork;
  final String title;
  final TvMetrics metrics;

  /// Shown on the placeholder while the art is still on its way.
  final String? fallbackLabel;

  @override
  Widget build(BuildContext context) => switch (artShapeOf(artwork)) {
        ArtShape.wide =>
          ArtworkSurface(artwork: artwork, fallbackLabel: fallbackLabel),
        ArtShape.square || ArtShape.portrait => _FramedArt(
            artwork: artwork,
            ratio: artworkRatio(artwork) ?? 1,
            metrics: metrics,
          ),
        ArtShape.none => artworkPending(artwork)
            ? ArtworkSurface(artwork: artwork, fallbackLabel: fallbackLabel)
            : _TitleCard(title: title, metrics: metrics),
      };
}

/// The art itself, shrunk to a few dozen pixels and stretched: it reads as
/// a heavy blur of the picture's colours and costs nothing to draw, which
/// is what an older TV can afford behind a card or a hero.
class ArtWash extends StatelessWidget {
  const ArtWash({
    super.key,
    required this.artwork,
    this.alignment = Alignment.center,
    this.darken = 0.45,
  });

  final ArtworkReference artwork;
  final Alignment alignment;

  /// How much the wash is dimmed, 0 to 1.
  final double darken;

  // A saturation boost of 1.3, as a colour matrix.
  static const _saturate = ColorFilter.matrix(<double>[
    0.213 * -0.3 + 1.3, 0.715 * -0.3, 0.072 * -0.3, 0, 0, //
    0.213 * -0.3, 0.715 * -0.3 + 1.3, 0.072 * -0.3, 0, 0, //
    0.213 * -0.3, 0.715 * -0.3, 0.072 * -0.3 + 1.3, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => ColorFiltered(
        colorFilter: _saturate,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ArtworkSurface(
              artwork: artwork,
              decodeWidth: 32,
              filterQuality: FilterQuality.low,
              alignment: alignment,
            ),
            ColoredBox(color: Colors.black.withOpacity(darken)),
          ],
        ),
      );
}

class _FramedArt extends StatelessWidget {
  const _FramedArt({
    required this.artwork,
    required this.ratio,
    required this.metrics,
  });

  final ArtworkReference artwork;
  final double ratio;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          ArtWash(key: cardArtWashKey, artwork: artwork),
          Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: metrics.px(12)),
              child: AspectRatio(
                key: cardArtFrameKey,
                aspectRatio: ratio,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(metrics.px(8)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x80000000),
                        blurRadius: 12,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(metrics.px(8)),
                    child: ArtworkSurface(artwork: artwork),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.title, required this.metrics});

  final String title;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF223044), Color(0xFF10161F)],
          ),
        ),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              metrics.px(20),
              metrics.px(16),
              metrics.px(20),
              metrics.px(16),
            ),
            child: Text(
              title,
              key: cardArtTitleKey,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tvText(
                size: metrics.px(26),
                weight: FontWeight.w800,
                height: 1.05,
                letterSpacing: metrics.px(-0.26),
              ),
            ),
          ),
        ),
      );
}
