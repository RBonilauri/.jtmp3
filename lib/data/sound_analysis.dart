import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/song.dart';
import '../core/sound_track.dart';
import 'natif.dart';

/// Écoute un morceau à côté de la lecture, à partir de l'image `first`.
abstract interface class SoundSource {
  void start(
    Song song,
    int first, {
    required void Function(int at, Uint8List frames) onFrames,
    required void Function({required bool ok}) onEnd,
  });
  void stop();
}

/// Décode le MP3 sur le téléphone : voir `SoundReader.java`.
class AndroidSoundSource implements SoundSource {
  static const _channel = MethodChannel('fr.pickles.jtmp3/son');
  int _token = 0;

  @override
  void start(
    Song song,
    int first, {
    required void Function(int at, Uint8List frames) onFrames,
    required void Function({required bool ok}) onEnd,
  }) {
    final token = ++_token;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments as Map<Object?, Object?>;
      // Reste d'une écoute précédente.
      if (args['token'] != _token) return;
      switch (call.method) {
        case 'frames':
          onFrames(args['first']! as int, args['data']! as Uint8List);
        case 'end':
          onEnd(ok: args['ok']! as bool);
      }
    });
    AndroidNatif.channel
        .invokeMethod<void>('soundStart', {
          'token': token,
          'uri': song.uri,
          'first': first,
        })
        .catchError((Object e) {
          debugPrint('Visualizer : $e');
          if (token == _token) onEnd(ok: false);
        });
  }

  @override
  void stop() {
    _token++;
    AndroidNatif.channel.invokeMethod<void>('soundStop').ignore();
  }
}

/// Garde l'analyse du morceau affiché par le visualizer.
class SoundAnalysis extends ChangeNotifier {
  SoundAnalysis(this._source);

  /// Images d'avant l'instant demandé : la partition montre le passé.
  static const _margin = SoundTrack.rate * 6;

  final SoundSource _source;
  String? _key;
  bool _running = false;
  bool _finished = false;

  SoundTrack? track;

  /// Le morceau en cours ne peut pas être analysé.
  bool failed = false;

  /// À appeler tant que le visualizer est affiché.
  void follow(Song song, Duration at) {
    final key = '${song.id}/${song.modified}';
    final frame = at.inMilliseconds * SoundTrack.rate ~/ 1000;
    final known = track;
    if (key == _key) {
      if (failed || known == null) return;
      // Retour avant le début connu : reprendre l'écoute plus tôt.
      if (frame >= known.first && (_running || _finished)) return;
    }
    _start(song, key, frame < _margin ? 0 : frame - _margin);
  }

  void _start(Song song, String key, int first) {
    if (_running) _source.stop();
    final next = SoundTrack(first);
    _key = key;
    _running = true;
    _finished = false;
    failed = false;
    track = next;
    _source.start(
      song,
      first,
      onFrames: (at, frames) {
        next.add(at, frames);
        notifyListeners();
      },
      onEnd: ({required ok}) {
        _running = false;
        _finished = true;
        failed = !ok && next.end == next.first;
        notifyListeners();
      },
    );
  }

  /// Visualizer caché : inutile de finir. Une analyse terminée est gardée.
  void stop() {
    if (!_running) return;
    _source.stop();
    _running = false;
    _key = null;
    track = null;
  }
}
