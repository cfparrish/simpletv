// Shared fakes for the Ruh tests: a scripted RuhClient, a canned transport,
// and a feed builder shaped like the server's answer. Not a test file.

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders the rest of this test file in the launcher's own typeface, so a
/// layout test measures what the TV draws rather than the test font's
/// squares (which are about twice as wide). Loaded from the asset file on
/// disk; the font stays loaded for the tests that follow in the same file.
Future<void> loadFigtree(WidgetTester tester) => tester.runAsync(() async {
      final bytes = await File('assets/fonts/Figtree-VariableFont_wght.ttf')
          .readAsBytes();
      final loader = FontLoader('Figtree')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    });

Map<String, Object?> sampleItemJson({
  String entryId = 'entry-dune',
  String kind = 'movie',
  String title = 'Dune: Part Two',
  String? year = '2024',
  String? overview = 'Paul Atreides unites with the Fremen.',
  int? runtimeMinutes = 166,
  int? seasonCount,
  String? posterUrl = 'https://image.tmdb.org/t/p/w500/dune.jpg',
  String? backdropUrl = 'https://image.tmdb.org/t/p/w1280/dune-wide.jpg',
  String? trailerYoutubeId = 'Way9Dexny3w',
  Map<String, Object?>? watch = const {
    'flatrate': [
      {'provider_id': 1899, 'provider_name': 'HBO Max'},
    ],
    'free': [],
    'ads': [],
    'rent': [
      {'provider_id': 2, 'provider_name': 'Apple TV'},
      {'provider_id': 3, 'provider_name': 'Google Play Movies'},
    ],
    'buy': [],
    'checked_at': '2026-10-03T00:00:00+00:00',
  },
}) =>
    {
      'entry_id': entryId,
      'kind': kind,
      'title': title,
      'year': year,
      'overview': overview,
      'runtime_minutes': runtimeMinutes,
      'season_count': seasonCount,
      'poster_url': posterUrl,
      'backdrop_url': backdropUrl,
      'trailer_youtube_id': trailerYoutubeId,
      'watch': watch,
    };

Map<String, Object?> sampleShelfJson({
  String listId = 'list-up-next',
  String title = 'Up next',
  String kind = 'up_next',
  List<Map<String, Object?>>? items,
}) =>
    {
      'list_id': listId,
      'title': title,
      'kind': kind,
      'items': items ??
          [
            sampleItemJson(),
            sampleItemJson(
              entryId: 'entry-severance',
              kind: 'show',
              title: 'Severance',
              year: '2022',
              overview: 'Work and life, surgically divided.',
              runtimeMinutes: null,
              seasonCount: 2,
              trailerYoutubeId: 'vimeo-key',
              watch: const {
                'flatrate': [
                  {'provider_id': 350, 'provider_name': 'Apple TV+'},
                ],
                'free': [],
                'ads': [],
                'rent': [],
                'buy': [],
                'checked_at': null,
              },
            ),
          ],
    };

Map<String, Object?> sampleFeedJson({
  String version = 'v1',
  int? refreshAfterSeconds = 300,
  List<Map<String, Object?>>? shelves,
}) =>
    {
      'version': version,
      'refresh_after_seconds': refreshAfterSeconds,
      'shelves': shelves ?? [sampleShelfJson()],
    };

CatalogFeed sampleFeed({
  String version = 'v1',
  int? refreshAfterSeconds = 300,
  List<Map<String, Object?>>? shelves,
}) =>
    CatalogFeed.fromJson(
      sampleFeedJson(
        version: version,
        refreshAfterSeconds: refreshAfterSeconds,
        shelves: shelves,
      ),
    )!;

/// Answers each call from a script; the default answers are a code, pending,
/// and the sample feed.
class FakeRuhClient implements RuhClient {
  final List<String> calls = [];
  final Queue<LinkStartResult Function()> startAnswers = Queue();
  final Queue<LinkPollResult Function()> pollAnswers = Queue();
  FeedResult Function(String secret, String? knownVersion)? feedAnswer;
  TitleStateResult Function(String titleId)? titleAnswer;
  FutureOr<TitleWriteResult> Function(String call)? writeAnswer;

  int get startCount => calls.where((call) => call == 'start').length;

  int get feedCount => calls.where((call) => call.startsWith('feed:')).length;

  @override
  Future<LinkStartResult> startLink() async {
    calls.add('start');
    if (startAnswers.isNotEmpty) return startAnswers.removeFirst()();
    return const LinkCodeIssued(
      secret: 'secret-1',
      userCode: 'ABCDEFGH',
      expiresIn: Duration(seconds: 600),
      interval: Duration(seconds: 5),
    );
  }

  @override
  Future<LinkPollResult> pollLink(String secret) async {
    calls.add('poll:$secret');
    if (pollAnswers.isNotEmpty) return pollAnswers.removeFirst()();
    return const LinkPending();
  }

  @override
  Future<FeedResult> fetchFeed(String secret, {String? knownVersion}) async {
    calls.add('feed:$secret:$knownVersion');
    final answer = feedAnswer;
    if (answer != null) return answer(secret, knownVersion);
    return FeedUpdated(sampleFeed());
  }

  @override
  Future<TitleStateResult> fetchTitleState(
      String secret, String titleId) async {
    calls.add('title:$secret:$titleId');
    return titleAnswer?.call(titleId) ?? const TitleNotOnRuh();
  }

  @override
  Future<TitleWriteResult> rateTitle(
      String secret, String titleId, int score) async {
    final call = 'rate:$secret:$titleId:$score';
    calls.add(call);
    return await (writeAnswer?.call(call) ?? const TitleWriteSaved());
  }

  @override
  Future<TitleWriteResult> setTitleList(
    String secret,
    String titleId,
    String listId, {
    required bool inList,
  }) async {
    final call = 'list:$secret:$titleId:$listId:$inList';
    calls.add(call);
    return await (writeAnswer?.call(call) ?? const TitleWriteSaved());
  }

  /// Unknown unless a test sets an answer.
  SeasonResult Function(String title, String? entryId)? seasonAnswer;

  @override
  Future<SeasonResult> fetchSeason(
    String secret, {
    required String title,
    String? entryId,
    required int season,
    required int episode,
    String? episodeTitle,
  }) async {
    calls.add('season:$secret:$title:$entryId:$season:$episode');
    return seasonAnswer?.call(title, entryId) ?? const SeasonUnknown();
  }
}

/// Hands back canned HTTP answers and records what was posted.
class FakeTransport implements RuhTransport {
  FakeTransport(this.answer);

  final RuhRpcResponse Function(String function, Map<String, Object?> body)
      answer;
  final List<(String, Map<String, Object?>)> posts = [];

  @override
  Future<RuhRpcResponse> post(
    String function,
    Map<String, Object?> body,
  ) async {
    posts.add((function, body));
    return answer(function, body);
  }

  @override
  Future<RuhRpcResponse> postFunction(
    String function,
    Map<String, Object?> body,
  ) async {
    posts.add(('functions/$function', body));
    return answer('functions/$function', body);
  }
}
