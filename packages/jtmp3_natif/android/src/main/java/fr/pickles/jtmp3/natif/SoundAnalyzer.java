package fr.pickles.jtmp3.natif;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * Cherche dans le son ce que joue chaque famille d'instruments, 50 fois par
 * seconde. Sans dépendance à Android : vérifié par `tool/SoundCheck.java`.
 *
 * Les instruments sont mélangés dans un MP3 : ils sont devinés d'après les
 * attaques, la hauteur des notes et leur place entre gauche et droite.
 *
 * Une image fait SIZE octets, relus par `lib/core/sound_track.dart` :
 * 0 attaques (1 grosse caisse, 2 caisse claire, 4 cymbales), 1 et 2 nombre de
 * coups de caisse claire et de cymbales, 3 et 4 niveau et note de la basse,
 * 5 à 7 niveau, note et place de la mélodie, puis 5 notes d'accord (note,
 * niveau, place) et 32 points de la forme du son.
 */
public final class SoundAnalyzer {
    public static final int RATE = 50;
    public static final int CHORD = 5;
    public static final int WAVE = 32;
    public static final int SIZE = 8 + CHORD * 3 + WAVE;

    private static final int SHORT = 1024;
    private static final int LONG = 8192;
    private static final int LOW = 28;
    private static final int HIGH = 95;
    /** Écarts des harmoniques, en demi-tons, et part à retirer. */
    private static final int[] OVER = {12, 19, 24, 28};
    private static final float[] SHARE = {.55f, .45f, .4f, .3f};
    /** Force minimale d'une attaque, pour ignorer le souffle. */
    private static final float[] FLOOR = {.004f, .0002f, .00005f};
    /** Force d'un coup, comparée au plus fort entendu récemment. */
    private static final float[] NEEDED = {.4f, .35f, .12f};

    /** Reçoit chaque image, dans l'ordre. */
    public interface Sink {
        void frame(int index, byte[] data);
    }

    private static final class Note {
        final int n;
        float v;
        float pan;

        Note(int n, float v, float pan) {
            this.n = n;
            this.v = v;
            this.pan = pan;
        }
    }

    private final int rate;
    private final Sink sink;
    private final Fft shortFft = new Fft(SHORT);
    private final Fft longFft = new Fft(LONG);

    private final float[] left = new float[LONG * 4];
    private final float[] right = new float[LONG * 4];
    /** Position dans le morceau du premier échantillon gardé. */
    private long base;
    private int kept;
    private int next;

    private float[] before;
    private float[] current = new float[SHORT / 2];
    private final float[] average = new float[3];
    private final float[] peak = new float[3];
    private final int[] rest = new int[3];
    private final int[] count = new int[3];
    private float kick;
    private float snare;
    private float bass;
    private int bassNote = 36;
    private float melody;
    private int melodyNote = 72;
    private float melodyPan;
    private float topBass = .02f;
    private float topMelody = .01f;
    private float topChord = .01f;
    private float topWave = .1f;
    private List<Note> chord = new ArrayList<>();

    /** Analyse à partir de l'image {@code first} ; ce qui précède est ignoré. */
    public SoundAnalyzer(int rate, int first, Sink sink) {
        this.rate = rate;
        this.next = first;
        this.sink = sink;
    }

    public void add(float[] l, float[] r, int length) {
        for (int from = 0; from < length; ) {
            int n = Math.min(length - from, left.length - kept);
            System.arraycopy(l, from, left, kept, n);
            System.arraycopy(r, from, right, kept, n);
            kept += n;
            from += n;
            advance(kept);
        }
    }

    /** Fin du morceau : les dernières images sont complétées par du silence. */
    public void end() {
        long last = base + kept;
        float[] silence = new float[LONG / 2];
        long stop = last * RATE / rate;
        add(silence, silence, silence.length);
        next = (int) Math.max(next, stop);
    }

    private long center(int frame) {
        return (long) frame * rate / RATE;
    }

    private void advance(int available) {
        while (center(next) + LONG / 2 <= base + available) {
            analyze(next, (int) (center(next) - base));
            next++;
        }
        int drop = (int) Math.min(kept, Math.max(0, center(next) - LONG / 2 - base));
        System.arraycopy(left, drop, left, 0, kept - drop);
        System.arraycopy(right, drop, right, 0, kept - drop);
        kept -= drop;
        base += drop;
    }

