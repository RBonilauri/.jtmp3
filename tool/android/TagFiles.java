package fr.pickles.jtmp3;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.ContentValues;
import android.content.Intent;
import android.content.IntentSender;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.media.MediaScannerConnection;
import android.net.Uri;
import android.os.Build;
import android.os.ParcelFileDescriptor;
import android.provider.MediaStore;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import fr.pickles.jtmp3.natif.Covers;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Lit et écrit les étiquettes des MP3.
 *
 * Quand tout le fichier doit être réécrit, la nouvelle version complète est
 * d'abord enregistrée dans l'app. Si l'écriture est coupée, elle sert à
 * réparer le MP3 à l'ouverture suivante.
 */
final class TagFiles {
    static final int WRITE_REQUEST = 7302;
    static final int COVER_REQUEST = 7303;
    private static final ExecutorService WORK = Executors.newSingleThreadExecutor();

    private final Activity activity;
    private MethodChannel.Result pending;

    private interface Job {
        Object run() throws Exception;
    }

    TagFiles(Activity activity, BinaryMessenger messenger) {
        this.activity = activity;
        new MethodChannel(messenger, "fr.pickles.jtmp3/tags").setMethodCallHandler(this::handle);
    }

    private void handle(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "requestWrite":
            case "trash":
            case "untrash":
            case "delete":
                ask(call.method, call.argument("ids"), result);
                break;
            case "read":
                run(result, () -> read(call.argument("id")));
                break;
            case "write":
                run(result, () -> {
                    write(call.argument("id"), call.argument("tag"), call.argument("oldLength"));
                    return null;
                });
                break;
            case "rename":
                run(result, () -> rename(call.argument("id"), call.argument("name")));
                break;
            case "rescan":
                run(result, () -> {
                    rescan(call.argument("ids"));
                    return null;
                });
                break;
            case "interrupted":
                run(result, this::interrupted);
                break;
            case "restore":
                run(result, () -> {
                    String id = call.argument("id");
                    copyBack(id, backup(id));
                    return null;
                });
                break;
            case "canSkipConfirmation":
                result.success(Build.VERSION.SDK_INT >= 31 && MediaStore.canManageMedia(activity));
                break;
            case "askSkipConfirmation":
                if (Build.VERSION.SDK_INT >= 31) {
                    activity.startActivity(new Intent(
                            "android.settings.REQUEST_MANAGE_MEDIA",
                            Uri.fromParts("package", activity.getPackageName(), null)));
                }
                result.success(null);
                break;
            case "pickCover":
                if (!claim(result)) return;
                activity.startActivityForResult(
                        new Intent(Intent.ACTION_GET_CONTENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType("image/*"),
                        COVER_REQUEST);
                break;
            default:
                result.notImplemented();
        }
    }

    private boolean claim(MethodChannel.Result result) {
        if (pending != null) {
            result.error("busy", "une autre demande est en cours", null);
            return false;
        }
        pending = result;
        return true;
    }

    private void run(MethodChannel.Result result, Job job) {
        WORK.execute(() -> {
            try {
                Object value = job.run();
                activity.runOnUiThread(() -> result.success(value));
            } catch (Exception | OutOfMemoryError e) {
                Log.w("jtmp3", "Fichier MP3", e);
                activity.runOnUiThread(() -> result.error("file", String.valueOf(e.getMessage()), null));
            }
        });
    }

    private static Uri uri(String id) {
        return ContentUris.withAppendedId(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, Long.parseLong(id));
    }

    private void ask(String what, List<String> ids, MethodChannel.Result result) {
        if (Build.VERSION.SDK_INT < 30) {
            result.error("version", "Android 11 ou plus récent est nécessaire", null);
            return;
        }
        if (!claim(result)) return;
        List<Uri> uris = new ArrayList<>();
        for (String id : ids) uris.add(uri(id));
        try {
            ContentResolver resolver = activity.getContentResolver();
            PendingIntent ask;
            switch (what) {
                case "trash":
                    ask = MediaStore.createTrashRequest(resolver, uris, true);
                    break;
                case "untrash":
                    ask = MediaStore.createTrashRequest(resolver, uris, false);
                    break;
                case "delete":
                    ask = MediaStore.createDeleteRequest(resolver, uris);
                    break;
                default:
                    ask = MediaStore.createWriteRequest(resolver, uris);
            }
            activity.startIntentSenderForResult(ask.getIntentSender(), WRITE_REQUEST, null, 0, 0, 0);
        } catch (IntentSender.SendIntentException | RuntimeException e) {
            pending = null;
            result.error("permission", String.valueOf(e.getMessage()), null);
        }
    }

