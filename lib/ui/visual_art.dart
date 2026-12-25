import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/sound_track.dart';
import '../core/visual_scene.dart';
import 'flower.dart';

/// Un visualizer qui avance avec la musique, par pas de 1/60 s.
abstract class VisualArt {
  /// `null` si le téléphone ne sait pas l'afficher.
  static Future<VisualArt?> load(VisualScene scene) async {
    if (scene == VisualScene.fleur) {
      final shaders = await FlowerShaders.load();
      return shaders == null ? null : Flower(shaders);
    }
    final shaders = await SceneShaders.load(scene);
    return shaders == null ? null : SceneArt(scene, shaders);
  }

  static const stepTime = 1 / 60;

  @protected
  double time = 0;

  bool get ready;

  @protected
  void step(SoundTrack track, double t);

  void paint(Canvas canvas, Size size);
  void dispose();

  /// Fait avancer le dessin jusqu'à l'instant [now], en secondes.
  void advance(SoundTrack track, double now) {
    if (!ready) {
      // Déjà dessiné à l'ouverture, même en pause.
      time = now - 40 * stepTime;
    } else if (now < time - 0.05 || now > time + 0.5) {
      // Saut dans le morceau : la trace continue depuis le nouvel endroit.
      time = now - stepTime;
    }
    // Un téléphone lent saute des étapes au lieu de prendre du retard.
    if (ready && now - time > 4 * stepTime) time = now - 4 * stepTime;
    while (time + stepTime <= now + 1e-6) {
      time += stepTime;
      step(track, max(0, time));
    }
  }
}

class ArtPainter extends CustomPainter {
  const ArtPainter(this.art, {super.repaint});
  final VisualArt art;

  @override
  void paint(Canvas canvas, Size size) => art.paint(canvas, size);

  @override
  bool shouldRepaint(ArtPainter old) => old.art != art;
}

/// Programmes d'une scène, préparés une seule fois.
class SceneShaders {
  SceneShaders._(this.draw, this.show, this.flipped);

  final ui.FragmentProgram draw;
  final ui.FragmentProgram show;

  /// Ce téléphone retourne les images relues par un programme graphique.
  final bool flipped;

  static final _loading = <VisualScene, Future<SceneShaders?>>{};
  static Future<bool>? _flip;

  static Future<SceneShaders?> load(VisualScene scene) =>
      _loading[scene] ??= _load(scene);

  static Future<SceneShaders?> _load(VisualScene scene) async {
    try {
      return SceneShaders._(
        await ui.FragmentProgram.fromAsset('shaders/${scene.name}.frag'),
        await ui.FragmentProgram.fromAsset('shaders/palette.frag'),
        await (_flip ??= _isFlipped()),
      );
    } catch (e) {
      debugPrint('Visualizer ${scene.name} : $e');
      return null;
    }
  }

  /// Recopie une image blanche en haut et noire en bas, puis compare.
  static Future<bool> _isFlipped() async {
    const side = 8.0;
    const area = Rect.fromLTWH(0, 0, side, side);
    ui.Image render(void Function(Canvas) draw) {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder));
      final picture = recorder.endRecording();
      final image = picture.toImageSync(side.toInt(), side.toInt());
      picture.dispose();
      return image;
    }

    Future<int> top(ui.Image image) async =>
        (await image.toByteData())!.getUint8(0);

    final program = await ui.FragmentProgram.fromAsset('shaders/copie.frag');
    final model = render((canvas) {
      canvas.drawColor(Colors.black, BlendMode.src);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, side, side / 2),
        Paint()..color = Colors.white,
      );
    });
    final shader =
        program.fragmentShader()
          ..setFloat(0, side)
          ..setFloat(1, side)
          ..setImageSampler(0, model);
    final copy = render(
      (canvas) => canvas.drawRect(area, Paint()..shader = shader),
    );
    final flipped = (await top(model) > 127) != (await top(copy) > 127);
    model.dispose();
    copy.dispose();
    shader.dispose();
    return flipped;
  }
}

/// Une scène écrite dans `shaders/`, avec ce que joue la musique en entrée.
class SceneArt extends VisualArt {
  SceneArt(this.scene, SceneShaders shaders)
    : _draw = shaders.draw.fragmentShader(),
      _show = shaders.show.fragmentShader(),
      _flip = shaders.flipped ? 1 : 0;

  static const _side = 800;
  static const _reach = 1.6;
  static const _bands = SoundTrack.waveSize;

  final VisualScene scene;
  final ui.FragmentShader _draw;
  final ui.FragmentShader _show;
  final double _flip;
  ui.Image? _trace;
  ui.Image? _sound;
  double _drive = 0;
  double _melodyNote = 0.5;
  final _levels = List.filled(_bands, 0.0);

  /// Chaque note d'accord garde sa place, pour que sa lumière ne saute pas.
  final _slots = List.generate(5, (_) => _Slot());

  @override
  bool get ready => _sound != null;