    private void analyze(int index, int center) {
        shortFft.run(left, right, center);
        float step = (float) rate / SHORT;
        for (int i = 0; i < current.length; i++) {
            current[i] = shortFft.at(i);
        }
        if (before == null) before = current.clone();
        float[] rise = {
            rise(40, 130, step), rise(1200, 5000, step), rise(7500, 14000, step),
        };
        float[] swap = before;
        before = current;
        current = swap;

        boolean[] hit = new boolean[3];
        for (int i = 0; i < 3; i++) {
            rest[i]--;
            peak[i] = Math.max(Math.max(rise[i], peak[i] * .9982f), FLOOR[i]);
            hit[i] = rest[i] < 0 && rise[i] > average[i] * 2 && rise[i] > peak[i] * NEEDED[i];
            average[i] = average[i] * .94f + rise[i] * .06f;
            if (hit[i]) rest[i] = 7;
        }
        // Une caisse claire fait aussi du bruit dans l'aigu.
        if (hit[1]) hit[2] = false;
        for (int i = 0; i < 3; i++) if (hit[i]) count[i]++;
        kick = hit[0] ? 1 : kick * .87f;
        snare = hit[1] ? 1 : snare * .87f;

        longFft.run(left, right, center);
        findBass();
        findNotes();
        sink.frame(index, pack(hit, center));
    }

    private float rise(float from, float to, float step) {
        float sum = 0;
        int n = 0;
        int end = Math.min(current.length, (int) Math.ceil(to / step));
        for (int i = Math.max(1, (int) (from / step)); i < end; i++) {
            sum += Math.max(0, current[i] - before[i]);
            n++;
        }
        return n == 0 ? 0 : sum / n;
    }

    private void findBass() {
        float step = (float) rate / LONG;
        float best = 0;
        int at = 0;
        for (int i = (int) Math.ceil(38 / step); i < 135 / step; i++) {
            float v = longFft.at(i);
            if (v > best) {
                best = v;
                at = i;
            }
        }
        // L'octave du dessus sonne parfois plus fort que la note elle-même.
        for (int i = at / 2 - 1; at > 0 && i <= at / 2 + 1; i++) {
            if (i >= 38 / step && longFft.at(i) > best * .3f
                    && longFft.at(i) >= longFft.at(i - 1)
                    && longFft.at(i) >= longFft.at(i + 1)) {
                best = longFft.at(i);
                at = i;
                break;
            }
        }
        topBass = Math.max(Math.max(best, topBass * .9976f), .004f);
        bass += (Math.min(1, best / topBass * 1.3f) - bass) * .4f;
        // La grosse caisse couvre la basse un court instant.
        if (at == 0 || kick >= .55f || best <= topBass * .12f) return;
        float a = longFft.at(at - 1);
        float b = longFft.at(at + 1);
        float bend = 2 * (a - 2 * best + b);
        float exact = at + (bend == 0 ? 0 : (a - b) / bend);
        bassNote = Math.max(LOW, Math.min(60, note(exact * step)));
    }

    private static int note(float hz) {
        return (int) Math.round(69 + 12 * Math.log(hz / 440) / Math.log(2));
    }

    private void findNotes() {
        float step = (float) rate / LONG;
        float[] level = new float[HIGH - LOW + 1];
        float[] pan = new float[level.length];
        for (int n = LOW; n <= HIGH; n++) {
            double hz = 440 * Math.pow(2, (n - 69) / 12.0);
            float best = 0;
            int at = 0;
            int end = Math.min(LONG / 2 - 1, (int) Math.round(hz * 1.029 / step));
            for (int i = Math.max(1, (int) Math.round(hz * .972 / step)); i <= end; i++) {
                float v = longFft.at(i);
                if (v > best) {
                    best = v;
                    at = i;
                }
            }
            level[n - LOW] = best * (float) Math.sqrt(hz / 260);
            pan[n - LOW] = best == 0 ? 0 : (longFft.right[at] - longFft.left[at]) / best;
        }
        float[] raw = level.clone();
        for (int i = 0; i < level.length; i++) {
            for (int k = 0; k < OVER.length; k++) {
                if (i >= OVER[k]) {
                    level[i] = Math.max(0, level[i] - raw[i - OVER[k]] * SHARE[k]);
                }
            }
        }
        float high = 0;
        float middle = 0;
        for (int n = 52; n <= HIGH; n++) {
            if (n >= 66) high = Math.max(high, level[n - LOW]);
            else middle = Math.max(middle, level[n - LOW]);
        }
        topMelody = Math.max(Math.max(high, topMelody * .9964f), .002f);
        topChord = Math.max(Math.max(middle, topChord * .9964f), .002f);

        List<Note> notes = new ArrayList<>();
        Note lead = null;
        float score = 0;
        for (int n = 52; n <= HIGH; n++) {
            int i = n - LOW;
            float v = level[i] / (n >= 66 ? topMelody : topChord);
            if (v <= .14f || level[i] < level[i - 1]
                    || (n < HIGH && level[i] < level[i + 1])) continue;
            Note note = new Note(n, (float) Math.sqrt(Math.min(1, v)), pan[i]);
            notes.add(note);
            float s = note.v * (Math.abs(n - melodyNote) < 8 ? 1.12f : 1);
            if (n >= 66 && s > score) {
                score = s;
                lead = note;
            }
        }
        if (lead != null && lead.v > .42f && snare < .8f) {
            melodyNote = lead.n;
            melodyPan = lead.pan;
            melody += (lead.v - melody) * .51f;
        } else {
            melody *= .917f;
            if (melody < .3f) lead = null;
        }

        for (Note c : chord) c.v *= .946f;
        for (Note note : notes) {
            if (note == lead || note.n >= 84) continue;
            Note same = null;
            for (Note c : chord) if (c.n == note.n) same = c;
            if (same == null) {
                chord.add(note);
            } else if (note.v > same.v) {
                same.v = note.v;
                same.pan = note.pan;
            }
        }
        List<Note> loud = new ArrayList<>();
        for (Note c : chord) if (c.v > .2f) loud.add(c);
        loud.sort((a, b) -> Float.compare(b.v, a.v));
        chord = new ArrayList<>(loud.subList(0, Math.min(CHORD, loud.size())));
    }

