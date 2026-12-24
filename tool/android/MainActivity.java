package fr.pickles.jtmp3;

import android.Manifest;
import android.content.ContentUris;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.provider.MediaStore;
import android.provider.Settings;

import com.ryanheise.audioservice.AudioServiceActivity;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/** Donne à Flutter la liste des MP3 du dossier Music et gère l'autorisation. */
public class MainActivity extends AudioServiceActivity {
    private static final int REQUEST = 7301;

    private MethodChannel.Result pendingPermission;

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(
                engine.getDartExecutor().getBinaryMessenger(), "fr.pickles.jtmp3/library")
                .setMethodCallHandler((call, result) -> {
                    switch (call.method) {
                        case "hasPermission":
                            result.success(granted());
                            break;
                        case "requestPermission":
                            request(result);
                            break;
                        case "openSettings":
                            startActivity(new Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", getPackageName(), null)));
                            result.success(null);
                            break;
                        case "songs":
                            loadSongs(result);
                            break;
                        case "closeTask":
                            // L'installeur a sa propre tâche : sans cela,
                            // l'ancienne fiche resterait dans les applis
                            // récentes après la mise à jour.
                            result.success(null);
                            finishAndRemoveTask();
                            break;
                        default:
                            result.notImplemented();
                    }
                });
    }

    private static String permission() {
        return Build.VERSION.SDK_INT >= 33
                ? "android.permission.READ_MEDIA_AUDIO"
                : Manifest.permission.READ_EXTERNAL_STORAGE;
    }

    private boolean granted() {
        return checkSelfPermission(permission()) == PackageManager.PERMISSION_GRANTED;
    }

    private void request(MethodChannel.Result result) {
        if (granted()) {
            result.success(true);
        } else if (pendingPermission != null) {
            result.success(false);
        } else {
            pendingPermission = result;
            requestPermissions(new String[] {permission()}, REQUEST);
        }
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code != REQUEST || pendingPermission == null) return;
        MethodChannel.Result result = pendingPermission;
        pendingPermission = null;
        result.success(granted());
    }

    private void loadSongs(MethodChannel.Result result) {
        new Thread(() -> {
            try {
                List<Map<String, Object>> songs = querySongs();
                runOnUiThread(() -> result.success(songs));
            } catch (RuntimeException e) {
                runOnUiThread(() -> result.error("query", String.valueOf(e), null));
            }
        }).start();
    }

    private List<Map<String, Object>> querySongs() {
        // Dossier Music à la racine du téléphone ou de la carte SD, avec ses
        // sous-dossiers. LIKE ignore les majuscules.
        boolean relative = Build.VERSION.SDK_INT >= 29;
        String where = (relative ? "relative_path LIKE ?" : "_data LIKE ?")
                + " AND _display_name LIKE '%.mp3'";
        String[] args = {relative ? "Music/%" : "/storage/%/Music/%"};
        String[] columns = {"_id", "title", "artist", "duration", "date_added"};
        Uri table = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI;
        List<Map<String, Object>> songs = new ArrayList<>();
        try (Cursor c = getContentResolver().query(table, columns, where, args, null)) {
            if (c == null) throw new IllegalStateException("médiathèque indisponible");
            while (c.moveToNext()) {
                Map<String, Object> song = new HashMap<>();
                song.put("id", c.getLong(0));
                song.put("uri", ContentUris.withAppendedId(table, c.getLong(0)).toString());
                song.put("title", c.getString(1));
                song.put("artist", c.getString(2));
                song.put("duration", c.getLong(3));
                song.put("added", c.getLong(4));
                songs.add(song);
            }
        }
        return songs;
    }
}