  @override
  void step(SoundTrack track, double t) {
    _follow(track, t);
    _drawSound(track, (t * SoundTrack.rate).floor());
    _set(track, t);
    if (!scene.trace) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final old = _trace ?? _black();
    const side = _side * 1.0;
    _draw
      ..setFloat(0, side)
      ..setFloat(1, side)
      ..setImageSampler(0, old, filterQuality: FilterQuality.low);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, side, side),
      Paint()..shader = _draw,
    );
    final picture = recorder.endRecording();
    _trace = picture.toImageSync(_side, _side);
    picture.dispose();
    old.dispose();
  }

  static ui.Image _black() {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.black, BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(4, 4);
    picture.dispose();
    return image;
  }

  void _follow(SoundTrack track, double t) {
    final notes = [...track.chord((t * SoundTrack.rate).floor())];
    for (final slot in _slots) {
      final level =
          notes.where((c) => c.note == slot.note).firstOrNull?.level ?? 0;
      slot.level += (level - slot.level) * 0.16;
    }
    for (final c in notes) {
      if (_slots.any((s) => s.note == c.note)) continue;
      final free = _slots.reduce((a, b) => a.level <= b.level ? a : b);
      if (free.level < 0.15) {
        free
          ..note = c.note
          ..pan = c.pan;
      }
    }
    final height = ((track.melodyPoint(t).note - 62) / 30).clamp(0.0, 1.0);
    _melodyNote += (height - _melodyNote) * 0.18;
    // Repart de zéro avant de perdre en précision.
    _drive =
        (_drive +
            (0.25 + track.strength(Hit.kick, t) * 1.1 + track.bass(t) * 0.3) *
                VisualArt.stepTime) %
        1000;

    // Des fréquences reconstruites à partir de ce que joue chaque instrument.
    final kick = track.strength(Hit.kick, t);
    final snare = track.strength(Hit.snare, t);
    final cymbal = track.strength(Hit.cymbal, t, fade: 0.84);
    final peaks = [
      (0.03, 0.07, max(kick, track.bass(t))),
      for (final c in notes) (0.15 + (c.note - 48) / 36 * 0.4, 0.035, c.level),
      (0.4 + _melodyNote * 0.35, 0.045, track.melody(t)),
      (0.7, 0.11, snare * 0.7),
      (0.93, 0.07, cymbal * 0.7),
    ];
    for (var i = 0; i < _bands; i++) {
      final x = i / (_bands - 1);
      var level = 0.0;
      for (final (at, width, height) in peaks) {
        final d = (x - at) / width;
        level = max(level, height * exp(-d * d));
      }
      _levels[i] = max(level, _levels[i] * 0.9);
    }
  }

  /// Deux lignes : la forme du son, puis les fréquences.
  void _drawSound(SoundTrack track, int frame) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..isAntiAlias = false;
    void dot(int x, double y, double level) => canvas.drawRect(
      Rect.fromLTWH(x * 1.0, y, 1, 2),
      paint
        ..color = Color.from(
          alpha: 1,
          red: level.clamp(0, 1),
          green: 0,
          blue: 0,
        ),
    );
    for (var i = 0; i < _bands; i++) {
      dot(i, 0, track.wave(frame, i) / 2 + 0.5);
      dot(i, 2, _levels[i]);
    }
    final picture = recorder.endRecording();
    final old = _sound;
    _sound = picture.toImageSync(_bands, 4);
    picture.dispose();
    old?.dispose();
  }

  /// Dans l'ordre de `commun.glsl`, après la taille.
  void _set(SoundTrack track, double t) {
    final values = [
      t,
      track.strength(Hit.kick, t),
      track.strength(Hit.snare, t),
      track.strength(Hit.cymbal, t, fade: 0.84),
      track.bass(t),
      track.melody(t),
      _melodyNote,
      for (final kind in Hit.values) track.lastHit(kind, t) % 100.0,
      _drive,
      _flip,
      for (final s in _slots) ...[
        ((s.note - 48) / 36).clamp(0.0, 1.0),
        s.level,
        s.pan,
      ],
    ];
    for (final (i, v) in values.indexed) {
      _draw.setFloat(i + 2, v);
    }
    _draw.setImageSampler(1, _sound!, filterQuality: FilterQuality.low);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sound = _sound;
    if (sound == null) return;
    final area = Offset.zero & size;
    if (!scene.trace) {
      _draw
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setImageSampler(0, sound);
      canvas.drawRect(area, Paint()..shader = _draw);
      return;
    }
    final trace = _trace;
    if (trace == null) return;
    // Tout l'écran reste dans la partie dessinée.
    final zoom = min(1, _reach * 0.97 * size.shortestSide / size.longestSide);
    final values = [
      size.width,
      size.height,
      time,
      zoom,
      scene.fold,
      scene.palette,
      scene.spread,
      _flip,
    ];
    for (final (i, v) in values.indexed) {
      _show.setFloat(i, v.toDouble());
    }
    _show.setImageSampler(0, trace, filterQuality: FilterQuality.low);
    canvas.drawRect(area, Paint()..shader = _show);
  }

  @override
  void dispose() {
    _trace?.dispose();
    _sound?.dispose();
    _trace = _sound = null;
    _draw.dispose();
    _show.dispose();
  }
}

class _Slot {
  int note = 60;
  double level = 0;
  double pan = 0;
}
