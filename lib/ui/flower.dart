import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/sound_track.dart';

/// Les deux programmes graphiques, préparés une seule fois.
class FlowerShaders {
  FlowerShaders._(this.trace, this.show);

  final ui.FragmentProgram trace;
  final ui.FragmentProgram show;

  static Future<FlowerShaders?>? _loading;

  /// `null` si le téléphone ne sait pas les afficher.
  static Future<FlowerShaders?> load() => _loading ??= _load();

  static Future<FlowerShaders?> _load() async {
    try {
      return FlowerShaders._(
        await ui.FragmentProgram.fromAsset('shaders/fleur_trace.frag'),
        await ui.FragmentProgram.fromAsset('shaders/fleur.frag'),
      );
    } catch (e) {
      debugPrint('Visualizer : $e');
      return null;
    }
  }
}

/// Fleur : un kaléidoscope dont les pétales s'ouvrent avec la musique.
///
/// Comme sur les vieux lecteurs, chaque image reprend la précédente, la
/// déforme, puis reçoit de l'encre là où le son joue.
class Flower {
  Flower(FlowerShaders shaders)
    : _warp = shaders.trace.fragmentShader(),
      _show = shaders.show.fragmentShader();

  static const _side = 800;

  /// Moitié du dessin couvert par la trace, plus large que l'écran.
  static const _reach = 1.6;
  static const _step = 1 / 60;

  final ui.FragmentShader _warp;
  final ui.FragmentShader _show;
  ui.Image? _trace;
  double _at = 0;

  bool get ready => _trace != null;

  /// Fait avancer la trace jusqu'à l'instant [now], en secondes.
  void advance(SoundTrack track, double now) {
    if (_trace == null) {
      // Déjà fleurie à l'ouverture, même en pause.
      _at = now - 40 * _step;
    } else if (now < _at - 0.05 || now > _at + 0.5) {
      // Saut dans le morceau : la trace continue depuis le nouvel endroit.
      _at = now - _step;
    }
    // Un téléphone lent saute des étapes au lieu de prendre du retard.
    if (_trace != null && now - _at > 4 * _step) _at = now - 4 * _step;
    while (_at + _step <= now + 1e-6) {
      _at += _step;
      _draw(track, max(0, _at));
    }
  }

