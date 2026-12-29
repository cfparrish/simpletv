/* Simple TV - GPL-3.0-or-later */

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import '../ruh/ruh_title_match.dart' show sameTitle;
import 'android_platform_bridge.dart';
import 'provider_rows.dart';

/// Decides what moves between Continue Watching and Finished or moved on.
/// Simple TV never sees what is watched, only the Watch Next rows the apps
/// publish, so it decides from those, and a card is in one row at a time:
///
/// - A movie its app still lists in its credits ([atCredits]: its last
///   [creditsLength], or [listedFinishLine] of it) is Finished at once; a
///   pause short of that is not an ending.
/// - A row its app stops listing stays in Continue Watching, held by Simple
///   TV, for [dropWait], since apps drop a finished episode before they add
///   the next and drop and re-add rows. Then it moves: a movie last seen at
///   [droppedFinishLine] or more is Finished at once (the app dropping it
///   says it ended), a show whose last episode was seen there is Caught up,
///   and anything else Stopped where it was.
/// - With Ruh linked ([schedule]), a show its app drops is asked about once.
///   If the viewer was at the end of an episode, or on the newest one out
///   (some apps save the place only now and then, and drop the row once it
///   is watched), and the season's next episode comes out within
///   [waitingHorizon], the card stays in Continue Watching for it, with its
///   day ([nextEpisodeFor]): until its app lists the title again, or
///   [outLimit] after the episode is out, when the show counts as moved on.
///   Seen to its end with nothing more of the season soon ([nothingSoon]),
///   it is Caught up at once instead of after [dropWait]. An episode its
///   app still lists in its credits is asked about the same way: Caught up
///   at once, or shown waiting for a next episode still to come while the
///   app lists it there. Shows Simple TV filed under Finished before an
///   account was linked are asked about once too. Without an account
///   nothing is asked.
/// - A short start ([isShortStart]) stays out of Continue Watching, and
///   counts as moved on [shortStartWait] after it was first seen, unless it
///   is watched further.
/// - Nothing moves when the same title is listed under another row, or
///   when an app's rows vanish together (a sign-out, a profile switch).
/// - A card in Finished goes back to Continue Watching as soon as its app
///   lists something new for it: another episode, the title again after the
///   app dropped it, or the title played on (its position moved by
///   [playedAgain], short of the end). That holds for the viewer's own moves
///   and Removes too.
///
/// While another app is in front, [observe] notes where the rows have got
/// to without deciding anything, so a title watched to its end is judged by
/// how far it got rather than by where it was when the launcher last
/// looked.
class SharedPreferencesDeviceHistoryTracker
    implements DeviceHistoryTracker, KeptCards {
  SharedPreferencesDeviceHistoryTracker(
    this.bridge,
    this.preferences,
    this.history, {
    DateTime Function()? clock,
    this.schedule,
  }) : _clock = clock ?? DateTime.now;

  static const listedFinishLine = 0.95;
  static const creditsLength = Duration(minutes: 10);
  static const creditsFloor = 0.85;
  static const droppedFinishLine = 0.9;
  static const dropWait = Duration(hours: 24);
  static const shortStartWait = Duration(days: 7);
  static const playedAgain = Duration(seconds: 30);
  static const waitingHorizon = Duration(days: 21);
  static const outLimit = Duration(days: 14);
  static const askAgainAfter = Duration(hours: 1);

  static const _observationsKey = 'simple_tv.device_watch_history.v1';
  static const _semanticsMigrationKey =
      'simple_tv.device_watch_history.movie_and_series_v2';
  static const _keptCardsMigrationKey =
      'simple_tv.device_watch_history.kept_cards_v3';
  // Shows Simple TV filed under Finished before an account was linked: set
  // once they have all been asked about; the time of the last try that
  // could not finish, so it waits [askAgainAfter] before the next.
  static const _waitingMigrationKey =
      'simple_tv.device_watch_history.next_episodes_v4';
  static const _waitingMigrationTriedKey =
      'simple_tv.device_watch_history.next_episodes_tried_at';
  // The rows the viewer took out of history, which an earlier version kept
  // so its tracker would not archive them again while their app listed
  // them. Each entry now says whether its app lists it.
  static const _retiredRemovedKey = 'simple_tv.local_history_removed.v1';
  static const _observationMaxAge = Duration(days: 180);
  static const _observationLimit = 300;
  // How long a bulk disappearance (a profile switch, a provider reset) is
  // given to undo itself before the rows it took are forgotten.
  static const _resetHoldMaxAge = Duration(days: 7);

  final AndroidPlatformBridge bridge;
  final SharedPreferences preferences;
  final LocalHistoryRepository history;
  final DateTime Function() _clock;

  /// The viewer's linked Ruh account, asked when a show's next episode
  /// comes out; null in a build without Ruh.
  final EpisodeSchedule? schedule;

  @override
  Future<void> reconcile() async {
    final legacyBroughtBack = await _migrate();
    final current = await _readRows();
    if (current == null) return;
    final listed = current.values.toList(growable: false);
    final now = _clock().toUtc();
    final previous = _loadObservations();
    await _waitForNextEpisodes(previous, listed, now);

    // Finished cards whose apps list something new for them go back, the
    // whole title at once. The rows that brought them back show in Continue
    // Watching even when they look like short starts: the title was played
    // again.
    final entries = <CompletedItem>[];
    final returnedIds = <String>{};
    var historyChanged = false;
    final judgedEntries = [
      for (final entry in await history.loadItems())
        () {
          final matches = [
            for (final item in listed)
              if (sameTitle(entry.identity, item.identity)) item,
          ];
          return (
            entry: entry,
            matches: matches,
            judged: _judge(entry, matches)
          );
        }(),
    ];
    final returning = [
      for (final one in judgedEntries)
        if (one.judged == null && one.matches.isNotEmpty) one.entry.identity,
    ];
    for (final (:entry, :matches, :judged) in judgedEntries) {
      if (judged == null ||
          returning.any((title) => sameTitle(title, entry.identity))) {
        historyChanged = true;
        returnedIds.addAll(matches.map((item) => item.id));
        continue;
      }
      if (!identical(judged, entry)) historyChanged = true;
      // One card per title: an older entry whose own row its app no longer
      // lists keeps nothing off Continue Watching, and goes.
      if (!current.containsKey(judged.id) &&
          entries.any((kept) => sameTitle(kept.identity, judged.identity))) {
        historyChanged = true;
        continue;
      }
      entries.add(judged);
    }
    if (historyChanged) await history.saveItems(entries);
    final archivedIds = {for (final entry in entries) entry.id};

    bool exempt(String id) {
      final old = previous[id];
      return legacyBroughtBack.contains(id) ||
          returnedIds.contains(id) ||
          (old != null && (old.broughtBack || old.restored || old.returned));
    }

    // A row Continue Watching shows, which carries its title on.
    bool carries(ContinueWatchingItem row) =>
        !archivedIds.contains(row.id) && (!isShortStart(row) || exempt(row.id));

    Future<void> archive(
      ContinueWatchingItem item,
      LocalDisposition disposition, {
      required bool listedNow,
    }) async {
      // One card per title: an entry already there for the same title whose
      // row its app no longer lists gives way (one it lists still keeps that
      // row off Continue Watching), and the new one stays off the row if the
      // title was removed.
      final sameTitled = [
        for (final entry in entries)
          if (sameTitle(entry.identity, item.identity)) entry,
      ];
      final removed = sameTitled
          .any((entry) => entry.disposition == LocalDisposition.hidden);
      final same = [
        for (final entry in sameTitled)
          if (!current.containsKey(entry.id)) entry,
      ];
      if (same.isNotEmpty) {
        entries.removeWhere(same.contains);
        archivedIds.removeAll(same.map((entry) => entry.id));
        await history.saveItems(entries);
      }
      await history.saveDisposition(
        item,
        removed ? LocalDisposition.hidden : disposition,
        byViewer: removed,
        recordedAt: now,
        listed: listedNow,
        seenEpisodes: [
          for (final other in listed)
            if (sameTitle(item.identity, other.identity)) other.episodeKey,
        ],
      );
      entries
        ..clear()
        ..addAll(await history.loadItems());
      archivedIds
        ..clear()
        ..addAll(entries.map((entry) => entry.id));
    }

    final next = <String, _ObservedWatchNext>{};
    for (final item in listed) {
      if (archivedIds.contains(item.id)) continue;
      final old = previous[item.id];
      final firstSeenAt = old?.firstSeenAt ?? now;
      // A card the viewer brought back is left where they put it while its
      // app lists it.
      final broughtBack = legacyBroughtBack.contains(item.id) ||
          (old != null && (old.broughtBack || old.restored));
      final returned =
          returnedIds.contains(item.id) || (old?.returned ?? false);
      var seen = _ObservedWatchNext.listed(
        item,
        old,
        now,
        broughtBack: broughtBack,
        returned: returned,
      );
      if (!broughtBack) {
        if (item.contentType == ProgramContentType.movie && atCredits(item)) {
          await archive(item, LocalDisposition.finished, listedNow: true);
          continue;
        }
        if (!returned &&
            isShortStart(item) &&
            now.difference(firstSeenAt) >= shortStartWait) {
          await archive(item, LocalDisposition.gaveUp, listedNow: true);
          continue;
        }
        // An episode its app still lists at its end (some apps leave a
        // finished one up for months) is asked about once: a season with
        // nothing more soon is Caught up now, and a next episode still to
        // come shows on the card until the app moves on. Not while the app
        // lists the title under another row too (the next season's first
        // episode, say): that row carries it.
        if (item.isEpisodic &&
            atCredits(item) &&
            _mayAsk(seen, now) &&
            !listed.any(
              (other) =>
                  other.id != item.id &&
                  carries(other) &&
                  sameTitle(item.identity, other.identity),
            )) {
          final lookup = await schedule!.season(item);
          if (lookup is SeasonFound && nothingSoon(item, lookup, now)) {
            await archive(item, LocalDisposition.caughtUp, listedNow: true);
            continue;
          }
          seen = switch (lookup) {
            SeasonFound() && final found => seen.asked(
                now,
                waitingFor: nextEpisodeFor(item, found, now, finished: true),
              ),
            SeasonNotKnown() => seen.asked(now),
            SeasonLookupFailed() => seen.askFailed(now),
          };
        }
      }
      next[item.id] = seen;
    }

    final counts = _ProviderCounts(previous.values, listed);
    for (final entry in previous.entries) {
      final old = entry.value;
      final item = old.item;
      if (current.containsKey(entry.key) || archivedIds.contains(entry.key)) {
        continue;
      }
      // Listed under another row Continue Watching shows: that row carries
      // the title on.
      if (listed.any(
        (other) => carries(other) && sameTitle(item.identity, other.identity),
      )) {
        continue;
      }
      if (old.restored) {
        next[entry.key] = old.seenAt(now);
        continue;
      }
      if (old.lastSeenAt.isBefore(now.subtract(_observationMaxAge))) continue;
      // Rows held through a bulk disappearance that have not come back
      // within the grace period are dropped without an archive entry: their
      // fate is unknown.
      if (old.heldSince case final heldSince?) {
        if (now.difference(heldSince) < _resetHoldMaxAge) {
          next[entry.key] = old;
        }
        continue;
      }
      // Only a row that has just gone can be part of a reset; one already
      // missing keeps its own count.
      if (old.firstMissingAt == null && counts.lookLikeAReset(item)) {
        next[entry.key] = old.held(now);
        continue;
      }

      final firstMissingAt = old.firstMissingAt ?? now;
      final waited = old.firstMissingAt != null &&
          !now.difference(firstMissingAt).isNegative &&
          now.difference(firstMissingAt) >= dropWait;
      final atEnd = (item.progress ?? 0) >= droppedFinishLine;
      if (isShortStart(item)) {
        if (now.difference(old.firstSeenAt) >= shortStartWait) {
          await archive(item, LocalDisposition.gaveUp, listedNow: false);
        } else {
          next[entry.key] = old.missingSince(firstMissingAt);
        }
      } else if (item.contentType == ProgramContentType.movie) {
        if (atEnd) {
          await archive(item, LocalDisposition.finished, listedNow: false);
        } else if (waited) {
          await archive(item, LocalDisposition.stopped, listedNow: false);
        } else {
          next[entry.key] = old.missingSince(firstMissingAt);
        }
      } else if (item.isEpisodic) {
        var kept = old.missingSince(firstMissingAt);
        if (kept.waitingFor == null && _mayAsk(kept, now)) {
          final lookup = await schedule!.season(item);
          // Seen to its end, with nothing more soon: no next episode is on
          // its way for the app to add, so there is no day to wait.
          if (atEnd && lookup is SeasonFound && nothingSoon(item, lookup, now)) {
            await archive(item, LocalDisposition.caughtUp, listedNow: false);
            continue;
          }
          kept = switch (lookup) {
            SeasonFound() && final found => kept.asked(
                now,
                waitingFor: nextEpisodeFor(item, found, now),
              ),
            SeasonNotKnown() => kept.asked(now),
            SeasonLookupFailed() => kept.askFailed(now),
          };
        }
        final waiting = kept.waitingFor;
        if (waiting != null) {
          if (_waitedOut(waiting, firstMissingAt, now)) {
            await archive(item, LocalDisposition.gaveUp, listedNow: false);
          } else {
            next[entry.key] = kept;
          }
        } else if (waited) {
          await archive(
            item,
            atEnd ? LocalDisposition.caughtUp : LocalDisposition.stopped,
            listedNow: false,
          );
        } else {
          next[entry.key] = kept;
        }
      }
      // Any other row (a clip, a channel, a row naming no kind) leaves with
      // its app's row.
    }

    await _saveObservations(next.values);
  }

  /// [entry] as it stays in Finished, or null when it leaves: it goes back
  /// to Continue Watching, or it was removed and its app no longer lists
  /// it, so there is nothing left to keep off.
  CompletedItem? _judge(
    CompletedItem entry,
    List<ContinueWatchingItem> matches,
  ) {
    if (matches.isEmpty) {
      if (entry.disposition == LocalDisposition.hidden) return null;
      return entry.listed == false ? entry : entry.copyWith(listed: false);
    }
    if (entry.listed == null) {
      // Stored before entries kept their row. Simple TV's own guesses are
      // made again from the row the app lists now; the viewer's moves take
      // that row as where they stood.
      if (!entry.byViewer) return null;
      final same = matches.firstWhere(
        (item) => item.id == entry.id,
        orElse: () => matches.first,
      );
      return entry.copyWith(
        listed: true,
        seenEpisodes: [for (final item in matches) item.episodeKey],
        position: same.position,
        duration: same.duration,
      );
    }
    if (_somethingNew(entry, matches)) return null;
    // A movie moved on or stopped that its app now lists at its end was
    // watched to the end.
    if (!entry.isEpisodic &&
        (entry.disposition == LocalDisposition.gaveUp ||
            entry.disposition == LocalDisposition.stopped) &&
        matches.any(_atListedEnd)) {
      return entry.copyWith(
        disposition: LocalDisposition.finished,
        listed: true,
      );
    }
    return entry.listed == true ? entry : entry.copyWith(listed: true);
  }

  bool _somethingNew(CompletedItem entry, List<ContinueWatchingItem> matches) {
    if (entry.isEpisodic) {
      final seen = {entry.episodeKey, ...entry.seenEpisodes};
      if (matches.any((item) => !seen.contains(item.episodeKey))) return true;
    }
    final same = entry.isEpisodic
        ? matches.where((item) => item.episodeKey == entry.episodeKey).toList()
        : matches;
    if (entry.listed == false) {
      // Listed again after its app dropped it. A finished movie that comes
      // back still at its end has not been watched again.
      return !(entry.disposition == LocalDisposition.finished &&
          same.isNotEmpty &&
          same.every(_atListedEnd));
    }
    for (final item in same) {
      if (_atListedEnd(item)) continue;
      final before = entry.position;
      final after = item.position;
      if (before == null || after == null) continue;
      if ((after - before).abs() >= playedAgain) return true;
    }
    return false;
  }

  static bool _atListedEnd(ContinueWatchingItem item) => atCredits(item);

  /// Whether [item] is in its credits: at [listedFinishLine] or more, or
  /// past [creditsFloor] with no more than [creditsLength] left (a long
  /// film's credits start well before its last five percent).
  static bool atCredits(ContinueWatchingItem item) {
    final progress = item.progress ?? 0;
    if (progress >= listedFinishLine) return true;
    final position = item.position;
    final duration = item.duration;
    return progress >= creditsFloor &&
        position != null &&
        duration != null &&
        duration - position <= creditsLength;
  }

  /// The episode a show its app dropped at [item] waits for, or null when
  /// it waits for none: the viewer was at the end of [item]'s episode, or
  /// on the newest one out, and the season has a next episode with a day no
  /// more than [waitingHorizon] away (already out counts: its app has not
  /// listed it). A season's last episode, or one without a day, waits for
  /// nothing. [finished] says the viewer was at the episode's end when the
  /// caller already knows (a row its app lists in its credits).
  static NextEpisode? nextEpisodeFor(
    ContinueWatchingItem item,
    SeasonFound found,
    DateTime now, {
    bool? finished,
  }) {
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    if (season == null || episode == null || found.season != season) {
      return null;
    }
    final next = _following(season, episode, found);
    if (next == null) return null;
    final atEnd = finished ?? (item.progress ?? 0) >= droppedFinishLine;
    // Nothing after [item] is out yet, in its season or the next.
    final newestOut = next.daysUntil(now) > 0 &&
        !found.airDates.entries.any(
          (other) =>
              other.key > episode &&
              other.value != null &&
              NextEpisode(
                    season: season,
                    episode: other.key,
                    airDate: other.value!,
                  ).daysUntil(now) <=
                  0,
        );
    if (!atEnd && !newestOut) return null;
    if (next.daysUntil(now) > waitingHorizon.inDays) return null;
    return next;
  }

  /// The episode after [episode] of [season], with its day: the season's
  /// next one, or after the season's last, the next season's first. Null
  /// when that episode has no day yet, or there is none.
  static NextEpisode? _following(int season, int episode, SeasonFound found) {
    if (found.airDates.containsKey(episode + 1)) {
      final airDate = found.airDates[episode + 1];
      return airDate == null
          ? null
          : NextEpisode(season: season, episode: episode + 1, airDate: airDate);
    }
    if (found.airDates.keys.any((other) => other > episode)) return null;
    final start = found.nextSeasonStart;
    return start == null
        ? null
        : NextEpisode(season: season + 1, episode: 1, airDate: start);
  }

  /// Whether Ruh's answer says nothing more of [item]'s show is coming soon:
  /// the next episode, or after a season's last, the next season's first,
  /// has a day more than [waitingHorizon] away, or the season is over with
  /// no next season known to start. A later season already out is more to
  /// watch, and an episode without a day yet is not known to be far off.
  static bool nothingSoon(
    ContinueWatchingItem item,
    SeasonFound found,
    DateTime now,
  ) {
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    if (season == null || episode == null || found.season != season) {
      return false;
    }
    if (_following(season, episode, found) case final next?) {
      return next.daysUntil(now) > waitingHorizon.inDays;
    }
    return !found.airDates.keys.any((other) => other >= episode + 1);
  }

  /// Whether a waiting card has waited [outLimit] since its episode came
  /// out, or since its app dropped it if the episode was already out then.
  static bool _waitedOut(
    NextEpisode waiting,
    DateTime droppedAt,
    DateTime now,
  ) {
    DateTime day(DateTime moment) {
      final local = NextEpisode.calendarDay(moment);
      return DateTime.utc(local.year, local.month, local.day);
    }

    final out = DateTime.utc(
      waiting.airDate.year,
      waiting.airDate.month,
      waiting.airDate.day,
    );
    final dropped = day(droppedAt);
    final from = out.isAfter(dropped) ? out : dropped;
    return !day(now).isBefore(from.add(outLimit));
  }

  /// Whether to ask about [kept]'s show now: an account is linked, the row
  /// numbers its episode, it has not been answered, and a failed ask was
  /// [askAgainAfter] ago or more.
  bool _mayAsk(_ObservedWatchNext kept, DateTime now) {
    final source = schedule;
    final failedAt = kept.askFailedAt;
    return source != null &&
        source.canAsk &&
        _numbered(kept.item) &&
        kept.askedAt == null &&
        (failedAt == null || now.difference(failedAt) >= askAgainAfter);
  }

  /// Whether [item] names a season and an episode from 1 up. Ruh refuses a
  /// season 0 (the specials some apps list) or an episode 0, and a refusal
  /// would be asked again every hour.
  static bool _numbered(ContinueWatchingItem item) {
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    return season != null && season >= 1 && episode != null && episode >= 1;
  }

  /// Shows Simple TV itself filed as Caught up or Stopped, which their apps
  /// no longer list: each is asked about once when an account is linked,
  /// and one waiting for an episode goes back to Continue Watching as a
  /// waiting card (the viewer's own moves stay where they put them).
  Future<void> _waitForNextEpisodes(
    Map<String, _ObservedWatchNext> observations,
    List<ContinueWatchingItem> listed,
    DateTime now,
  ) async {
    final source = schedule;
    if (source == null ||
        !source.canAsk ||
        preferences.getBool(_waitingMigrationKey) == true) {
      return;
    }
    final triedAt =
        parsedDateTime(preferences.getString(_waitingMigrationTriedKey));
    if (triedAt != null && now.difference(triedAt) < askAgainAfter) return;
    var failed = false;
    for (final entry in await history.loadItems()) {
      final card = entry.asContinueItem();
      if (entry.byViewer ||
          entry.listed != false ||
          (entry.disposition != LocalDisposition.caughtUp &&
              entry.disposition != LocalDisposition.stopped) ||
          !card.isEpisodic ||
          !_numbered(card) ||
          listed.any((row) => sameTitle(row.identity, card.identity))) {
        continue;
      }
      final lookup = await source.season(card);
      if (lookup is SeasonLookupFailed) {
        failed = true;
        continue;
      }
      if (lookup is! SeasonFound) continue;
      final waiting = nextEpisodeFor(card, lookup, now);
      if (waiting == null) continue;
      // Saved before its Finished entry goes, and before the next show is
      // asked about: a pass cut short at any point leaves each show in one
      // row or the other, and one still in Finished is asked about again.
      observations[entry.id] = _ObservedWatchNext(
        item: card,
        firstSeenAt: entry.recordedAt ?? now,
        lastSeenAt: now,
        firstMissingAt: now,
      ).asked(now, waitingFor: waiting);
      await _saveObservations(observations.values);
      await history.remove(entry.id);
    }
    if (failed) {
      await preferences.setString(
        _waitingMigrationTriedKey,
        now.toIso8601String(),
      );
    } else {
      await preferences.setBool(_waitingMigrationKey, true);
      await preferences.remove(_waitingMigrationTriedKey);
    }
  }

  @override
  Future<void> observe() async {
    final legacyBroughtBack = await _migrate();
    final current = await _readRows();
    if (current == null) return;
    final now = _clock().toUtc();
    final archivedIds = {
      for (final entry in await history.loadItems()) entry.id,
    };
    final observations = _loadObservations();
    for (final item in current.values) {
      if (archivedIds.contains(item.id)) continue;
      final old = observations[item.id];
      observations[item.id] = _ObservedWatchNext.listed(
        item,
        old,
        now,
        broughtBack: legacyBroughtBack.contains(item.id) ||
            (old != null && (old.broughtBack || old.restored)),
        returned: old?.returned ?? false,
      );
    }
    await _saveObservations(observations.values);
  }

  @override
  Future<void> bringBack(
    ContinueWatchingItem item, {
    required bool listed,
  }) async {
    final now = _clock().toUtc();
    final observations = _loadObservations();
    observations[item.id] = _ObservedWatchNext(
      item: item,
      firstSeenAt: observations[item.id]?.firstSeenAt ?? now,
      lastSeenAt: now,
      broughtBack: listed,
      restored: !listed,
    );
    await _saveObservations(observations.values);
  }

  @override
  Future<KeptCardsView> keptCards(List<ContinueWatchingItem> listed) async {
    final observations = _loadObservations();
    if (observations.isEmpty) return KeptCardsView.empty;
    final archivedIds = {
      for (final entry in await history.loadItems()) entry.id,
    };
    bool exempt(String id) => switch (observations[id]) {
          final old? => old.broughtBack || old.restored || old.returned,
          null => false,
        };
    // A listed row Continue Watching shows, which carries its title on.
    bool carries(ContinueWatchingItem row) =>
        !archivedIds.contains(row.id) && (!isShortStart(row) || exempt(row.id));
    final counts = _ProviderCounts(observations.values, listed);
    final items = <ContinueWatchingItem>[];
    final showAnyway = <String>{};
    final waitingListed = <String, NextEpisode>{};
    final listedById = {for (final item in listed) item.id: item};
    for (final observation in observations.values) {
      final item = observation.item;
      if (listedById[item.id] case final row?) {
        if (exempt(item.id)) showAnyway.add(item.id);
        // Waits only while the row is still at the end it was asked about,
        // and only for an episode that was still to come then: one already
        // out is the app's to list, and the row itself opens the show.
        if (observation.waitingFor case final waiting?
            when atCredits(row) &&
                !waiting.isOut(observation.askedAt ?? _clock().toUtc())) {
          waitingListed[item.id] = waiting;
        }
        continue;
      }
      if (listed.any(
        (other) => carries(other) && sameTitle(item.identity, other.identity),
      )) {
        continue;
      }
      if (observation.waitingFor case final waiting?) {
        items.add(item.asWaiting(waiting));
        continue;
      }
      final shown = switch (observation) {
        _ when observation.restored => true,
        _ when observation.heldSince != null => false,
        _
            when observation.firstMissingAt == null &&
                counts.lookLikeAReset(item) =>
          false,
        _ when isShortStart(item) => false,
        _ when item.contentType == ProgramContentType.movie =>
          (item.progress ?? 0) < droppedFinishLine,
        _ => item.isEpisodic,
      };
      if (shown) items.add(item.asKept());
    }
    return KeptCardsView(
      items: items,
      showAnyway: showAnyway,
      waiting: waitingListed,
    );
  }

  /// Brings stored data up to date; answers the rows an earlier version
  /// had been told the viewer took out of history, once, so the pass that
  /// follows marks them brought back.
  Future<Set<String>> _migrate() async {
    if (preferences.getBool(_semanticsMigrationKey) != true) {
      await history.clearLegacyAutomaticItems();
      await preferences.remove(_observationsKey);
      await preferences.setBool(_semanticsMigrationKey, true);
    }
    if (preferences.getBool(_keptCardsMigrationKey) == true) return const {};
    // An earlier version judged each row of a bulk drop on its own, so an
    // app trimming its list put a dozen titles in Finished at once. Its
    // entries made in the same minute, three or more from one app, are
    // taken out: these rules hold such a drop instead.
    final stored = await history.loadItems();
    final batches = <String, int>{};
    String batch(CompletedItem entry) =>
        '${entry.providerPackageName}|${entry.recordedAt?.toIso8601String().substring(0, 16)}';
    for (final entry in stored) {
      if (entry.byViewer || entry.recordedAt == null) continue;
      batches[batch(entry)] = (batches[batch(entry)] ?? 0) + 1;
    }
    final kept = [
      for (final entry in stored)
        if (entry.byViewer ||
            entry.recordedAt == null ||
            batches[batch(entry)]! < 3)
          entry,
    ];
    if (kept.length != stored.length) await history.saveItems(kept);
    final removed = {
      ...?preferences.getStringList(_retiredRemovedKey),
    };
    await preferences.remove(_retiredRemovedKey);
    await preferences.setBool(_keptCardsMigrationKey, true);
    return removed;
  }

  /// The rows the apps list now, by id; null when the TV would not say.
  Future<Map<String, ContinueWatchingItem>?> _readRows() async {
    final List<Map<String, Object?>> rows;
    try {
      rows = await bridge.getDeviceWatchNextPrograms();
    } on PlatformException {
      return null;
    }
    final current = <String, ContinueWatchingItem>{};
    for (final row in rows) {
      final item = watchNextItemFromRow(row);
      if (item == null ||
          item.kind == WatchNextKind.watchlist ||
          item.kind == WatchNextKind.unknown) {
        continue;
      }
      current[item.id] = item;
    }
    return current;
  }

  Map<String, _ObservedWatchNext> _loadObservations() => {
        for (final source
            in preferences.getStringList(_observationsKey) ?? const <String>[])
          if (_decodeObservation(source) case final observation?)
            observation.item.id: observation,
      };

  Future<void> _saveObservations(Iterable<_ObservedWatchNext> observations) {
    final bounded = observations.toList(growable: false)
      ..sort((left, right) => right.lastSeenAt.compareTo(left.lastSeenAt));
    return preferences.setStringList(
      _observationsKey,
      bounded
          .take(_observationLimit)
          .map(_encodeObservation)
          .toList(growable: false),
    );
  }
}

