package fr.pickles.jtmp3.natif;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.media.browse.MediaBrowser;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.RemoteViews;

/**
 * Lecteur sur l'écran d'accueil : pochette, titre, commandes et mode de lecture.
 *
 * Si l'app est fermée, un bouton démarre le service de lecture sans ouvrir
 * d'écran ; Flutter retrouve alors la dernière liste et exécute la commande.
 */
public class PlayerWidget extends AppWidgetProvider {
    private static final String COMMAND = "fr.pickles.jtmp3.WIDGET";
    private static final String STATE = "widget";
    private static final int COVER = 480;

    private static String coverPath;
    private static Bitmap cover;
    private static MediaBrowser starter;

    /** Enregistre le morceau affiché et met à jour les widgets posés. */
    static void show(Context context, String title, String artist, String path, boolean playing,
                     String mode) {
        state(context).edit()
                .putString("title", title)
                .putString("artist", artist)
                .putString("cover", path)
                .putString("mode", mode)
                .putBoolean("playing", playing)
                .apply();
        update(context);
    }

    /** Lecture arrêtée avec l'app : le bouton redevient « lecture ». */
    static void stopped(Context context) {
        state(context).edit().putBoolean("playing", false).apply();
        update(context);
    }

    private static SharedPreferences state(Context context) {
        return context.getSharedPreferences(STATE, Context.MODE_PRIVATE);
    }

    private static void update(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        ComponentName widget = new ComponentName(context, PlayerWidget.class);
        if (manager.getAppWidgetIds(widget).length == 0) return;
        manager.updateAppWidget(widget, views(context));
    }

    private static synchronized RemoteViews views(Context context) {
        SharedPreferences s = state(context);
        String title = s.getString("title", null);
        String artist = s.getString("artist", null);
        boolean playing = s.getBoolean("playing", false);
        boolean empty = title == null;

        RemoteViews v = new RemoteViews(context.getPackageName(), R.layout.player_widget);
        v.setTextViewText(R.id.widget_title,
                empty ? context.getString(R.string.widget_empty) : title);
        v.setTextViewText(R.id.widget_artist, artist);
        v.setViewVisibility(R.id.widget_artist,
                artist == null || artist.isEmpty() ? View.GONE : View.VISIBLE);
        v.setImageViewResource(R.id.widget_play,
                playing ? R.drawable.widget_pause : R.drawable.widget_play);
        v.setContentDescription(R.id.widget_play,
                context.getString(playing ? R.string.widget_pause : R.string.widget_play));

        int icon = R.drawable.widget_mode_auto;
        int label = R.string.widget_mode_auto;
        String mode = s.getString("mode", "auto");
        if ("shuffle".equals(mode)) {
            icon = R.drawable.widget_mode_shuffle;
            label = R.string.widget_mode_shuffle;
        } else if ("repeatOne".equals(mode)) {
            icon = R.drawable.widget_mode_repeat;
            label = R.string.widget_mode_repeat;
        }
        v.setImageViewResource(R.id.widget_mode, icon);
        v.setContentDescription(R.id.widget_mode, context.getString(label));
        v.setViewVisibility(R.id.widget_mode, empty ? View.GONE : View.VISIBLE);
        v.setOnClickPendingIntent(R.id.widget_mode, command(context, "mode", 4));

        Bitmap image = cover(s.getString("cover", null));
        v.setImageViewBitmap(R.id.widget_cover, image);
        v.setViewVisibility(R.id.widget_cover, image == null ? View.GONE : View.VISIBLE);
        v.setViewVisibility(R.id.widget_shade, image == null ? View.GONE : View.VISIBLE);

        PendingIntent open = open(context);
        v.setOnClickPendingIntent(android.R.id.background, open);
        // Rien à relancer : tout ouvre l'app.
        v.setOnClickPendingIntent(R.id.widget_previous,
                empty ? open : command(context, "previous", 1));
        v.setOnClickPendingIntent(R.id.widget_play,
                empty ? open : command(context, "toggle", 2));
        v.setOnClickPendingIntent(R.id.widget_next,
                empty ? open : command(context, "next", 3));
        return v;
    }

    private static Bitmap cover(String path) {
        if (path == null) return null;
        if (path.equals(coverPath) && cover != null) return cover;
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        BitmapFactory.decodeFile(path, o);
        o.inSampleSize = Math.max(1, Integer.highestOneBit(
                Math.max(1, Math.min(o.outWidth, o.outHeight) / COVER)));
        o.inJustDecodeBounds = false;
        Bitmap image = BitmapFactory.decodeFile(path, o);
        if (image == null) return null;
        // Android limite la taille des images d'un widget.
        cover = image.getWidth() > COVER
                ? Bitmap.createScaledBitmap(image, COVER, COVER, true)
                : image;
        coverPath = path;
        return cover;
    }

    private static PendingIntent open(Context context) {
        Intent app = context.getPackageManager()
                .getLaunchIntentForPackage(context.getPackageName());
        return PendingIntent.getActivity(context, 0, app,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static PendingIntent command(Context context, String name, int code) {
        Intent intent = new Intent(context, PlayerWidget.class)
                .setAction(COMMAND)
                .putExtra("command", name)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND);
        return PendingIntent.getBroadcast(context, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    @Override
    public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        manager.updateAppWidget(ids, views(context));
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        if (!COMMAND.equals(intent.getAction())) {
            super.onReceive(context, intent);
            return;
        }
        if (NatifPlugin.command(intent.getStringExtra("command"))) return;
        // App fermée : la commande attend que Flutter soit prêt.
        start(context.getApplicationContext());
        BroadcastReceiver.PendingResult result = goAsync();
        new Handler(Looper.getMainLooper()).postDelayed(result::finish, 9000);
    }

    /** Démarre le service de lecture en s'y connectant. */
    private static void start(Context context) {
        if (starter != null) return;
        starter = new MediaBrowser(
                context,
                new ComponentName(context, "com.ryanheise.audioservice.AudioService"),
                new MediaBrowser.ConnectionCallback(),
                null);
        starter.connect();
        // La lecture lancée, le service se maintient tout seul.
        new Handler(Looper.getMainLooper()).postDelayed(() -> {
            starter.disconnect();
            starter = null;
        }, 30000);
    }
}
