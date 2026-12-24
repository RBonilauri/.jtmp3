package fr.pickles.jtmp3;

import android.Manifest;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Log;

import com.ryanheise.audioservice.AudioServiceActivity;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Donne à Flutter la liste des MP3 du dossier Music et gère l'autorisation. */
public class MainActivity extends AudioServiceActivity {
    private static final int REQUEST = 7301;
    private static final ExecutorService COVERS = Executors.newFixedThreadPool(2);

    private MethodChannel.Result pendingPermission;
    private TagFiles tagFiles;

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        tagFiles = new TagFiles(this, engine.getDartExecutor().getBinaryMessenger());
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
                            loadSongs(result, false);
                            break;
                        case "trashed":
                            loadSongs(result, true);
                            break;
                        case "artwork":
                            loadArtwork(call, result);
                            break;
                        case "apkPath":
                            File apk = ApkProvider.file(this);
                            apk.getParentFile().mkdirs();
                            result.success(apk.getPath());
                            break;
                        case "installApk":
                            installApk(result);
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

    /** Ouvre l'installeur, ou le réglage qui l'autorise s'il manque. */
    private void installApk(MethodChannel.Result result) {
        try {
            if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls()) {
                startActivity(new Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.fromParts("package", getPackageName(), null)));
                result.success(false);
                return;
            }
            startActivity(new Intent(Intent.ACTION_VIEW)
                    .setDataAndType(
                            ApkProvider.uri(this), "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                            | Intent.FLAG_GRANT_READ_URI_PERMISSION));
            result.success(true);
        } catch (RuntimeException e) {
            result.error("install", String.valueOf(e), null);
        }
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

    @Override
    protected void onActivityResult(int request, int code, Intent data) {
        if (tagFiles != null && tagFiles.onActivityResult(request, code, data)) return;
        super.onActivityResult(request, code, data);
    }

    /** Chemin d'un JPEG de la pochette, gardé en cache, ou null sans pochette. */
    private void loadArtwork(MethodCall call, MethodChannel.Result result) {
        long id = Long.parseLong(call.argument("id"));
        int size = call.argument("size");
        File folder = new File(getCacheDir(), "covers");
        File file = new File(folder, id + "_" + call.argument("modified") + "_" + size + ".jpg");
        COVERS.execute(() -> {
            String path = null;
            try {
                if (!file.exists()) {
                    folder.mkdirs();
                    File part = File.createTempFile("cover", ".tmp", folder);
                    try (FileOutputStream out = new FileOutputStream(part)) {
                        Bitmap cover = readCover(id, size);
                        // Fichier vide : pas de pochette, inutile de rechercher.
                        if (cover != null) cover.compress(Bitmap.CompressFormat.JPEG, 90, out);
                    }
                    if (!part.renameTo(file)) part.delete();
                }
                if (file.length() > 0) path = file.getPath();
            } catch (IOException | RuntimeException e) {
                Log.w("jtmp3", "Pochette illisible : " + id, e);
            }
            String found = path;
            runOnUiThread(() -> result.success(found));
        });
    }

    private Bitmap readCover(long id, int size) throws IOException {
        Uri uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id);
        MediaMetadataRetriever reader = new MediaMetadataRetriever();
        byte[] data;
        try {
            reader.setDataSource(this, uri);
            data = reader.getEmbeddedPicture();
        } finally {
            reader.release();
        }
        return data == null ? null : square(data, size);
    }

    /** Image carrée et centrée, d'au plus size pixels de côté. */
    static Bitmap square(byte[] data, int size) {
        BitmapFactory.Options options = new BitmapFactory.Options();
        options.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(data, 0, data.length, options);
        int shortest = Math.min(options.outWidth, options.outHeight);
        if (shortest <= 0) return null;
        options.inJustDecodeBounds = false;
        options.inSampleSize = Math.max(1, Integer.highestOneBit(shortest / size));
        Bitmap full = BitmapFactory.decodeByteArray(data, 0, data.length, options);
        if (full == null) return null;
        // Carré centré, jamais agrandi.
        int side = Math.min(full.getWidth(), full.getHeight());
        Bitmap square = Bitmap.createBitmap(
                full, (full.getWidth() - side) / 2, (full.getHeight() - side) / 2, side, side);
        return side > size ? Bitmap.createScaledBitmap(square, size, size, true) : square;
    }

    private Cursor queryTrash(Uri table, String[] columns, String where, String[] args) {
        Bundle query = new Bundle();
        query.putString(ContentResolver.QUERY_ARG_SQL_SELECTION, where);
        query.putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, args);
        query.putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_ONLY);
        return getContentResolver().query(table, columns, query, null);
    }

    private void loadSongs(MethodChannel.Result result, boolean trashed) {
        new Thread(() -> {
            try {
                List<Map<String, Object>> songs = querySongs(trashed);
                runOnUiThread(() -> result.success(songs));
            } catch (RuntimeException e) {
                runOnUiThread(() -> result.error("query", String.valueOf(e), null));
            }
        }).start();
    }

    private List<Map<String, Object>> querySongs(boolean trashed) {
        // Dossier Music à la racine du téléphone ou de la carte SD, avec ses
        // sous-dossiers. LIKE ignore les majuscules.
        boolean relative = Build.VERSION.SDK_INT >= 29;
        String where = (relative ? "relative_path LIKE ?" : "_data LIKE ?")
                + " AND _display_name LIKE '%.mp3'";
        String[] args = {relative ? "Music/%" : "/storage/%/Music/%"};
        String[] columns = {"_id", "title", "artist", "duration", "date_added",
                "album", "album_id", "track", "date_modified", "year", "_display_name"};
        if (Build.VERSION.SDK_INT >= 30) {
            columns = Arrays.copyOf(columns, columns.length + 2);
            columns[columns.length - 2] = "genre";
            columns[columns.length - 1] = "album_artist";
        }
        Uri table = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI;
        List<Map<String, Object>> songs = new ArrayList<>();
        if (trashed && Build.VERSION.SDK_INT < 30) return songs;
        try (Cursor c = trashed
                ? queryTrash(table, columns, where, args)
                : getContentResolver().query(table, columns, where, args, null)) {
            if (c == null) throw new IllegalStateException("médiathèque indisponible");
            while (c.moveToNext()) {
                Map<String, Object> song = new HashMap<>();
                song.put("id", c.getLong(0));
                song.put("uri", ContentUris.withAppendedId(table, c.getLong(0)).toString());
                song.put("title", c.getString(1));
                song.put("artist", c.getString(2));
                song.put("duration", c.getLong(3));
                song.put("added", c.getLong(4));
                song.put("album", c.getString(5));
                song.put("albumId", c.getLong(6));
                song.put("track", c.getInt(7));
                song.put("modified", c.getLong(8));
                song.put("year", c.getInt(9));
                song.put("fileName", c.getString(10));
                if (c.getColumnCount() > 12) {
                    song.put("genre", c.getString(11));
                    song.put("albumArtist", c.getString(12));
                }
                songs.add(song);
            }
        }
        return songs;
    }
}
