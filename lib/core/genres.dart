import 'library_index.dart';
import 'song.dart';
import 'song_group.dart';

/// Du plus précis au plus vague : « pop rap » est du rap, pas de la pop.
final _styles = <(String, RegExp)>[
  for (final (style, words) in [
    ('Bande originale', 'soundtrack|score|bande originale|video game music'),
    ('J-pop', 'j-?pop|j-?rock|anime|anison'),
    ('Rap', 'hip[ -]?hop|rap|trap|drill|grime|boom bap'),
    ('Chanson', 'chanson(?: francaise)?|variete francaise'),
    ('Afro', 'afro\\w*|amapiano|coupe-decale|zouk'),
    ('Reggae', 'reggae|dancehall|dub|ska|ragga'),
    ('R&B', 'r&b|rnb|soul|contemporary r&b'),
    ('Funk', 'funk|disco'),
    ('Metal', 'metal\\w*|\\w*metal'),
    ('Jazz', 'jazz|bebop|swing'),
    ('Classique', 'classical|opera|baroque|orchestral'),
    ('Latino', 'latin\\w*|reggaeton|salsa|bossa nova|bachata|cumbia'),
    (
      'Électro',
      'electro\\w*|house|techno|trance|dubstep|edm|synthwave|drum and bass|dnb',
    ),
    ('Rock', 'rock|punk|grunge'),
    ('Pop', '\\w*pop'),
  ])
    (style, RegExp('(?:^|[^a-z])(?:$words)(?:\$|[^a-z])')),
];

/// Style d'après les mots-clés trouvés sur internet, vide si aucun ne parle.
String genreFromTags(Iterable<(String, int)> tags) {
  final sorted = [...tags]..sort((a, b) => b.$2.compareTo(a.$2));
  for (final (tag, count) in sorted) {
    if (count <= 0) continue;
    for (final (style, words) in _styles) {
      if (words.hasMatch(fold(tag))) return style;
    }
  }
  return '';
}

/// Style habituel de chaque artiste de la bibliothèque : au moins deux
/// morceaux, et les trois quarts d'accord.
Map<String, String> usualGenres(Iterable<Song> songs) {
  final counts = <String, Map<String, int>>{};
  for (final s in songs) {
    if (s.artist.isEmpty || s.genre.isEmpty) continue;
    final of = counts[fold(mainArtist(s.artist))] ??= {};
    of[s.genre] = (of[s.genre] ?? 0) + 1;
  }
  return {
    for (final MapEntry(:key, :value) in counts.entries)
      if (value.entries.reduce((a, b) => b.value > a.value ? b : a)
          case final best
          when best.value >= 2 &&
              best.value * 4 >= value.values.fold(0, (a, b) => a + b) * 3)
        key: best.key,
  };
}
