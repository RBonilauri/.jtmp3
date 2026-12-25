import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'cover.dart';
import 'screen.dart';
import 'scene_sheet.dart';
import 'services.dart';
import 'visual_art.dart';

/// Pochette de la page de lecture, ou visualizer à sa place.
///
/// Toucher passe de l'un à l'autre.
class VisualizerCover extends StatelessWidget {
  const VisualizerCover({super.key, required this.song});
  final Song song;

  static Widget _button(String tooltip, IconData icon, VoidCallback onTap) =>
      IconButton(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0x80000000),
          foregroundColor: Colors.white,
        ),
        onPressed: onTap,
        icon: Icon(icon),
      );

  @override
  Widget build(BuildContext context) {
    final setting = Services.of(context).visualizer;
    final cover = Cover(song: song, large: true, radius: 20);
    return ValueListenableBuilder(
      valueListenable: setting,
      builder:
          (context, on, _) => Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: true,
                label:
                    on
                        ? 'Visualizer, voir la pochette'
                        : 'Pochette, voir le visualizer',
                child: GestureDetector(
                  key: const Key('cover'),
                  onTap: setting.toggle,
                  child:
                      on
                          ? Stack(
                            fit: StackFit.expand,
                            children: [
                              cover,
                              ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: const Visualizer(),
                              ),
                            ],
                          )
                          : cover,
                ),
              ),
              if (on)
                Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _button(
                          'Changer de visualizer',
                          Icons.auto_awesome_outlined,
                          () => showScenes(context),
                        ),
                        const SizedBox(width: 4),
                        _button(
                          'Plein écran',
                          Icons.fullscreen,
                          () => _openFullScreen(context),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
    );
  }
}

Future<void> _openFullScreen(BuildContext context) =>
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const _FullScreen(),
        transitionsBuilder:
            (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
      ),
    );

/// Visualizer seul ; toucher l'écran revient à la page de lecture, glisser de
/// côté en montre un autre.
class _FullScreen extends StatefulWidget {
  const _FullScreen();

  @override
  State<_FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<_FullScreen> {
  late final _setting = Services.of(context).visualizer;
  Timer? _named;
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    keepScreenOn(on: true);
    _setting.scene.addListener(_name);
  }

  /// Montre le nom un instant après un changement.
  void _name() {
    _named?.cancel();
    setState(() {
      _named = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _named = null);
      });
    });
  }

  @override
  void dispose() {
    _named?.cancel();
    _setting.scene.removeListener(_name);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    keepScreenOn(on: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Quitter le plein écran',
    child: GestureDetector(
      key: const Key('full-screen'),
      onTap: () => Navigator.of(context).pop(),
      onHorizontalDragEnd: (drag) {
        final speed = drag.primaryVelocity ?? 0;
        if (speed.abs() < 200) return;
        _setting.choose(_setting.scene.value.step(speed < 0 ? 1 : -1));
      },
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Visualizer(stopsSound: false),
            Align(
              alignment: const Alignment(0, 0.85),
              child: AnimatedOpacity(
                opacity: _named == null ? 0 : 1,
                duration: const Duration(milliseconds: 300),
                child: _Caption(_setting.scene.value.label),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// L'animation du morceau en cours ; vide tant qu'elle n'est pas prête.
class Visualizer extends StatefulWidget {
  const Visualizer({super.key, this.stopsSound = true});

  /// Arrête l'analyse en partant, sauf si la page d'en dessous s'en sert.
  final bool stopsSound;

  @override
  State<Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<Visualizer>
    with SingleTickerProviderStateMixin {
  late final _services = Services.of(context);
  late final _playback = _services.playback;
  late final _sound = _services.sound;
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  final _frame = ValueNotifier(0);
  late final _scene = _services.visualizer.scene;
  VisualArt? _art;
  bool _unsupported = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _advance());
    _playback.addListener(_onPlayback);
    // Position changée pendant une pause, ou premières images reçues.
    _playback.position.addListener(_advance);
    _sound.addListener(_onSound);
    _lifecycle = AppLifecycleListener(onResume: _advance);
    _scene.addListener(_load);
    _load();
    _advance();
    _onPlayback();
  }

  Future<void> _load() async {
    final wanted = _scene.value;
    final art = await VisualArt.load(wanted);
    // Encore changé pendant le chargement.
    if (!mounted || wanted != _scene.value) {
      art?.dispose();
      return;
    }
    final old = _art;
    setState(() {
      _unsupported = art == null;
      _art = art;
    });
    // Peut encore servir à l'image en cours.
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _advance();
  }

  @override
  void dispose() {
    _scene.removeListener(_load);
    _playback.removeListener(_onPlayback);
    _playback.position.removeListener(_advance);
    _sound.removeListener(_onSound);
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.dispose();
    _art?.dispose();
    if (widget.stopsSound) _sound.stop();
    super.dispose();
  }

  void _onSound() {
    if (_art?.ready != true || !_playback.playing) _advance();
    // Montre ou enlève le message d'échec.
    setState(() {});
  }

  void _advance() {
    // Écran éteint ou app cachée : rien à dessiner, donc rien à analyser.
    final state = WidgetsBinding.instance.lifecycleState;
    final song = _playback.current;
    if (song == null ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      return;
    }
    final now = _playback.now;
    _sound.follow(song, now);
    final track = _sound.track;
    final art = _art;
    final at = now.inMicroseconds / 1e6;
    if (art == null ||
        track == null ||
        !track.has((at * 50).floor()) && !art.ready) {
      return;
    }
    final first = !art.ready;
    art.advance(track, at);
    _frame.value++;
    if (first && mounted) setState(() {});
  }

  /// En pause, l'image reste figée et ne consomme rien.
  void _onPlayback() {
    if (_playback.playing == _ticker.isActive) return;
    _playback.playing ? _ticker.start() : _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    if (_unsupported || _sound.failed) {
      return Center(
        child: _Caption(
          _unsupported
              ? 'Ce téléphone ne peut pas afficher ce visualizer'
              : 'Pas de visualizer pour ce morceau',
        ),
      );
    }
    if (art == null || !art.ready) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(painter: ArtPainter(art, repaint: _frame)),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xB3000000),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.normal,
        decoration: TextDecoration.none,
      ),
    ),
  );
}