  void _draw(SoundTrack track, double t) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const side = _side * 1.0;
    const area = Rect.fromLTWH(0, 0, side, side);
    final old = _trace;
    if (old == null) {
      canvas.drawColor(const Color(0xFF000000), BlendMode.src);
    } else {
      _warp
        ..setFloat(0, side)
        ..setFloat(1, side)
        ..setFloat(2, t)
        ..setFloat(3, track.strength(Hit.kick, t))
        ..setImageSampler(0, old, filterQuality: FilterQuality.low);
      canvas.drawRect(area, Paint()..shader = _warp);
    }
    canvas.translate(side / 2, side / 2);
    canvas.scale(side / 2 / _reach);
    _ink(canvas, track, t);
    canvas.scale(1, -1);
    _ink(canvas, track, t);
    final picture = recorder.endRecording();
    _trace = picture.toImageSync(_side, _side);
    picture.dispose();
    old?.dispose();
  }

  /// Rouge : intensité. Vert : place dans la palette.
  static Color _color(double strength, double hue) =>
      Color.from(alpha: strength.clamp(0, 1), red: 0.92, green: hue, blue: 0);

  void _ink(Canvas canvas, SoundTrack track, double t) {
    final frame = (t * SoundTrack.rate).floor();
    final snare = track.strength(Hit.snare, t);
    final paint =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    // Un trait net dans un halo. L'encre s'ajoute à chaque image : un halo
    // plus dense finirait par tout remplir.
    void lines(double width, double strength, void Function() draw) {
      for (final (w, s) in const [(3.2, 0.015), (1.8, 0.05), (0.7, 0.4)]) {
        paint
          ..strokeWidth = width * w
          ..color = _color(strength * s, paint.color.g);
        draw();
      }
    }

    // La forme du son, le long du pétale ; la basse la renforce.
    final bass = 0.25 + track.bass(t);
    canvas.save();
    canvas.rotate(0.25 - sin(t * 0.3) * 0.2);
    final path = Path();
    var last = Offset.zero;
    for (var i = 0; i <= 48; i++) {
      final x = i / 48 * _reach;
      final w = min(1, x / 2 + 0.2) * (SoundTrack.waveSize - 1);
      final k = min(w.floor(), SoundTrack.waveSize - 2);
      final a = track.wave(frame, k);
      final y = (a + (track.wave(frame, k + 1) - a) * (w - k)) * 0.22;
      final p = Offset(x, y);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final middle = (last + p) / 2;
        path.quadraticBezierTo(last.dx, last.dy, middle.dx, middle.dy);
      }
      last = p;
    }
    for (final (w, s) in const [(0.07, 0.015), (0.036, 0.05), (0.013, 0.4)]) {
      canvas.drawPath(
        path,
        paint
          ..strokeWidth = w
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(_reach, 0),
            [
              for (var i = 0; i < 4; i++)
                _color(bass * s * exp(-i / 3 * _reach * 0.8), 0.1),
            ],
            const [0, 1 / 3, 2 / 3, 1],
          ),
      );
    }
    paint.shader = null;
    canvas.restore();

    // Une lueur par note d'accord.
    for (final c in track.chord(frame)) {
      final slot = c.note % 5;
      _glow(
        canvas,
        Offset.fromDirection(
          0.08 + (c.note - 48) / 90 % 0.4,
          0.24 + slot * 0.15,
        ),
        0.075,
        c.level * 0.35,
        0.35 + slot * 0.06,
      );
    }

    // La caisse claire : une onde qui s'ouvre depuis le cœur.
    if (snare > 0.1) {
      paint.color = _color(1, 0.8);
      lines(
        0.03,
        snare * snare * 0.8,
        () => canvas.drawCircle(Offset.zero, 0.15 + (1 - snare) * 0.8, paint),
      );
    }

    // La mélodie : une tache vive, plus loin du cœur quand elle monte.
    final melody = track.melody(t);
    if (melody > 0.12) {
      final note = ((track.melodyPoint(t).note - 62) / 30).clamp(0, 1);
      final at = Offset(0.3 + note * 0.5, 0.12 + 0.1 * sin(t));
      _glow(canvas, at, 0.1, melody * 0.6, 0.62);
    }
  }

  void _glow(
    Canvas canvas,
    Offset at,
    double radius,
    double level,
    double hue,
  ) => canvas.drawCircle(
    at,
    radius,
    Paint()
      ..shader = ui.Gradient.radial(
        at,
        radius,
        [_color(level, hue), _color(level * 0.1, hue), _color(0, hue)],
        const [0, 0.45, 1],
      ),
  );

  /// Moitié du petit côté : tout l'écran reste dans la partie dessinée.
  static double zoomFor(Size size) =>
      min(1, _reach * 0.97 * size.shortestSide / size.longestSide);

  /// Affiche la fleur dans [size].
  void paint(Canvas canvas, Size size) {
    final trace = _trace;
    if (trace == null) return;
    _show
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, _at)
      ..setFloat(3, zoomFor(size))
      ..setImageSampler(0, trace, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = _show);
  }

  void dispose() {
    _trace?.dispose();
    _trace = null;
    _warp.dispose();
    _show.dispose();
  }
}

class FlowerPainter extends CustomPainter {
  const FlowerPainter(this.flower, {super.repaint});
  final Flower flower;

  @override
  void paint(Canvas canvas, Size size) => flower.paint(canvas, size);

  @override
  bool shouldRepaint(FlowerPainter old) => old.flower != flower;
}