/// How many rows each app had when the launcher last looked, and has now;
/// a sharp fall is a sign-out or a profile switch, not a viewer finishing
/// several titles at once.
class _ProviderCounts {
  _ProviderCounts(
    Iterable<_ObservedWatchNext> previous,
    Iterable<ContinueWatchingItem> current,
  ) {
    final currentIds = {for (final item in current) item.id};
    for (final observation in previous) {
      // Only the rows the app listed when the launcher last looked: not a
      // row already missing or held (which would make a later single
      // disappearance look like another reset), and not a card the viewer
      // brought back, which is Simple TV's.
      if (observation.restored ||
          observation.firstMissingAt != null ||
          observation.heldSince != null) {
        continue;
      }
      final packageName = observation.item.providerPackageName ?? '';
      _before[packageName] = (_before[packageName] ?? 0) + 1;
      if (!currentIds.contains(observation.item.id)) {
        _dropped[packageName] = (_dropped[packageName] ?? 0) + 1;
      }
    }
    for (final item in current) {
      final packageName = item.providerPackageName ?? '';
      _after[packageName] = (_after[packageName] ?? 0) + 1;
    }
  }

  final Map<String, int> _before = {};
  final Map<String, int> _after = {};
  final Map<String, int> _dropped = {};

  /// Whether [item]'s app dropped three or more rows at once (a viewer does
  /// not finish three titles between two looks; an app trimming its list
  /// does), lost every one of two or more, or more than half of three or
  /// more.
  bool lookLikeAReset(ContinueWatchingItem item) {
    final packageName = item.providerPackageName ?? '';
    final before = _before[packageName] ?? 0;
    final after = _after[packageName] ?? 0;
    return (_dropped[packageName] ?? 0) >= 3 ||
        (before >= 2 && after == 0) ||
        (before >= 3 && after * 2 < before);
  }
}

