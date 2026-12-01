// WHAT: the Ruh shelves repository's cache and refresh rules: the last good
// feed survives a restart, a refresh happens only when the feed is older
// than its own refresh_after_seconds, the known version is sent and an
// unchanged answer keeps the shelves, `unlinked` forgets the secret and the
// cache, a 429 stops every call until Retry-After has elapsed, failures are
// recorded for Diagnostics, and linking stores the secret in the secure
// store and nothing else. Rate and Lists go out only with the secret, and
// a failed call comes back as a result, never a throw or an unlink.
// WHY: the television must show the shelves at once after a restart, must
// not hammer the server, and must obey the phone's Disconnect.
// USED BY: lib/simple_tv/ruh/ruh_shelves_repository.dart,
// lib/simple_tv/ruh/ruh_stores.dart,
// lib/simple_tv/presentation/home_controller.dart.

import 'dart:convert';

import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_link_controller.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_shelves_repository.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_stores.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

/// A secure store that can be switched to "unavailable": reads and writes
/// then throw the way the Keystore-backed store does.
class _FlakySecureStore implements SecureStore {
  _FlakySecureStore(this.inner);

  final InMemoryKeyValueStore inner;
  var failing = false;
  var reads = 0;

  @override
  Future<String?> read(String key) async {
    reads++;
    if (failing) throw const SecureStoreException('Secure storage unavailable');
    return inner.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    if (failing) throw const SecureStoreException('Secure storage unavailable');
    return inner.write(key, value);
  }

  @override
  Future<void> delete(String key) => inner.delete(key);
}

class _FlakyFileStore extends InMemoryKeyValueStore {
  var failWrites = false;

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('disk full');
    return super.write(key, value);
  }
}

