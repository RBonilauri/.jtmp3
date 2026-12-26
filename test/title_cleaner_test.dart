import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/title_cleaner.dart';

Song song(String title, {String artist = '', String file = ''}) => Song(
  id: title,
  title: title,
  artist: artist,
  uri: 'content://x',
  addedAt: DateTime(2026),
  duration: const Duration(minutes: 3),
  fileName: file.isEmpty ? '$title.mp3' : file,
);

const known = {'ledzeppelin', 'youssoupha', 'kanyewest', 'yungbae'};

void main() {
  void check(
    String title,
    String wantedTitle,
    String wantedArtist, {
    String artist = '',
    String file = '',
    bool sure = true,
  }) => test('$title [$artist]', () {
    final c = cleanName(song(title, artist: artist, file: file), known);
    expect((c.title, c.artist), (wantedTitle, wantedArtist));
    expect(c.sure, sure, reason: c.why);
  });

  // Titres vus dans la bibliothèque de Pickles.
  check('Youssoupha - Viens', 'Viens', 'Youssoupha', artist: 'Youssoupha');
  check(
    'Kanye West - We Major (ft. Nas & Really Doe)',
    'We Major (feat. Nas & Really Doe)',
    'Kanye West',
    artist: 'Kanye West',
  );
  check('Kashmir-Led Zeppelin', 'Kashmir', 'Led Zeppelin', sure: false);
  check(
    'Kavinsky - Nightcall (feat. Lovefoxxx)',
    'Nightcall (feat. Lovefoxxx)',
    'Kavinsky',
    sure: false,
  );
  check('Yung Bae - Welcome to the Disco', 'Welcome to the Disco', 'Yung Bae');
  check(
    'Zombie Juice - Lava - Prod. By TKO',
    'Lava',
    'Zombie Juice',
    sure: false,
  );
  check(
    'Zeurti (OZ) - 404 not found #PANAME #RAP',
    '404 not found',
    'Zeurti (OZ)',
    sure: false,
  );
  check('В последний раз', 'В последний раз', '');
  check(' Vivaldi - Le printemps', 'Le printemps', 'Vivaldi', sure: false);
  check(
    '@Joey Valence & Brae - Hooligang',
    'Hooligang',
    'Joey Valence & Brae',
    sure: false,
  );
  check(
    '䄀␀䄀倀',
    'Praise the Lord',
    r'A$AP Rocky',
    file: r'A$AP Rocky - Praise the Lord (Official Video).mp3',
    sure: false,
  );

  // Décorations des sites et des clips.
  check(
    'Kanye West - Wolves (Official Music Video) [HD]',
    'Wolves',
    'Kanye West',
  );
  check('Kanye West - Wolves | Official Audio', 'Wolves', 'Kanye West');
  check('Kanye West - Wolves Official Video', 'Wolves', 'Kanye West');
  check('Kanye West - Wolves (Lyrics)', 'Wolves', 'Kanye West');
  check('Wolves', 'Wolves', 'KanyeWest', artist: 'KanyeWestVEVO');
  check(
    'Kanye West - Wolves (Clip Officiel)',
    'Wolves',
    'Kanye West',
    artist: 'KanyeWestVEVO',
  );
  check('y2mate.com - Kanye West - Wolves (320 kbps)', 'Wolves', 'Kanye West');
  check('Kanye_West_-_Wolves.mp3', 'Wolves', 'Kanye West');
  check('Kanye West - L&#39;Ã©tÃ©', "L'été", 'Kanye West');

  // Ce qui fait partie de la chanson reste.
  check('Kanye West - Wolves (Live)', 'Wolves (Live)', 'Kanye West');
  check('Kanye West - Wolves - Remix', 'Wolves (Remix)', 'Kanye West');
  check('Wolves - Live', 'Wolves (Live)', '');
  check('Video Games', 'Video Games', 'Lana Del Rey', artist: 'Lana Del Rey');
  check('Free', 'Free', 'X', artist: 'X');
  check('Lyrics', 'Lyrics', '');
  check('Anti-Hero', 'Anti-Hero', 'Taylor Swift', artist: 'Taylor Swift');
  check('Anti-Hero', 'Anti-Hero', '');
  check('99 Problems', '99 Problems', 'JAY-Z', artist: 'JAY-Z');
  check('JAY-Z - 99 Problems', '99 Problems', 'JAY-Z', artist: 'JAY-Z');
  check('Produit', 'Produit', 'X', artist: 'X');
  check('Productivity', 'Productivity', '');
  check(
    'Wolves',
    'Wolves (feat. Sia)',
    'Kanye West',
    artist: 'Kanye West feat. Sia',
  );
  // Le nom avant le tiret ne part que s'il est l'artiste du fichier.
  check(
    'Kanye West - Wolves',
    'Kanye West - Wolves',
    'Wave Records',
    artist: 'Wave Records',
  );
  check(
    'Kanye West - Wolves (Official Video)',
    'Kanye West - Wolves',
    'Wave Records',
    artist: 'Wave Records',
  );
  check('KANYE WEST - Wolves', 'Wolves', 'Kanye West', artist: 'Kanye West');
  check('Wolves - Kanye West', 'Wolves', 'Kanye West', artist: 'Kanye West');
  check('Wolves - Live', 'Wolves (Live)', 'Kanye West', artist: 'Kanye West');
  check(
    'Nas - Titre',
    'Titre',
    'Nas & Lauryn Hill',
    artist: 'Nas & Lauryn Hill',
  );
  check('Zoé - Titre', 'Titre', 'Nas; Zoé', artist: 'Nas; Zoé');
  check('Nas & Ali - Titre', 'Nas & Ali - Titre', 'Nas', artist: 'Nas');
  check('Nas feat. Ali - Titre', 'Titre (feat. Ali)', 'Nas', artist: 'Nas');

  test('verrouillé seulement si un autre nom est dans le titre', () {
    bool locked(String title, String artist) =>
        cleanName(song(title, artist: artist), known).locked;
    expect(locked('Kanye West - Wolves', 'Wave Records'), isTrue);
    expect(locked('Kanye West - Wolves', 'Kanye West'), isFalse);
    expect(locked('Wolves - Live', 'Kanye West'), isFalse);
    expect(locked('Kanye West - Wolves', ''), isFalse);
  });

  test('un nettoyage ne change plus rien la deuxième fois', () {
    for (final t in [
      'Kanye West - We Major (ft. Nas & Really Doe)',
      'Kanye West - Wolves - Remix',
      'Kanye West - Wolves (Live) [Official Video]',
    ]) {
      final once = cleanName(song(t), known);
      final twice = cleanName(song(once.title, artist: once.artist), known);
      expect((twice.title, twice.artist), (once.title, once.artist));
    }
  });

  test('artistes connus', () {
    final found = knownArtists([
      song('A', artist: 'Nora Velin feat. Ali'),
      song('Yung Bae - Un'),
      song('Yung Bae - Deux'),
      song('Inconnu - Trois'),
    ]);
    expect(found, containsAll(['noravelin', 'yungbae']));
    expect(found, isNot(contains('inconnu')));
  });

  test('nom de fichier', () {
    expect(fileNameFor('Viens', 'Youssoupha'), 'Youssoupha - Viens.mp3');
    expect(fileNameFor('Qui ?/Quoi: "x"', ''), "Qui - Quoi - 'x'.mp3");
    expect(fileNameFor('...', ''), 'Sans titre.mp3');
    expect(sameFileName('A - B (1).mp3', 'A - B.mp3'), isTrue);
    expect(sameFileName('A - B.mp3', 'A - C.mp3'), isFalse);
  });
}
