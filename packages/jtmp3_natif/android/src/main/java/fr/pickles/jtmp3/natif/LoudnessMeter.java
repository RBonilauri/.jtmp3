package fr.pickles.jtmp3.natif;

import java.util.ArrayList;
import java.util.List;

/**
 * Volume ressenti d'un morceau, en LUFS (norme ITU-R BS.1770). Sans dépendance
 * à Android : vérifié par `tool/SoundCheck.java`.
 */
public final class LoudnessMeter {
    private final int block;
    private final Filter[] left;
    private final Filter[] right;
    private final List<Double> blocks = new ArrayList<>();
    private double sum;
    private int filled;

    public LoudnessMeter(int rate) {
        block = rate * 2 / 5;
        left = new Filter[] {shelf(rate), highPass(rate)};
        right = new Filter[] {shelf(rate), highPass(rate)};
    }

    public void add(float[] l, float[] r, int length) {
        for (int i = 0; i < length; i++) {
            double a = left[1].next(left[0].next(l[i]));
            double b = right[1].next(right[0].next(r[i]));
            sum += a * a + b * b;
            if (++filled == block) {
                blocks.add(sum / block);
                sum = 0;
                filled = 0;
            }
        }
    }

    /** Volume, ou {@code null} pour un silence. */
    public Double result() {
        double silence = power(-70);
        Double all = mean(silence);
        if (all == null) return null;
        // Les passages très calmes ne comptent pas.
        Double loud = mean(Math.max(silence, all / 10));
        return loud == null ? null : lufs(loud);
    }

    private Double mean(double above) {
        double total = 0;
        int n = 0;
        for (double b : blocks) {
            if (b <= above) continue;
            total += b;
            n++;
        }
        return n == 0 ? null : total / n;
    }

    private static double lufs(double power) {
        return -.691 + 10 * Math.log10(power);
    }

    private static double power(double lufs) {
        return Math.pow(10, (lufs + .691) / 10);
    }

    /** L'oreille entend mieux les aigus... */
    private static Filter shelf(int rate) {
        double k = Math.tan(Math.PI * 1681.974450955533 / rate);
        double q = .7071752369554196;
        double h = Math.pow(10, 3.999843853973347 / 20);
        double b = Math.pow(h, .4996667741545416);
        double a = 1 + k / q + k * k;
        return new Filter((h + b * k / q + k * k) / a, 2 * (k * k - h) / a,
                (h - b * k / q + k * k) / a, 2 * (k * k - 1) / a, (1 - k / q + k * k) / a);
    }

    /** ... et moins bien les graves. */
    private static Filter highPass(int rate) {
        double k = Math.tan(Math.PI * 38.13547087602444 / rate);
        double q = .5003270373238773;
        double a = 1 + k / q + k * k;
        return new Filter(1, -2, 1, 2 * (k * k - 1) / a, (1 - k / q + k * k) / a);
    }

    private static final class Filter {
        private final double b0;
        private final double b1;
        private final double b2;
        private final double a1;
        private final double a2;
        private double z1;
        private double z2;

        Filter(double b0, double b1, double b2, double a1, double a2) {
            this.b0 = b0;
            this.b1 = b1;
            this.b2 = b2;
            this.a1 = a1;
            this.a2 = a2;
        }

        double next(double x) {
            double y = b0 * x + z1;
            z1 = b1 * x - a1 * y + z2;
            z2 = b2 * x - a2 * y;
            return y;
        }
    }
}
