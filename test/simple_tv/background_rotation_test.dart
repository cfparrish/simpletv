// WHAT: the background changes by session, every picture in turn.
// With the pictures alone (the default), each fresh open shows the next of
// the paintings and the viewer's own pictures, so every one has its turn
// once before any comes round again; the rotation carries on across
// restarts, and as pictures are added to the folder or leave it (each open
// reads the folder before it chooses, so the change counts at once). With
// Continue Watching chosen as well, every other session shows the next
// picture and the sessions between show the Continue Watching pictures in
// turn, skipping any that are not wide and large enough to fill the screen,
// and any that are not of an actual title: a channel's, a clip's or an
// event's, and on a linked TV every card the TV did not match to a Ruh title;
// until one arrives, the picture shown last stays, and until the TV
// knows whether it is linked, no card lends its picture. Opening the
// launcher fresh starts a session and saves the count; nothing else (a
// refresh, the focus) changes the background within one. Choosing the
// pictures alone in Settings replaces a Continue Watching picture at once.
// WHY: every picture should come round as often as the others, never one
// more than the rest, and the Continue Watching pictures (often small, or
// carrying words such as Trending) are left out unless the viewer asks for
// them. Before that, the background changed only when the launcher's
// process started, and once showed an app's logo instead of a show.
// USED BY: lib/simple_tv/presentation/home_controller.dart
// (startSession, setBackgroundSource, _chooseBackground, _isTitlePicture,
// _loadRuhCache), lib/simple_tv/domain/picture_rotation.dart,
// home_screen.dart (the "opened" event).

