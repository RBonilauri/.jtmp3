import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/artists.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/song_group.dart';
import 'package:jtmp3/core/title_cleaner.dart';

Song song(String title, String artist) => Song(
  id: title,
  title: title,
  artist: artist,
  uri: title,
  addedAt: DateTime(2026),
  duration: const Duration(minutes: 3),
);

void main() {
  test('duo coupé au point-virgule seulement', () {
    expect(artistsIn('Kavinsky; Lovefoxxx'), ['Kavinsky', 'Lovefoxxx']);
    expect(artistsIn('Simon & Garfunkel'), ['Simon & Garfunkel']);
    expect(artistsIn('Nora Velin feat. Ali'), ['Nora Velin']);
    expect(artistsIn(''), isEmpty);
    expect(song('a', 'Kavinsky;Lovefoxxx').by, 'Kavinsky & Lovefoxxx');
    expect(
      fileNameFor('Nightcall', 'Kavinsky; Lovefoxxx'),
      'Kavinsky & Lovefoxxx - Nightcall.mp3',
    );
  });

  test('invités lus dans le titre et dans l’artiste', () {
    expect(splitGuests('Nas, Ali & Zoé'), ['Nas', 'Ali', 'Zoé']);
    expect(splitGuests('Nas, Ali, and Zoé'), ['Nas', 'Ali', 'Zoé']);
    expect(splitGuests('Tyler, The Creator & Nas'), [
      'Tyler, The Creator',
      'Nas',
    ]);
    expect(splitGuests('Nas & Lune & Fils', {'lune & fils'}), [
      'Nas',
      'Lune & Fils',
    ]);
    expect(splitGuests('Lil Nas X'), ['Lil Nas X']);
    expect(guestsOf(song('Granit ft. Ali - Remix', 'Nora')), ['Ali']);
    expect(guestsOf(song('Granit (feat. Ali)', 'Nora feat. Zoé')), [
      'Ali',
      'Zoé',
    ]);
    expect(guestsOf(song('Granit', 'Nora')), isEmpty);
    // Le titre après le tiret n'est pas perdu.
    expect(guestPart('Nora feat. Ali - Granit'), 'Ali');
    expect(withoutGuests('Nora feat. Ali - Granit'), 'Nora - Granit');
    expect(withoutGuests('Granit ft. Ali (Live)'), 'Granit (Live)');
    expect(withoutGuests('Granit (feat. Ali - Zoé)'), 'Granit');
  });

  test('artiste pris avant le tiret', () {
    expect(cutArtist('Amy Macdonald - This is the life lyrics'), (
      artist: 'Amy Macdonald',
      title: 'This is the life lyrics',
    ));
    expect(cutArtist('Jay-Z - 99 Problems')?.artist, 'Jay-Z');
    expect(cutArtist('Vingt-deux'), isNull);
    expect(cutArtist('- Granit'), isNull);
  });

  test('titre recomposé', () {
    expect(
      titleWith('Granit', ['Ali', 'Nas', 'Zoé']),
      'Granit (feat. Ali, Nas & Zoé)',
    );
    expect(titleWith('Granit (feat. Ali)', []), 'Granit');
    expect(
      titleWith('Granit (Live) ft. Ali', ['Nas']),
      'Granit (Live) (feat. Nas)',
    );
  });

  test('groupes : duo chez les deux, invité à part', () {
    final groups = {
      for (final g in artistsOf([
        song('Granit (feat. Ali)', 'Nora'),
        song('Aube', 'Ali; Nora'),
        song('Seul', 'Lune & Fils'),
        song('Bitume (feat. Lune & Fils)', 'Nora'),
      ]))
        g.title: (g.songs.length, g.guestSongs.length),
    };
    expect(groups, {'Nora': (3, 0), 'Ali': (1, 1), 'Lune & Fils': (1, 1)});
  });
}
