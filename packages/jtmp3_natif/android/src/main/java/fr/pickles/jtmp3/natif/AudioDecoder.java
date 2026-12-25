package fr.pickles.jtmp3.natif;

import android.content.Context;
import android.media.AudioFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.net.Uri;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.ShortBuffer;
import java.util.function.BooleanSupplier;

/** Décode un morceau à côté de la lecture. */
final class AudioDecoder {
    interface Sink {
        void start(int rate);

        void add(float[] left, float[] right, int length);
    }

    private AudioDecoder() {}

    /** Décode {@code length} microsecondes, ou tout si négatif. */
    static void decode(Context context, Uri uri, long from, long length, Sink sink,
                       BooleanSupplier cancelled) throws IOException {
        MediaExtractor extractor = new MediaExtractor();
        MediaCodec codec = null;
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
            if (from > 0) extractor.seekTo(from, MediaExtractor.SEEK_TO_CLOSEST_SYNC);
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME));
            codec.configure(format, null, null, 0);
            codec.start();
            run(extractor, codec, length, sink, cancelled);
        } finally {
            if (codec != null) codec.release();
            extractor.release();
        }
    }

    private static void run(MediaExtractor extractor, MediaCodec codec, long length, Sink sink,
                            BooleanSupplier cancelled) {
        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
        int channels = 0;
        boolean floats = false;
        boolean sent = false;
        long left = Long.MAX_VALUE;
        float[] l = new float[0];
        float[] r = l;
        while (!cancelled.getAsBoolean() && left > 0) {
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
                if (channels == 0) {
                    MediaFormat f = codec.getOutputFormat();
                    channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    floats = f.containsKey("pcm-encoding")
                            && f.getInteger("pcm-encoding") == AudioFormat.ENCODING_PCM_FLOAT;
                    int rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE);
                    if (length >= 0) left = length * rate / 1000000;
                    sink.start(rate);
                }
                ByteBuffer data = codec.getOutputBuffer(out);
                data.position(info.offset);
                data.limit(info.offset + info.size);
                data.order(ByteOrder.nativeOrder());
                int n = info.size / (floats ? 4 : 2) / channels;
                if (l.length < n) {
                    l = new float[n];
                    r = new float[n];
                }
                int other = channels > 1 ? 1 : 0;
                if (floats) {
                    FloatBuffer pcm = data.asFloatBuffer();
                    for (int i = 0; i < n; i++) {
                        l[i] = pcm.get(i * channels);
                        r[i] = pcm.get(i * channels + other);
                    }
                } else {
                    ShortBuffer pcm = data.asShortBuffer();
                    for (int i = 0; i < n; i++) {
                        l[i] = pcm.get(i * channels) / 32768f;
                        r[i] = pcm.get(i * channels + other) / 32768f;
                    }
                }
                sink.add(l, r, n);
                left -= n;
            }
            codec.releaseOutputBuffer(out, false);
            if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) return;
        }
    }
}
