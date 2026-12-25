package fr.pickles.jtmp3.natif;

import android.media.audiofx.Equalizer;
import android.media.audiofx.LoudnessEnhancer;
import android.util.Log;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Égaliseur et renfort de volume du téléphone, posés sur la lecture en cours.
 * Un refus du téléphone n'empêche jamais la musique de jouer.
 */
final class Effects {
    private int session = -1;
    private Equalizer equalizer;
    private LoudnessEnhancer enhancer;

    /** Bandes réglables, ou {@code null} si le téléphone n'a pas d'égaliseur. */
    Map<String, Object> info(int id) {
        open(id);
        if (equalizer == null) return null;
        try {
            List<Double> bands = new ArrayList<>();
            for (short i = 0; i < equalizer.getNumberOfBands(); i++) {
                bands.add(equalizer.getCenterFreq(i) / 1000.0);
            }
            short[] range = equalizer.getBandLevelRange();
            Map<String, Object> out = new HashMap<>();
            out.put("bands", bands);
            out.put("min", range[0] / 100.0);
            out.put("max", range[1] / 100.0);
            return out;
        } catch (RuntimeException e) {
            Log.w("jtmp3", "Égaliseur", e);
            return null;
        }
    }

    void apply(int id, List<Double> gains, double boost) {
        open(id);
        try {
            if (equalizer != null) {
                for (short i = 0; i < Math.min(gains.size(), equalizer.getNumberOfBands()); i++) {
                    equalizer.setBandLevel(i, (short) Math.round(gains.get(i) * 100));
                }
                equalizer.setEnabled(!gains.isEmpty());
            }
        } catch (RuntimeException e) {
            Log.w("jtmp3", "Égaliseur", e);
        }
        try {
            if (enhancer != null) {
                enhancer.setTargetGain((int) Math.round(boost * 100));
                enhancer.setEnabled(boost > 0);
            }
        } catch (RuntimeException e) {
            Log.w("jtmp3", "Volume", e);
        }
    }

    private void open(int id) {
        if (id == session) return;
        close();
        session = id;
        try {
            equalizer = new Equalizer(0, id);
        } catch (RuntimeException e) {
            Log.w("jtmp3", "Égaliseur indisponible", e);
        }
        try {
            enhancer = new LoudnessEnhancer(id);
        } catch (RuntimeException e) {
            Log.w("jtmp3", "Renfort de volume indisponible", e);
        }
    }

    void close() {
        if (equalizer != null) equalizer.release();
        if (enhancer != null) enhancer.release();
        equalizer = null;
        enhancer = null;
        session = -1;
    }
}
