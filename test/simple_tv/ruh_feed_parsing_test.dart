// WHAT: parsing of the Ruh server's answers: a full feed, `unchanged`,
// `unlinked`, a 429 with Retry-After, empty shelves, missing optional fields
// and unknown fields, the link answers, the response size cap, and the
// panel's Rate and Lists calls (what each posts, a score kept only from
// 1 to 10, the lists in the server's order, not on Ruh, a 429 and a
// refusal), with a first score taking the title off Up next.
// WHY: the television shows whatever the feed says and must stay up when the
// server adds a field, leaves one out, or asks it to back off.
// USED BY: lib/simple_tv/ruh/ruh_models.dart,
// lib/simple_tv/ruh/ruh_client.dart.

import 'dart:convert';

import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  group('title art and logo', () {
    CatalogTitle parse(Map<String, Object?> extra) => CatalogTitle.fromJson({
          ...sampleItemJson(),
          ...extra,
        })!;

    test('title art becomes the card\'s picture; the logo is then not kept',
        () {
      final title = parse({
        'title_art_url': 'https://image.tmdb.org/t/p/w780/titled.jpg',
        'logo_url': 'https://image.tmdb.org/t/p/w500/logo.png',
      });
      expect(title.cardArtwork?.primaryUri.toString(),
          'https://image.tmdb.org/t/p/w780/titled.jpg');
      expect(title.logoArtwork, isNull);
      expect(title.artwork.primaryUri.toString(),
          'https://image.tmdb.org/t/p/w1280/dune-wide.jpg',
          reason: 'the hero keeps the textless picture');
      final restored = CatalogTitle.fromJson(title.toJson())!;
      expect(restored.titleArtUrl, title.titleArtUrl);
      expect(restored.logoUrl, title.logoUrl);
    });

    test('a logo without title art is kept for the card', () {
      final title =
          parse({'logo_url': 'https://image.tmdb.org/t/p/w500/logo.png'});
      expect(title.cardArtwork, isNull);
      expect(title.logoArtwork?.primaryUri.toString(),
          'https://image.tmdb.org/t/p/w500/logo.png');
    });

    test('only https addresses count, and older feeds have neither', () {
      final title = parse({
        'title_art_url': 'http://image.tmdb.org/t/p/w780/titled.jpg',
        'logo_url': 'javascript:alert(1)',
      });
      expect(title.titleArtUrl, isNull);
      expect(title.logoUrl, isNull);
      expect(title.cardArtwork, isNull);
      expect(title.logoArtwork, isNull);
      final old = CatalogTitle.fromJson(sampleItemJson())!;
      expect(old.cardArtwork, isNull);
      expect(old.logoArtwork, isNull);
    });
  });

  RuhRpcResponse json(Object? body, {int status = 200, Duration? retryAfter}) =>
      RuhRpcResponse(
        statusCode: status,
        body: jsonEncode(body),
        retryAfter: retryAfter,
      );

  group('feed', () {
    test('a full feed parses every field the panel shows', () async {
      final transport = FakeTransport((_, __) => json(sampleFeedJson()));
      final result = await RuhRpcClient(transport)
          .fetchFeed('secret-1', knownVersion: 'v0');

      expect(transport.posts.single.$1, 'tv_feed_v1');
      expect(transport.posts.single.$2, {
        'p_secret': 'secret-1',
        'p_known_version': 'v0',
      });
      final feed = (result as FeedUpdated).feed;
      expect(feed.version, 'v1');
      expect(feed.refreshAfter, const Duration(minutes: 5));
      expect(feed.shelves, hasLength(1));
      final shelf = feed.shelves.single;
      expect(shelf.listId, 'list-up-next');
      expect(shelf.title, 'Up next');
      expect(shelf.kind, CatalogShelfKind.upNext);
      expect(shelf.items.map((item) => item.title),
          ['Dune: Part Two', 'Severance']);

      final dune = shelf.items.first;
      expect(dune.kind, CatalogTitleKind.movie);
      expect(dune.year, '2024');
      expect(dune.runtime, const Duration(minutes: 166));
      expect(dune.seasonCount, isNull);
      expect(dune.posterUrl.toString(),
          'https://image.tmdb.org/t/p/w500/dune.jpg');
      expect(dune.artwork.primaryUri, dune.backdropUrl,
          reason: 'the wide backdrop leads on the shelves and in the hero');
      expect(dune.artwork.thumbnailUri, dune.posterUrl);
      expect(dune.trailerYoutubeId, 'Way9Dexny3w');
      expect(dune.hasValidTrailer, isTrue);
      expect(dune.watch!.stream.single.providerName, 'HBO Max');
      expect(dune.watch!.stream.single.providerId, 1899);
      expect(dune.watch!.rent.map((offer) => offer.providerName),
          ['Apple TV', 'Google Play Movies']);
      expect(dune.watch!.free, isEmpty);
      expect(dune.watch!.checkedAt, DateTime.utc(2026, 10, 3));

      final severance = shelf.items.last;
      expect(severance.kind, CatalogTitleKind.show);
      expect(severance.runtime, isNull);
      expect(severance.seasonCount, 2);
      expect(severance.hasValidTrailer, isFalse,
          reason: 'a non-YouTube key never becomes a Trailer button');
      expect(severance.watch!.checkedAt, isNull);
    });

    test('unchanged, unlinked and 429 map to their results', () async {
      Future<FeedResult> fetch(RuhRpcResponse response) =>
          RuhRpcClient(FakeTransport((_, __) => response))
              .fetchFeed('secret-1', knownVersion: 'v1');

      final unchanged = await fetch(json({'unchanged': true, 'version': 'v1'}));
      expect((unchanged as FeedUnchanged).version, 'v1');

      expect(await fetch(json({'status': 'unlinked'})), isA<FeedUnlinked>());

      final limited = await fetch(json(
        {'code': 'tv_feed_limit', 'message': 'Too many requests'},
        status: 429,
        retryAfter: const Duration(seconds: 45),
      ));
      expect(
          (limited as FeedRateLimited).retryAfter, const Duration(seconds: 45));

      final limitedWithoutHeader = await fetch(json(const {}, status: 429));
      expect((limitedWithoutHeader as FeedRateLimited).retryAfter,
          ruhDefaultRetryAfter);

      final limitedTooSoon = await fetch(json(
        const {},
        status: 429,
        retryAfter: const Duration(seconds: 1),
      ));
      expect(
          (limitedTooSoon as FeedRateLimited).retryAfter, ruhMinimumRetryAfter,
          reason: 'a one-second wait would be a tight loop');
    });

    test('the backdrop leads and the poster is the fallback', () {
      CatalogTitle item({String? poster, String? backdrop}) =>
          CatalogTitle.fromJson(
            sampleItemJson(posterUrl: poster, backdropUrl: backdrop),
          )!;

      final both = item(
        poster: 'https://image.tmdb.org/t/p/w500/p.jpg',
        backdrop: 'https://image.tmdb.org/t/p/w1280/b.jpg',
      );
      expect(both.artwork.primaryUri.toString(),
          'https://image.tmdb.org/t/p/w1280/b.jpg');
      expect(both.artwork.thumbnailUri.toString(),
          'https://image.tmdb.org/t/p/w500/p.jpg');

      final posterOnly = item(poster: 'https://image.tmdb.org/t/p/w500/p.jpg');
      expect(posterOnly.artwork.primaryUri, posterOnly.posterUrl,
          reason: 'with no backdrop the poster is the card and hero art');
      expect(posterOnly.artwork.thumbnailUri, isNull);

      final backdropOnly =
          item(backdrop: 'https://image.tmdb.org/t/p/w1280/b.jpg');
      expect(backdropOnly.artwork.primaryUri, backdropOnly.backdropUrl);
      expect(backdropOnly.artwork.thumbnailUri, isNull);

      expect(item().artwork.isMissing, isTrue);

      // The disk cache keeps both URLs, so a restored feed picks the same.
      final restored = CatalogTitle.fromJson(
        jsonDecode(jsonEncode(both.toJson())),
      )!;
      expect(restored.artwork.primaryUri, both.backdropUrl);
      expect(restored.artwork.thumbnailUri, both.posterUrl);
    });

    test('a repeated list id keeps its first shelf only', () {
      final feed = CatalogFeed.fromJson(
        sampleFeedJson(
          shelves: [
            sampleShelfJson(listId: 'list-a', title: 'First'),
            sampleShelfJson(listId: 'list-b', title: 'Other'),
            sampleShelfJson(listId: 'list-a', title: 'Repeat'),
          ],
        ),
      )!;
      expect(feed.shelves.map((shelf) => shelf.title), ['First', 'Other']);
    });

    test('a numeric year reads like a text one', () {
      final feed = CatalogFeed.fromJson(
        sampleFeedJson(
          shelves: [
            sampleShelfJson(
              items: [
                {'entry_id': 'e1', 'title': 'Number', 'year': 2024},
                {'entry_id': 'e2', 'title': 'Decimal', 'year': 1999.0},
                {'entry_id': 'e3', 'title': 'Text', 'year': '2001'},
                {'entry_id': 'e4', 'title': 'None', 'year': null},
              ],
            ),
          ],
        ),
      )!;
      expect(feed.shelves.single.items.map((item) => item.year),
          ['2024', '1999', '2001', null]);
    });

    test('empty shelves and an empty feed parse to empty lists', () {
      final empty = CatalogFeed.fromJson(sampleFeedJson(shelves: []))!;
      expect(empty.shelves, isEmpty);
      expect(empty.itemCount, 0);

      final emptyShelf = CatalogFeed.fromJson(
        sampleFeedJson(shelves: [sampleShelfJson(items: [])]),
      )!;
      expect(emptyShelf.shelves.single.items, isEmpty);
    });

    test('missing optional fields are tolerated and unknown ones ignored', () {
      final feed = CatalogFeed.fromJson({
        'version': 'v2',
        'next_thing': {'a': 1},
        'shelves': [
          {
            'list_id': 'list-a',
            'title': 'Bare',
            'kind': 'user',
            'items': [
              {'entry_id': 'e1', 'title': 'Only a title', 'surprise': true},
              {'entry_id': 'e2'},
              {'title': 'No id'},
              'not an object',
              {
                'entry_id': 'e3',
                'title': 'Odd values',
                'runtime_minutes': '95',
                'season_count': 0,
                'poster_url': 'http://insecure.example/poster.jpg',
                'backdrop_url': 'ftp://nope',
                'watch': 'nothing',
              },
              {'entry_id': 'e1', 'title': 'Duplicate of e1'},
            ],
          },
          {'title': 'no list id'},
        ],
      })!;

      expect(feed.refreshAfter, CatalogFeed.defaultRefreshAfter,
          reason: 'no refresh_after_seconds falls back to five minutes');
      expect(feed.shelves, hasLength(1));
      final items = feed.shelves.single.items;
      expect(items.map((item) => item.entryId), ['e1', 'e3'],
          reason: 'items without an id or title, and repeats, are dropped');
      final bare = items.first;
      expect(bare.kind, CatalogTitleKind.unknown);
      expect(bare.year, isNull);
      expect(bare.overview, isNull);
      expect(bare.runtime, isNull);
      expect(bare.watch, isNull);
      expect(bare.artwork.isMissing, isTrue);
      expect(bare.hasValidTrailer, isFalse);
      final odd = items.last;
      expect(odd.runtime, const Duration(minutes: 95));
      expect(odd.seasonCount, 0);
      expect(odd.posterUrl, isNull, reason: 'only https images are kept');
      expect(odd.backdropUrl, isNull);
      expect(odd.watch, isNull);
    });

    test('refresh_after_seconds has a floor', () {
      final feed = CatalogFeed.fromJson(
        sampleFeedJson(refreshAfterSeconds: 1),
      )!;
      expect(feed.refreshAfter, CatalogFeed.minimumRefreshAfter);
    });

    test('a feed survives the disk round trip', () {
      final feed = sampleFeed();
      final restored = CatalogFeed.fromJson(
        jsonDecode(jsonEncode(feed.toJson())),
      )!;
      expect(restored.version, feed.version);
      expect(restored.refreshAfter, feed.refreshAfter);
      expect(restored.shelves.single.kind, CatalogShelfKind.upNext);
      final item = restored.shelves.single.items.first;
      expect(item.title, 'Dune: Part Two');
      expect(item.runtime, const Duration(minutes: 166));
      expect(item.watch!.rent, hasLength(2));
      expect(item.watch!.checkedAt, DateTime.utc(2026, 10, 3));
      expect(
        item.artwork.primaryUri,
        feed.shelves.single.items.first.backdropUrl,
      );
    });

    test('an answer that is not a feed or a status is an error', () async {
      Future<FeedResult> fetch(RuhRpcResponse response) =>
          RuhRpcClient(FakeTransport((_, __) => response)).fetchFeed('s');

      await expectLater(
          fetch(json({'hello': 1})), throwsA(isA<RuhClientException>()));
      await expectLater(
        fetch(const RuhRpcResponse(statusCode: 200, body: 'not json')),
        throwsA(isA<RuhClientException>()),
      );
      await expectLater(
        fetch(json({'message': 'nope'}, status: 500)),
        throwsA(isA<RuhClientException>()),
      );
    });
  });

  group('link answers', () {
    test('tv_link_start pending and throttled', () async {
      final issued = await RuhRpcClient(FakeTransport((_, __) => json({
            'status': 'pending',
            'secret': 'a' * 64,
            'user_code': 'ABCDEFGH',
            'expires_in': 600,
            'interval': 5,
          }))).startLink();
      expect((issued as LinkCodeIssued).userCode, 'ABCDEFGH');
      expect(issued.secret, 'a' * 64);
      expect(issued.expiresIn, const Duration(seconds: 600));
      expect(issued.interval, const Duration(seconds: 5));

      final throttled = await RuhRpcClient(FakeTransport((_, __) => json({
            'status': 'throttled',
            'retry_after': 600,
          }))).startLink();
      expect((throttled as LinkThrottled).retryAfter,
          const Duration(seconds: 600));

      final limited = await RuhRpcClient(FakeTransport(
        (_, __) => json(const {},
            status: 429, retryAfter: const Duration(seconds: 30)),
      )).startLink();
      expect(
          (limited as LinkThrottled).retryAfter, const Duration(seconds: 30));

      // Floors: a code must live long enough to be typed, and a wait of
      // zero must not become a loop.
      final short = await RuhRpcClient(FakeTransport((_, __) => json({
            'status': 'pending',
            'secret': 's',
            'user_code': 'ABCDEFGH',
            'expires_in': 2,
            'interval': 5,
          }))).startLink();
      expect((short as LinkCodeIssued).expiresIn, ruhMinimumLinkLifetime);
      final eager = await RuhRpcClient(FakeTransport((_, __) => json({
            'status': 'throttled',
            'retry_after': 0,
          }))).startLink();
      expect((eager as LinkThrottled).retryAfter, ruhMinimumRetryAfter);
    });

    test('tv_link_poll statuses', () async {
      Future<LinkPollResult> poll(Object? body) =>
          RuhRpcClient(FakeTransport((_, __) => json(body))).pollLink('s');

      expect(await poll({'status': 'pending'}), isA<LinkPending>());
      final approved = await poll({'status': 'approved', 'name': 'Den'});
      expect((approved as LinkApproved).name, 'Den');
      expect(await poll({'status': 'expired'}), isA<LinkExpired>());
      await expectLater(
          poll({'status': 'weird'}), throwsA(isA<RuhClientException>()));
    });
  });

  group("the account's titles", () {
    test(
        'a feed carries its titles, drops unusable ones, and keeps them '
        'through the cache', () {
      final feed = CatalogFeed.fromJson({
        ...sampleFeedJson(),
        'titles': [
          {
            'entry_id': 'e1',
            'kind': 'show',
            'title': ' Fleabag ',
            'year': 2016
          },
          {'entry_id': 'e2', 'kind': 'movie', 'title': 'Dune', 'year': null},
          {'entry_id': 'e3', 'kind': 'season', 'title': 'Not a title'},
          {'kind': 'movie', 'title': 'No id'},
          'not a title',
        ],
      })!;
      expect([for (final t in feed.titles) t.entryId], ['e1', 'e2']);
      expect(feed.titles.first.kind, CatalogTitleKind.show);
      expect(feed.titles.first.title, 'Fleabag');
      expect(feed.titles.first.year, '2016');
      final cached = CatalogFeed.fromJson(feed.toJson())!;
      expect(
          [for (final t in cached.titles) '${t.entryId}:${t.title}:${t.year}'],
          ['e1:Fleabag:2016', 'e2:Dune:null']);
      expect(CatalogFeed.fromJson(sampleFeedJson())!.titles, isEmpty,
          reason: 'a feed from before titles reads as none');
    });
  });

  group('transport limits', () {
    test('an oversize body is refused', () async {
      Stream<List<int>> body(List<int> sizes) =>
          Stream.fromIterable([for (final size in sizes) List.filled(size, 0)]);

      final small = await readBoundedBody(body([1024, 1024]), maxBytes: 4096);
      expect(small.length, 2048);

      await expectLater(
        readBoundedBody(body([3000, 2000]), maxBytes: 4096),
        throwsA(isA<RuhClientException>()),
      );
      await expectLater(
        readBoundedBody(
          body([3 * 1024 * 1024, 1024 * 1024, 1]),
        ),
        throwsA(isA<RuhClientException>()),
        reason: 'the default cap is 4 MB',
      );
    });

    test('Retry-After is read as seconds only', () {
      expect(parseRetryAfter('120'), const Duration(seconds: 120));
      expect(parseRetryAfter(' 7 '), const Duration(seconds: 7));
      expect(parseRetryAfter('-1'), isNull);
      expect(parseRetryAfter('Wed, 21 Oct 2026 07:28:00 GMT'), isNull);
      expect(parseRetryAfter(null), isNull);
    });
  });

  group('rate and lists', () {
    Map<String, Object?> list(String id, {bool has = false}) => {
          'list_id': id,
          'title': 'List $id',
          'kind': id == 'up' ? 'up_next' : 'user',
          'view': 'ranked',
          'items': 9,
          'has_title': has,
        };

    test('the title answer keeps the lists in order and a 1 to 10 score',
        () async {
      final transport = FakeTransport((_, __) => json({
            'status': 'ok',
            'entry_id': 'entry-dune',
            'kind': 'movie',
            'score': 8,
            'lists': [
              list('a', has: true),
              list('up'),
              list('a'),
              {'title': 'no id'},
              'not a list',
            ],
            'later_field': true,
          }));
      final result = await RuhRpcClient(transport)
          .fetchTitleState('secret-1', 'tmdb-movie-693134');

      expect(transport.posts.single.$1, 'tv_title_v1');
      expect(transport.posts.single.$2,
          {'p_secret': 'secret-1', 'p_title': 'tmdb-movie-693134'});
      final state = (result as TitleStateLoaded).state;
      expect(state.entryId, 'entry-dune');
      expect(state.score, 8);
      expect([for (final choice in state.lists) choice.listId], ['a', 'up'],
          reason: 'a list named twice is shown once, as first named');
      expect(state.lists.first.hasTitle, isTrue);
      expect(state.lists.first.view, 'ranked');
      expect(state.lists.last.isUpNext, isTrue);
      expect(state.listsHolding, 1);

      for (final score in [0, 11, 'eight', null]) {
        final odd = await RuhRpcClient(FakeTransport((_, __) => json({
              'status': 'ok',
              'entry_id': 'entry-dune',
              'score': score,
              'lists': null,
            }))).fetchTitleState('s', 't');
        expect((odd as TitleStateLoaded).state.score, isNull,
            reason: '$score is no score');
        expect(odd.state.lists, isEmpty);
      }
    });

    test('a first score takes the title off Up next; a changed one does not',
        () {
      final state = RuhTitleState.fromJson({
        'entry_id': 'entry-dune',
        'lists': [list('up', has: true), list('a', has: true)],
      })!;
      final first = state.rated(8);
      expect(first.score, 8);
      expect(
          [for (final choice in first.lists) choice.hasTitle], [false, true]);
      expect(first.lists.first.items, 8);
      final changed = state.rated(6).withList('up', true).rated(9);
      expect(
          [for (final choice in changed.lists) choice.hasTitle], [true, true]);
    });

    test('not on Ruh, unlinked, a 429 and a broken answer', () async {
      Future<TitleStateResult> fetch(RuhRpcResponse response) =>
          RuhRpcClient(FakeTransport((_, __) => response))
              .fetchTitleState('s', 't');

      expect(await fetch(json({'status': 'not_on_ruh'})), isA<TitleNotOnRuh>());
      expect(await fetch(json({'status': 'unlinked'})),
          isA<TitleStateUnavailable>());
      expect(await fetch(json({'status': 'ok'})), isA<TitleStateUnavailable>(),
          reason: 'no entry id');
      expect(await fetch(json({}, status: 429)), isA<TitleStateUnavailable>());
      await expectLater(
        fetch(json({}, status: 500)),
        throwsA(isA<RuhClientException>()),
      );
    });

    test('a rating and a list change post their arguments and read the status',
        () async {
      final transport = FakeTransport(
        (function, _) =>
            json({'status': function == 'tv_rate_v1' ? 'ok' : 'no_list'}),
      );
      final client = RuhRpcClient(transport);
      expect(
          await client.rateTitle('s', 'entry-dune', 8), isA<TitleWriteSaved>());
      final refused =
          await client.setTitleList('s', 'entry-dune', 'list-1', inList: true);
      expect((refused as TitleWriteRefused).reason, 'no_list');
      expect(transport.posts[0].$1, 'tv_rate_v1');
      expect(transport.posts[0].$2,
          {'p_secret': 's', 'p_title': 'entry-dune', 'p_score': 8});
      expect(transport.posts[1].$1, 'tv_list_set_v1');
      expect(transport.posts[1].$2, {
        'p_secret': 's',
        'p_title': 'entry-dune',
        'p_list_id': 'list-1',
        'p_in': true,
      });

      Future<TitleWriteResult> rate(RuhRpcResponse response) =>
          RuhRpcClient(FakeTransport((_, __) => response))
              .rateTitle('s', 'e', 7);
      expect(((await rate(json({}, status: 429))) as TitleWriteRefused).reason,
          'limited');
      expect(
          ((await rate(json({'status': 'removed'}))) as TitleWriteRefused)
              .reason,
          'removed');
      expect(((await rate(json({}))) as TitleWriteRefused).reason, 'unknown');
    });
  });
}
