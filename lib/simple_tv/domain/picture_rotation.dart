/* Simple TV - GPL-3.0-or-later */

import 'models.dart';

/// A picture's identity in the background's rotation: a bundled
/// painting by its asset, one of the viewer's own by its file name. It stays
/// the same when the folder is read again, so the rotation survives
/// pictures coming and going, and no two pictures share one, so the
/// rotation can never stall on a picture.
String pictureKey(BackgroundSelection picture) {
  final asset = picture.assetPath;
  if (asset != null) return asset;
  final path = picture.filePath ?? '';
  return path.substring(path.lastIndexOf(RegExp(r'[\\/]')) + 1);
}

/// Where in [pictures] the rotation goes after [last] (a [pictureKey]): the
/// next one, and the first again after the end, so every picture has its
/// turn once before any comes round again. When [last] was one of the
/// viewer's pictures and has left the folder, the first named after it takes
/// the turn, by the folder's order (names without regard to case); when it
/// was a painting an update has removed, the round starts again. [pictures]
/// is never empty.
int nextPictureIndex(List<BackgroundSelection> pictures, String? last) {
  if (last == null) return 0;
  final keys = [for (final picture in pictures) pictureKey(picture)];
  final at = keys.indexOf(last);
  if (at >= 0) return (at + 1) % pictures.length;
  // Only a painting's key, its asset path, has a slash.
  if (last.contains('/')) return 0;
  final gone = last.toLowerCase();
  for (var index = 0; index < pictures.length; index++) {
    if (pictures[index].filePath != null &&
        keys[index].toLowerCase().compareTo(gone) > 0) {
      return index;
    }
  }
  return 0;
}