    /** Réponse à une demande d'autorisation ou au choix d'une image. */
    boolean onActivityResult(int request, int code, Intent data) {
        if (request != WRITE_REQUEST && request != COVER_REQUEST) return false;
        MethodChannel.Result result = pending;
        pending = null;
        if (result == null) return true;
        boolean ok = code == Activity.RESULT_OK;
        if (request == WRITE_REQUEST) {
            result.success(ok);
        } else if (!ok || data == null || data.getData() == null) {
            result.success(null);
        } else {
            Uri image = data.getData();
            run(result, () -> saveCover(image));
        }
        return true;
    }

    private Map<String, Object> read(String id) throws IOException {
        try (ParcelFileDescriptor fd = open(id, "r");
                FileInputStream in = new FileInputStream(fd.getFileDescriptor())) {
            FileChannel file = in.getChannel();
            Map<String, Object> out = new HashMap<>();
            out.put("tag", bytes(file, 0, tagLength(file)));
            out.put("tail", file.size() < 128 ? null : bytes(file, file.size() - 128, 128));
            return out;
        }
    }

    private ParcelFileDescriptor open(String id, String mode) throws IOException {
        ParcelFileDescriptor fd = activity.getContentResolver().openFileDescriptor(uri(id), mode);
        if (fd == null) throw new IOException("fichier introuvable");
        return fd;
    }

    private static byte[] bytes(FileChannel file, long from, int count) throws IOException {
        ByteBuffer buffer = ByteBuffer.allocate(count);
        while (buffer.hasRemaining()) {
            if (file.read(buffer, from + buffer.position()) < 0) {
                throw new IOException("fichier incomplet");
            }
        }
        return buffer.array();
    }

    /** Longueur de l'étiquette ID3v2 en tête du fichier, 0 sans étiquette. */
    private static int tagLength(FileChannel file) throws IOException {
        if (file.size() < 10) return 0;
        byte[] h = bytes(file, 0, 10);
        if (h[0] != 'I' || h[1] != 'D' || h[2] != '3') return 0;
        int size = (h[6] & 0x7f) << 21 | (h[7] & 0x7f) << 14 | (h[8] & 0x7f) << 7 | (h[9] & 0x7f);
        // En 2.4, un pied de 10 octets peut suivre.
        int length = 10 + size + (h[3] == 4 && (h[5] & 0x10) != 0 ? 10 : 0);
        if (length > file.size()) throw new IOException("étiquette incomplète");
        return length;
    }

    private void write(String id, byte[] tag, int oldLength) throws IOException {
        File copy = backup(id);
        try (ParcelFileDescriptor fd = open(id, "r");
                FileInputStream in = new FileInputStream(fd.getFileDescriptor())) {
            FileChannel file = in.getChannel();
            if (tagLength(file) != oldLength) throw new IOException("fichier modifié entre-temps");
            if (tag.length != oldLength) {
                // Nouvelle version complète, d'abord à l'abri dans l'app.
                File part = new File(copy.getPath() + ".part");
                part.getParentFile().mkdirs();
                try (FileOutputStream out = new FileOutputStream(part)) {
                    out.write(tag);
                    copy(file, oldLength, out.getChannel());
                    out.getFD().sync();
                } catch (IOException e) {
                    part.delete();
                    throw e;
                }
                if (part.length() != tag.length + file.size() - oldLength || !part.renameTo(copy)) {
                    part.delete();
                    throw new IOException("copie de secours impossible");
                }
            }
        }
        if (tag.length == oldLength) {
            // Même taille : seul le début change, le son n'est pas touché.
            try (ParcelFileDescriptor fd = open(id, "rw");
                    FileOutputStream out = new FileOutputStream(fd.getFileDescriptor())) {
                ByteBuffer buffer = ByteBuffer.wrap(tag);
                while (buffer.hasRemaining()) out.getChannel().write(buffer, buffer.position());
                out.getFD().sync();
            }
        } else {
            copyBack(id, copy);
        }
    }

