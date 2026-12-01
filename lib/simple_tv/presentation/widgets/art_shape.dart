/* Simple TV - GPL-3.0-or-later */

import '../../domain/models.dart';

/// The shape of a piece of artwork, which decides how a card and the New
/// hero present it: wide art fills the frame, square and portrait art sit
/// framed on a wash of their own colours, and no art at all leaves the
/// title to speak for itself.
enum ArtShape { wide, square, portrait, none }

/// True when there are pixels to draw: decoded bytes, or a bundled fixture.
bool hasArtwork(ArtworkReference artwork) {
  final bytes = artwork.primaryBytes ?? artwork.thumbnailBytes;
  if (bytes != null && bytes.isNotEmpty) return true;
  final uri = artwork.primaryUri ?? artwork.thumbnailUri;
  return uri?.scheme == 'fixture';
}

/// True while the artwork has an address but its bytes have not arrived
/// (or could not be read): the card shows a neutral placeholder rather than
/// claiming there is no art.
bool artworkPending(ArtworkReference artwork) =>
    !hasArtwork(artwork) &&
    (artwork.primaryUri != null || artwork.thumbnailUri != null);

/// Width over height, from the decoded size when known.
double? artworkRatio(ArtworkReference artwork) {
  final ratio = artwork.intrinsicAspectRatio;
  if (ratio != null && ratio.isFinite && ratio > 0) return ratio;
  final width = artwork.pixelWidth;
  final height = artwork.pixelHeight;
  if (width != null && height != null && width > 0 && height > 0) {
    return width / height;
  }
  return null;
}

/// Wide art narrower than this, in pixels, is framed in New's hero rather
/// than blown up across its 1560 px billboard.
const billboardMinWidth = 1200;

/// True when the picture is known to be narrower than [billboardMinWidth].
bool tooSmallForBillboard(ArtworkReference artwork) {
  final width = artwork.pixelWidth;
  return width != null && width > 0 && width < billboardMinWidth;
}

/// A ratio of 1.5 or more is wide, 0.9 to 1.5 square, under 0.9 portrait.
/// Art whose size is not known yet counts as wide, the common case.
ArtShape artShapeOf(ArtworkReference artwork) {
  if (!hasArtwork(artwork)) return ArtShape.none;
  final ratio = artworkRatio(artwork) ?? 16 / 9;
  if (ratio >= 1.5) return ArtShape.wide;
  if (ratio >= 0.9) return ArtShape.square;
  return ArtShape.portrait;
}