class _ObservedWatchNext {
  const _ObservedWatchNext({
    required this.item,
    required this.firstSeenAt,
    required this.lastSeenAt,
    this.firstMissingAt,
    this.heldSince,
    this.broughtBack = false,
    this.restored = false,
    this.returned = false,
    this.waitingFor,
    this.askedAt,
    this.askFailedAt,
  });

  /// [item] as its app lists it at [now]. Ruh's answer about the episode
  /// stays while the row is on the same one and still at its end, so it is
  /// not asked again; a row played again from earlier, or moved to another
  /// episode, is asked about afresh when it next ends or is dropped.
  factory _ObservedWatchNext.listed(
    ContinueWatchingItem item,
    _ObservedWatchNext? old,
    DateTime now, {
    required bool broughtBack,
    required bool returned,
  }) {
    final same = old != null &&
        old.item.episodeKey == item.episodeKey &&
        SharedPreferencesDeviceHistoryTracker.atCredits(item);
    return _ObservedWatchNext(
      item: item,
      firstSeenAt: old?.firstSeenAt ?? now,
      lastSeenAt: now,
      broughtBack: broughtBack,
      returned: returned,
      waitingFor: same ? old.waitingFor : null,
      askedAt: same ? old.askedAt : null,
      askFailedAt: same ? old.askFailedAt : null,
    );
  }

