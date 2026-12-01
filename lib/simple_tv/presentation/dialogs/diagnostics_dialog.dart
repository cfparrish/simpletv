/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../ruh/ruh_format.dart';
import '../../ruh/ruh_shelves_repository.dart';
import '../tv_design.dart';

/// The read-only diagnostics view: device, provider access, the Ruh
/// connection, per-service coverage and the Leanback app candidates.
class DiagnosticsDialog extends StatelessWidget {
  const DiagnosticsDialog({
    super.key,
    required this.snapshot,
    this.ruh,
    this.ruhLoadError,
  });

  final Future<DiagnosticsSnapshot> snapshot;

  /// Null when this build has no Ruh configuration.
  final RuhDiagnostics? ruh;

  /// A failure inside the launcher's own Ruh cache or refresh step.
  final String? ruhLoadError;

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: const Color(0xFF11161E),
        title: const Text('Read-only TV diagnostics'),
        content: SizedBox(
          width: 980,
          height: 600,
          child: FutureBuilder<DiagnosticsSnapshot>(
            future: snapshot,
            builder: (context, result) {
              if (result.hasError) {
                return const Center(
                  child: Text(
                    'Diagnostics could not read this device.',
                    style: TextStyle(color: TvColors.muted),
                  ),
                );
              }
              final data = result.data;
              if (data == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView(
                children: [
                  Text(
                    '${data.manufacturer} ${data.model}  •  Android API ${data.sdk}',
                    style: const TextStyle(
                      color: TvColors.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    data.applicationId,
                    style: const TextStyle(color: TvColors.faint),
                  ),
                  const SizedBox(height: 24),
                  _DiagnosticLine(
                    label: 'Watch Next',
                    value: _providerDescription(data.watchNext),
                  ),
                  _DiagnosticLine(
                    label: 'Preview channels',
                    value: _providerDescription(data.previewChannels),
                  ),
                  _DiagnosticLine(
                    label: 'READ_TV_LISTINGS',
                    value: data.readTvListingsPermission
                        ? 'granted'
                        : 'not granted',
                  ),
                  if (data.newArrivalsError case final error?)
                    _DiagnosticLine(
                      label: 'New channels',
                      value: 'last load failed: $error',
                    ),
                  if (ruh case final ruh?) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Ruh account',
                      style: TextStyle(
                        color: TvColors.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _DiagnosticLine(
                      label: 'Connection',
                      value: ruh.linked
                          ? 'connected as ${ruh.tvName ?? 'TV'}'
                          : 'not connected',
                    ),
                    _DiagnosticLine(
                      label: 'Last fetch',
                      value: ruh.lastFetchAt == null
                          ? 'never'
                          : formatDateTime(ruh.lastFetchAt!),
                    ),
                    _DiagnosticLine(
                      label: 'Shelves',
                      value:
                          '${ruh.shelfCount} shelf(s), ${ruh.itemCount} item(s)',
                    ),
                    _DiagnosticLine(
                      label: 'Last error',
                      value: ruh.lastError ?? 'none',
                    ),
                    if (ruhLoadError case final error?)
                      _DiagnosticLine(label: 'Launcher', value: error),
                    if (ruh.retryNotBefore case final until?)
                      _DiagnosticLine(
                        label: 'Next request',
                        value: 'not before ${formatDateTime(until)}',
                      ),
                  ],
                  const SizedBox(height: 24),
                  const Text(
                    'Content published by your services',
                    style: TextStyle(
                      color: TvColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (data.contentCoverage.isEmpty)
                    const Text(
                      'No provider coverage details were available.',
                      style: TextStyle(color: TvColors.muted),
                    )
                  else
                    for (final coverage in data.contentCoverage)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 180,
                              child: Text(
                                coverage.label,
                                style: TextStyle(
                                  color: coverage.installed
                                      ? TvColors.ink
                                      : TvColors.faint,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                coverage.installed
                                    ? 'Watch Next ${coverage.watchNextCount} '
                                        '(saved ${coverage.watchlistCount})  •  '
                                        '${coverage.previewChannelCount} recommendation '
                                        'channel(s), ${coverage.previewProgramCount} item(s), '
                                        '${coverage.previewVideoCount} preview video(s)\n'
                                        'Artwork: ${_artworkCoverage(coverage)}'
                                    : 'not installed or not exposed as a TV app',
                                style: const TextStyle(
                                  color: TvColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 24),
                  const Text(
                    'Leanback app candidates',
                    style: TextStyle(
                      color: TvColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (data.launchableApps.isEmpty)
                    const Text(
                      'No Leanback launch activities were visible.',
                      style: TextStyle(color: TvColors.muted),
                    )
                  else
                    for (final app in data.launchableApps)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                app.label,
                                style: const TextStyle(color: TvColors.ink),
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: Text(
                                app.packageName,
                                style: const TextStyle(color: TvColors.muted),
                              ),
                            ),
                            SizedBox(
                              width: 160,
                              child: Text(
                                app.hasBanner
                                    ? 'banner'
                                    : app.hasIcon
                                        ? 'icon only'
                                        : 'no artwork',
                                textAlign: TextAlign.end,
                                style: const TextStyle(color: TvColors.faint),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );

  static String _providerDescription(DiagnosticProviderStatus status) {
    if (status.readable) return '${status.count} visible row(s)';
    return 'unavailable${status.error == null ? '' : ' • ${status.error}'}';
  }

  static String _artworkCoverage(DiagnosticContentCoverage coverage) {
    final schemes = coverage.artworkSchemes.entries
        .map((entry) => '${entry.key} ${entry.value}')
        .join(', ');
    final available = schemes.isEmpty ? 'no URI schemes' : schemes;
    return '$available; ${coverage.missingArtworkCount} missing';
  }
}

class _DiagnosticLine extends StatelessWidget {
  const _DiagnosticLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 220,
              child: Text(
                label,
                style: const TextStyle(color: TvColors.muted),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(color: TvColors.ink),
              ),
            ),
          ],
        ),
      );
}