void main() {
  final epoch = DateTime.utc(2026, 11, 1, 20);

  ({
    CachedRuhShelvesRepository repository,
    FakeRuhClient client,
    InMemoryKeyValueStore secure,
    InMemoryKeyValueStore files,
  }) build({
    required DateTime Function() now,
    FakeRuhClient? client,
    InMemoryKeyValueStore? secure,
    InMemoryKeyValueStore? files,
    bool linked = true,
  }) {
    final secureStore = secure ?? InMemoryKeyValueStore();
    if (linked && secure == null) {
      secureStore.values[CachedRuhShelvesRepository.secretKey] = 'secret-1';
    }
    final fileStore = files ?? InMemoryKeyValueStore();
    final fakeClient = client ?? FakeRuhClient();
    return (
      repository: CachedRuhShelvesRepository(
        client: fakeClient,
        secureStore: secureStore,
        privateStore: fileStore,
        now: now,
      ),
      client: fakeClient,
      secure: secureStore,
      files: fileStore,
    );
  }

  test('without a secret nothing is linked, cached or fetched', () async {
    final harness = build(now: () => epoch, linked: false);
    harness.files.values[CachedRuhShelvesRepository.feedFile] = 'stale';

    expect(await harness.repository.loadCached(), isEmpty);
    expect(await harness.repository.refresh(force: true), isEmpty);
    expect(harness.repository.isLinked, isFalse);
    expect(harness.client.calls, isEmpty);
    expect(harness.files.values, isEmpty, reason: 'a stale cache is dropped');
  });

  test('a fetched feed is cached and read back by a fresh repository',
      () async {
    final harness = build(now: () => epoch);

    expect(await harness.repository.loadCached(), isEmpty);
    final shelves = await harness.repository.refresh();
    expect(shelves.single.title, 'Up next');
    expect(harness.client.calls, ['feed:secret-1:null']);
    expect(harness.repository.lastFetchAt, epoch);
    expect(harness.repository.diagnostics.shelfCount, 1);
    expect(harness.repository.diagnostics.itemCount, 2);
    expect(harness.repository.diagnostics.feedVersion, 'v1');

    final restarted = build(
      now: () => epoch.add(const Duration(minutes: 1)),
      secure: harness.secure,
      files: harness.files,
    );
    final cached = await restarted.repository.loadCached();
    expect(cached.single.items.first.title, 'Dune: Part Two');
    expect(restarted.repository.isLinked, isTrue);
    expect(restarted.repository.lastFetchAt, epoch);
    expect(restarted.client.calls, isEmpty);
    expect(await restarted.repository.refresh(), same(cached),
        reason: 'one minute old is not due');
  });

  test('a refresh happens only when the feed is older than refresh_after',
      () async {
    var now = epoch;
    final harness = build(now: () => now);
    await harness.repository.refresh();
    expect(harness.client.feedCount, 1);

    now = epoch.add(const Duration(minutes: 4, seconds: 59));
    final sameShelves = harness.repository.shelves;
    expect(await harness.repository.refresh(), same(sameShelves));
    expect(harness.client.feedCount, 1);

    harness.client.feedAnswer =
        (secret, knownVersion) => FeedUnchanged(knownVersion!);
    now = epoch.add(const Duration(minutes: 5));
    expect(await harness.repository.refresh(), same(sameShelves));
    expect(harness.client.calls.last, 'feed:secret-1:v1',
        reason: 'the known version is sent');
    expect(harness.repository.lastFetchAt, now,
        reason: 'unchanged still counts as a fresh fetch');

    now = epoch.add(const Duration(minutes: 9));
    await harness.repository.refresh();
    expect(harness.client.feedCount, 2, reason: 'the clock restarted');

    harness.client.feedAnswer =
        (_, __) => FeedUpdated(sampleFeed(version: 'v2', shelves: []));
    now = epoch.add(const Duration(minutes: 10));
    expect(await harness.repository.refresh(), isEmpty);
    expect(harness.repository.diagnostics.feedVersion, 'v2');
    expect(await harness.repository.refresh(force: true), isEmpty);
    expect(harness.client.calls.last, 'feed:secret-1:v2');
  });

  test('unlinked forgets the secret and the cache', () async {
    final harness = build(now: () => epoch);
    await harness.repository.refresh();
    expect(harness.files.values, isNotEmpty);
    var notified = 0;
    harness.repository.addListener(() => notified++);

    harness.client.feedAnswer = (_, __) => const FeedUnlinked();
    expect(await harness.repository.refresh(force: true), isEmpty);
    expect(harness.repository.isLinked, isFalse);
    expect(harness.secure.values, isEmpty);
    expect(harness.files.values, isEmpty);
    expect(notified, 1);

    expect(await harness.repository.refresh(force: true), isEmpty);
    expect(harness.client.feedCount, 2, reason: 'no call without a secret');
  });

  test('a 429 blocks every call until Retry-After has elapsed', () async {
    var now = epoch;
    final harness = build(now: () => now);
    harness.client.feedAnswer =
        (_, __) => const FeedRateLimited(Duration(seconds: 60));

    expect(await harness.repository.refresh(), isEmpty);
    expect(harness.repository.diagnostics.lastError, contains('Too many'));
    expect(harness.repository.diagnostics.retryNotBefore,
        epoch.add(const Duration(seconds: 60)));

    now = epoch.add(const Duration(seconds: 59));
    await harness.repository.refresh(force: true);
    expect(harness.client.feedCount, 1);

    harness.client.feedAnswer = null;
    now = epoch.add(const Duration(seconds: 60));
    expect(await harness.repository.refresh(), hasLength(1));
    expect(harness.client.feedCount, 2);
    expect(harness.repository.diagnostics.lastError, isNull);
    expect(harness.repository.diagnostics.retryNotBefore, isNull);
  });

  test('a fetch time in the future counts as stale', () async {
    final harness = build(now: () => epoch);
    harness.files.values[CachedRuhShelvesRepository.feedFile] = jsonEncode({
      'saved_at': epoch.add(const Duration(days: 2)).toIso8601String(),
      'feed': sampleFeedJson(version: 'v-future'),
    });

    final cached = await harness.repository.loadCached();
    expect(cached, hasLength(1), reason: 'the cache still shows');
    await harness.repository.refresh();
    expect(harness.client.calls, ['feed:secret-1:v-future'],
        reason: 'a clock set back must not stop every refresh');
  });

  test('an unreadable secure store keeps the cache and retries later',
      () async {
    var now = epoch;
    final seeded = build(now: () => now);
    seeded.files.values[CachedRuhShelvesRepository.linkFile] =
        '{"name":"Den TV"}';
    await seeded.repository.refresh();
    expect(seeded.files.values[CachedRuhShelvesRepository.feedFile], isNotNull);

    final secure = _FlakySecureStore(seeded.secure)..failing = true;
    final client = FakeRuhClient();
    final repository = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: seeded.files,
      now: () => now,
    );

    final cached = await repository.loadCached();
    expect(cached, hasLength(1), reason: 'the shelves stay on screen');
    expect(repository.isLinked, isTrue);
    expect(repository.tvName, 'Den TV');
    expect(repository.diagnostics.lastError, contains('unavailable'));
    expect(
        seeded.files.values.keys, contains(CachedRuhShelvesRepository.feedFile),
        reason: 'nothing is cleared on a transient failure');

    now = epoch.add(const Duration(minutes: 10));
    expect(await repository.refresh(), same(cached));
    expect(client.calls, isEmpty, reason: 'no secret, no request');
    expect(secure.reads, 2, reason: 'the secret is tried again');

    secure.failing = false;
    expect(await repository.refresh(), hasLength(1));
    expect(client.calls, ['feed:secret-1:v1']);
    expect(repository.diagnostics.lastError, isNull);
  });

  test('an unreadable store with nothing cached is simply not linked',
      () async {
    final secure = _FlakySecureStore(InMemoryKeyValueStore())..failing = true;
    final files = InMemoryKeyValueStore();
    final client = FakeRuhClient();
    final repository = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: files,
      now: () => epoch,
    );

    expect(await repository.loadCached(), isEmpty);
    expect(repository.isLinked, isFalse);
    expect(await repository.refresh(force: true), isEmpty);
    expect(client.calls, isEmpty);
  });

  test('a store that recovers as empty means the TV is not linked', () async {
    final seeded = build(now: () => epoch);
    seeded.files.values[CachedRuhShelvesRepository.linkFile] =
        '{"name":"Den TV"}';
    await seeded.repository.refresh();
    final secure = _FlakySecureStore(InMemoryKeyValueStore())..failing = true;
    final repository = CachedRuhShelvesRepository(
      client: FakeRuhClient(),
      secureStore: secure,
      privateStore: seeded.files,
      now: () => epoch,
    );
    expect(await repository.loadCached(), hasLength(1));
    expect(repository.isLinked, isTrue);

    secure.failing = false;
    expect(await repository.refresh(force: true), isEmpty);
    expect(repository.isLinked, isFalse);
    expect(seeded.files.values, isEmpty);
  });

  test('a link survives a failed name write', () async {
    final files = _FlakyFileStore()..failWrites = true;
    final secure = InMemoryKeyValueStore();
    final client = FakeRuhClient()
      ..pollAnswers.add(() => const LinkApproved('Den TV'));
    final repository = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: files,
      now: () => epoch,
    );
    final controller = repository.startLink();
    addTearDown(controller.dispose);

    await controller.start();
    await controller.pollNow();
    expect(controller.phase, RuhLinkPhase.approved,
        reason: 'the secret is stored; the name is cosmetic');
    expect(repository.isLinked, isTrue);
    expect(repository.tvName, 'Den TV');
    expect(secure.values[CachedRuhShelvesRepository.secretKey], 'secret-1');
    expect(repository.diagnostics.lastError, contains('name'));

    await Future<void>.delayed(Duration.zero);
    expect(client.feedCount, 1, reason: 'the first fetch still happens');
    expect(repository.shelves, hasLength(1));
  });

  test('a failed secret write fails the link', () async {
    final secure = _FlakySecureStore(InMemoryKeyValueStore())..failing = true;
    final client = FakeRuhClient()
      ..pollAnswers.add(() => const LinkApproved('Den TV'));
    final repository = CachedRuhShelvesRepository(
      client: client,
      secureStore: secure,
      privateStore: InMemoryKeyValueStore(),
      now: () => epoch,
    );
    final controller = repository.startLink();
    addTearDown(controller.dispose);

    await controller.start();
    await controller.pollNow();
    expect(controller.phase, RuhLinkPhase.failed);
    expect(repository.isLinked, isFalse);
  });

  test('a failed fetch keeps the shelves and records the error', () async {
    var now = epoch;
    final harness = build(now: () => now);
    final shelves = await harness.repository.refresh();

    harness.client.feedAnswer =
        (_, __) => throw const RuhClientException('No connection');
    now = epoch.add(const Duration(minutes: 6));
    expect(await harness.repository.refresh(), same(shelves));
    expect(harness.repository.diagnostics.lastError, 'No connection');
    expect(harness.repository.lastFetchAt, epoch);
  });

  test('linking stores only the secret in the secure store', () async {
    final harness = build(now: () => epoch, linked: false);
    harness.client.pollAnswers.add(() => const LinkApproved('Den TV'));
    final controller = harness.repository.startLink();
    addTearDown(controller.dispose);
    var notified = 0;
    harness.repository.addListener(() => notified++);

    await controller.start();
    // Drive the poll directly rather than waiting on the timer.
    await controller.pollNow();
    expect(controller.phase, RuhLinkPhase.approved);
    expect(harness.secure.values,
        {CachedRuhShelvesRepository.secretKey: 'secret-1'});
    expect(harness.repository.isLinked, isTrue);
    expect(harness.repository.tvName, 'Den TV');
    expect(harness.files.values.keys,
        contains(CachedRuhShelvesRepository.linkFile));
    expect(harness.files.values[CachedRuhShelvesRepository.linkFile],
        isNot(contains('secret-1')));
    expect(notified, greaterThanOrEqualTo(1));

    // The link kicks off a forced refresh; let it land.
    await Future<void>.delayed(Duration.zero);
    expect(harness.client.feedCount, 1);
    expect(harness.repository.shelves, hasLength(1));
  });

  test('disconnect clears the secret, the name and the feed', () async {
    final harness = build(now: () => epoch);
    harness.files.values[CachedRuhShelvesRepository.linkFile] =
        '{"name":"Den TV"}';
    await harness.repository.refresh();
    expect(harness.repository.tvName, 'Den TV');

    await harness.repository.disconnect();
    expect(harness.repository.isLinked, isFalse);
    expect(harness.repository.tvName, isNull);
    expect(harness.repository.shelves, isEmpty);
    expect(harness.secure.values, isEmpty);
    expect(harness.files.values, isEmpty);
    expect(harness.repository.diagnostics.lastFetchAt, isNull);
  });

  test('Rate and Lists go out with the secret, and never while unlinked',
      () async {
    final unlinked = build(now: () => epoch, linked: false);
    await unlinked.repository.loadCached();
    expect(await unlinked.repository.titleState('entry-dune'),
        isA<TitleStateUnavailable>());
    final refused = await unlinked.repository.rate('entry-dune', 8);
    expect((refused as TitleWriteRefused).reason, 'unlinked');
    expect(
      await unlinked.repository.setList('entry-dune', 'list-1', inList: true),
      isA<TitleWriteRefused>(),
    );
    expect(unlinked.client.calls, isEmpty);

    final harness = build(now: () => epoch);
    await harness.repository.loadCached();
    harness.client.titleAnswer = (id) => TitleStateLoaded(
          RuhTitleState(entryId: id, score: 8, lists: const []),
        );
    expect(await harness.repository.titleState('tmdb-tv-1396'),
        isA<TitleStateLoaded>());
    expect(
        await harness.repository.rate('entry-dune', 9), isA<TitleWriteSaved>());
    expect(
      await harness.repository.setList('entry-dune', 'list-1', inList: false),
      isA<TitleWriteSaved>(),
    );
    expect(harness.client.calls, [
      'title:secret-1:tmdb-tv-1396',
      'rate:secret-1:entry-dune:9',
      'list:secret-1:entry-dune:list-1:false',
    ]);
  });

  test('a failed Rate or Lists call comes back as a result and is recorded',
      () async {
    final harness = build(now: () => epoch);
    await harness.repository.loadCached();
    harness.client.titleAnswer =
        (_) => throw const RuhClientException('No connection');
    harness.client.writeAnswer =
        (_) => throw const RuhClientException('Server answered 500');
    expect(await harness.repository.titleState('entry-dune'),
        isA<TitleStateUnavailable>());
    expect(harness.repository.diagnostics.lastError, 'No connection');
    final failed = await harness.repository.rate('entry-dune', 7);
    expect((failed as TitleWriteRefused).reason, 'failed');
    expect(harness.repository.diagnostics.lastError, 'Server answered 500');
    expect(harness.repository.isLinked, isTrue,
        reason: 'a failed write never unlinks the TV');
  });
}
