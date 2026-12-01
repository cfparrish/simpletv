package io.github.cfparrish.simpletv;

import android.content.Context;
import android.content.pm.PackageManager;
import android.media.tv.TvContract;
import android.net.Uri;
import android.os.Build;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The read-only diagnostics snapshot: device, permission, whether each
 * provider table can be read and how many rows it holds, per-package
 * coverage, and the Leanback app candidates.
 */
final class Diagnostics {
    private final Context context;
    private final TvProviderReader providers;
    private final LaunchableApps launchableApps;

    Diagnostics(Context context, TvProviderReader providers, LaunchableApps launchableApps) {
        this.context = context;
        this.providers = providers;
        this.launchableApps = launchableApps;
    }

    Map<String, Object> getDiagnostics() {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("manufacturer", Build.MANUFACTURER);
        result.put("model", Build.MODEL);
        result.put("sdk", Build.VERSION.SDK_INT);
        result.put("packageName", context.getPackageName());
        result.put("readTvListingsPermission",
                permission("android.permission.READ_TV_LISTINGS"));

        List<Map<String, Object>> apps = launchableApps.getLaunchableApps();
        List<Map<String, Object>> appSummary = new ArrayList<>();
        for (Map<String, Object> app : apps) {
            Map<String, Object> summary = new HashMap<>();
            summary.put("label", app.get("label"));
            summary.put("packageName", app.get("packageName"));
            summary.put("hasBanner", Boolean.TRUE.equals(app.get("hasBanner")));
            summary.put("hasIcon", Boolean.TRUE.equals(app.get("hasIcon")));
            appSummary.add(summary);
        }
        result.put("launchableApps", appSummary);

        addProviderDiagnostics(result, "watchNext", () ->
                providers.getWatchNextPrograms(Collections.emptySet(), true));
        addProviderDiagnostics(result, "previewChannels", () ->
                providers.getPreviewChannels(Collections.emptySet(), true, Collections.emptySet()));
        result.put("contentCoverage", contentCoverage(apps));
        return result;
    }

    private List<Map<String, Object>> contentCoverage(List<Map<String, Object>> apps) {
        Map<String, Map<String, Object>> byPackage = new LinkedHashMap<>();
        for (Map<String, Object> app : apps) {
            Object packageValue = app.get("packageName");
            if (!(packageValue instanceof String packageName)) continue;
            Map<String, Object> row = coverageRow(packageName);
            row.put("installed", true);
            byPackage.put(packageName, row);
        }
        try {
            for (Map<String, Object> program :
                    providers.getWatchNextPrograms(Collections.emptySet(), true)) {
                Object packageValue = program.get("packageName");
                if (!(packageValue instanceof String packageName)) continue;
                Map<String, Object> row = byPackage.computeIfAbsent(
                        packageName,
                        this::coverageRow
                );
                increment(row, "watchNextCount", 1);
                if (TvProviderReader.mapLong(program, "watchNextType") ==
                        TvContract.WatchNextPrograms.WATCH_NEXT_TYPE_WATCHLIST) {
                    increment(row, "watchlistCount", 1);
                }
                recordArtworkCoverage(row, program);
            }
        } catch (Exception ignored) {
            // The top-level provider diagnostic reports why this query failed.
        }
        try {
            for (Map<String, Object> channel :
                    providers.getPreviewChannels(
                            Collections.emptySet(),
                            true,
                            Collections.emptySet()
                    )) {
                Object packageValue = channel.get("packageName");
                if (!(packageValue instanceof String packageName)) continue;
                Map<String, Object> row = byPackage.computeIfAbsent(
                        packageName,
                        this::coverageRow
                );
                increment(row, "previewChannelCount", 1);
                Object programs = channel.get("programs");
                increment(
                        row,
                        "previewProgramCount",
                        programs instanceof List<?> list ? list.size() : 0
                );
                if (programs instanceof List<?> list) {
                    for (Object item : list) {
                        if (item instanceof Map<?, ?> program) {
                            Object previewVideo = program.get("previewVideoUri");
                            if (previewVideo instanceof String uri && !uri.isBlank()) {
                                increment(row, "previewVideoCount", 1);
                            }
                            recordArtworkCoverage(row, program);
                        }
                    }
                }
            }
        } catch (Exception ignored) {
            // The top-level provider diagnostic reports why this query failed.
        }
        return new ArrayList<>(byPackage.values());
    }

    private Map<String, Object> coverageRow(String packageName) {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("packageName", packageName);
        row.put("installed", false);
        row.put("watchNextCount", 0);
        row.put("watchlistCount", 0);
        row.put("previewChannelCount", 0);
        row.put("previewProgramCount", 0);
        row.put("previewVideoCount", 0);
        row.put("missingArtworkCount", 0);
        row.put("artworkSchemes", new LinkedHashMap<String, Integer>());
        return row;
    }

    private void recordArtworkCoverage(Map<String, Object> coverage, Map<?, ?> program) {
        Object value = program.get("posterUri");
        if (!(value instanceof String rawUri) || rawUri.isBlank()) {
            value = program.get("thumbnailUri");
        }
        if (!(value instanceof String rawUri) || rawUri.isBlank()) {
            increment(coverage, "missingArtworkCount", 1);
            return;
        }
        String scheme = Uri.parse(rawUri).getScheme();
        if (scheme == null || scheme.isBlank()) scheme = "path";
        Object schemesValue = coverage.get("artworkSchemes");
        if (!(schemesValue instanceof Map<?, ?> rawSchemes)) return;
        @SuppressWarnings("unchecked")
        Map<String, Integer> schemes = (Map<String, Integer>) rawSchemes;
        schemes.put(scheme, schemes.getOrDefault(scheme, 0) + 1);
    }

    private void increment(Map<String, Object> row, String key, int amount) {
        Object value = row.get(key);
        int current = value instanceof Number number ? number.intValue() : 0;
        row.put(key, current + amount);
    }

    private void addProviderDiagnostics(Map<String, Object> target, String key, Work query) {
        Map<String, Object> status = new LinkedHashMap<>();
        try {
            Object value = query.run();
            int count = value instanceof List<?> list ? list.size() : 0;
            status.put("readable", true);
            status.put("count", count);
        } catch (Exception error) {
            status.put("readable", false);
            status.put("count", 0);
            status.put("error", error.getClass().getSimpleName());
        }
        target.put(key, status);
    }

    private boolean permission(String name) {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M
                || context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED;
    }
}
