package fr.pickles.jtmp3.natif;

import android.content.Context;
import android.net.Uri;
import android.os.Process;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.io.IOException;

/**
 * Analyse un morceau pour le visualizer, à côté de la lecture : ni micro ni
 * autorisation de plus.
 */
final class SoundReader implements Runnable, AudioDecoder.Sink {
    interface Listener {
        void frames(int first, byte[] data);

        void end(boolean ok);
    }

    /** Images envoyées ensemble : une demi-seconde. */
    private static final int BATCH = 25;

    private final Context context;
    private final Uri uri;
    private final int first;
    private final Listener listener;
    private final ByteArrayOutputStream batch = new ByteArrayOutputStream();
    private volatile boolean cancelled;
    private SoundAnalyzer analyzer;
    private int batchStart;
    private int batched;

    SoundReader(Context context, Uri uri, int first, Listener listener) {
        this.context = context;
        this.uri = uri;
        this.first = first;
        this.listener = listener;
        batchStart = first;
    }

    void cancel() {
        cancelled = true;
    }

    @Override
    public void run() {
        if (cancelled) return;
        Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND);
        boolean ok = false;
        try {
            // Décodé depuis le début : chercher une position dans un MP3 est
            // imprécis, et l'image serait en décalage avec le son.
            AudioDecoder.decode(context, uri, 0, -1, this, () -> cancelled);
            if (analyzer != null) analyzer.end();
            ok = true;
        } catch (IOException | RuntimeException e) {
            Log.w("jtmp3", "Visualizer : morceau illisible", e);
        }
        if (cancelled) return;
        flush();
        listener.end(ok);
    }

    @Override
    public void start(int rate) {
        analyzer = new SoundAnalyzer(rate, first, this::frame);
    }

    @Override
    public void add(float[] left, float[] right, int length) {
        analyzer.add(left, right, length);
    }

    private void frame(int index, byte[] data) {
        batch.write(data, 0, data.length);
        if (++batched == BATCH) flush();
    }

    private void flush() {
        if (batched == 0 || cancelled) return;
        listener.frames(batchStart, batch.toByteArray());
        batchStart += batched;
        batched = 0;
        batch.reset();
    }
}
