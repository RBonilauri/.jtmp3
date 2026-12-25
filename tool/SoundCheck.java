import fr.pickles.jtmp3.natif.LoudnessMeter;
import fr.pickles.jtmp3.natif.SoundAnalyzer;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/** Joue un morceau connu à l'analyse et vérifie ce qu'elle y entend. */
public class SoundCheck {
    static final int RATE = 44100;
    static final double BEAT = .5;

    public static void main(String[] args) {
        int length = (int) (RATE * 16 * BEAT);
        float[] l = new float[length];
        float[] r = new float[length];
        int[] tune = {76, 74, 72, 79};
        Random random = new Random(1);
        for (int beat = 0; beat < 16; beat++) {
            int start = (int) (beat * BEAT * RATE);
            for (int i = 0; i < RATE * BEAT; i++) {
                double t = (double) i / RATE;
                double v = .15 * Math.exp(-t * 2) * Math.sin(2 * Math.PI * 55 * t);
                if (beat % 2 == 0) {
                    v += .8 * Math.exp(-t * 14)
                            * Math.sin(2 * Math.PI * (48 * t + 4 * (1 - Math.exp(-t * 30))));
                } else {
                    v += .3 * Math.exp(-t * 25) * (random.nextDouble() * 2 - 1);
                }
                // Mélodie à droite.
                double m = .2 * Math.exp(-t * 2)
                        * Math.sin(2 * Math.PI * hz(tune[beat % 4]) * t);
                l[start + i] += v;
                r[start + i] += v + m;
            }
        }
        List<byte[]> frames = new ArrayList<>();
        SoundAnalyzer analyzer = new SoundAnalyzer(RATE, 0, (i, data) -> {
            check(i == frames.size(), "images dans l'ordre");
            frames.add(data);
        });
        // Tailles irrégulières, comme celles du décodeur.
        for (int at = 0, n = 1152; at < length; at += n, n = n % 5000 + 577) {
            n = Math.min(n, length - at);
            analyzer.add(java.util.Arrays.copyOfRange(l, at, at + n),
                    java.util.Arrays.copyOfRange(r, at, at + n), n);
        }
        analyzer.end();
        check(Math.abs(frames.size() - 400) <= 1, "durée : " + frames.size());

        for (int beat = 1; beat < 16; beat++) {
            int at = (int) (beat * BEAT * SoundAnalyzer.RATE);
            boolean kick = false;
            boolean snare = false;
            for (int i = at - 3; i <= at + 3; i++) {
                kick |= (frames.get(i)[0] & 1) != 0;
                snare |= (frames.get(i)[0] & 2) != 0;
            }
            check(kick == (beat % 2 == 0), "grosse caisse, temps " + beat);
            check(snare == (beat % 2 == 1), "caisse claire, temps " + beat);
            byte[] later = frames.get(at + 14);
            check(later[6] == tune[beat % 4], "mélodie, temps " + beat + " : " + later[6]);
            check((later[7] & 255) > 200, "mélodie à droite");
            check(Math.abs(later[4] - 33) <= 1, "basse, temps " + beat + " : " + later[4]);
        }
        // Valeurs de référence de la norme.
        check(Math.abs(level(48000, 1, 1)) < .1, "volume maximal");
        check(Math.abs(level(44100, .1, .1) + 20) < .1, "volume -20");
        // Un long silence ne change pas le résultat.
        check(Math.abs(level(44100, .1, 0) + 20) < .2, "silence ignoré");

        System.out.println("Analyse du son : tout est juste.");
    }

    static double level(int rate, double first, double second) {
        LoudnessMeter meter = new LoudnessMeter(rate);
        float[] pcm = new float[rate * 4];
        for (int part = 0; part < 2; part++) {
            for (int i = 0; i < pcm.length; i++) {
                pcm[i] = (float) ((part == 0 ? first : second)
                        * Math.sin(2 * Math.PI * 997 * i / rate));
            }
            meter.add(pcm, pcm, pcm.length);
        }
        return meter.result();
    }

    static double hz(int note) {
        return 440 * Math.pow(2, (note - 69) / 12.0);
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }
}
