/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';

/// Fills an artwork reference with bytes through the hardened native reader:
/// the primary URI first, the thumbnail when that fails.
class AndroidArtworkRepository implements ArtworkRepository {
  const AndroidArtworkRepository(this.bridge);

  final AndroidPlatformBridge bridge;

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async {
    LocalArtworkData? primary;
    LocalArtworkData? thumbnail;
    try {
      primary = await bridge.readArtwork(artwork.primaryUri);
    } on PlatformException {
      // A provider row remains usable when one artwork URI is unavailable.
    }
    if (primary == null) {
      try {
        thumbnail = await bridge.readArtwork(artwork.thumbnailUri);
      } on PlatformException {
        // The card will render its intentionally neutral text fallback.
      }
    }
    return ArtworkReference(
      primaryUri: artwork.primaryUri,
      thumbnailUri: artwork.thumbnailUri,
      primaryBytes: primary?.bytes,
      thumbnailBytes: thumbnail?.bytes,
      intrinsicAspectRatio: primary?.aspectRatio ??
          thumbnail?.aspectRatio ??
          artwork.intrinsicAspectRatio,
      pixelWidth: primary?.width ?? thumbnail?.width ?? artwork.pixelWidth,
      pixelHeight: primary?.height ?? thumbnail?.height ?? artwork.pixelHeight,
    );
  }
}
