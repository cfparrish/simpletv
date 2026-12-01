// WHAT: Settings, Background with the remote. Right from Settings'
// list enters the two choices on the current one, which is marked; Up and
// Down move between them; Select chooses and saves at once, and the choice
// holds when the viewer leaves the row and comes back; Left or Back returns
// to Settings' list. Below the choices the page says how many of the
// viewer's own pictures there are and where their folder is on the TV, and
// says plainly when the folder is empty or the TV has none, while it reads
// them, and when the TV did not list them. In the whole app, a choice made
// here reaches the home screen's saved setting.
// WHY: viewers choose whether the background uses their pictures alone or
// also Continue Watching pictures, and see plainly that their pictures
// folder starts empty.
// USED BY: lib/simple_tv/presentation/settings_background.dart,
// lib/simple_tv/presentation/settings_screen.dart (the Background row).

import 'dart:async';

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_background.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/settings_screen.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/tv_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const both = BackgroundSource.picturesAndContinueWatching;
  const folder =
      '/storage/emulated/0/Android/data/tv.example/files/Backgrounds';
  late List<BackgroundSource> chosen;

  Future<void> pumpSettings(
    WidgetTester tester, {
    _Pictures? pictures,
    BackgroundSource source = BackgroundSource.pictures,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    chosen = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTvTheme(),
        home: SettingsScreen(
          ruh: null,
          systemServices: FixtureSystemServices(),
          onShowDiagnostics: () async {},
          backgroundPictures: pictures ?? _Pictures(folder: folder, files: 23),
          backgroundSource: source,
          onBackgroundSourceChanged: (source) async => chosen.add(source),
          fixedNow: DateTime(2026, 11, 19, 21, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(backgroundSettingsPageKey), findsOneWidget,
        reason: 'Background is the first row without Ruh or Apps');
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  bool marked(WidgetTester tester, BackgroundSource source) => find
      .descendant(
        of: find.byKey(backgroundOptionKey(source)),
        matching: find.byIcon(Icons.radio_button_checked_rounded),
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('the current choice is marked, and Select saves another at once',
      (tester) async {
    await pumpSettings(tester);
    expect(find.text('Pictures'), findsOneWidget);
    expect(find.text('Pictures and Continue Watching'), findsOneWidget);
    expect(marked(tester, BackgroundSource.pictures), isTrue);
    expect(marked(tester, both), isFalse);

    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'background-option-pictures',
        reason: 'Right enters on the current choice');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'background-option-picturesAndContinueWatching');
    await press(tester, LogicalKeyboardKey.select);
    expect(chosen, [both]);
    expect(marked(tester, both), isTrue);
    expect(marked(tester, BackgroundSource.pictures), isFalse);

    await press(tester, LogicalKeyboardKey.select);
    expect(chosen, [both], reason: 'the current choice again changes nothing');
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.select);
    expect(chosen, [both, BackgroundSource.pictures]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Left or Back returns to the list, and the choice holds',
      (tester) async {
    await pumpSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'settings-row-background');

    // Away to Diagnostics and back: the page is built again, as chosen.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.byKey(backgroundSettingsPageKey), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(marked(tester, both), isTrue);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'background-option-picturesAndContinueWatching');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(focused(), 'settings-row-background');
  });

  testWidgets('the folder and how many pictures it holds', (tester) async {
    await pumpSettings(tester);
    expect(find.text('YOUR PICTURES · 23'), findsOneWidget);
    expect(
      find.text('23 pictures from your folder take turns with the 3 '
          'paintings.'),
      findsOneWidget,
    );
    expect(find.text(folder), findsOneWidget);
  });

  testWidgets('one picture', (tester) async {
    await pumpSettings(tester, pictures: _Pictures(folder: folder, files: 1));
    expect(
      find.text('1 picture from your folder takes turns with the 3 '
          'paintings.'),
      findsOneWidget,
    );
  });

  testWidgets('an empty folder says so plainly, and where it is',
      (tester) async {
    await pumpSettings(tester, pictures: _Pictures(folder: folder));
    expect(find.text('YOUR PICTURES · 0'), findsOneWidget);
    expect(
      find.text('Your pictures folder is empty. Until you add some, the 3 '
          'paintings take turns.'),
      findsOneWidget,
    );
    expect(find.text(folder), findsOneWidget);
    expect(find.textContaining('Copy them in with ADB'), findsOneWidget);
  });

  testWidgets('a TV without a folder says the paintings take turns',
      (tester) async {
    await pumpSettings(tester, pictures: _Pictures());
    expect(
      find.text('This TV has no folder for your pictures, so the 3 paintings '
          'take turns.'),
      findsOneWidget,
    );
    expect(find.text('Folder on this TV'), findsNothing);
  });

  testWidgets('Select on the Background row enters it too', (tester) async {
    await pumpSettings(tester);
    expect(focused(), 'settings-row-background');
    await press(tester, LogicalKeyboardKey.select);
    expect(focused(), 'background-option-pictures');
  });

  testWidgets('while it reads the folder, it says so', (tester) async {
    final answer = Completer<void>();
    await pumpSettings(
      tester,
      pictures: _Pictures(folder: folder, wait: answer),
    );
    expect(find.text('Reading your pictures folder.'), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Reading your pictures folder.'), findsNothing);
    expect(find.text('YOUR PICTURES · 0'), findsOneWidget);
  });

  testWidgets('when the TV did not list them, it says so; choices still work',
      (tester) async {
    await pumpSettings(
      tester,
      pictures: _Pictures(folder: folder, fails: true),
    );
    expect(find.text('This TV did not list your pictures.'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(chosen, [both]);
  });

  testWidgets('in the whole app, a choice reaches the saved setting',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    final settings = FixtureSettingsRepository();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: fixtures.newArrivals,
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: fixtures.background,
          settings: settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
          systemServices: FixtureSystemServices(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Up to the header's Settings glyph, Select: Background is the first row.
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.select);
    expect(focused(), 'settings-row-background');
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect((await settings.loadSettings()).backgroundSource, both);
  });
}

/// Three paintings, then [files] of the viewer's pictures in [folder].
class _Pictures implements BackgroundRepository {
  _Pictures({this.folder, this.files = 0, this.wait, this.fails = false});

  final String? folder;
  final int files;

  /// Holds the answer until it completes.
  final Completer<void>? wait;

  /// The TV does not list them.
  final bool fails;

  @override
  Future<List<BackgroundSelection>> loadPictures() async {
    await wait?.future;
    if (fails) throw StateError('not listed');
    return _list();
  }

  List<BackgroundSelection> _list() => [
        for (final name in ['a', 'b', 'c'])
          BackgroundSelection(
            assetPath: 'assets/$name.jpg',
            description: 'Painting',
          ),
        for (var index = 1; index <= files; index++)
          BackgroundSelection(
            filePath: '$folder/$index.jpg',
            description: 'Background picture',
          ),
      ];

  @override
  Future<String?> picturesFolder() async => folder;
}
