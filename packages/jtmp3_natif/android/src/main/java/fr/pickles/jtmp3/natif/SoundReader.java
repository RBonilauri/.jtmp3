package fr.pickles.jtmp3.natif;

import android.content.Context;
import android.media.AudioFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.net.Uri;
import android.os.Process;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.ShortBuffer;

/**
 * Décode un morceau pour le visualizer, à côté de la lecture : ni micro ni
 * autorisation de plus.
 */
final class SoundReader implements Runnable {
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
        MediaExtractor extractor = new MediaExtractor();
        MediaCodec codec = null;
        boolean ok = false;
        try {
            extractor.setDataSource(context, uri, null);
            MediaFormat format = null;
            for (int i = 0; i < extractor.getTrackCount() && format == null; i++) {
                MediaFormat f = extractor.getTrackFormat(i);
                if (f.getString(MediaFormat.KEY_MIME).startsWith("audio/")) {
                    extractor.selectTrack(i);
                    format = f;
                }
            }
            if (format == null) throw new IOException("aucune piste audio");
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME));
            codec.configure(format, null, null, 0);
            codec.start();
            decode(extractor, codec);
            ok = true;
        } catch (IOException | RuntimeException e) {
            Log.w("jtmp3", "Visualizer : morceau illisible", e);
        } finally {
            if (codec != null) codec.release();
            extractor.release();
        }
        if (!cancelled) {
            flush();
            listener.end(ok);
        }
    }

    // Décodé depuis le début : chercher une position dans un MP3 est imprécis,
    // et l'image serait en décalage avec le son.
    private void decode(MediaExtractor extractor, MediaCodec codec) {
        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
        SoundAnalyzer analyzer = null;
        int channels = 2;
        boolean floats = false;
        boolean sent = false;
        float[] left = new float[0];
        float[] right = left;
        while (!cancelled) {
            if (!sent) {
                int in = codec.dequeueInputBuffer(5000);
                if (in >= 0) {
                    int size = extractor.readSampleData(codec.getInputBuffer(in), 0);
                    sent = size < 0;
                    codec.queueInputBuffer(in, 0, Math.max(0, size),
                            Math.max(0, extractor.getSampleTime()),
                            sent ? MediaCodec.BUFFER_FLAG_END_OF_STREAM : 0);
                    if (!sent) extractor.advance();
                }
            }
            int out = codec.dequeueOutputBuffer(info, 5000);
            if (out < 0) continue;
            if (info.size > 0) {
                if (analyzer == null) {
                    MediaFormat f = codec.getOutputFormat();
                    channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    floats = f.containsKey("pcm-encoding")
                            && f.getInteger("pcm-encoding") == AudioFormat.ENCODING_PCM_FLOAT;
                    analyzer = new SoundAnalyzer(
                            f.getInteger(MediaFormat.KEY_SAMPLE_RATE), first, this::frame);
                }
                ByteBuffer data = codec.getOutputBuffer(out);
                data.position(info.offset);
                data.limit(info.offset + info.size);
                data.order(ByteOrder.nativeOrder());
                int n = info.size / (floats ? 4 : 2) / channels;
                if (left.length < n) {
                    left = new float[n];
                    right = new float[n];
                }
                int other = channels > 1 ? 1 : 0;
                if (floats) {
                    FloatBuffer pcm = data.asFloatBuffer();
                    for (int i = 0; i < n; i++) {
                        left[i] = pcm.get(i * channels);
                        right[i] = pcm.get(i * channels + other);
                    }
                } else {
                    ShortBuffer pcm = data.asShortBuffer();
                    for (int i = 0; i < n; i++) {
                        left[i] = pcm.get(i * channels) / 32768f;
                        right[i] = pcm.get(i * channels + other) / 32768f;
                    }
                }
                analyzer.add(left, right, n);
            }
            codec.releaseOutputBuffer(out, false);
            if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                if (analyzer != null) analyzer.end();
                return;
            }
        }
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
