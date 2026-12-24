package fr.pickles.jtmp3.natif;

import android.appwidget.AppWidgetManager;
import android.content.ComponentName;
import android.content.Context;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Ce qui doit marcher même quand la lecture tourne sans écran ouvert. */
public class NatifPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private static final ExecutorService WORK = Executors.newFixedThreadPool(2);
    private static final ExecutorService WIDGET = Executors.newSingleThreadExecutor();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());

    /** Canal vers Flutter une fois la dernière liste retrouvée. */
    private static MethodChannel ready;
    private static String waiting;

    private Context context;
    private MethodChannel channel;

    /** Transmet un bouton du widget ; faux si Flutter n'est pas encore prêt. */
    static boolean command(String name) {
        if (ready == null) {
            waiting = name;
            return false;
        }
        ready.invokeMethod("command", name);
        return true;
    }

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "fr.pickles.jtmp3/natif");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        if (ready == channel) ready = null;
        WIDGET.execute(() -> PlayerWidget.stopped(context));
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "artwork": {
                long id = Long.parseLong(call.argument("id"));
                String modified = call.argument("modified");
                int size = call.argument("size");
                WORK.execute(() -> {
                    String path = Covers.path(context, id, modified, size);
                    MAIN.post(() -> result.success(path));
                });
                break;
            }
            case "filesDir":
                result.success(context.getFilesDir().getPath());
                break;
            case "show": {
                String title = call.argument("title");
                String artist = call.argument("artist");
                String cover = call.argument("cover");
                String mode = call.argument("mode");
                boolean playing = Boolean.TRUE.equals(call.argument("playing"));
                WIDGET.execute(() -> PlayerWidget.show(
                        context, title, artist, cover, playing, mode));
                result.success(null);
                break;
            }
            case "ready":
                ready = channel;
                result.success(waiting);
                waiting = null;
                break;
            case "pin": {
                AppWidgetManager manager = AppWidgetManager.getInstance(context);
                result.success(Build.VERSION.SDK_INT >= 26
                        && manager.isRequestPinAppWidgetSupported()
                        && manager.requestPinAppWidget(
                                new ComponentName(context, PlayerWidget.class), null, null));
                break;
            }
            default:
                result.notImplemented();
        }
    }
}