  final ContinueWatchingItem item;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;
  final DateTime? firstMissingAt;

  /// When the row started being held through a bulk disappearance; null
  /// while it is seen or missing on its own.
  final DateTime? heldSince;

  /// The viewer brought the card back from Finished while its app listed
  /// it: it is not moved again while the app keeps listing it.
  final bool broughtBack;

  /// The viewer brought the card back from Finished after its app had
  /// dropped it: Simple TV holds it in Continue Watching until the app
  /// lists the title again or the viewer moves it.
  final bool restored;

  /// The title came back from Finished while its app lists it: the row is
  /// shown even if it looks like a short start.
  final bool returned;

  /// The next episode this dropped show's card is held for; see
  /// [SharedPreferencesDeviceHistoryTracker.nextEpisodeFor].
  final NextEpisode? waitingFor;

  /// When the viewer's Ruh account answered for this dropped show (whether
  /// or not it waits for anything): it is not asked again.
  final DateTime? askedAt;

  /// When asking last failed: it is asked again
  /// [SharedPreferencesDeviceHistoryTracker.askAgainAfter] later.
  final DateTime? askFailedAt;

  /// Answered at [at], waiting for [waitingFor] or for nothing.
  _ObservedWatchNext asked(DateTime at, {NextEpisode? waitingFor}) =>
      _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        firstMissingAt: firstMissingAt,
        heldSince: heldSince,
        broughtBack: broughtBack,
        restored: restored,
        returned: returned,
        waitingFor: waitingFor,
        askedAt: at,
      );

  _ObservedWatchNext askFailed(DateTime at) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        firstMissingAt: firstMissingAt,
        heldSince: heldSince,
        broughtBack: broughtBack,
        restored: restored,
        returned: returned,
        askFailedAt: at,
      );

  /// A held card, kept fresh so the bound on observations keeps it.
  _ObservedWatchNext seenAt(DateTime value) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: value,
        restored: restored,
      );

  _ObservedWatchNext missingSince(DateTime value) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        firstMissingAt: value,
        waitingFor: waitingFor,
        askedAt: askedAt,
        askFailedAt: askFailedAt,
      );

  _ObservedWatchNext held(DateTime heldSince) => _ObservedWatchNext(
        item: item,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt,
        heldSince: heldSince,
      );
}

