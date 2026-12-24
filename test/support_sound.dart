import 'dart:typed_data';

import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/sound_track.dart';
import 'package:jtmp3/data/sound_analysis.dart';

/// Écoute dont le test envoie les images lui-même.
class FakeSound implements SoundSource {
  final started = <(String, int)>[];
  int stops = 0;
  late void Function(int at, Uint8List frames) send;
  late void Function({required bool ok}) end;

  @override
  void start(
    Song song,
    int first, {
    required void Function(int at, Uint8List frames) onFrames,
    required void Function({required bool ok}) onEnd,
  }) {
    started.add((song.id, first));
    send = onFrames;
    end = onEnd;
  }

  @override
  void stop() => stops++;
}

/// Images où tout joue : coups réguliers, basse, mélodie et accord.
Uint8List loudFrames(int count) {
  final data = Uint8List(count * SoundTrack.frameSize);
  for (var i = 0; i < count; i++) {
    final at = i * SoundTrack.frameSize;
    data[at] =
        (i % 25 == 0 ? 1 : 0) | (i % 25 == 12 ? 2 : 0) | (i % 12 == 6 ? 4 : 0);
    data[at + 1] = i ~/ 25;
    data[at + 2] = i ~/ 12;
    data.setAll(at + 3, [200, 33 + i ~/ 50, 220, 72 + i ~/ 20 % 12, 200]);
    data.setAll(at + 8, [57, 230, 60, 60, 200, 90, 64, 180, 40]);
    for (var k = 0; k < SoundTrack.waveSize; k++) {
      data[at + 23 + k] = (i * 7 + k * 31) % 256;
    }
  }
  return data;
}
