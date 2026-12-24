import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/library_index.dart';
import 'package:jtmp3/core/song.dart';

Song song(String title, {String artist = '', int day = 1}) => Song(
      id: title,
      title: title,
      artist: artist,
      uri: 'content://$title',
      addedAt: DateTime(2026, 1, day),
      duration: Duration.zero,
    );

List<String> titles(List<Song> songs) => [for (final s in songs) s.title];

void main() {
  test('range les accents, chiffres et autres alphabets', () {
    expect(letterOf('Éclipse'), 'E');
    expect(letterOf('E\u0301clipse'), 'E');
    expect(letterOf('œuvre'), 'O');
    expect(letterOf('99 routes'), symbolLetter);
    expect(letterOf('« Citation »'), symbolLetter);
    expect(letterOf(''), symbolLetter);
    expect(letterOf('さくら'), otherLetter);
  });

  test('tri alphabétique : symboles, A-Z sans accents, autres', () {
    final sorted = sortSongs([
      song('さくら'),
      song('zebra'),
      song('Étoile'),
      song('eau'),
      song('Fable'),
      song('7 jours'),
    ], SortMode.title);
    expect(titles(sorted), [
      '7 jours', 'eau', 'Étoile', 'Fable', 'zebra', 'さくら', //
    ]);
  });

  test('tri par date : plus récent en premier, puis alphabétique', () {
    final sorted = sortSongs([
      song('b', day: 2),
      song('vieux'),
      song('a', day: 2),
      song('neuf', day: 9),
    ], SortMode.recent);
    expect(titles(sorted), ['neuf', 'a', 'b', 'vieux']);
  });

  test('recherche sans accents ni majuscules, titre et artiste', () {
    final all = [song('Été indigo', artist: 'Nora'), song('Hiver')];
    expect(titles(searchSongs(all, 'ete')), ['Été indigo']);
    expect(titles(searchSongs(all, 'NORA indigo')), ['Été indigo']);
    expect(searchSongs(all, 'xyz'), isEmpty);
    expect(searchSongs(all, '  '), all);
  });

  test('une lettre absente mène à la suivante, sinon à la dernière', () {
    final starts = letterStarts([song('Avion'), song('Bus'), song('Moto')]);
    expect(starts, {'A': 0, 'B': 1, 'M': 2});
    expect(indexForLetter(starts, 'C'), 2);
    expect(indexForLetter(starts, 'Z'), 2);
    expect(indexForLetter(starts, symbolLetter), 0);
    expect(indexForLetter({}, 'A'), isNull);
  });

  test("lit une ligne d'Android, artiste inconnu masqué", () {
    final s = Song.fromMap({
      'id': 4, 'title': 'X', 'artist': '<unknown>', //
      'uri': 'content://4', 'added': 60, 'duration': null,
    });
    expect((s.id, s.artist, s.duration), ('4', '', Duration.zero));
    expect(s.addedAt.toUtc(), DateTime.utc(1970, 1, 1, 0, 1));
  });
}
