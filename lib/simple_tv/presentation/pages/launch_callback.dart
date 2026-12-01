/* Simple TV - GPL-3.0-or-later */

/// Opens something over the launcher: [action] starts it and answers whether
/// anything on this television handled it; [title] names it when nothing did.
typedef LaunchCallback = void Function(
  String title,
  Future<bool> Function() action,
);
