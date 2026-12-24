import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/sound_track.dart';
import '../data/visualizer_setting.dart';

const _background = Color(0xFF0B1417);
const _kick = Color(0xFFFF6B4A);
const _bass = Color(0xFF9A6BFF);
const _snare = Color(0xFFFFD166);
const _chord = Color(0xFF38A3E0);
const _melody = Color(0xFFFF8AC4);
const _cymbal = Color(0xFFD8F7F0);
const _turn = 2 * pi;

Color _fade(Color color, double alpha) =>
    color.withValues(alpha: alpha.clamp(0, 1));

double _between(double v, double low, double high) =>
    ((v - low) / (high - low)).clamp(0, 1);

/// Dessine l'instant [time] du morceau, en secondes. Une couleur par famille
/// d'instruments, sauf la spirale qui prend celles de la pochette.
class VisualizerPainter extends CustomPainter {
  VisualizerPainter({
    required this.style,
    required this.track,
    required this.time,
    required this.colors,
    super.repaint,
  });

  final VisualizerStyle style;
  final SoundTrack track;
  final double Function() time;
  final List<Color> colors;

  final _fill = Paint();
  final _line =
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final t = max(0.0, time());
    final w = size.shortestSide;
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(_background, BlendMode.src);
    switch (style) {
      case VisualizerStyle.score:
        _score(canvas, w, t);
      case VisualizerStyle.stage:
        _stage(canvas, w, t);
      case VisualizerStyle.system:
        _system(canvas, w, t);
      case VisualizerStyle.spiral:
        _spiral(canvas, w, t);
    }
  }

  void _disc(Canvas canvas, double x, double y, double radius, Color color) {
    if (radius <= 0 || color.a == 0) return;
    canvas.drawCircle(Offset(x, y), radius, _fill..color = color);
  }

  /// Les notes défilent vers la gauche, la batterie en bas.
  void _score(Canvas canvas, double w, double t) {
    const seconds = 4.2;
    final now = t * SoundTrack.rate;
    final step = w * 0.88 / (seconds * SoundTrack.rate);
    final head = w * 0.9;
    double y(num note) => w * (0.74 - (note - 28) / 67 * 0.68);
    for (var n = 36; n < 96; n += 12) {
      canvas.drawRect(
        Rect.fromLTWH(0, y(n), w, 1),
        _fill..color = const Color(0x0CFFFFFF),
      );
    }

    // Une note tenue est dessinée d'un seul trait.
    void bars(
      Color color,
      double height,
      Map<int, double> Function(int frame) notes,
    ) {
      final open = <int, (int, double)>{};
      void close(int note, int to) {
        final (from, level) = open.remove(note)!;
        final right = head - (now - to) * step;
        final left = max(-w * 0.05, head - (now - from) * step);
        // Les traits trop courts sont du bruit.
        if (to - from < 3 && to < now.floor()) return;
        final age = 1 - (now - to) / (seconds * SoundTrack.rate) * 0.85;
        canvas.drawRRect(
          RRect.fromLTRBR(
            left,
            y(note) - height / 2,
            max(left + 1, min(right, head)),
            y(note) + height / 2,
            Radius.circular(height / 2),
          ),
          _fill..color = _fade(color, age * (0.35 + level * 0.65)),
        );
      }

      final last = now.floor() + 1;
      for (var f = last - (seconds * SoundTrack.rate).ceil(); f <= last; f++) {
        final playing = f == last ? const <int, double>{} : notes(f);
        for (final note in [...open.keys]) {
          if (!playing.containsKey(note)) close(note, f);
        }
        playing.forEach((note, level) {
          final known = open[note];
          open[note] = (known?.$1 ?? f, max(known?.$2 ?? 0, level));
        });
      }
    }

    bars(
      _chord,
      w * 0.014,
      (f) => {for (final c in track.chord(f)) c.note: c.level * 0.8},
    );
    bars(
      _bass,
      w * 0.028,
      (f) =>
          track.bass(f / SoundTrack.rate) > 0.2
              ? {track.bassNote(f): track.bass(f / SoundTrack.rate)}
              : const {},
    );
    bars(
      _melody,
      w * 0.024,
      (f) =>
          track.melodyLevel(f) > 0.35
              ? {track.melodyNote(f): track.melodyLevel(f)}
              : const {},
    );

    for (var f = now.floor(); f > now - seconds * SoundTrack.rate; f--) {
      final x = head - (now - f) * step;
      final age = 1 - (now - f) / (seconds * SoundTrack.rate) * 0.85;
      // Le coup gonfle en passant la ligne.
      final pop = 1 + 0.9 * pow(0.8, now - f);
      if (track.hit(Hit.kick, f)) {
        _disc(canvas, x, w * 0.94, w * 0.021 * pop, _fade(_kick, age));
      }
      if (track.hit(Hit.snare, f)) {
        _disc(canvas, x, w * 0.875, w * 0.016 * pop, _fade(_snare, age));
      }
      if (track.hit(Hit.cymbal, f)) {
        _disc(canvas, x, w * 0.82, w * 0.008 * pop, _fade(_cymbal, age));
      }
    }
    canvas.drawRect(
      Rect.fromLTWH(head, w * 0.04, max(1, w * 0.003), w * 0.93),
      _fill..color = const Color(0x55FFFFFF),
    );
  }

  /// Chaque son à sa place, de gauche à droite et du grave à l'aigu.
  void _stage(Canvas canvas, double w, double t) {
    double x(double pan) => w * (0.5 + (pan * 1.6).clamp(-1, 1) * 0.4);
    double y(double note) => w * (0.78 - (note - 48) / 48 * 0.68);
    final kick = track.strength(Hit.kick, t);
    final snare = track.strength(Hit.snare, t);
    final bass = track.bass(t);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, w * 0.9),
        width: w * (0.4 + kick * 0.56),
        height: w * (0.06 + kick * 0.1),
      ),
      _fill..color = _fade(_kick, 0.15 + kick * 0.6),
    );
    if (snare > 0.05) {
      for (var i = 0; i < 3; i++) {
        canvas.drawArc(
          Rect.fromCircle(
            center: Offset(w / 2, w * 0.88),
            radius: w * (0.2 + (1 - snare) * 0.5 - i * 0.035),
          ),
          pi,
          pi,
          false,
          _line
            ..color = _fade(_snare, snare * (1 - i * 0.35))
            ..strokeWidth = w * 0.012 * snare,
        );
      }
    }
    _wave(canvas, w, w * 0.82, t, bass);

    final now = (t * SoundTrack.rate).floor();
    for (final c in track.chord(now)) {
      final at = Offset(x(c.pan), y(c.note.toDouble()));
      _disc(canvas, at.dx, at.dy, w * 0.08 * c.level, _fade(_chord, 0.15));
      _disc(canvas, at.dx, at.dy, w * 0.05 * c.level, _fade(_chord, c.level));
    }
    _comet(canvas, w, t, (p, _) => Offset(x(p.pan), y(p.note)), w * 0.055);
    _dust(canvas, w, t, 0.24);
  }

  /// La basse, corde qui ondule ; plus la note est aiguë, plus elle est serrée.
  void _wave(Canvas canvas, double w, double y, double t, double level) {
    final note = track.bassNote((t * SoundTrack.rate).floor());
    final waves = 1 + max(0, note - 28) * 0.12;
    final path = Path();
    for (var i = 0; i <= 80; i++) {
      final dy = sin(i / 80 * _turn * waves + t * 7) * w * 0.04 * level;
      i == 0 ? path.moveTo(0, y + dy) : path.lineTo(i / 80 * w, y + dy);
    }
    canvas.drawPath(
      path,
      _line
        ..color = _fade(_bass, 0.3 + level * 0.7)
        ..strokeWidth = w * (0.006 + 0.02 * level),
    );
  }

  /// La mélodie : un point brillant et sa traîne.
  void _comet(
    Canvas canvas,
    double w,
    double t,
    Offset Function(({double note, double pan}) point, double at) place,
    double radius,
  ) {
    for (var i = 16; i >= 0; i--) {
      final at = t - i * 0.02;
      final level = track.melody(at);
      if (at < 0 || level < 0.12) continue;
      final p = place(track.melodyPoint(at), at);
      final near = 1 - i / 17;
      _disc(
        canvas,
        p.dx,
        p.dy,
        radius * level * (0.35 + near * 0.65),
        _fade(_melody, i == 0 ? 1 : near * near * 0.3),
      );
      if (i == 0) {
        _disc(canvas, p.dx, p.dy, radius * 0.4 * level, Colors.white);
      }
    }
  }

  /// Les cymbales : une poussière claire, ailleurs à chaque coup.
  void _dust(Canvas canvas, double w, double t, double height) {
    final level = track.strength(Hit.cymbal, t, fade: 0.87);
    if (level < 0.03) return;
    final n = track.count(Hit.cymbal, t);
    for (var i = 0; i < 24; i++) {
      _disc(
        canvas,
        (i * 0.618 + n * 0.23) % 1 * w,
        (i * 0.37 + n * 0.41) % 1 * w * height,
        w * 0.008 * level,
        _fade(_cymbal, level),
      );
    }
  }

  /// La grosse caisse au centre, les autres en orbite.
  void _system(Canvas canvas, double w, double t) {
    final kick = track.strength(Hit.kick, t);
    final snare = track.strength(Hit.snare, t);
    final cymbal = track.strength(Hit.cymbal, t, fade: 0.87);
    final bass = track.bass(t);
    final now = (t * SoundTrack.rate).floor();
    canvas.save();
    canvas.translate(w / 2, w / 2);
    _disc(canvas, 0, 0, w * (0.1 + kick * 0.09), _fade(_kick, 0.2));
    _disc(canvas, 0, 0, w * (0.07 + kick * 0.07), _kick);

    final lobes = 3 + track.bassNote(now) % 7;
    final ring = Path();
    for (var i = 0; i < 120; i++) {
      final a = i / 120 * _turn;
      final r = w * (0.18 + 0.028 * bass * sin(a * lobes + t * 6));
      final p = Offset(cos(a) * r, sin(a) * r);
      i == 0 ? ring.moveTo(p.dx, p.dy) : ring.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      ring..close(),
      _line
        ..color = _fade(_bass, 0.35 + bass * 0.65)
        ..strokeWidth = w * (0.006 + bass * 0.018),
    );

    if (snare > 0.05) {
      final turn = track.count(Hit.snare, t) * 0.3;
      _line
        ..color = _fade(_snare, snare)
        ..strokeWidth = w * 0.01;
      for (var i = 0; i < 16; i++) {
        final d = Offset.fromDirection(i / 16 * _turn + turn);
        final r = w * (0.24 + (1 - snare) * 0.1);
        canvas.drawLine(d * r, d * (r + w * 0.07 * snare), _line);
      }
    }
    for (final c in track.chord(now)) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: w * 0.36),
        c.note % 12 / 12 * _turn - pi / 2 - 0.2,
        0.4,
        false,
        _line
          ..color = _fade(_chord, c.level)
          ..strokeWidth = w * 0.03 * c.level,
      );
    }
    _comet(
      canvas,
      w,
      t,
      (p, at) => Offset.fromDirection(
        at * 1.3,
        w * (0.22 + _between(p.note, 60, 95) * 0.2),
      ),
      w * 0.032,
    );
    final n = track.count(Hit.cymbal, t);
    for (var i = 0; i < 26; i++) {
      final p = Offset.fromDirection(
        i * 2.4 + n * 1.7,
        w * (0.44 + i % 5 * 0.012),
      );
      _disc(canvas, p.dx, p.dy, w * 0.007 * cymbal, _fade(_cymbal, cymbal));
    }
    canvas.restore();
  }

  /// La forme du son tourne au centre et s'éloigne en grandissant.
  void _spiral(Canvas canvas, double w, double t) {
    const rings = 44;
    const gap = 1 / 30;
    final head = (t / gap).floor();
    canvas.save();
    canvas.translate(w / 2, w / 2);
    // Couleurs pleines : la transparence ferait des taches aux croisements.
    // Du plus ancien, au bord, au plus récent, au centre.
    for (var i = rings; i >= 0; i--) {
      final at = (head - i) * gap;
      if (at < 0) continue;
      final age = t - at;
      final frame = (at * SoundTrack.rate).round();
      if (!track.has(frame)) continue;
      final bass = track.bass(at);
      final scale = exp(age * 1.45) * (1 + 0.05 * track.strength(Hit.kick, t));
      final alpha = pow(1 - age / (rings * gap + gap), 0.85).toDouble();
      for (var arm = 0; arm < 3; arm++) {
        final start = -at * 0.5 + age * 1.5 + arm * _turn / 3;
        final path = Path();
        for (var k = 0; k < SoundTrack.waveSize; k++) {
          final part = k / (SoundTrack.waveSize - 1);
          // Les trois bras se rejoignent.
          final r =
              w *
              scale *
              (0.1 +
                  0.07 * bass +
                  track.wave(frame, k) * 0.1 * sqrt(sin(part * pi).abs()));
          final p = Offset.fromDirection(start + part * _turn / 3, r);
          k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          path,
          _line
            ..color =
                Color.lerp(_background, _palette(at * 0.12 + arm / 3), alpha)!
            ..strokeWidth = w * 0.017 * scale,
        );
      }
    }
    canvas.restore();
  }

  Color _palette(double at) {
    final p = at % 1 * colors.length;
    return Color.lerp(
      colors[p.floor() % colors.length],
      colors[(p.floor() + 1) % colors.length],
      p % 1,
    )!;
  }

  @override
  bool shouldRepaint(VisualizerPainter old) =>
      old.style != style || old.track != track || old.colors != colors;
}
