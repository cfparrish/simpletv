/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../ruh/ruh_availability.dart';
import '../../ruh/ruh_models.dart';
import '../app_tiles.dart';
import '../tv_design.dart';
import '../widgets/art_shape.dart';
import '../widgets/artwork.dart';
import '../widgets/card_art.dart';
import '../widgets/tv_focus_surface.dart';

const ruhCardNameKey = Key('ruh-card-name');
const ruhCardPosterKey = Key('ruh-card-poster');
const ruhCardTitleArtKey = Key('ruh-card-title-art');
const ruhCardLogoKey = Key('ruh-card-logo');
const availabilityBadgeKey = Key('availability-badge');
const otherServicesGlyphKey = Key('availability-other-services');
const toBuyGlyphKey = Key('availability-to-buy');

/// A card on one of the linked account's lists. It shows the title's English
/// art, which has the title in the picture, when the feed has some; else the
/// textless wide picture with the title's logo, or with the name written,
/// over a shade at its foot. A title with only a poster is a narrow card of
/// the poster, which carries its own name. The corner says where the title
/// can be watched, before the card is focused.
class RuhCard extends StatelessWidget {
  const RuhCard({
    super.key,
    required this.title,
    required this.shelfTitle,
    required this.apps,
    required this.metrics,
    required this.onFocus,
    required this.onPressed,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
  });

  final CatalogTitle title;

  /// The list the card is on, for the spoken label.
  final String shelfTitle;

  /// The apps on this TV, which the corner matches services against.
  final List<InstalledApp> apps;
  final TvMetrics metrics;
  final VoidCallback onFocus;
  final VoidCallback onPressed;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  /// TMDB's posters are 2:3.
  static const posterRatio = 2 / 3;

  /// Whether [title] is drawn as a poster card: it has no title art, and its
  /// picture is a poster, once the picture has arrived, or before then when
  /// the feed sent only a poster.
  static bool showsPoster(CatalogTitle title) {
    if (title.cardArtwork != null) return false;
    final artwork = title.artwork;
    if (hasArtwork(artwork)) return artShapeOf(artwork) == ArtShape.portrait;
    return title.backdropUrl == null && title.posterUrl != null;
  }

  /// The card's width at [height]: a poster's for a poster card, else
  /// [wideWidth], the width every landscape card on New has.
  static double widthFor(
    CatalogTitle title, {
    required double height,
    required double wideWidth,
  }) =>
      showsPoster(title) ? height * posterRatio : wideWidth;

  @override
  Widget build(BuildContext context) {
    final artwork = title.artwork;
    final poster = showsPoster(title);
    // Until the title art arrives, or when it never does, the card shows the
    // textless picture.
    final titleArt = switch (title.cardArtwork) {
      final art? when artShapeOf(art) == ArtShape.wide => art,
      _ => null,
    };
    final textless = !poster &&
        titleArt == null &&
        (artShapeOf(artwork) == ArtShape.wide || artworkPending(artwork));
    final logo = switch (title.logoArtwork) {
      final art? when textless && hasArtwork(art) => art,
      _ => null,
    };
    final availability = cardAvailability(title.watch, apps);
    return TvFocusSurface(
      ensureVisibleOnFocus: false,
      focusNode: focusNode,
      borderRadius: BorderRadius.circular(metrics.cornerRadius),
      semanticLabel: _spokenLabel(availability),
      onFocusChanged: (focused) {
        onFocusChanged(focused);
        if (focused) onFocus();
      },
      onKeyEvent: onKeyEvent,
      onPressed: onPressed,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (poster)
            _PosterArt(title: title, metrics: metrics)
          else if (titleArt != null)
            ArtworkSurface(key: ruhCardTitleArtKey, artwork: titleArt)
          else
            CardArt(artwork: artwork, title: title.title, metrics: metrics),
          if (textless) ...[
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xD9080A0E),
                    Color(0x80080A0E),
                    Color(0x00080A0E),
                  ],
                  stops: [0, 0.32, 0.64],
                ),
              ),
            ),
            if (logo != null)
              Positioned.fill(
                child: _TitleLogo(
                  logo: logo,
                  title: title.title,
                  metrics: metrics,
                ),
              )
            else
              Positioned(
                left: metrics.px(18),
                right: metrics.px(18),
                bottom: metrics.px(14),
                child: _writtenName(title.title, metrics),
              ),
          ],
          Positioned(
            top: metrics.px(10),
            right: metrics.px(10),
            child: AvailabilityBadge(
              availability: availability,
              metrics: metrics,
              // A poster card has room for one chip.
              maxApps: poster ? 1 : OnTheseApps.maxApps,
            ),
          ),
        ],
      ),
    );
  }

  String _spokenLabel(CardAvailability availability) {
    final where = switch (availability) {
      OnTheseApps(:final apps) =>
        'on ${apps.map((app) => app.label).join(' and ')}',
      OnOtherServices() => 'streaming on a service this TV does not have',
      ToBuy() => 'to rent or buy',
      Unavailable() => null,
    };
    return [title.title, shelfTitle, if (where != null) where].join(', ');
  }
}

