package io.github.cfparrish.simpletv;

import android.content.Context;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.media.tv.TvContract;
import android.net.Uri;
import android.os.Build;
import android.provider.BaseColumns;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Read-only access to the Watch Next and preview-channel rows the installed
 * services publish to Android TV. Rows come back as plain maps for the
 * method channel; nothing here writes to a provider.
 */
final class TvProviderReader {
    private final Context context;

    TvProviderReader(Context context) {
        this.context = context;
    }

    List<Map<String, Object>> getWatchNextPrograms(Set<String> allowed, boolean includeAll) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return Collections.emptyList();
        if (!includeAll && allowed.isEmpty()) return Collections.emptyList();

        List<Map<String, Object>> rows = new ArrayList<>();
        try (Cursor cursor = context.getContentResolver().query(
                TvContract.WatchNextPrograms.CONTENT_URI,
                null,
                null,
                null,
                null
        )) {
            if (cursor == null) return rows;
            while (cursor.moveToNext()) {
                String packageName = text(cursor, TvContract.WatchNextPrograms.COLUMN_PACKAGE_NAME);
                if (!includeAll && !allowed.contains(packageName)) continue;
                String intentUri = text(cursor, TvContract.WatchNextPrograms.COLUMN_INTENT_URI);
                String title = text(cursor, TvContract.WatchNextPrograms.COLUMN_TITLE);
                if (intentUri == null || title == null) continue;
                Long browsable = number(cursor, TvContract.WatchNextPrograms.COLUMN_BROWSABLE);
                if (browsable != null && browsable == 0) continue;

                Map<String, Object> row = baseProgram(cursor, packageName, title, intentUri);
                row.put("episodeTitle", text(cursor, TvContract.WatchNextPrograms.COLUMN_EPISODE_TITLE));
                row.put("programType", number(cursor, TvContract.WatchNextPrograms.COLUMN_TYPE));
                // Keep the raw episodic coordinates when providers publish
                // them. Simple TV uses these only for the high-confidence
                // "new season" case (episode one of season two or later).
                row.put("seasonNumber", number(cursor, "season_number"));
                row.put("episodeNumber", number(cursor, "episode_number"));
                row.put("seasonDisplayNumber", text(cursor, "season_display_number"));
                row.put("episodeDisplayNumber", text(cursor, "episode_display_number"));
                row.put("description", fallback(
                        text(cursor, TvContract.WatchNextPrograms.COLUMN_SHORT_DESCRIPTION),
                        text(cursor, TvContract.WatchNextPrograms.COLUMN_LONG_DESCRIPTION)
                ));
                row.put("watchNextType", number(cursor,
                        TvContract.WatchNextPrograms.COLUMN_WATCH_NEXT_TYPE));
                row.put("lastEngagementTimeMillis", number(cursor,
                        TvContract.WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS));
                row.put("positionMillis", number(cursor,
                        TvContract.WatchNextPrograms.COLUMN_LAST_PLAYBACK_POSITION_MILLIS));
                row.put("durationMillis", number(cursor,
                        TvContract.WatchNextPrograms.COLUMN_DURATION_MILLIS));
                row.put("previewVideoUri", text(cursor,
                        TvContract.WatchNextPrograms.COLUMN_PREVIEW_VIDEO_URI));
                rows.add(row);
            }
        }
        rows.sort((left, right) -> Long.compare(
                mapLong(right, "lastEngagementTimeMillis"),
                mapLong(left, "lastEngagementTimeMillis")
        ));
        return rows;
    }

    List<Map<String, Object>> getPreviewChannels(
            Set<String> allowed,
            boolean includeAll,
            Set<String> titlePhrases
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return Collections.emptyList();
        if (!includeAll && allowed.isEmpty()) return Collections.emptyList();

        List<Map<String, Object>> channels = new ArrayList<>();
        try (Cursor cursor = context.getContentResolver().query(
                TvContract.Channels.CONTENT_URI,
                null,
                null,
                null,
                null
        )) {
            if (cursor == null) return channels;
            while (cursor.moveToNext()) {
                String type = text(cursor, TvContract.Channels.COLUMN_TYPE);
                if (type != null && !TvContract.Channels.TYPE_PREVIEW.equals(type)) continue;
                String packageName = text(cursor, TvContract.Channels.COLUMN_PACKAGE_NAME);
                if (!includeAll && !allowed.contains(packageName)) continue;
                Long channelId = number(cursor, BaseColumns._ID);
                if (channelId == null) continue;
                String channelTitle = fallback(
                        text(cursor, TvContract.Channels.COLUMN_DISPLAY_NAME),
                        packageLabel(packageName)
                );
                if (!titlePhrases.isEmpty() &&
                        !matchesAnyTitlePhrase(channelTitle, titlePhrases)) continue;

                List<Map<String, Object>> programs = getPreviewPrograms(channelId, packageName);
                if (programs.isEmpty() && !includeAll) continue;

                Map<String, Object> channel = new HashMap<>();
                channel.put("id", channelId);
                channel.put("packageName", packageName);
                channel.put("providerName", packageLabel(packageName));
                channel.put("title", channelTitle);
                channel.put("browsable", number(cursor, TvContract.Channels.COLUMN_BROWSABLE));
                channel.put("programs", programs);
                channels.add(channel);
            }
        }
        return channels;
    }

    private boolean matchesAnyTitlePhrase(String title, Set<String> phrases) {
        String normalized = " " + title.toLowerCase()
                .replaceAll("[^a-z0-9]+", " ")
                .trim() + " ";
        for (String phrase : phrases) {
            String candidate = phrase.toLowerCase()
                    .replaceAll("[^a-z0-9]+", " ")
                    .trim();
            if (!candidate.isEmpty() && normalized.contains(" " + candidate + " ")) {
                return true;
            }
        }
        return false;
    }

    private List<Map<String, Object>> getPreviewPrograms(long channelId, String packageName) {
        List<Map<String, Object>> programs = new ArrayList<>();
        Uri uri = TvContract.buildPreviewProgramsUriForChannel(channelId);
        try (Cursor cursor = context.getContentResolver().query(uri, null, null, null, null)) {
            if (cursor == null) return programs;
            while (cursor.moveToNext()) {
                String title = text(cursor, TvContract.PreviewPrograms.COLUMN_TITLE);
                String intentUri = text(cursor, TvContract.PreviewPrograms.COLUMN_INTENT_URI);
                if (title == null || intentUri == null) continue;
                Map<String, Object> row = baseProgram(cursor, packageName, title, intentUri);
                row.put("description", fallback(
                        text(cursor, TvContract.PreviewPrograms.COLUMN_SHORT_DESCRIPTION),
                        text(cursor, TvContract.PreviewPrograms.COLUMN_LONG_DESCRIPTION)
                ));
                row.put("weight", number(cursor, TvContract.PreviewPrograms.COLUMN_WEIGHT));
                row.put("releaseDate", text(cursor,
                        TvContract.PreviewPrograms.COLUMN_RELEASE_DATE));
                row.put("previewVideoUri",
                        text(cursor, TvContract.PreviewPrograms.COLUMN_PREVIEW_VIDEO_URI));
                row.put("durationMillis",
                        number(cursor, TvContract.PreviewPrograms.COLUMN_DURATION_MILLIS));
                programs.add(row);
            }
        }
        programs.sort((left, right) -> Long.compare(
                mapLong(right, "weight"),
                mapLong(left, "weight")
        ));
        return programs;
    }

    private Map<String, Object> baseProgram(
            Cursor cursor,
            String packageName,
            String title,
            String intentUri
    ) {
        Map<String, Object> row = new HashMap<>();
        Long id = number(cursor, BaseColumns._ID);
        row.put("id", id == null ? -1L : id);
        row.put("packageName", packageName);
        row.put("providerName", packageLabel(packageName));
        row.put("title", title);
        row.put("intentUri", intentUri);
        row.put("contentId", text(cursor, TvContract.PreviewPrograms.COLUMN_CONTENT_ID));
        row.put("internalProviderId",
                text(cursor, TvContract.PreviewPrograms.COLUMN_INTERNAL_PROVIDER_ID));
        row.put("canonicalGenres",
                text(cursor, TvContract.PreviewPrograms.COLUMN_CANONICAL_GENRE));
        row.put("posterUri", text(cursor, TvContract.PreviewPrograms.COLUMN_POSTER_ART_URI));
        row.put("thumbnailUri", text(cursor, TvContract.PreviewPrograms.COLUMN_THUMBNAIL_URI));
        return row;
    }

    private String packageLabel(String packageName) {
        if (packageName == null) return "Unknown provider";
        try {
            return String.valueOf(context.getPackageManager()
                    .getApplicationLabel(context.getPackageManager()
                            .getApplicationInfo(packageName, 0)));
        } catch (PackageManager.NameNotFoundException ignored) {
            return packageName;
        }
    }

    private static String text(Cursor cursor, String column) {
        int index = cursor.getColumnIndex(column);
        return index < 0 || cursor.isNull(index) ? null : cursor.getString(index);
    }

    private static Long number(Cursor cursor, String column) {
        int index = cursor.getColumnIndex(column);
        return index < 0 || cursor.isNull(index) ? null : cursor.getLong(index);
    }

    static long mapLong(Map<String, Object> values, String key) {
        Object value = values.get(key);
        return value instanceof Number number ? number.longValue() : 0L;
    }

    private static String fallback(String preferred, String fallback) {
        return preferred == null || preferred.isBlank() ? fallback : preferred;
    }
}
