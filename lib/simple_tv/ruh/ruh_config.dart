/* Simple TV - GPL-3.0-or-later */

/// Build-time configuration for the Ruh catalog feed.
///
/// Both values arrive through `--dart-define` and are never written into the
/// source tree:
///
/// ```
/// flutter build apk --dart-define=RUH_SUPABASE_URL=https://<project>.supabase.co \
///                   --dart-define=RUH_SUPABASE_ANON_KEY=<publishable key>
/// ```
///
/// When either define is missing the whole Ruh feature is absent: no row in
/// Settings, no shelves on New and no network traffic. The open-source build
/// therefore runs without any backend.
class RuhConfig {
  const RuhConfig({required this.supabaseUrl, required this.anonKey});

  /// The configuration compiled into this build.
  static const fromEnvironment = RuhConfig(
    supabaseUrl: String.fromEnvironment('RUH_SUPABASE_URL'),
    anonKey: String.fromEnvironment('RUH_SUPABASE_ANON_KEY'),
  );

  /// Origin of the Supabase project, for example `https://x.supabase.co`.
  final String supabaseUrl;

  /// The publishable (anon) key. It identifies the project, not a person, and
  /// travels only in request headers.
  final String anonKey;

  /// The parsed origin, or null when the URL is absent or not https.
  Uri? get origin {
    if (supabaseUrl.isEmpty) return null;
    final parsed = Uri.tryParse(supabaseUrl);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      return null;
    }
    return parsed;
  }

  bool get isConfigured => origin != null && anonKey.trim().isNotEmpty;
}
