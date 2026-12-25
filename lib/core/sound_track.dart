import 'dart:math';
import 'dart:typed_data';

/// Attaques reconnues par l'analyse.
enum Hit {
  kick(1),
  snare(2),
  cymbal(4);

  const Hit(this.bit);
  final int bit;
}

typedef SoundNote = ({int note, double level, double pan});

/// Ce que joue chaque famille d'instruments au fil d'un morceau.
///
/// Rempli par `SoundAnalyzer.java`, qui décrit le contenu d'une image. Tout se
/// lit pour un instant donné : reculer ou mettre en pause ne change rien.
class SoundTrack {
  SoundTrack(this.first) : end = first;

  static const rate = 50;
  static const chordSize = 5;
  static const waveSize = 32;
  static const frameSize = 8 + chordSize * 3 + waveSize;

  /// Première image connue, et image qui suit la dernière.
  final int first;
  int end;
  Uint8List _data = Uint8List(frameSize * rate * 60);

  void add(int at, Uint8List frames) {
    if (at != end) return;
    final from = (end - first) * frameSize;
    if (from + frames.length > _data.length) {
      _data = Uint8List((from + frames.length) * 2)..setAll(0, _data);
    }
    _data.setAll(from, frames);
    end += frames.length ~/ frameSize;
  }

  bool has(int frame) => frame >= first && frame < end;

  int _byte(int frame, int offset) =>
      has(frame) ? _data[(frame - first) * frameSize + offset] : 0;

  bool hit(Hit kind, int frame) => _byte(frame, 0) & kind.bit != 0;

  /// Nombre de coups, pour changer de dessin à chacun. Reboucle à 256.
  int count(Hit kind, double t) =>
      _byte((t * rate).floor(), kind == Hit.snare ? 1 : 2);

  /// 1 au moment du coup, puis baisse ; [fade] est la part gardée en 1/60 s.
  double strength(Hit kind, double t, {double fade = 0.89}) {
    final now = (t * rate).floor();
    for (var f = now; f > now - rate; f--) {
      if (hit(kind, f)) return pow(fade, (t - f / rate) * 60).toDouble();
    }
    return 0;
  }

  /// Image du dernier coup, 0 s'il date de plus d'une seconde. Sert de numéro
  /// au hasard : le même coup donne toujours le même dessin.
  int lastHit(Hit kind, double t) {
    final now = (t * rate).floor();
    for (var f = now; f > now - rate; f--) {
      if (hit(kind, f)) return f;
    }
    return 0;
  }

  double _smooth(int offset, double t) {
    final f = (t * rate).floor();
    final a = _byte(f, offset) / 255;
    if (!has(f + 1)) return a;
    return a + (_byte(f + 1, offset) / 255 - a) * (t * rate - f);
  }

  double bass(double t) => _smooth(3, t);
  int bassNote(int frame) => _byte(frame, 4);
  double melody(double t) => _smooth(5, t);
  double melodyLevel(int frame) => _byte(frame, 5) / 255;
  int melodyNote(int frame) => _byte(frame, 6);

  /// Note et place de la mélodie, adoucies pour un point qui glisse.
  ({double note, double pan}) melodyPoint(double t) {
    final now = (t * rate).floor();
    var note = 0.0;
    var pan = 0.0;
    var total = 0.0;
    for (var i = 0; i < 9; i++) {
      final f = now - i;
      if (!has(f)) break;
      // La plus ancienne sort en douceur quand le temps avance.
      final weight =
          i == 8 ? 1 - (t * rate - now) : (i == 0 ? t * rate - now : 1);
      note += _byte(f, 6) * weight;
      pan += (_byte(f, 7) / 127.5 - 1) * weight;
      total += weight;
    }
    if (total < 0.01) {
      return (note: _byte(now, 6).toDouble(), pan: _byte(now, 7) / 127.5 - 1);
    }
    return (note: note / total, pan: pan / total);
  }

  Iterable<SoundNote> chord(int frame) sync* {
    for (var i = 0; i < chordSize; i++) {
      final note = _byte(frame, 8 + i * 3);
      if (note == 0) return;
      yield (
        note: note,
        level: _byte(frame, 9 + i * 3) / 255,
        pan: _byte(frame, 10 + i * 3) / 127.5 - 1,
      );
    }
  }

  /// Point [i] de la forme du son, de -1 à 1.
  double wave(int frame, int i) =>
      has(frame) ? _byte(frame, 8 + chordSize * 3 + i) / 127.5 - 1 : 0;
}