/// The title's name, as the card writes it at its foot.
Widget _writtenName(String title, TvMetrics metrics) => Text(
      title,
      key: ruhCardNameKey,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: tvText(
        size: metrics.px(26),
        weight: FontWeight.w700,
        height: 1.08,
        letterSpacing: metrics.px(-0.26),
      ),
    );

/// The title's logo at the card's foot, at most 60% of the card wide and 42%
/// high. A logo the TV cannot draw leaves the name written in its place.
class _TitleLogo extends StatelessWidget {
  const _TitleLogo({
    required this.logo,
    required this.title,
    required this.metrics,
  });

  final ArtworkReference logo;
  final String title;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final bytes = logo.primaryBytes ?? logo.thumbnailBytes;
          final width = constraints.maxWidth * 0.6;
          final name = Align(
            alignment: Alignment.bottomLeft,
            child: _writtenName(title, metrics),
          );
          return Stack(
            children: [
              Positioned(
                left: metrics.px(16),
                bottom: metrics.px(14),
                width: width,
                height: constraints.maxHeight * 0.42,
                child: bytes == null
                    ? name
                    : Image.memory(
                        bytes,
                        key: ruhCardLogoKey,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomLeft,
                        gaplessPlayback: true,
                        cacheWidth: ArtworkSurface.decodeStep(
                          (width * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                        ),
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, __, ___) => name,
                      ),
              ),
            ],
          );
        },
      );
}

/// The poster, filling a poster-shaped card. With no poster to show, the
/// name is written on the card instead, smaller than on a landscape card.
class _PosterArt extends StatelessWidget {
  const _PosterArt({required this.title, required this.metrics});

  final CatalogTitle title;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final artwork = title.artwork;
    if (hasArtwork(artwork) || artworkPending(artwork)) {
      return ArtworkSurface(key: ruhCardPosterKey, artwork: artwork);
    }
    return DecoratedBox(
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
          padding: EdgeInsets.all(metrics.px(12)),
          child: Text(
            title.title,
            key: ruhCardNameKey,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: tvText(
              size: metrics.px(20),
              weight: FontWeight.w700,
              height: 1.08,
            ),
          ),
        ),
      ),
    );
  }
}

/// The corner of a catalog card that says where its title can be watched:
/// the apps on this TV that include it, as small circles of their icons;
/// a plus when only a service this TV lacks includes it; a quiet
/// price tag when it can only be rented or bought. Nothing otherwise. Each
/// sits on a dark pill, so it reads over any picture.
class AvailabilityBadge extends StatelessWidget {
  const AvailabilityBadge({
    super.key,
    required this.availability,
    required this.metrics,
    this.maxApps = OnTheseApps.maxApps,
  });

  final CardAvailability availability;
  final TvMetrics metrics;
  final int maxApps;

  /// The price tag's colour: a muted sand, quieter than the app chips.
  static const tagColor = Color(0xD9D9BE8C);

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final chips = switch (availability) {
      OnTheseApps(:final apps) => [
          for (final app in apps.take(maxApps))
            AppChip(app: app, metrics: metrics),
        ],
      OnOtherServices() => [
          Container(
            key: otherServicesGlyphKey,
            width: AppChip.sizeFor(metrics),
            height: AppChip.sizeFor(metrics),
            decoration: const BoxDecoration(
              color: Color(0x2EFFFFFF),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.add_rounded, color: TvColors.ink, size: px(22)),
          ),
        ],
      ToBuy() => [
          SizedBox.square(
            key: toBuyGlyphKey,
            dimension: AppChip.sizeFor(metrics),
            child: Icon(Icons.sell_outlined, color: tagColor, size: px(17)),
          ),
        ],
      Unavailable() => const <Widget>[],
    };
    if (chips.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      key: availabilityBadgeKey,
      decoration: BoxDecoration(
        color: const Color(0xA8080A0E),
        borderRadius: BorderRadius.circular(px(999)),
      ),
      child: Padding(
        padding: EdgeInsets.all(px(3)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < chips.length; index++) ...[
              if (index > 0) SizedBox(width: px(4)),
              chips[index],
            ],
          ],
        ),
      ),
    );
  }
}
