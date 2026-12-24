import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/sound_track.dart';
import 'package:jtmp3/data/sound_analysis.dart';
import 'package:jtmp3/data/visualizer_setting.dart';
import 'package:jtmp3/ui/cover_colors.dart';
import 'package:jtmp3/ui/visualizer_painter.dart';

import 'support_sound.dart';

Song song(String id, {int modified = 0}) => Song(
  id: id,
  title: id,
  artist: '',
  duration: Duration.zero,
  uri: 'x',
  addedAt: DateTime(2026),
  modified: modified,
);

void main() {
  test('relit coups, notes et niveaux', () {
    final track = SoundTrack(100)..add(100, loudFrames(200));
    expect(track.has(99), isFalse);
    expect(track.has(299), isTrue);
    expect(track.has(300), isFalse);
    expect(track.hit(Hit.kick, 125), isTrue);
    expect(track.hit(Hit.snare, 125), isFalse);
    expect(track.strength(Hit.kick, 125 / 50), 1);
    expect(track.strength(Hit.kick, 126 / 50), inInclusiveRange(0.8, 0.95));
    expect(track.strength(Hit.kick, 0), 0);
    expect(track.chord(110).map((c) => c.note), [57, 60, 64]);
    expect(track.bass(3), closeTo(200 / 255, 0.01));
    // Morceau plus long que la place prévue au départ.
    for (var i = 0; i < 40; i++) {
      track.add(track.end, loudFrames(200));
    }
    expect(track.end, 100 + 41 * 200);
    expect(track.hit(Hit.kick, 100 + 8 * 200), isTrue);
    // Un bloc qui ne suit pas est ignoré.
    track.add(5, loudFrames(10));
    expect(track.end, 100 + 41 * 200);
  });

  test('les quatre visualizers se dessinent à tout moment', () {
    final full = SoundTrack(0)..add(0, loudFrames(500));
    final late = SoundTrack(300)..add(300, loudFrames(10));
    final silent = SoundTrack(0)..add(0, Uint8List(SoundTrack.frameSize * 100));
    for (final style in VisualizerStyle.values) {
      for (final track in [full, late, silent]) {
        for (final t in [0.0, 0.013, 3.1, 6.05, 9.99, 60.0]) {
          final recorder = PictureRecorder();
          VisualizerPainter(
            style: style,
            track: track,
            time: () => t,
            colors: defaultColors,
          ).paint(Canvas(recorder), const Size(300, 300));
          recorder.endRecording().dispose();
        }
      }
    }
  });

  test('écoute : changement de morceau, retour en arrière, échec', () {
    final source = FakeSound();
    final sound = SoundAnalysis(source);
    final a = song('a');
    sound.follow(a, const Duration(seconds: 60));
    expect(source.started, [('a', 54 * 50)]);
    source.send(54 * 50, loudFrames(500));
    sound.follow(a, const Duration(seconds: 61));
    expect(source.started, hasLength(1));
    // Plus tôt que le début connu.
    sound.follow(a, const Duration(seconds: 3));
    expect(source.started.last, ('a', 0));
    source.send(0, loudFrames(500));
    source.end(ok: true);
    // Terminée, elle est gardée quand on cache le visualizer.
    sound.stop();
    sound.follow(a, const Duration(seconds: 200));
    expect(source.started, hasLength(2));
    // Fichier modifié, puis autre morceau illisible.
    sound.follow(song('a', modified: 1), Duration.zero);
    expect(source.started, hasLength(3));
    sound.follow(song('b'), Duration.zero);
    source.end(ok: false);
    expect(sound.failed, isTrue);
    sound.follow(song('b'), Duration.zero);
    expect(source.started, hasLength(4));
    sound.follow(a, Duration.zero);
    expect(sound.failed, isFalse);
  });

  test('couleurs de la pochette', () {
    List<int> pixels(List<List<int>> colors) => [
      for (final c in colors)
        for (var i = 0; i < 100; i++) ...[...c, 255],
    ];
    expect(
      pickColors(
        pixels([
          [128, 128, 128],
        ]),
      ),
      defaultColors,
    );
    final red = pickColors(
      pixels([
        [220, 20, 20],
      ]),
    );
    expect(red, hasLength(3));
    expect(red.first.r, greaterThan(red.first.b));
    final two = pickColors(
      pixels([
        [20, 40, 220],
        [220, 20, 20],
      ]),
    );
    expect({two[0].b > two[0].r, two[1].b > two[1].r}, {true, false});
  });
}
