import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'cover.dart';
import 'flower.dart';
import 'services.dart';

/// Pochette de la page de lecture, ou visualizer à sa place.
///
/// Toucher passe de l'un à l'autre.
class VisualizerCover extends StatelessWidget {
  const VisualizerCover({super.key, required this.song});
  final Song song;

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
                    child: IconButton(
                      tooltip: 'Plein écran',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x80000000),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _openFullScreen(context),
                      icon: const Icon(Icons.fullscreen),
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

/// Visualizer seul ; toucher l'écran revient à la page de lecture.
class _FullScreen extends StatefulWidget {
  const _FullScreen();

  @override
  State<_FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<_FullScreen> {
  static const _channel = MethodChannel('fr.pickles.jtmp3/library');

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _keepAwake(true);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _keepAwake(false);
    super.dispose();
  }

  void _keepAwake(bool on) =>
      _channel.invokeMethod<void>('keepAwake', on).ignore();

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Quitter le plein écran',
    child: GestureDetector(
      key: const Key('full-screen'),
      onTap: () => Navigator.of(context).pop(),
      child: const ColoredBox(
        color: Colors.black,
        child: SizedBox.expand(child: Visualizer(stopsSound: false)),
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
  Flower? _flower;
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
    _load();
    _advance();
    _onPlayback();
  }

  Future<void> _load() async {
    final shaders = await FlowerShaders.load();
    if (!mounted) return;
    setState(() {
      _unsupported = shaders == null;
      _flower = shaders == null ? null : Flower(shaders);
    });
    _advance();
  }

  @override
  void dispose() {
    _playback.removeListener(_onPlayback);
    _playback.position.removeListener(_advance);
    _sound.removeListener(_onSound);
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.dispose();
    _flower?.dispose();
    if (widget.stopsSound) _sound.stop();
    super.dispose();
  }

  void _onSound() {
    if (_flower?.ready != true || !_playback.playing) _advance();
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
    final flower = _flower;
    final at = now.inMicroseconds / 1e6;
    if (flower == null ||
        track == null ||
        !track.has((at * 50).floor()) && !flower.ready) {
      return;
    }
    final first = !flower.ready;
    flower.advance(track, at);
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
    final flower = _flower;
    if (_unsupported || _sound.failed) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xB3000000),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            _unsupported
                ? 'Ce téléphone ne peut pas afficher le visualizer'
                : 'Pas de visualizer pour ce morceau',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.normal,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    if (flower == null || !flower.ready) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(painter: FlowerPainter(flower, repaint: _frame)),
    );
  }
}
