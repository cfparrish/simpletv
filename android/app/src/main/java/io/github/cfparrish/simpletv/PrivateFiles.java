package io.github.cfparrish.simpletv;

import android.content.Context;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.regex.Pattern;

/**
 * Plain files in the app's private files directory, written whole and
 * swapped into place so a reader never sees a partial file.
 */
final class PrivateFiles {
    // A stored name: renaming it would lose the files an existing install
    // keeps here.
    private static final String PRIVATE_FILES_DIRECTORY = "simple-tv";
    private static final int MAX_PRIVATE_FILE_BYTES = 8 * 1024 * 1024;
    private static final Pattern PRIVATE_FILE_NAME =
            Pattern.compile("[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}");

    private final Context context;

    PrivateFiles(Context context) {
        this.context = context;
    }

    private File privateFile(String name) throws IOException {
        if (name == null || !PRIVATE_FILE_NAME.matcher(name).matches()) {
            throw new IOException("Invalid file name");
        }
        File directory = new File(context.getFilesDir(), PRIVATE_FILES_DIRECTORY);
        if ((!directory.exists() && !directory.mkdirs()) || !directory.isDirectory()) {
            throw new IOException("Private storage is unavailable");
        }
        return new File(directory, name);
    }

    void write(String name, String contents) throws IOException {
        if (contents == null) throw new IOException("Missing contents");
        byte[] bytes = contents.getBytes(StandardCharsets.UTF_8);
        if (bytes.length > MAX_PRIVATE_FILE_BYTES) throw new IOException("Contents too large");
        File target = privateFile(name);
        File temporary = new File(target.getParentFile(), target.getName() + ".tmp");
        try (FileOutputStream output = new FileOutputStream(temporary)) {
            output.write(bytes);
            output.getFD().sync();
        }
        if (!temporary.renameTo(target)) {
            temporary.delete();
            throw new IOException("Could not replace the file");
        }
    }

    String read(String name) throws IOException {
        File file = privateFile(name);
        if (!file.isFile()) return null;
        if (file.length() > MAX_PRIVATE_FILE_BYTES) {
            file.delete();
            return null;
        }
        try (InputStream input = new FileInputStream(file)) {
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            byte[] buffer = new byte[16 * 1024];
            int read;
            while ((read = input.read(buffer)) != -1) {
                output.write(buffer, 0, read);
            }
            return new String(output.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    void delete(String name) throws IOException {
        File file = privateFile(name);
        if (file.exists() && !file.delete()) throw new IOException("Could not delete the file");
    }
}
