import 'dart:math';

import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/listening_log.dart';

import 'support_natif.dart';

class FakeLog extends ListeningLog {
  FakeLog(this.listens) : super(FakeNatif());

  final List<Listen> listens;

  @override
  Future<List<Listen>> read() async => listens;
}

/// Quatre mois d'écoutes inventées, jusqu'au 25 décembre 2026 à midi.
List<Listen> fakeListens(List<Song> songs) {
  final random = Random(3);
  final found = <Listen>[];
  for (var day = 0; day < 116; day++) {
    final date = DateTime(2026, 9, 1 + day);
    if (random.nextInt(9) == 0) continue;
    final n = 3 + random.nextInt(date.weekday == 5 ? 22 : 10);
    var at = date.add(
      Duration(hours: date.weekday > 5 ? 0 : const [7, 12, 18, 20][day % 4]),
    );
    if (date.month == 12 && date.day == 25) at = DateTime(2026, 12, 25, 9);
    for (var i = 0; i < n; i++) {
      // Les premiers de la liste reviennent plus souvent.
      final r = random.nextDouble();
      final song = songs[(r * r * r * songs.length).floor()];
      final cut = random.nextInt(8) == 0;
      final time = cut ? const Duration(seconds: 12) : song.duration;
      found.add(Listen.of(song, at, time));
      at = at.add(time + const Duration(seconds: 1));
    }
    if (date.month == 11 && date.day == 14) {
      for (var i = 0; i < 9; i++) {
        found.add(Listen.of(songs[1], at, songs[1].duration));
        at = at.add(songs[1].duration);
      }
    }
  }
  return found;
}
