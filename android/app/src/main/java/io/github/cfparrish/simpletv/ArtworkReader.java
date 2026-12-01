package io.github.cfparrish.simpletv;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.SystemClock;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * The hardened artwork reader: local content URIs are read as they are;
 * public https URLs are fetched with redirect, address, size, decode and
 * deadline limits, normalised and kept in a bounded private cache.
 */
final class ArtworkReader {
    private static final int MAX_ARTWORK_BYTES = 8 * 1024 * 1024;
    private static final long MAX_ARTWORK_PIXELS = 24_000_000L;
    // The hero's billboard is 1560 px wide on a 1080p surface, so a picture
    // kept at this edge is never drawn larger than it is. TMDB backdrops
    // arrive at 1280 and are stored as they come; only a larger picture (a
    // provider's 1920 banner) is brought down to it, at about one and a half
    // times the bytes a 1280 edge made.
    private static final int ARTWORK_MAX_EDGE = 1600;
    private static final int MAX_REDIRECTS = 4;
    private static final int CONNECT_TIMEOUT_MILLIS = 5_000;
    private static final int READ_TIMEOUT_MILLIS = 8_000;
    // The connect and read timeouts bound one socket operation each; a slow
    // server that keeps trickling bytes or redirecting would otherwise hold
    // one of the three worker threads indefinitely.
    private static final long DOWNLOAD_DEADLINE_MILLIS = 20_000;
    private static final long ARTWORK_CACHE_MAX_BYTES = 64L * 1024 * 1024;
    // Catalog shelves hold up to 200 posters each; a lower file cap made the
    // cache evict them between refreshes and download them again.
    private static final int ARTWORK_CACHE_MAX_FILES = 600;
    private static final long ARTWORK_CACHE_MAX_AGE_MILLIS = 30L * 24 * 60 * 60 * 1000;

    private final Context context;

    ArtworkReader(Context context) {
        this.context = context;
    }

    Map<String, Object> readArtwork(String rawUri) throws IOException {
        if (rawUri == null || rawUri.isBlank()) return Collections.emptyMap();
        Uri uri = Uri.parse(rawUri);
        String scheme = uri.getScheme();
        if ("https".equalsIgnoreCase(scheme)) {
            return artworkResult(readRemoteArtwork(rawUri));
        }
        if (!("content".equalsIgnoreCase(scheme)
                || "android.resource".equalsIgnoreCase(scheme))) {
            // Provider-controlled file paths and cleartext HTTP are deliberately
            // excluded. Installed apps can share local art through content URIs.
            return Collections.emptyMap();
        }
        try (InputStream input = context.getContentResolver().openInputStream(uri)) {
            if (input == null) return Collections.emptyMap();
            return artworkResult(readBounded(input));
        }
    }

    private byte[] readRemoteArtwork(String rawUri) throws IOException {
        File cache = new File(artworkCacheDirectory(), sha256(rawUri) + ".img");
        long now = System.currentTimeMillis();
        if (cache.isFile() && cache.length() > 0
                && now - cache.lastModified() <= ARTWORK_CACHE_MAX_AGE_MILLIS) {
            try (InputStream input = new FileInputStream(cache)) {
                byte[] bytes = readBounded(input);
                cache.setLastModified(now);
                return bytes;
            } catch (IOException invalidCache) {
                cache.delete();
            }
        } else if (cache.exists()) {
            cache.delete();
        }

        URL current = new URL(rawUri);
        byte[] downloaded = null;
        long deadline = SystemClock.elapsedRealtime() + DOWNLOAD_DEADLINE_MILLIS;
        for (int redirects = 0; redirects <= MAX_REDIRECTS; redirects++) {
            checkDeadline(deadline);
            validatePublicHttpsUrl(current);
            HttpURLConnection connection = (HttpURLConnection) current.openConnection();
            try {
                connection.setConnectTimeout(CONNECT_TIMEOUT_MILLIS);
                connection.setReadTimeout(READ_TIMEOUT_MILLIS);
                connection.setInstanceFollowRedirects(false);
                connection.setRequestProperty("Accept", "image/*");
                connection.setRequestProperty("User-Agent", "SimpleTV/0.1 AndroidTV");
                int response = connection.getResponseCode();
                if (response == HttpURLConnection.HTTP_MOVED_PERM
                        || response == HttpURLConnection.HTTP_MOVED_TEMP
                        || response == HttpURLConnection.HTTP_SEE_OTHER
                        || response == 307
                        || response == 308) {
                    String location = connection.getHeaderField("Location");
                    if (location == null || location.isBlank() || redirects == MAX_REDIRECTS) {
                        throw new IOException("Invalid artwork redirect");
                    }
                    current = new URL(current, location);
                    continue;
                }
                if (response < 200 || response >= 300) {
                    throw new IOException("Artwork server returned " + response);
                }
                String contentType = connection.getContentType();
                if (contentType == null
                        || !contentType.toLowerCase(java.util.Locale.US).startsWith("image/")) {
                    throw new IOException("Artwork response was not an image");
                }
                long contentLength = connection.getContentLengthLong();
                if (contentLength > MAX_ARTWORK_BYTES) {
                    throw new IOException("Artwork exceeds download size limit");
                }
                try (InputStream input = connection.getInputStream()) {
                    downloaded = readBounded(input, deadline);
                }
                break;
            } finally {
                connection.disconnect();
            }
        }
        if (downloaded == null || downloaded.length == 0) {
            throw new IOException("Artwork download was empty");
        }

        byte[] normalized = normalizeRemoteArtwork(downloaded);
        File temporary = new File(cache.getParentFile(), cache.getName() + ".tmp");
        try (FileOutputStream output = new FileOutputStream(temporary)) {
            output.write(normalized);
        }
        if (!temporary.renameTo(cache)) {
            temporary.delete();
        }
        pruneArtworkCache();
        return normalized;
    }

