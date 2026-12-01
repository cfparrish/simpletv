/* Simple TV - GPL-3.0-or-later */

// Text the panel and Settings show for catalog values.

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `2 h 19 min`, `2 h`, `45 min`.
String formatRuntime(Duration runtime) {
  final hours = runtime.inHours;
  final minutes = runtime.inMinutes.remainder(60);
  if (hours == 0) return '$minutes min';
  if (minutes == 0) return '$hours h';
  return '$hours h $minutes min';
}

/// `1 season`, `3 seasons`.
String formatSeasons(int count) => count == 1 ? '1 season' : '$count seasons';

/// `3 Oct 2026`. The server stamps its checks in UTC and the day is all the
/// line says, so it is shown as stamped rather than shifted to local time.
String formatShortDate(DateTime date) {
  final utc = date.toUtc();
  return '${utc.day} ${_shortMonths[utc.month - 1]} ${utc.year}';
}

/// `3 Oct 2026, 7:42 PM` in local time, for "last updated" lines.
String formatDateTime(DateTime time) {
  final local = time.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '${local.day} ${_shortMonths[local.month - 1]} ${local.year}, '
      '$hour:$minute $period';
}

/// The JustWatch credit, with the check date when the feed carries one.
String justWatchLine(DateTime? checkedAt) => checkedAt == null
    ? 'Streaming availability from JustWatch'
    : 'Streaming availability from JustWatch · checked '
        '${formatShortDate(checkedAt)}';
