// WHAT: New's hero asks the app's image server for a bigger copy of a
// provider program's picture, says a bigger one is coming until it has
// arrived, and then shows it; it fetches the pictures of the programs
// either side of the focused one ahead of time; when the server refuses
// the bigger size the hero keeps the card's own picture; a picture whose
// address carries no size is never asked for again; and a program its app
// describes nowhere has no synopsis line rather than a placeholder.
// WHY: the apps hand the launcher card-sized pictures, which the hero's
// 1560 px billboard blew up.
// USED BY: lib/simple_tv/presentation/home_controller.dart (heroArtwork,
// prepareHeroArtwork), lib/simple_tv/presentation/new_detail/
// hero_content.dart.

import 'dart:typed_data';

import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/hero_content.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> settle() async {
    for (var round = 0; round < 8; round++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<(HomeController, _Artwork)> start() async {
    final artwork = _Artwork();
    final fixtures = createFixtureDependencies();
    final home = HomeController(
      SimpleTvDependencies(
        continueWatching: fixtures.continueWatching,
        newArrivals: _Row(),
        installedApps: fixtures.installedApps,
        localHistory: InMemoryLocalHistoryRepository(),
        deviceHistory: fixtures.deviceHistory,
        artwork: artwork,
        background: fixtures.background,
        settings: fixtures.settings,
        launcher: fixtures.launcher,
        diagnostics: fixtures.diagnostics,
      ),
    );
    await home.load();
    await settle();
    artwork.asked.clear();
    return (home, artwork);
  }

  ArrivalItem item(HomeController home, String id) => home.arrivalChannels
      .expand((channel) => channel.items)
      .firstWhere((candidate) => candidate.id == id);

  test('the hero gets a bigger copy, saying so until it arrives', () async {
    final (home, artwork) = await start();
    addTearDown(home.dispose);
    final card = item(home, 'b').artwork;
    expect(card.pixelWidth, 544, reason: 'the card keeps the app picture');

    final first = home.heroArtwork(card);
    expect(first.largerComing, isTrue);
    expect(first.artwork.pixelWidth, 544);
    expect(artwork.asked.single, contains('width=1600'));

    await settle();
    final second = home.heroArtwork(card);
    expect(second.largerComing, isFalse);
    expect(second.artwork.pixelWidth, 1600);
    expect(artwork.asked, hasLength(1), reason: 'asked once');
  });

  test('the programs either side are fetched ahead', () async {
    final (home, artwork) = await start();
    addTearDown(home.dispose);
    home.prepareHeroArtwork('b');
    expect(artwork.asked, hasLength(2));
    expect(artwork.asked.any((url) => url.contains('/a/')), isTrue);
    expect(artwork.asked.any((url) => url.contains('/refused/')), isTrue);
    await settle();
    expect(home.heroArtwork(item(home, 'a').artwork).artwork.pixelWidth, 1600);
  });

  test("a refused size leaves the card's own picture", () async {
    final (home, _) = await start();
    addTearDown(home.dispose);
    final card = item(home, 'refused').artwork;
    home.heroArtwork(card);
    await settle();
    final hero = home.heroArtwork(card);
    expect(hero.largerComing, isFalse);
    expect(hero.artwork.pixelWidth, 544);
  });

  test('a program with no description has no synopsis', () async {
    final (home, _) = await start();
    addTearDown(home.dispose);
    expect(resolveHeroContent(const ArrivalSubject('quiet'), home)?.synopsis,
        isNull);
    expect(resolveHeroContent(const ArrivalSubject('a'), home)?.synopsis,
        'A program.');
  });

  test('a picture with no size in its address is shown as it is', () async {
    final (home, artwork) = await start();
    addTearDown(home.dispose);
    final card = item(home, 'netflix').artwork;
    final hero = home.heroArtwork(card);
    expect(hero.largerComing, isFalse);
    expect(identical(hero.artwork, card), isTrue);
    expect(artwork.asked, isEmpty);
  });
}

/// Disney+-style addresses for three programs, and one with no size.
class _Row implements NewArrivalsRepository {
  ArrivalItem program(String id, String address,
          {String description = 'A program.'}) =>
      ArrivalItem(
        id: id,
        providerName: 'Disney+',
        providerPackageName: 'com.disney.disneyplus',
        channelTitle: 'Recommended',
        title: 'Program $id',
        description: description,
        playbackIntent: Uri.parse('fixture-intent://$id'),
        artwork: ArtworkReference(primaryUri: Uri.parse(address)),
      );

  @override
  Future<List<ArrivalChannel>> loadChannels() async => [
        ArrivalChannel(
          id: 'disney',
          providerName: 'Disney+',
          title: 'Recommended',
          items: [
            program(
                'a', 'https://img.bamgrid.com/a/scale?width=544&height=306'),
            program(
                'b', 'https://img.bamgrid.com/b/scale?width=544&height=306'),
            program(
              'refused',
              'https://img.bamgrid.com/refused/scale?width=544&height=306',
            ),
            program('netflix', 'https://art.nflxso.net/dnm/api/v6/x.jpg'),
            program('quiet', 'https://art.nflxso.net/dnm/api/v6/q.jpg',
                description: ''),
          ],
        ),
      ];
}

/// Answers each address at the width it asks for; refuses the bigger size
/// for addresses under /refused/, as a server might, and then reads the
/// card's address behind it, as the native reader does.
class _Artwork implements ArtworkRepository {
  final List<String> asked = [];

  @override
  Future<ArtworkReference> resolve(ArtworkReference artwork) async {
    final primary = artwork.primaryUri!;
    asked.add(primary.toString());
    final width = int.tryParse(primary.queryParameters['width'] ?? '') ?? 853;
    final refused = primary.path.contains('/refused/') && width > 544;
    final bytes = Uint8List.fromList(const [1, 2, 3]);
    if (refused) {
      return ArtworkReference(
        primaryUri: artwork.primaryUri,
        thumbnailUri: artwork.thumbnailUri,
        thumbnailBytes: bytes,
        intrinsicAspectRatio: 16 / 9,
        pixelWidth: 544,
        pixelHeight: 306,
      );
    }
    return ArtworkReference(
      primaryUri: artwork.primaryUri,
      thumbnailUri: artwork.thumbnailUri,
      primaryBytes: bytes,
      intrinsicAspectRatio: 16 / 9,
      pixelWidth: width,
      pixelHeight: (width * 9 / 16).round(),
    );
  }
}
