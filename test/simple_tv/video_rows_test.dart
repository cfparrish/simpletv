// WHAT: YouTube's rows on New are drawn the way Google TV draws them: three
// and a quarter large cards, each with its title, its channel line and its
// length, and no hero. While one of their cards has focus the hero steps
// aside and the rows start under the top bar; a card on any other row
// brings the hero and the rows' usual place back. The other rows show four
// and a quarter cards.
// WHY: YouTube's thumbnails are small and square-ish, and the hero blew
// them up and framed them badly; Google TV's own YouTube rows read better.
// USED BY: lib/simple_tv/presentation/pages/new_page.dart (_buildVideoShelf),
// lib/simple_tv/presentation/cards/video_card.dart,
// lib/simple_tv/presentation/home_screen.dart (_showRowsOnly).

import 'package:simple_tv_launcher/simple_tv/app.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/domain/repositories.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/cards/video_card.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/new_detail/new_hero.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/pages/new_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixtures = createFixtureDependencies();
    await tester.pumpWidget(
      SimpleTvApp(
        dependencies: SimpleTvDependencies(
          continueWatching: fixtures.continueWatching,
          newArrivals: _Rows(),
          installedApps: fixtures.installedApps,
          localHistory: fixtures.localHistory,
          deviceHistory: fixtures.deviceHistory,
          artwork: fixtures.artwork,
          background: fixtures.background,
          settings: fixtures.settings,
          launcher: fixtures.launcher,
          diagnostics: fixtures.diagnostics,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets(
      'a YouTube row has no hero and moves up; the other rows bring it back',
      (tester) async {
    await pumpShell(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'new-shows-s0');
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    final showsTitle = tester.getRect(find.text('Shows'));
    expect(showsTitle.top, closeTo(NewHero.shelfTop, 1),
        reason: 'under the hero');
    final card = tester.getRect(find.byKey(const ValueKey('arrival-s1')));
    expect(card.size, const Size(NewPage.cardWidth, NewPage.cardHeight));

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'new-videos-v0');
    expect(find.byKey(newDetailStageKey), findsNothing,
        reason: 'no hero for a video row');
    expect(tester.getRect(find.text('Recommended for you')).top,
        closeTo(NewPage.rowsOnlyTop, 1),
        reason: 'the rows start under the top bar');
    final video = tester.getRect(find.byKey(const ValueKey('arrival-v0')));
    expect(video.width, VideoCard.width);
    expect(find.text('A Long Video About Paddles'), findsOneWidget);
    expect(find.text('Friday Pickleball • 2 days ago'), findsNWidgets(4));
    expect(find.text('1:05:56'), findsOneWidget);
    expect(find.text('12:43'), findsOneWidget);

    // Down to the last row: anchored while the page is still at its
    // tallest, it must still land in its slot under the hero.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'new-more-m0');
    expect(find.byKey(newDetailStageKey), findsOneWidget);
    expect(tester.getRect(find.text('More shows')).top,
        closeTo(NewHero.shelfTop, 1));

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'new-videos-v0');
    expect(tester.getRect(find.text('Recommended for you')).top,
        closeTo(NewPage.rowsOnlyTop, 1));

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'new-shows-s0');
    expect(find.byKey(newDetailStageKey), findsOneWidget,
        reason: 'the hero comes back');
    expect(
        tester.getRect(find.text('Shows')).top, closeTo(NewHero.shelfTop, 1));
    expect(tester.takeException(), isNull);
  });

  test('a length reads the way YouTube writes it', () {
    expect(formatVideoLength(const Duration(seconds: 42)), '0:42');
    expect(
        formatVideoLength(const Duration(minutes: 57, seconds: 51)), '57:51');
    expect(
      formatVideoLength(const Duration(hours: 1, minutes: 5, seconds: 56)),
      '1:05:56',
    );
  });
}

class _Rows implements NewArrivalsRepository {
  @override
  Future<List<ArrivalChannel>> loadChannels() async => [
        ArrivalChannel(
          id: 'shows',
          providerName: 'Hulu',
          title: 'Shows',
          items: [
            for (var index = 0; index < 6; index++)
              ArrivalItem(
                id: 's$index',
                providerName: 'Hulu',
                providerPackageName: 'com.hulu.livingroomplus',
                channelTitle: 'Shows',
                title: 'Show $index',
                description: 'A show.',
                playbackIntent: Uri.parse('fixture-intent://s$index'),
                artwork: const ArtworkReference(),
              ),
          ],
        ),
        ArrivalChannel(
          id: 'videos',
          providerName: 'YouTube',
          title: 'Recommended for you',
          items: [
            for (final (index, title, length) in [
              (0, 'A Long Video About Paddles', 3956),
              (1, 'Fifteen Things', 763),
              (2, 'Another Video', 300),
              (3, 'One More', 61),
            ])
              ArrivalItem(
                id: 'v$index',
                providerName: 'YouTube',
                providerPackageName: youTubePackage,
                channelTitle: 'Recommended for you',
                title: title,
                description: 'Friday Pickleball • 2 days ago',
                playbackIntent: Uri.parse('fixture-intent://v$index'),
                artwork: const ArtworkReference(),
                runtime: Duration(seconds: length),
              ),
          ],
        ),
        ArrivalChannel(
          id: 'more',
          providerName: 'Hulu',
          title: 'More shows',
          items: [
            for (var index = 0; index < 6; index++)
              ArrivalItem(
                id: 'm$index',
                providerName: 'Hulu',
                providerPackageName: 'com.hulu.livingroomplus',
                channelTitle: 'More shows',
                title: 'More $index',
                description: 'A show.',
                playbackIntent: Uri.parse('fixture-intent://m$index'),
                artwork: const ArtworkReference(),
              ),
          ],
        ),
      ];
}
