import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/genres.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/song_group.dart';
import 'package:jtmp3/core/stats.dart';

Song song(String id, String genre) => Song(
  id: id,
  title: id,
  artist: 'Nora',
  genre: genre,
  uri: id,
  addedAt: DateTime(2026),
  duration: const Duration(minutes: 3),
);

void main() {
  final a = song('a', 'Rock; Rap');
  final b = song('b', 'rap');
  final c = song('c', '');

  test('styles lus et écrits, sans répétition', () {
    expect(stylesIn('Rap;Funk ; rap;'), ['Rap', 'Funk']);
    expect(stylesIn(''), isEmpty);
    // Un nom avec une barre reste un seul style.
    expect(stylesIn('Hip-Hop/Rap'), ['Hip-Hop/Rap']);
    expect(joinStyles(['Rap', 'Funk']), 'Rap; Funk');
  });

  test('choix sur plusieurs morceaux', () {
    final pick = StylePick([a, b, c]);
    expect(pick.countOf('Rap'), 2);
    expect(pick.changed, isFalse);
    pick.toggle('Rap');
    expect(pick.countOf('Rap'), 3);
    expect([for (final s in pick.songs) pick.editFor(s)], [null, null, 'Rap']);
    pick.toggle('Rap');
    expect(pick.editFor(a), 'Rock');
    expect(pick.editFor(b), '');
    expect(pick.editFor(c), isNull);
    pick.toggle('Rap');
    expect(pick.changed, isFalse);
    pick.add('Funk; Soul');
    expect(pick.editFor(b), 'rap; Funk; Soul');
    expect(pick.label, 'Style : Funk, Soul');
  });

  test('un morceau est dans chacun de ses styles', () {
    final groups = {
      for (final g in genresOf([a, b, c])) g.title: g,
    };
    expect(groups.keys, unorderedEquals(['Rock', 'Rap', 'Sans style']));
    expect(groups['Rap']!.songs.length, 2);
    final top = rankAll(
      [Play(a, DateTime(2026), const Duration(minutes: 3))],
      (s) => stylesIn(s.genre).map((g) => (id: g, title: g, subtitle: '')),
      byTime: true,
    );
    expect([for (final r in top) r.count], [1, 1]);
  });
}
