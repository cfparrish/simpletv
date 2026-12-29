/* Simple TV - GPL-3.0-or-later */

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'ruh_client.dart';
import 'ruh_link_controller.dart';
import 'ruh_models.dart';
import 'ruh_stores.dart';
import 'ruh_title_match.dart';

/// What Diagnostics and Settings show about the Ruh connection.
@immutable
class RuhDiagnostics {
  const RuhDiagnostics({
    required this.linked,
    this.tvName,
    this.lastFetchAt,
    this.lastError,
    this.shelfCount = 0,
    this.itemCount = 0,
    this.retryNotBefore,
    this.feedVersion,
  });

  final bool linked;
  final String? tvName;

  /// The last time the server answered the feed call, with new or unchanged.
  final DateTime? lastFetchAt;
  final String? lastError;
  final int shelfCount;
  final int itemCount;

  /// Set after a 429: no feed call is made before this time.
  final DateTime? retryNotBefore;
  final String? feedVersion;
}

/// The shelves a Ruh account sends to this television, with the last good
/// feed kept on disk so New fills in at once after a restart.
abstract class RuhShelvesRepository implements Listenable {
  bool get isLinked;

  String? get tvName;

  /// The current shelves. The list instance changes only when the feed does,
  /// so callers can compare by identity.
  List<CatalogShelf> get shelves;

  /// Every movie and show in the account's lists, from the same feed:
  /// what Continue Watching and Finished cards are matched against.
  List<RuhKnownTitle> get titles;

  DateTime? get lastFetchAt;

  RuhDiagnostics get diagnostics;

  /// Restores the secret and the cached feed without touching the network.
  Future<List<CatalogShelf>> loadCached();

  /// Fetches the feed when it is due (no cache yet, or older than the feed's
  /// `refresh_after_seconds`), unless a 429 asked for a wait that has not
  /// elapsed. Returns the shelves afterwards, refreshed or not.
  Future<List<CatalogShelf>> refresh({bool force = false});

  /// Starts a link attempt. The caller owns the controller.
  RuhLinkController startLink();

  /// Forgets the secret, the name and the cached feed.
  Future<void> disconnect();
}

/// Rate and Lists for one title, from the panel (the hold menu). Each call
/// is made for this TV's account with its secret; nothing is sent while the
/// TV is not linked. A failure comes back as a result, never a throw.
abstract interface class RuhTitleActions {
  Future<TitleStateResult> titleState(String titleId);

  Future<TitleWriteResult> rate(String titleId, int score);

  Future<TitleWriteResult> setList(
    String titleId,
    String listId, {
    required bool inList,
  });
}