    private void validatePublicHttpsUrl(URL url) throws IOException {
        if (!"https".equalsIgnoreCase(url.getProtocol()) || url.getHost().isBlank()) {
            throw new IOException("Only public HTTPS artwork is allowed");
        }
        for (InetAddress address : InetAddress.getAllByName(url.getHost())) {
            byte[] raw = address.getAddress();
            boolean uniqueLocalV6 = raw.length == 16 && (raw[0] & 0xFE) == 0xFC;
            boolean carrierGradeNat = raw.length == 4
                    && (raw[0] & 0xFF) == 100
                    && ((raw[1] & 0xC0) == 64);
            if (address.isAnyLocalAddress()
                    || address.isLoopbackAddress()
                    || address.isLinkLocalAddress()
                    || address.isSiteLocalAddress()
                    || address.isMulticastAddress()
                    || uniqueLocalV6
                    || carrierGradeNat) {
                throw new IOException("Private artwork hosts are not allowed");
            }
        }
    }

    private byte[] readBounded(InputStream input) throws IOException {
        return readBounded(input, Long.MAX_VALUE);
    }

    private byte[] readBounded(InputStream input, long deadlineMillis) throws IOException {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[16 * 1024];
        int total = 0;
        int read;
        while ((read = input.read(buffer)) != -1) {
            checkDeadline(deadlineMillis);
            total += read;
            if (total > MAX_ARTWORK_BYTES) {
                throw new IOException("Artwork exceeds size limit");
            }
            output.write(buffer, 0, read);
        }
        return output.toByteArray();
    }

    private void checkDeadline(long deadlineMillis) throws IOException {
        if (SystemClock.elapsedRealtime() >= deadlineMillis) {
            throw new IOException("Artwork download exceeded its deadline");
        }
    }

    private Map<String, Object> artworkResult(byte[] bytes) throws IOException {
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        bounds.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0
                || (long) bounds.outWidth * bounds.outHeight > MAX_ARTWORK_PIXELS) {
            throw new IOException("Artwork dimensions are invalid or too large");
        }
        Map<String, Object> result = new HashMap<>();
        result.put("bytes", bytes);
        result.put("width", bounds.outWidth);
        result.put("height", bounds.outHeight);
        return result;
    }

    private byte[] normalizeRemoteArtwork(byte[] raw) throws IOException {
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        bounds.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(raw, 0, raw.length, bounds);
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0
                || (long) bounds.outWidth * bounds.outHeight > MAX_ARTWORK_PIXELS) {
            throw new IOException("Artwork dimensions are invalid or too large");
        }

        int sample = 1;
        int largest = Math.max(bounds.outWidth, bounds.outHeight);
        while (largest / (sample * 2) >= ARTWORK_MAX_EDGE) sample *= 2;
        BitmapFactory.Options options = new BitmapFactory.Options();
        options.inSampleSize = sample;
        Bitmap bitmap = BitmapFactory.decodeByteArray(raw, 0, raw.length, options);
        if (bitmap == null) throw new IOException("Artwork could not be decoded");
        try {
            int width = bitmap.getWidth();
            int height = bitmap.getHeight();
            double scale = Math.min(1.0, (double) ARTWORK_MAX_EDGE / Math.max(width, height));
            if (scale < 1.0) {
                Bitmap scaled = Bitmap.createScaledBitmap(
                        bitmap,
                        Math.max(1, (int) Math.round(width * scale)),
                        Math.max(1, (int) Math.round(height * scale)),
                        true
                );
                bitmap.recycle();
                bitmap = scaled;
            }
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            Bitmap.CompressFormat format = bitmap.hasAlpha()
                    ? Bitmap.CompressFormat.PNG
                    : Bitmap.CompressFormat.JPEG;
            if (!bitmap.compress(format, 88, output)) {
                throw new IOException("Artwork could not be cached");
            }
            byte[] normalized = output.toByteArray();
            if (normalized.length > MAX_ARTWORK_BYTES) {
                throw new IOException("Normalized artwork exceeds size limit");
            }
            return normalized;
        } finally {
            if (!bitmap.isRecycled()) bitmap.recycle();
        }
    }

    private File artworkCacheDirectory() throws IOException {
        File directory = new File(context.getCacheDir(), "provider-artwork");
        if ((!directory.exists() && !directory.mkdirs()) || !directory.isDirectory()) {
            throw new IOException("Artwork cache is unavailable");
        }
        return directory;
    }

    private void pruneArtworkCache() throws IOException {
        File[] files = artworkCacheDirectory().listFiles(File::isFile);
        if (files == null) return;
        List<File> ordered = new ArrayList<>();
        Collections.addAll(ordered, files);
        ordered.sort(Comparator.comparingLong(File::lastModified));
        long now = System.currentTimeMillis();
        long total = 0;
        int kept = 0;
        for (int index = ordered.size() - 1; index >= 0; index--) {
            File file = ordered.get(index);
            boolean expired = now - file.lastModified() > ARTWORK_CACHE_MAX_AGE_MILLIS;
            if (expired
                    || kept >= ARTWORK_CACHE_MAX_FILES
                    || total + file.length() > ARTWORK_CACHE_MAX_BYTES) {
                file.delete();
            } else {
                total += file.length();
                kept++;
            }
        }
    }

    private String sha256(String value) throws IOException {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            StringBuilder result = new StringBuilder();
            for (byte item : digest.digest(value.getBytes(StandardCharsets.UTF_8))) {
                result.append(String.format(java.util.Locale.US, "%02x", item));
            }
            return result.toString();
        } catch (Exception error) {
            throw new IOException("Artwork cache key failed", error);
        }
    }
}