    private byte[] pack(boolean[] hit, int center) {
        byte[] out = new byte[SIZE];
        out[0] = (byte) ((hit[0] ? 1 : 0) | (hit[1] ? 2 : 0) | (hit[2] ? 4 : 0));
        out[1] = (byte) count[1];
        out[2] = (byte) count[2];
        out[3] = unit(bass);
        out[4] = (byte) bassNote;
        out[5] = unit(melody);
        out[6] = (byte) melodyNote;
        out[7] = unit(melodyPan / 2 + .5f);
        int at = 8;
        for (Note c : chord) {
            out[at] = (byte) c.n;
            out[at + 1] = unit(c.v);
            out[at + 2] = unit(c.pan / 2 + .5f);
            at += 3;
        }
        int part = 32;
        float[] wave = new float[WAVE];
        float top = 0;
        for (int i = 0; i < WAVE; i++) {
            for (int j = 0; j < part; j++) {
                int k = center + (i - WAVE / 2) * part + j;
                if (k >= 0) wave[i] += (left[k] + right[k]) / part;
            }
            top = Math.max(top, Math.abs(wave[i]));
        }
        topWave = Math.max(Math.max(top, topWave * .9976f), .02f);
        for (int i = 0; i < WAVE; i++) {
            out[8 + CHORD * 3 + i] = unit(wave[i] / topWave / 2 + .5f);
        }
        return out;
    }

    private static byte unit(float v) {
        return (byte) Math.round(Math.max(0, Math.min(1, v)) * 255);
    }

    /** Spectres gauche et droit, calculés en une seule transformée. */
    private static final class Fft {
        final float[] left;
        final float[] right;
        private final int n;
        private final float[] re;
        private final float[] im;
        private final float[] window;
        private final float[] cos;
        private final float[] sin;

        Fft(int n) {
            this.n = n;
            re = new float[n];
            im = new float[n];
            window = new float[n];
            cos = new float[n / 2];
            sin = new float[n / 2];
            left = new float[n / 2];
            right = new float[n / 2];
            for (int i = 0; i < n; i++) {
                window[i] = (float) (.5 - .5 * Math.cos(2 * Math.PI * i / n));
            }
            for (int i = 0; i < n / 2; i++) {
                cos[i] = (float) Math.cos(2 * Math.PI * i / n);
                sin[i] = (float) -Math.sin(2 * Math.PI * i / n);
            }
        }

        float at(int i) {
            return left[i] + right[i];
        }

        void run(float[] l, float[] r, int center) {
            int from = center - n / 2;
            Arrays.fill(re, 0);
            Arrays.fill(im, 0);
            for (int i = Math.max(0, -from); i < n; i++) {
                re[i] = l[from + i] * window[i];
                im[i] = r[from + i] * window[i];
            }
            for (int i = 1, j = 0; i < n; i++) {
                int bit = n >> 1;
                for (; (j & bit) != 0; bit >>= 1) j ^= bit;
                j ^= bit;
                if (i < j) {
                    float t = re[i];
                    re[i] = re[j];
                    re[j] = t;
                    t = im[i];
                    im[i] = im[j];
                    im[j] = t;
                }
            }
            for (int size = 2; size <= n; size <<= 1) {
                int half = size >> 1;
                int stride = n / size;
                for (int i = 0; i < n; i += size) {
                    for (int k = 0; k < half; k++) {
                        float c = cos[k * stride];
                        float s = sin[k * stride];
                        int a = i + k;
                        int b = a + half;
                        float x = re[b] * c - im[b] * s;
                        float y = re[b] * s + im[b] * c;
                        re[b] = re[a] - x;
                        im[b] = im[a] - y;
                        re[a] += x;
                        im[a] += y;
                    }
                }
            }
            for (int k = 1; k < n / 2; k++) {
                float a = re[k];
                float b = im[k];
                float c = re[n - k];
                float d = im[n - k];
                left[k] = (float) Math.sqrt((a + c) * (a + c) + (b - d) * (b - d)) / n;
                right[k] = (float) Math.sqrt((b + d) * (b + d) + (c - a) * (c - a)) / n;
            }
        }
    }
}