String _encodeObservation(_ObservedWatchNext observation) => jsonEncode({
      'id': observation.item.id,
      'providerName': observation.item.providerName,
      'providerPackageName': observation.item.providerPackageName,
      'title': observation.item.title,
      'episodeTitle': observation.item.episodeTitle,
      'intent': observation.item.playbackIntent.toString(),
      'poster': observation.item.artwork.primaryUri?.toString(),
      'thumbnail': observation.item.artwork.thumbnailUri?.toString(),
      'ratio': observation.item.artwork.intrinsicAspectRatio,
      'positionMillis': observation.item.position?.inMilliseconds,
      'durationMillis': observation.item.duration?.inMilliseconds,
      'kind': observation.item.kind.name,
      'lastEngagementTime':
          observation.item.lastEngagementTime?.toUtc().toIso8601String(),
      'description': observation.item.description,
      'contentId': observation.item.contentId,
      'contentType': observation.item.contentType.name,
      'seasonNumber': observation.item.seasonNumber,
      'episodeNumber': observation.item.episodeNumber,
      'firstSeenAt': observation.firstSeenAt.toUtc().toIso8601String(),
      'lastSeenAt': observation.lastSeenAt.toUtc().toIso8601String(),
      'firstMissingAt': observation.firstMissingAt?.toUtc().toIso8601String(),
      'heldSince': observation.heldSince?.toUtc().toIso8601String(),
      if (observation.broughtBack) 'broughtBack': true,
      if (observation.restored) 'restored': true,
      if (observation.returned) 'returned': true,
      if (observation.waitingFor case final next?)
        'waitingFor': {
          'season': next.season,
          'episode': next.episode,
          'airDate': _day(next.airDate),
        },
      if (observation.askedAt case final at?)
        'askedAt': at.toUtc().toIso8601String(),
      if (observation.askFailedAt case final at?)
        'askFailedAt': at.toUtc().toIso8601String(),
    });

