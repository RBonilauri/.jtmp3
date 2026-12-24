package fr.pickles.jtmp3.natif;

import android.content.ContentUris;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.provider.MediaStore;
import android.util.Log;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

/** Pochettes contenues dans les MP3. */
public final class Covers {
    private Covers() {}

    /** Chemin d'un JPEG de la pochette, gardé en cache, ou null sans pochette. */
    static String path(Context context, long id, String modified, int size) {
        File folder = new File(context.getCacheDir(), "covers");
        File file = new File(folder, id + "_" + modified + "_" + size + ".jpg");
        try {
            if (!file.exists()) {
                folder.mkdirs();
                File part = File.createTempFile("cover", ".tmp", folder);
                try (FileOutputStream out = new FileOutputStream(part)) {
                    Bitmap cover = read(context, id, size);
                    // Fichier vide : pas de pochette, inutile de rechercher.
                    if (cover != null) cover.compress(Bitmap.CompressFormat.JPEG, 90, out);
                }
                if (!part.renameTo(file)) part.delete();
            }
            return file.length() > 0 ? file.getPath() : null;
        } catch (IOException | RuntimeException e) {
            Log.w("jtmp3", "Pochette illisible : " + id, e);
            return null;
        }
    }

    private static Bitmap read(Context context, long id, int size) throws IOException {
        Uri uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id);
        MediaMetadataRetriever reader = new MediaMetadataRetriever();
        byte[] data;
        try {
            reader.setDataSource(context, uri);
            data = reader.getEmbeddedPicture();
        } finally {
            reader.release();
        }
        return data == null ? null : square(data, size);
    }

    /** Image carrée et centrée, d'au plus size pixels de côté. */
    public static Bitmap square(byte[] data, int size) {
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
}
