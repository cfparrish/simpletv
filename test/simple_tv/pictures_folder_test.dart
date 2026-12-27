// WHAT: the backgrounds are the bundled paintings, then the viewer's own
// pictures from Simple TV's folder on the TV, in name order: JPEG, PNG and
// WebP files only, none over the size limit, no more than the count limit;
// a missing folder, or none, leaves the paintings; the folder's path is
// what Settings shows, or none when the TV gives none; a picture is drawn
// from its file, at the screen's width in device pixels (a TV at twice the
// density decodes it at 1920, not the 960 Flutter reports). The background's setting and the
// picture shown last are kept, and an unknown stored choice is Pictures.
// WHY: viewers keep their own pictures on the TV, sized for it, in a folder
// Simple TV reads.
// USED BY: lib/simple_tv/data/production_repositories.dart
// (PicturesBackgroundRepository),
// lib/simple_tv/presentation/chrome/home_background.dart.

import 'dart:io';

import 'package:simple_tv_launcher/simple_tv/data/production_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/chrome/home_background.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('pictures');
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  Future<void> put(String name, {int bytes = 3}) =>
      File('${folder.path}${Platform.pathSeparator}$name')
          .writeAsBytes(List.filled(bytes, 7));

  String nameOf(BackgroundSelection selection) =>
      selection.assetPath ?? File(selection.filePath!).uri.pathSegments.last;

  test('the paintings, then the pictures in name order', () async {
    for (final name in ['b.JPG', 'a.png', 'c.webp', 'notes.txt', 'd.gif']) {
      await put(name);
    }
    await Directory('${folder.path}${Platform.pathSeparator}more.jpg').create();
    final list = await PicturesBackgroundRepository(
      () async => folder.path,
      bundled: _Paintings(),
    ).loadPictures();
    expect(
        list.map(nameOf), ['one.jpg', 'two.jpg', 'a.png', 'b.JPG', 'c.webp']);
  });

  test('a picture over the size limit is left out, and the count is capped',
      () async {
    await put('a.jpg');
    await put('b.jpg', bytes: 40);
    await put('c.jpg');
    await put('d.jpg');
    final list = await PicturesBackgroundRepository(
      () async => folder.path,
      bundled: _Paintings(),
      maxBytes: 10,
      maxPictures: 2,
    ).loadPictures();
    expect(list.map(nameOf), ['one.jpg', 'two.jpg', 'a.jpg', 'c.jpg']);
  });

  test('no folder, or one that is gone, leaves the paintings', () async {
    final none = await PicturesBackgroundRepository(
      () async => null,
      bundled: _Paintings(),
    ).loadPictures();
    expect(none.map(nameOf), ['one.jpg', 'two.jpg']);
    await folder.delete(recursive: true);
    final gone = await PicturesBackgroundRepository(
      () async => folder.path,
      bundled: _Paintings(),
    ).loadPictures();
    expect(gone.map(nameOf), ['one.jpg', 'two.jpg']);
  });

  test("the folder's path, or none when the TV gives none", () async {
    expect(
      await PicturesBackgroundRepository(() async => folder.path)
          .picturesFolder(),
      folder.path,
    );
    expect(
      await PicturesBackgroundRepository(() async => null).picturesFolder(),
      isNull,
    );
    expect(
      await PicturesBackgroundRepository(() async => throw StateError('no'))
          .picturesFolder(),
      isNull,
    );
  });

  test('the choice and the picture shown last are kept', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final settings =
        ProductionSettingsRepository(const ServiceCatalog([]), preferences, 0);
    expect((await settings.loadSettings()).backgroundSource,
        BackgroundSource.pictures,
        reason: 'the default');
    await settings
        .saveBackgroundSource(BackgroundSource.picturesAndContinueWatching);
    await settings.saveLastPicture('05-peak-and-moon.jpg');
    final loaded = await settings.loadSettings();
    expect(
        loaded.backgroundSource, BackgroundSource.picturesAndContinueWatching);
    expect(loaded.lastPicture, '05-peak-and-moon.jpg');
    await preferences.setString(
      ProductionSettingsRepository.backgroundSourceKey,
      'something-else',
    );
    expect((await settings.loadSettings()).backgroundSource,
        BackgroundSource.pictures);
  });

  testWidgets(
      'a picture is drawn from its file at the screen width in device '
      'pixels', (tester) async {
    // A TV whose interface is 1920 x 1080 at twice the density (Sony's are):
    // Flutter sees 960 x 540. Decoded at 1280 and stretched, every picture
    // was soft.
    final path = '${folder.path}${Platform.pathSeparator}a.jpg';
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(960, 540),
          devicePixelRatio: 2,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: HomeBackground(
            selection: BackgroundSelection(
              filePath: path,
              description: 'Background picture',
            ),
            metrics: TvMetrics.fromAvailable(const Size(960, 540)),
          ),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as ResizeImage;
    expect((provider.imageProvider as FileImage).file.path, path);
    expect(provider.width, 1920);
  });

  test('the decode width is the screen in device pixels, within bounds', () {
    expect(HomeBackground.decodeWidth(960, 2), 1920);
    expect(HomeBackground.decodeWidth(1920, 1), 1920);
    expect(HomeBackground.decodeWidth(1280, 1.5), 1920);
    expect(HomeBackground.decodeWidth(1920, 2), 3840);
    expect(HomeBackground.decodeWidth(1920, 3), 3840);
    expect(HomeBackground.decodeWidth(640, 1), 1280);
  });
}

class _Paintings implements BackgroundRepository {
  @override
  Future<List<BackgroundSelection>> loadPictures() async => const [
        BackgroundSelection(assetPath: 'one.jpg', description: 'One'),
        BackgroundSelection(assetPath: 'two.jpg', description: 'Two'),
      ];

  @override
  Future<String?> picturesFolder() async => null;
}