String _day(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

NextEpisode? _decodeNextEpisode(Object? value) {
  if (value is! Map) return null;
  final season = AndroidPlatformBridge.integer(value['season']);
  final episode = AndroidPlatformBridge.integer(value['episode']);
  final day = value['airDate'];
  final parsed = day is String ? DateTime.tryParse(day) : null;
  if (season == null || episode == null || parsed == null) return null;
  return NextEpisode(
    season: season,
    episode: episode,
    airDate: DateTime(parsed.year, parsed.month, parsed.day),
  );
}

_ObservedWatchNext? _decodeObservation(String source) {
  try {
    final value = jsonDecode(source) as Map<String, Object?>;
    final id = value['id'] as String?;
    final title = value['title'] as String?;
    final intent = rowUri(value['intent']);
    final firstSeenAt = parsedDateTime(value['firstSeenAt']);
    final lastSeenAt = parsedDateTime(value['lastSeenAt']);
    if (id == null ||
        title == null ||
        intent == null ||
        firstSeenAt == null ||
        lastSeenAt == null) {
      return null;
    }
    final contentType = ProgramContentType.values.firstWhere(
      (candidate) => candidate.name == value['contentType'],
      orElse: () => ProgramContentType.unknown,
    );
    final seasonNumber = AndroidPlatformBridge.integer(value['seasonNumber']);
    final episodeNumber = AndroidPlatformBridge.integer(value['episodeNumber']);
    final named = splitEpisodeTitle(
      title,
      value['episodeTitle'] as String?,
      episode: contentType != ProgramContentType.movie &&
          (contentType == ProgramContentType.tvEpisode ||
              seasonNumber != null ||
              episodeNumber != null),
    );
    return _ObservedWatchNext(
      item: ContinueWatchingItem(
        id: id,
        providerName: textOr(value['providerName'], 'Unknown provider'),
        providerPackageName: value['providerPackageName'] as String?,
        title: named.title,
        episodeTitle: named.episodeTitle,
        playbackIntent: intent,
        artwork: ArtworkReference(
          primaryUri: rowUri(value['poster']),
          thumbnailUri: rowUri(value['thumbnail']),
          intrinsicAspectRatio: (value['ratio'] as num?)?.toDouble(),
        ),
        position: rowDurationAllowZero(value['positionMillis']),
        duration: rowDuration(value['durationMillis']),
        kind: WatchNextKind.values.firstWhere(
          (candidate) => candidate.name == value['kind'],
          orElse: () => WatchNextKind.unknown,
        ),
        lastEngagementTime: parsedDateTime(value['lastEngagementTime']),
        description: value['description'] as String?,
        contentId: value['contentId'] as String?,
        contentType: contentType,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      ),
      firstSeenAt: firstSeenAt,
      lastSeenAt: lastSeenAt,
      firstMissingAt: parsedDateTime(value['firstMissingAt']),
      heldSince: parsedDateTime(value['heldSince']),
      broughtBack: value['broughtBack'] == true,
      restored: value['restored'] == true,
      returned: value['returned'] == true,
      waitingFor: _decodeNextEpisode(value['waitingFor']),
      askedAt: parsedDateTime(value['askedAt']),
      askFailedAt: parsedDateTime(value['askFailedAt']),
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}