    private static void copy(FileChannel from, long position, FileChannel to) throws IOException {
        while (position < from.size()) {
            long n = from.transferTo(position, from.size() - position, to);
            if (n <= 0) throw new IOException("copie interrompue");
            position += n;
        }
    }

    private void copyBack(String id, File copy) throws IOException {
        if (!copy.exists()) throw new IOException("copie de secours absente");
        try (ParcelFileDescriptor fd = open(id, "rw");
                FileOutputStream out = new FileOutputStream(fd.getFileDescriptor());
                FileInputStream in = new FileInputStream(copy)) {
            FileChannel target = out.getChannel();
            target.position(0);
            copy(in.getChannel(), 0, target);
            target.truncate(copy.length());
            out.getFD().sync();
            if (target.size() != copy.length()) throw new IOException("écriture incomplète");
        }
        copy.delete();
    }

    private File backup(String id) {
        return new File(new File(activity.getFilesDir(), "ecriture"), Long.parseLong(id) + ".mp3");
    }

    private List<String> interrupted() {
        List<String> ids = new ArrayList<>();
        File[] files = new File(activity.getFilesDir(), "ecriture").listFiles();
        if (files == null) return ids;
        for (File f : files) {
            String name = f.getName();
            if (name.endsWith(".mp3")) {
                ids.add(name.substring(0, name.length() - 4));
            } else {
                // Copie jamais terminée : le MP3 d'origine est intact.
                f.delete();
            }
        }
        return ids;
    }

    private String rename(String id, String name) throws IOException {
        ContentResolver resolver = activity.getContentResolver();
        ContentValues values = new ContentValues();
        values.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
        if (resolver.update(uri(id), values, null, null) == 0) {
            throw new IOException("fichier introuvable");
        }
        // Android ajoute « (1) » si le nom est déjà pris.
        try (Cursor c = resolver.query(uri(id),
                new String[] {MediaStore.MediaColumns.DISPLAY_NAME}, null, null, null)) {
            return c != null && c.moveToFirst() ? c.getString(0) : name;
        }
    }

    private void rescan(List<String> ids) throws InterruptedException {
        List<String> paths = new ArrayList<>();
        ContentResolver resolver = activity.getContentResolver();
        for (String id : ids) {
            try (Cursor c = resolver.query(uri(id), new String[] {"_data"}, null, null, null)) {
                if (c != null && c.moveToFirst() && c.getString(0) != null) paths.add(c.getString(0));
            }
        }
        if (paths.isEmpty()) return;
        CountDownLatch left = new CountDownLatch(paths.size());
        MediaScannerConnection.scanFile(
                activity.getApplicationContext(),
                paths.toArray(new String[0]),
                null,
                (path, scanned) -> left.countDown());
        left.await(10 + paths.size(), TimeUnit.SECONDS);
    }

    private String saveCover(Uri image) throws IOException {
        byte[] data;
        try (InputStream in = activity.getContentResolver().openInputStream(image)) {
            if (in == null) throw new IOException("image illisible");
            ByteArrayOutputStream all = new ByteArrayOutputStream();
            byte[] buffer = new byte[65536];
            for (int n; (n = in.read(buffer)) > 0; ) all.write(buffer, 0, n);
            data = all.toByteArray();
        }
        Bitmap square = Covers.square(data, 1080);
        if (square == null) throw new IOException("image illisible");
        File file = new File(new File(activity.getFilesDir(), "pochettes"), UUID.randomUUID() + ".jpg");
        file.getParentFile().mkdirs();
        try (FileOutputStream out = new FileOutputStream(file)) {
            square.compress(Bitmap.CompressFormat.JPEG, 90, out);
        }
        return file.getPath();
    }
}
