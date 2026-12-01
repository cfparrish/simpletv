package io.github.cfparrish.simpletv;

import android.annotation.TargetApi;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Build;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.Key;
import java.security.KeyStore;
import java.security.KeyStoreException;
import java.security.ProviderException;
import java.util.regex.Pattern;

import javax.crypto.AEADBadTagException;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/**
 * One small value (the catalog device secret) encrypted with AES/GCM under
 * a key that lives in the Android Keystore and never leaves it. IV and
 * ciphertext are kept, base64, in app-private SharedPreferences. On API 21
 * and 22 the Keystore cannot hold a symmetric key, so there the value is
 * kept as it is in the same app-private preferences: still unreadable to
 * other apps, only not protected against a rooted device.
 *
 * Three outcomes reach Dart: the value, null (nothing stored, or an entry
 * that is provably damaged and has been removed), or an error (the Keystore
 * itself is unavailable right now). Only the last keeps the stored entry, so
 * a passing Keystore failure never costs the link.
 */
final class SecureStore {
    // Stored names: renaming either would lose an existing install's link
    // (the secret could no longer be read).
    private static final String SECURE_PREFERENCES = "simple_tv_secure_store";
    private static final String ANDROID_KEYSTORE = "AndroidKeyStore";
    private static final String SECURE_KEY_ALIAS = "simple_tv_secure_store_v1";
    private static final String SECURE_CIPHER = "AES/GCM/NoPadding";
    private static final String GCM_PREFIX = "gcm:";
    private static final String PLAIN_PREFIX = "plain:";
    private static final int MAX_SECURE_VALUE_CHARS = 4096;
    private static final Pattern STORE_KEY = Pattern.compile("[A-Za-z0-9_.-]{1,64}");

    private final Context context;

    SecureStore(Context context) {
        this.context = context;
    }

    synchronized void write(String key, String value) throws GeneralSecurityException {
        requireStoreKey(key);
        if (value == null || value.length() > MAX_SECURE_VALUE_CHARS) {
            throw new IllegalArgumentException("Invalid secure value");
        }
        String stored;
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            stored = PLAIN_PREFIX + value;
        } else {
            try {
                Cipher cipher = Cipher.getInstance(SECURE_CIPHER);
                cipher.init(Cipher.ENCRYPT_MODE, secureStoreKey());
                byte[] ciphertext = cipher.doFinal(value.getBytes(StandardCharsets.UTF_8));
                stored = GCM_PREFIX
                        + Base64.encodeToString(cipher.getIV(), Base64.NO_WRAP)
                        + ":"
                        + Base64.encodeToString(ciphertext, Base64.NO_WRAP);
            } catch (ProviderException unavailable) {
                // The Keystore wraps its own failures in this RuntimeException.
                throw new KeyStoreException("Keystore unavailable", unavailable);
            }
        }
        if (!securePreferences().edit().putString(key, stored).commit()) {
            throw new IllegalStateException("Secure store write failed");
        }
    }

    synchronized String read(String key) throws GeneralSecurityException {
        requireStoreKey(key);
        SharedPreferences preferences = securePreferences();
        String stored = preferences.getString(key, null);
        if (stored == null) return null;
        if (stored.startsWith(PLAIN_PREFIX)) return stored.substring(PLAIN_PREFIX.length());
        if (!stored.startsWith(GCM_PREFIX) || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            // An entry in no format this build writes is damaged.
            preferences.edit().remove(key).apply();
            return null;
        }
        try {
            String[] parts = stored.substring(GCM_PREFIX.length()).split(":", 2);
            if (parts.length != 2) throw new IllegalArgumentException("Malformed entry");
            byte[] iv = Base64.decode(parts[0], Base64.NO_WRAP);
            byte[] ciphertext = Base64.decode(parts[1], Base64.NO_WRAP);
            Cipher cipher = Cipher.getInstance(SECURE_CIPHER);
            cipher.init(Cipher.DECRYPT_MODE, secureStoreKey(), new GCMParameterSpec(128, iv));
            return new String(cipher.doFinal(ciphertext), StandardCharsets.UTF_8);
        } catch (AEADBadTagException | IllegalArgumentException damaged) {
            // The ciphertext does not match the key (a Keystore wipe replaced
            // the key) or the entry is malformed: the value is lost for good,
            // and the viewer links again. Every other failure is reported and
            // the entry kept for a later attempt.
            preferences.edit().remove(key).apply();
            return null;
        } catch (ProviderException unavailable) {
            throw new KeyStoreException("Keystore unavailable", unavailable);
        }
    }

    synchronized void delete(String key) {
        requireStoreKey(key);
        securePreferences().edit().remove(key).commit();
    }

    private void requireStoreKey(String key) {
        if (key == null || !STORE_KEY.matcher(key).matches()) {
            throw new IllegalArgumentException("Invalid store key");
        }
    }

    private SharedPreferences securePreferences() {
        return context.getSharedPreferences(SECURE_PREFERENCES, Context.MODE_PRIVATE);
    }

    @TargetApi(Build.VERSION_CODES.M)
    private SecretKey secureStoreKey() throws GeneralSecurityException {
        KeyStore keyStore;
        try {
            keyStore = KeyStore.getInstance(ANDROID_KEYSTORE);
            keyStore.load(null);
        } catch (IOException unavailable) {
            throw new KeyStoreException("Keystore unavailable", unavailable);
        }
        if (keyStore.containsAlias(SECURE_KEY_ALIAS)) {
            // An existing key is never replaced: a new one would make every
            // value already stored unreadable. A key that cannot be loaded
            // right now is reported instead.
            Key existing = keyStore.getKey(SECURE_KEY_ALIAS, null);
            if (existing instanceof SecretKey key) return key;
            throw new KeyStoreException("Stored key has an unexpected type");
        }
        try {
            return generateSecureStoreKey(256);
        } catch (GeneralSecurityException | ProviderException refused) {
            // Some Keystore implementations refuse 256-bit AES; 128 bits is
            // still ample for one device secret.
            return generateSecureStoreKey(128);
        }
    }

    @TargetApi(Build.VERSION_CODES.M)
    private SecretKey generateSecureStoreKey(int bits) throws GeneralSecurityException {
        KeyGenerator generator = KeyGenerator.getInstance(
                KeyProperties.KEY_ALGORITHM_AES,
                ANDROID_KEYSTORE
        );
        generator.init(new KeyGenParameterSpec.Builder(
                SECURE_KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(bits)
                .build());
        return generator.generateKey();
    }
}
