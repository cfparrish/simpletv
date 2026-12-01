// WHAT: how the Trailer button decides what to open: a valid YouTube id
// plays that video; anything else (no id, a key from another video site, an
// id of the wrong length) becomes a YouTube search for "<title> trailer".
// The Android services trim and cap the title and never pass an empty one.
// WHY: the feed never carries a URL; the television builds both launches
// from a validated id or the title alone, and every Ruh title must offer a
// Trailer button either way.
// USED BY: lib/simple_tv/ruh/ruh_models.dart (trailerLaunch),
// lib/simple_tv/data/system_services.dart (searchYouTubeTrailer),
// lib/simple_tv/presentation/ruh_panel.dart.

import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CatalogTitle title(String? trailerId) => CatalogTitle(
        entryId: 'e1',
        title: 'Villa Sorrel',
        trailerYoutubeId: trailerId,
      );

  test('a valid YouTube id plays by id', () {
    final launch = title('Way9Dexny3w').trailerLaunch;
    expect(launch, isA<TrailerById>());
    expect((launch as TrailerById).videoId, 'Way9Dexny3w');
  });

  test('no id, a foreign key or a malformed id searches for the title', () {
    for (final id in [null, 'vimeo-key', 'short', 'Way9Dexny3w!', ' ']) {
      final launch = title(id).trailerLaunch;
      expect(launch, isA<TrailerBySearch>(), reason: 'id: $id');
      expect((launch as TrailerBySearch).title, 'Villa Sorrel');
    }
  });

  test('the Android services send a trimmed, bounded title', () async {
    final bridge = _RecordingBridge();
    final services = AndroidSystemServices(bridge);

    expect(await services.searchYouTubeTrailer('  Villa Sorrel  '), isTrue);
    expect(bridge.titles, ['Villa Sorrel']);

    expect(await services.searchYouTubeTrailer('   '), isFalse);
    expect(bridge.titles, hasLength(1), reason: 'an empty title is not sent');

    await services.searchYouTubeTrailer('x' * 300);
    expect(bridge.titles.last.length, 200);
  });
}

class _RecordingBridge extends AndroidPlatformBridge {
  final List<String> titles = [];

  @override
  Future<bool> searchYouTubeTrailer(String title) async {
    titles.add(title);
    return true;
  }
}
