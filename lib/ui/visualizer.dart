import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'cover.dart';
import 'cover_colors.dart';
import 'services.dart';
import 'visualizer_painter.dart';

/// Pochette de la page de lecture, ou visualizer à sa place.
///
/// Toucher passe de l'un à l'autre ; glisser de côté change de visualizer.
class VisualizerCover extends StatelessWidget {
  const VisualizerCover({super.key, required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) {
    final setting = Services.of(context).visualizer;
    final cover = Cover(song: song, large: true, radius: 20);
    return ListenableBuilder(
      listenable: setting,
      builder:
          (context, _) => Semantics(
            button: true,
            label:
                setting.on
                    ? 'Visualizer ${setting.style.label}, voir la pochette'
                    : 'Pochette, voir le visualizer',
            child: GestureDetector(
              key: const Key('cover'),
              onTap: setting.toggle,
              onHorizontalDragEnd:
                  setting.on
                      ? (d) {
                        final speed = d.primaryVelocity ?? 0;
                        if (speed.abs() > 100) setting.move(speed < 0 ? 1 : -1);
                      }
                      : null,
              child:
                  setting.on
                      ? Stack(
                        fit: StackFit.expand,
                        children: [cover, _Visualizer(song: song)],
                      )
                      : cover,
            ),
          ),
    );
  }
}

class _Visualizer extends StatefulWidget {
  const _Visualizer({required this.song});
  final Song song;

  @override
  State<_Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<_Visualizer>
    with SingleTickerProviderStateMixin {
  late final _services = Services.of(context);
  late final _playback = _services.playback;
  late final _sound = _services.sound;
  late final _setting = _services.visualizer;
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  final _frame = ValueNotifier(0);
  late final Listenable _repaint = Listenable.merge([
    _frame,
    _playback.position,
    _sound,
  ]);

  List<Color> _colors = defaultColors;
  bool _showName = true;
  Timer? _nameTimer;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      _follow();
      _frame.value++;
    });
    _playback.addListener(_onPlayback);
    // Reculer pendant une pause demande aussi une autre partie du morceau.
    _playback.position.addListener(_follow);
    _lifecycle = AppLifecycleListener(onResume: _follow);
    _setting.addListener(_name);
    _services.covers.addListener(_loadColors);
    _loadColors();
    _name();
    _follow();
    _onPlayback();
  }

  @override
  void didUpdateWidget(_Visualizer old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id ||
        old.song.modified != widget.song.modified) {
      _loadColors();
    }
  }

  @override
  void dispose() {
    _playback.removeListener(_onPlayback);
    _playback.position.removeListener(_follow);
    _setting.removeListener(_name);
    _services.covers.removeListener(_loadColors);
    _nameTimer?.cancel();
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.dispose();
    _sound.stop();
    super.dispose();
  }

  void _follow() {
    // Écran éteint ou app cachée : rien à dessiner, donc rien à analyser.
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      return;
    }
    final song = _playback.current;
    if (song != null) _sound.follow(song, _playback.now);
  }

  /// En pause, l'image reste figée et ne consomme rien.
  void _onPlayback() {
    if (_playback.playing == _ticker.isActive) return;
    _playback.playing ? _ticker.start() : _ticker.stop();
  }

  void _name() {
    _nameTimer?.cancel();
    _nameTimer = Timer(
      const Duration(milliseconds: 1600),
      () => setState(() => _showName = false),
    );
    if (!_showName) setState(() => _showName = true);
  }

  Future<void> _loadColors() async {
    final song = widget.song;
    final colors = await coverColors(
      await _services.covers.path(song, large: false),
    );
    if (mounted && song.id == widget.song.id) setState(() => _colors = colors);
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: ListenableBuilder(
      listenable: Listenable.merge([_sound, _setting]),
      builder: (context, _) {
        final track = _sound.track;
        final ready = track != null && track.end > track.first;
        return Stack(
          fit: StackFit.expand,
          children: [
            // La pochette reste visible le temps des premières images.
            if (ready)
              RepaintBoundary(
                child: CustomPaint(
                  painter: VisualizerPainter(
                    style: _setting.style,
                    track: track,
                    time: () => _playback.now.inMicroseconds / 1e6,
                    colors: _colors,
                    repaint: _repaint,
                  ),
                ),
              ),
            if (_sound.failed)
              const _Label('Pas de visualizer pour ce morceau')
            else
              AnimatedOpacity(
                opacity: _showName ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: _Label(_setting.style.label),
              ),
          ],
        );
      },
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white)),
    ),
  );
}
