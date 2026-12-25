import 'dart:math';

/// Réglage d'égaliseur tout prêt : des décibels à cinq hauteurs de son.
enum EqualizerPreset {
  flat('Neutre', [0, 0, 0, 0, 0]),
  bass('Basses', [6, 4, 0, 0, 0]),
  voice('Voix', [-3, 0, 3, 4, 1]),
  treble('Aigus', [0, 0, 0, 4, 6]),
  rock('Rock', [4, 2, -1, 2, 4]),
  electro('Électro', [5, 3, -1, 1, 4]),
  acoustic('Acoustique', [3, 1, 1, 2, 3]),
  soft('Doux', [-3, 0, 1, -1, -4]),
  custom('Perso', [0, 0, 0, 0, 0]);

  const EqualizerPreset(this.label, this._curve);
  final String label;
  final List<double> _curve;

  static const _hertz = [60, 230, 910, 3600, 14000];

  /// Gain à [hertz] : chaque téléphone a ses propres bandes.
  double gainAt(double hertz) {
    if (hertz <= _hertz.first) return _curve.first;
    for (var i = 1; i < _hertz.length; i++) {
      if (hertz <= _hertz[i]) {
        final part =
            log(hertz / _hertz[i - 1]) / log(_hertz[i] / _hertz[i - 1]);
        return _curve[i - 1] + (_curve[i] - _curve[i - 1]) * part;
      }
    }
    return _curve.last;
  }
}

/// Volume visé, en LUFS : celui des services de musique en ligne.
const targetLoudness = -14.0;

/// Correction en décibels d'un morceau mesuré à [loudness].
double levelGain(double loudness) =>
    (targetLoudness - loudness).clamp(-12.0, 6.0);

double decibelsToVolume(double decibels) =>
    pow(10, decibels / 20).toDouble().clamp(0.0, 1.0);