import 'dart:async';
import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/picture_rotation.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  const both = BackgroundSource.picturesAndContinueWatching;

  Future<void> settle() async {
    for (var round = 0; round < 8; round++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<(HomeController, _Settings)> start(
    int turn, {
    BackgroundSource source = BackgroundSource.pictures,
    String? lastPicture,
    RuhShelvesRepository? ruh,
    BackgroundRepository? pictures,
  }) async {
    final settings = _Settings(turn, source: source, lastPicture: lastPicture);
    final fixtures = createFixtureDependencies();
    final home = HomeController(
      SimpleTvDependencies(
        continueWatching: _Rows(),
        newArrivals: _NoChannels(),
        installedApps: fixtures.installedApps,
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: fixtures.deviceHistory,
        artwork: _SizedArtwork(),
        background: pictures ?? fixtures.background,
        settings: settings,
        launcher: fixtures.launcher,
        diagnostics: fixtures.diagnostics,
        ruhShelves: ruh,
      ),
    );
    await home.load();
    await settle();
    await settle();
    return (home, settings);
  }

  /// A linked TV whose account has one title, "Show b".
  CachedRuhShelvesRepository linkedRuh({SecureStore? secure}) {
    final feed = CatalogFeed.fromJson({
      ...sampleFeedJson(),
      'titles': [
        {'entry_id': 'entry-b', 'kind': 'show', 'title': 'Show b'},
      ],
    })!;
    return CachedRuhShelvesRepository(
      client: FakeRuhClient()..feedAnswer = ((_, __) => FeedUpdated(feed)),
      secureStore: secure ??
          (InMemoryKeyValueStore()
            ..values[CachedRuhShelvesRepository.secretKey] = 'secret-1'),
      privateStore: InMemoryKeyValueStore(),
    );
  }

  /// The Continue Watching picture on screen, if one is.
  String? shown(HomeController home) =>
      home.background?.artwork?.primaryUri?.toString();

  /// The painting or picture on screen, by its key in the rotation.
  String? picture(HomeController home) {
    final selection = home.background;
    if (selection == null || selection.artwork != null) return null;
    return pictureKey(selection);
  }

  group('the rotation order', () {
    const painting = BackgroundSelection(
      assetPath: 'assets/painting.jpg',
      description: 'Painting',
    );
    BackgroundSelection file(String path) =>
        BackgroundSelection(filePath: path, description: 'Background picture');

    test('a picture is known by its asset, or its file name', () {
      expect(pictureKey(painting), 'assets/painting.jpg');
      expect(
        pictureKey(file('/storage/emulated/0/Backgrounds/Sea Pic.JPG')),
        'Sea Pic.JPG',
      );
      expect(pictureKey(file(r'C:\temp\pictures\b.png')), 'b.png');
    });

    test('two names that differ only in case each have their turn', () {
      final pictures = [file('/f/a.jpg'), file('/f/A.jpg'), file('/f/b.jpg')];
      expect(nextPictureIndex(pictures, 'a.jpg'), 1);
      expect(nextPictureIndex(pictures, 'A.jpg'), 2);
      expect(nextPictureIndex(pictures, 'B.JPG'), 0,
          reason: 'gone: nothing named after it, without regard to case');
    });

    test('after the last one, round to the first, and past a picture gone', () {
      final pictures = [painting, file('/f/01.jpg'), file('/f/03.jpg')];
      expect(nextPictureIndex(pictures, null), 0);
      expect(nextPictureIndex(pictures, 'assets/painting.jpg'), 1);
      expect(nextPictureIndex(pictures, '01.jpg'), 2);
      expect(nextPictureIndex(pictures, '03.jpg'), 0);
      expect(nextPictureIndex(pictures, '02.jpg'), 2,
          reason: 'a picture taken out: the one named after it');
      expect(nextPictureIndex(pictures, '09.jpg'), 0,
          reason: 'none named after it: round to the first');
      expect(nextPictureIndex(pictures, 'assets/gone.jpg'), 0);
      expect(
        nextPictureIndex([painting, file('/f/beach.jpg')], 'assets/gone.jpg'),
        0,
        reason: 'a painting an update removed starts the round again, '
            'not the first picture named after its path',
      );
    });
  });

  group('the pictures alone', () {
    test('each fresh open shows the next picture, every one in turn', () async {
      final (home, settings) = await start(0, pictures: _Pictures());
      addTearDown(home.dispose);
      final seen = [picture(home)];
      for (var open = 0; open < 7; open++) {
        await home.startSession();
        seen.add(picture(home));
      }
      expect(seen, [
        'first.jpg',
        'second.jpg',
        'third.jpg',
        'first.jpg',
        'second.jpg',
        'third.jpg',
        'first.jpg',
        'second.jpg',
      ]);
      expect(settings.savedPictures, seen,
          reason: 'each is kept as the picture shown last');
      expect(settings.saved, [1, 2, 3, 4, 5, 6, 7]);
    });

    test('the rotation carries on after a restart', () async {
      final (home, _) =
          await start(9, pictures: _Pictures(), lastPicture: 'second.jpg');
      addTearDown(home.dispose);
      expect(picture(home), 'third.jpg');
    });

    test('pictures added to the folder take their turns in name order',
        () async {
      final pictures = _Pictures();
      final (home, _) = await start(0, pictures: pictures);
      addTearDown(home.dispose);
      expect(picture(home), 'first.jpg');
      pictures.files.addAll(['/tv/Backgrounds/a.jpg', '/tv/Backgrounds/b.jpg']);
      await home.resumeRefreshes();
      final seen = <String?>[];
      for (var open = 0; open < 5; open++) {
        await home.startSession();
        seen.add(picture(home));
      }
      expect(seen, ['second.jpg', 'third.jpg', 'a.jpg', 'b.jpg', 'first.jpg']);
    });

    test('an open reads the folder first: an added picture takes this turn',
        () async {
      final pictures = _Pictures(slow: true);
      final (home, _) =
          await start(0, pictures: pictures, lastPicture: 'second.jpg');
      addTearDown(home.dispose);
      expect(picture(home), 'third.jpg');
      pictures.files.add('/tv/Backgrounds/a.jpg');
      // As on the TV: the resume's reload starts, then the open, at once.
      unawaited(home.resumeRefreshes());
      await home.startSession();
      expect(picture(home), 'a.jpg');
    });

    test('a picture removed while the launcher was away is never chosen',
        () async {
      final pictures = _Pictures(slow: true)
        ..files.addAll(['/tv/Backgrounds/a.jpg', '/tv/Backgrounds/b.jpg']);
      final (home, _) =
          await start(0, pictures: pictures, lastPicture: 'third.jpg');
      addTearDown(home.dispose);
      expect(picture(home), 'a.jpg');
      pictures.files.remove('/tv/Backgrounds/b.jpg');
      unawaited(home.resumeRefreshes());
      await home.startSession();
      expect(picture(home), 'first.jpg', reason: 'b.jpg is gone');
    });

    test('after the picture shown last leaves, the one named after it',
        () async {
      final pictures = _Pictures()
        ..files.addAll(['/tv/Backgrounds/a.jpg', '/tv/Backgrounds/c.jpg']);
      final (home, _) =
          await start(5, pictures: pictures, lastPicture: 'b.jpg');
      addTearDown(home.dispose);
      expect(picture(home), 'c.jpg');
    });

    test('no Continue Watching card lends its picture, in any session',
        () async {
      final (home, _) = await start(1, pictures: _Pictures());
      addTearDown(home.dispose);
      final seen = [home.background];
      for (var open = 0; open < 4; open++) {
        await home.startSession();
        seen.add(home.background);
      }
      expect(seen.map((selection) => selection?.artwork), everyElement(isNull));
      expect(
        seen.map((selection) => selection?.assetPath),
        everyElement(isNotNull),
      );
    });

    test('choosing Continue Watching as well keeps the picture on screen',
        () async {
      final (home, settings) = await start(0, pictures: _Pictures());
      addTearDown(home.dispose);
      await home.setBackgroundSource(both);
      expect(picture(home), 'first.jpg');
      expect(settings.savedSource, both);
      await home.startSession();
      expect(shown(home), 'https://art.example/wide-a.jpg',
          reason: 'the next session is a Continue Watching one');
    });
  });

  group('with Continue Watching', () {
    test('an even session shows the next picture', () async {
      final (home, _) = await start(4, source: both);
      addTearDown(home.dispose);
      expect(home.background?.assetPath, isNotNull);
      expect(home.background?.artwork, isNull);
    });

    test('an odd session shows a picture that fills the screen', () async {
      final (home, _) = await start(1, source: both);
      addTearDown(home.dispose);
      expect(shown(home), 'https://art.example/wide-a.jpg',
          reason: 'the small and the square pictures are skipped');
    });

    test('each fresh open is the next session, saved, in turn', () async {
      final (home, settings) = await start(1, source: both);
      addTearDown(home.dispose);
      final seen = [shown(home)];
      for (var open = 0; open < 4; open++) {
        await home.startSession();
        seen.add(shown(home));
      }
      expect(seen, [
        'https://art.example/wide-a.jpg',
        null,
        'https://art.example/wide-b.jpg',
        null,
        'https://art.example/wide-a.jpg',
      ]);
      expect(settings.saved, [2, 3, 4, 5]);
    });

    test('the picture turns go through every picture in order', () async {
      final (home, _) = await start(0, source: both, pictures: _Pictures());
      addTearDown(home.dispose);
      final seen = [picture(home)];
      for (var open = 0; open < 6; open++) {
        await home.startSession();
        seen.add(picture(home));
      }
      expect(seen, [
        'first.jpg',
        null,
        'second.jpg',
        null,
        'third.jpg',
        null,
        'first.jpg',
      ]);
    });

    test("a channel's picture is never the background", () async {
      final (home, _) = await start(1, source: both);
      addTearDown(home.dispose);
      final seen = {shown(home)};
      for (var open = 0; open < 6; open++) {
        await home.startSession();
        seen.add(shown(home));
      }
      expect(seen, {
        'https://art.example/wide-a.jpg',
        null,
        'https://art.example/wide-b.jpg',
      });
    });

    test('on a linked TV only the cards Ruh knows lend their pictures',
        () async {
      final (home, _) = await start(1, source: both, ruh: linkedRuh());
      addTearDown(home.dispose);
      final seen = [shown(home)];
      for (var open = 0; open < 4; open++) {
        await home.startSession();
        seen.add(shown(home));
      }
      expect(seen, [
        'https://art.example/wide-b.jpg',
        null,
        'https://art.example/wide-b.jpg',
        null,
        'https://art.example/wide-b.jpg',
      ]);
    });

    test(
        'until the TV knows whether it is linked, the picture shown last '
        'stays', () async {
      final secret = Completer<String?>();
      final (home, settings) = await start(
        1,
        source: both,
        pictures: _Pictures(),
        lastPicture: 'second.jpg',
        ruh: linkedRuh(secure: _Slow(secret)),
      );
      addTearDown(home.dispose);
      expect(picture(home), 'second.jpg',
          reason: 'the picture shown last while the secret is read');
      expect(settings.savedPictures, isEmpty,
          reason: 'waiting does not move the rotation on');
      secret.complete('secret-1');
      await settle();
      await settle();
      expect(shown(home), 'https://art.example/wide-b.jpg',
          reason: 'Show a would have been taken had the TV looked unlinked');
    });

    test('a refresh within a session keeps its background', () async {
      final (home, _) = await start(3, source: both);
      addTearDown(home.dispose);
      expect(shown(home), 'https://art.example/wide-b.jpg');
      await home.refreshProviderContent();
      await settle();
      expect(shown(home), 'https://art.example/wide-b.jpg');
    });

    test('choosing the pictures alone while a card session waits moves on once',
        () async {
      final secret = Completer<String?>();
      final (home, settings) = await start(
        1,
        source: both,
        pictures: _Pictures(),
        lastPicture: 'second.jpg',
        ruh: linkedRuh(secure: _Slow(secret)),
      );
      addTearDown(home.dispose);
      expect(picture(home), 'second.jpg');
      await home.setBackgroundSource(BackgroundSource.pictures);
      expect(picture(home), 'third.jpg');
      secret.complete('secret-1');
      await settle();
      await settle();
      expect(picture(home), 'third.jpg',
          reason: 'the card that arrives later does not take over');
      expect(settings.savedPictures, ['third.jpg']);
    });

    test('choosing the pictures alone replaces a card picture at once',
        () async {
      final (home, settings) =
          await start(1, source: both, pictures: _Pictures());
      addTearDown(home.dispose);
      expect(shown(home), 'https://art.example/wide-a.jpg');
      await home.setBackgroundSource(BackgroundSource.pictures);
      expect(picture(home), 'first.jpg');
      expect(settings.savedSource, BackgroundSource.pictures);
      await home.startSession();
      expect(picture(home), 'second.jpg');
    });
  });
}

class _Settings implements SettingsRepository {
  _Settings(this.turn, {required this.source, this.lastPicture});

  final int turn;
  final BackgroundSource source;
  final String? lastPicture;
  final List<int> saved = [];
  final List<String> savedPictures = [];
  BackgroundSource? savedSource;

  @override
  Future<LauncherSettings> loadSettings() async => LauncherSettings(
        motionPreviewsEnabled: false,
        approvedServiceIds: const [],
        sessionTurn: turn,
        backgroundSource: source,
        lastPicture: lastPicture,
      );

  @override
  Future<void> saveSessionTurn(int turn) async => saved.add(turn);

  @override
  Future<void> saveBackgroundSource(BackgroundSource source) async {
    savedSource = source;
  }

  @override
  Future<void> saveLastPicture(String key) async => savedPictures.add(key);
}

class _Rows implements ContinueWatchingRepository {
  ContinueWatchingItem item(
    String id,
    String art, {
    ProgramContentType type = ProgramContentType.unknown,
  }) =>
      ContinueWatchingItem(
        id: id,
        providerName: 'Provider',
        providerPackageName: 'provider.package',
        title: 'Show $id',
        playbackIntent: Uri.parse('fixture-intent://$id'),
        artwork: ArtworkReference(primaryUri: Uri.parse(art)),
        contentType: type,
      );

  @override
  Future<List<ContinueWatchingItem>> loadItems() async => [
        item('small', 'https://art.example/small.jpg'),
        item('a', 'https://art.example/wide-a.jpg'),
        item(
          'live',
          'https://art.example/wide-live.jpg',
          type: ProgramContentType.channel,
        ),
        item('square', 'https://art.example/square.jpg'),
        item('b', 'https://art.example/wide-b.jpg'),
      ];

  @override
  Future<void> recordLaunch(ContinueWatchingItem item) async {}
}

/// Answers every picture with bytes and the size its name says.
class _SizedArtwork implements ArtworkRepository {
  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async {
    final url = artwork.primaryUri.toString();
    final (width, height) = url.contains('small')
        ? (640, 360)
        : url.contains('square')
            ? (1000, 1000)
            : (1600, 900);
    return ArtworkReference(
      primaryUri: artwork.primaryUri,
      primaryBytes: Uint8List.fromList(const [1, 2, 3]),
      intrinsicAspectRatio: width / height,
      pixelWidth: width,
      pixelHeight: height,
    );
  }
}

class _NoChannels implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => const [];
}

/// A secure store whose one read answers when the test says.
class _Slow implements SecureStore {
  _Slow(this.answer);

  final Completer<String?> answer;

  @override
  Future<String?> read(String key) => answer.future;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

/// Three paintings, named for their order, then the viewer's [files], as
/// the folder lists them (in name order).
class _Pictures implements BackgroundRepository {
  _Pictures({this.slow = false});

  /// Answers a turn late, as a read of the TV's folder does.
  final bool slow;
  final List<String> files = [];

  @override
  Future<List<BackgroundSelection>> loadPictures() async {
    if (slow) await Future<void>.delayed(Duration.zero);
    return _list();
  }

  List<BackgroundSelection> _list() => [
        const BackgroundSelection(assetPath: 'first.jpg', description: 'First'),
        const BackgroundSelection(
          assetPath: 'second.jpg',
          description: 'Second',
        ),
        const BackgroundSelection(assetPath: 'third.jpg', description: 'Third'),
        for (final file in files)
          BackgroundSelection(
              filePath: file, description: 'Background picture'),
      ];

  @override
  Future<String?> picturesFolder() async => '/tv/Backgrounds';
}