class CachedRuhShelvesRepository extends ChangeNotifier
    implements RuhShelvesRepository, RuhTitleActions, EpisodeSchedule {
  CachedRuhShelvesRepository({
    required this.client,
    required this.secureStore,
    required this.privateStore,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const secretKey = 'ruh.device_secret';
  static const feedFile = 'ruh-feed.json';
  static const linkFile = 'ruh-link.json';

  final RuhClient client;
  final SecureStore secureStore;
  final KeyValueStore privateStore;
  final DateTime Function() _now;

  String? _secret;
  // True while the secure store could not be read at all (as opposed to
  // holding nothing). The link file and the cached feed are kept, the
  // shelves stay on screen, and the next load or refresh reads again.
  var _secretUnreadable = false;
  var _linkFilePresent = false;
  String? _tvName;
  CatalogFeed? _feed;
  List<CatalogShelf> _shelves = const [];
  DateTime? _fetchedAt;
  DateTime? _retryNotBefore;
  String? _lastError;
  var _restored = false;
  Future<void>? _restoring;
  Future<List<CatalogShelf>>? _inFlight;
  var _disposed = false;

  @override
  bool get isLinked =>
      _secret != null || (_secretUnreadable && _linkFilePresent);

  @override
  String? get tvName => _tvName;

  @override
  List<CatalogShelf> get shelves => _shelves;

  @override
  List<RuhKnownTitle> get titles => _feed?.titles ?? const [];

  @override
  DateTime? get lastFetchAt => _fetchedAt;

  @override
  RuhDiagnostics get diagnostics => RuhDiagnostics(
        linked: isLinked,
        tvName: _tvName,
        lastFetchAt: _fetchedAt,
        lastError: _lastError,
        shelfCount: _shelves.length,
        itemCount: _feed?.itemCount ?? 0,
        retryNotBefore: _retryNotBefore,
        feedVersion: _feed?.version,
      );

  @override
  Future<List<CatalogShelf>> loadCached() async {
    await _restore();
    return _shelves;
  }

  @override
  Future<List<CatalogShelf>> refresh({bool force = false}) async {
    await _restore();
    if (_disposed) return _shelves;
    if (_secret == null && _secretUnreadable) {
      // Try the store again; a clean "nothing stored" answer now means the
      // television really is not linked.
      await _readSecret();
      if (_disposed) return _shelves;
      if (_secret == null && !_secretUnreadable) {
        await _forget();
        return _shelves;
      }
    }
    if (_secret == null) return _shelves;
    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    if (!force && !_isDue) return _shelves;
    final retryNotBefore = _retryNotBefore;
    if (retryNotBefore != null && _now().isBefore(retryNotBefore)) {
      return _shelves;
    }
    final fetch = _fetch();
    _inFlight = fetch;
    try {
      return await fetch;
    } finally {
      _inFlight = null;
    }
  }

  @override
  RuhLinkController startLink() =>
      RuhLinkController(client: client, onApproved: _link);

  @override
  Future<void> disconnect() => _forget();

  @override
  Future<TitleStateResult> titleState(String titleId) async {
    final secret = _secret;
    if (secret == null) return const TitleStateUnavailable();
    try {
      return await client.fetchTitleState(secret, titleId);
    } on Object catch (caught) {
      _lastError = '$caught';
      return const TitleStateUnavailable();
    }
  }

  @override
  bool get canAsk => _secret != null;

  /// Asks Ruh about [item]'s show, which its app dropped: the app's name for
  /// it and the episode the viewer was on, with the Ruh show the TV matches
  /// that name to (the cards' rule: the account's titles, then trending) so
  /// Ruh need not search. Nothing is sent while the TV is not linked.
  @override
  Future<SeasonLookup> season(ContinueWatchingItem item) async {
    final secret = _secret;
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    if (secret == null || season == null || episode == null) {
      return const SeasonNotKnown();
    }
    final matched = RuhTitleMatcher([
      ...titles,
      for (final shelf in _shelves)
        if (shelf.kind == CatalogShelfKind.trending)
          for (final title in shelf.items)
            if (title.kind == CatalogTitleKind.show)
              RuhKnownTitle(
                entryId: title.entryId,
                kind: title.kind,
                title: title.title,
                year: title.year,
              ),
    ]).match(item.title, ProgramContentType.tvSeries);
    try {
      final answer = await client.fetchSeason(
        secret,
        title: item.title,
        entryId: matched?.entryId,
        season: season,
        episode: episode,
        episodeTitle: item.episodeTitle,
      );
      return switch (answer) {
        SeasonAnswered(:final season) =>
          SeasonFound(
            season.season,
            season.airDates,
            nextSeasonStart: season.nextSeasonStart,
          ),
        SeasonUnknown() => const SeasonNotKnown(),
        SeasonUnavailable() => const SeasonLookupFailed(),
      };
    } on Object catch (caught) {
      _lastError = '$caught';
      return const SeasonLookupFailed();
    }
  }

  @override
  Future<TitleWriteResult> rate(String titleId, int score) =>
      _write((secret) => client.rateTitle(secret, titleId, score));

  @override
  Future<TitleWriteResult> setList(
    String titleId,
    String listId, {
    required bool inList,
  }) =>
      _write(
        (secret) =>
            client.setTitleList(secret, titleId, listId, inList: inList),
      );

  Future<TitleWriteResult> _write(
    Future<TitleWriteResult> Function(String secret) send,
  ) async {
    final secret = _secret;
    if (secret == null) return const TitleWriteRefused('unlinked');
    try {
      return await send(secret);
    } on Object catch (caught) {
      _lastError = '$caught';
      return const TitleWriteRefused('failed');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get _isDue {
    final feed = _feed;
    final fetchedAt = _fetchedAt;
    if (feed == null || fetchedAt == null) return true;
    // A fetch time in the future means the clock was set back since; the
    // feed is treated as stale rather than as never due again.
    final age = _now().difference(fetchedAt);
    return age.isNegative || age >= feed.refreshAfter;
  }

  /// Restores once; concurrent callers share the attempt, and a failed one
  /// is tried again by the next caller.
  Future<void> _restore() async {
    if (_restored) return;
    final pending = _restoring;
    if (pending != null) return pending;
    final attempt = _restoreOnce();
    _restoring = attempt;
    try {
      await attempt;
      _restored = true;
    } finally {
      _restoring = null;
    }
  }

  Future<void> _readSecret() async {
    try {
      _secret = await secureStore.read(secretKey);
      _secretUnreadable = false;
    } on SecureStoreException catch (error) {
      _secret = null;
      _secretUnreadable = true;
      _lastError = error.message;
    } on Object {
      _secret = null;
      _secretUnreadable = true;
      _lastError = 'Secure storage unavailable';
    }
  }

  Future<void> _restoreOnce() async {
    await _readSecret();
    if (_secret == null && !_secretUnreadable) {
      // A secret can be lost (a Keystore reset) while the plain files
      // survive; nothing of the feed is kept without its connection.
      await _clearFiles();
      return;
    }
    final link = await _readJson(linkFile);
    _linkFilePresent = link != null;
    _tvName = _string(link?['name']);
    final cached = await _readJson(feedFile);
    final feed = CatalogFeed.fromJson(cached?['feed']);
    final savedAt = _string(cached?['saved_at']);
    if (feed != null && savedAt != null) {
      _feed = feed;
      _shelves = feed.shelves;
      _fetchedAt = DateTime.tryParse(savedAt);
    } else if (cached != null) {
      await privateStore.delete(feedFile);
    }
  }

  Future<List<CatalogShelf>> _fetch() async {
    final secret = _secret;
    if (secret == null) return _shelves;
    try {
      final result = await client.fetchFeed(
        secret,
        knownVersion: _feed?.version,
      );
      if (_disposed || _secret != secret) return _shelves;
      switch (result) {
        case FeedUpdated(:final feed):
          _feed = feed;
          _shelves = feed.shelves;
          _fetchedAt = _now();
          _lastError = null;
          _retryNotBefore = null;
          await _writeFeed();
        case FeedUnchanged():
          _fetchedAt = _now();
          _lastError = null;
          _retryNotBefore = null;
          await _writeFeed();
        case FeedUnlinked():
          await _forget();
          return _shelves;
        case FeedRateLimited(:final retryAfter):
          final wait = atLeast(retryAfter, ruhMinimumRetryAfter);
          _retryNotBefore = _now().add(wait);
          _lastError = 'Too many requests; waiting ${wait.inSeconds} s';
      }
    } on RuhClientException catch (error) {
      if (_disposed) return _shelves;
      _lastError = error.message;
    } on Object {
      if (_disposed) return _shelves;
      _lastError = 'Unexpected error';
    }
    notifyListeners();
    return _shelves;
  }

  Future<void> _link(String secret, String name) async {
    try {
      await _restore();
    } on Object {
      // Whatever was there is replaced below.
    }
    // The secret is the link; its write must succeed or the attempt fails.
    await secureStore.write(secretKey, secret);
    // The name and the old feed are cosmetic by comparison: a failure here
    // leaves a linked television that shows "TV" or a stale shelf for one
    // refresh, never a "could not connect".
    var linkFileWritten = false;
    try {
      await privateStore.delete(feedFile);
      await privateStore.write(
        linkFile,
        jsonEncode({
          'name': name,
          'linked_at': _now().toUtc().toIso8601String(),
        }),
      );
      linkFileWritten = true;
    } on Object {
      _lastError = 'Could not save the TV name';
    }
    _secret = secret;
    _secretUnreadable = false;
    _linkFilePresent = linkFileWritten;
    _tvName = name;
    _feed = null;
    _shelves = const [];
    _fetchedAt = null;
    _retryNotBefore = null;
    if (linkFileWritten) _lastError = null;
    notifyListeners();
    unawaited(refresh(force: true));
  }

  Future<void> _forget() async {
    try {
      await _restore();
    } on Object {
      // Forgetting does not depend on what could be restored.
    }
    _secret = null;
    _secretUnreadable = false;
    _linkFilePresent = false;
    _tvName = null;
    _feed = null;
    _shelves = const [];
    _fetchedAt = null;
    _retryNotBefore = null;
    _lastError = null;
    await secureStore.delete(secretKey);
    await _clearFiles();
    notifyListeners();
  }

  Future<void> _clearFiles() async {
    await privateStore.delete(feedFile);
    await privateStore.delete(linkFile);
  }

  Future<void> _writeFeed() async {
    final feed = _feed;
    final fetchedAt = _fetchedAt;
    if (feed == null || fetchedAt == null) return;
    try {
      await privateStore.write(
        feedFile,
        jsonEncode({
          'saved_at': fetchedAt.toUtc().toIso8601String(),
          'feed': feed.toJson(),
        }),
      );
    } on Object {
      // The shelves are already on screen; only the next cold start loses
      // them, and the next fetch writes again.
    }
  }

  Future<Map<String, Object?>?> _readJson(String file) async {
    final text = await privateStore.read(file);
    if (text == null) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      // Fall through: a damaged file is dropped below.
    }
    await privateStore.delete(file);
    return null;
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
