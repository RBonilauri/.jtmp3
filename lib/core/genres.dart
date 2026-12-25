import 'library_index.dart';
import 'song.dart';
import 'song_group.dart';

/// Styles d'un morceau, écrits « Rap; Funk » dans le fichier : un seul champ,
/// que tous les lecteurs savent montrer.
List<String> stylesIn(String genre) {
  final seen = <String>{};
  return [
    for (final part in genre.split(';'))
      if (part.trim() case final name
          when name.isNotEmpty && seen.add(fold(name)))
        name,
  ];
}

/// Le point-virgule sépare deux styles : il ne peut pas être dans un nom.
String joinStyles(Iterable<String> styles) =>
    stylesIn(styles.join(';')).join('; ');

/// Choix de styles pour un ou plusieurs morceaux. Ce qui n'est pas touché ne
/// change pas, même si les morceaux ont des styles différents.
class StylePick {
  StylePick(this.songs) {
    for (final s in songs) {
      for (final style in stylesIn(s.genre)) {
        final key = fold(style);
        _names[key] ??= style;
        _counts[key] = (_counts[key] ?? 0) + 1;
      }
    }
  }

  final List<Song> songs;
  final _names = <String, String>{};
  final _counts = <String, int>{};
  final _added = <String>{};
  final _removed = <String>{};

  /// Styles présents au départ ou ajoutés.
  Iterable<String> get names => _names.values;
  bool get changed => _added.isNotEmpty || _removed.isNotEmpty;

  /// Nombre de morceaux qui auront ce style.
  int countOf(String style) {
    final key = fold(style);
    if (_added.contains(key)) return songs.length;
    return _removed.contains(key) ? 0 : _counts[key] ?? 0;
  }

  /// Tous, puis aucun, puis comme au départ si seuls certains l'avaient.
  void toggle(String style) {
    final key = fold(style);
    _names[key] ??= style;
    final before = _counts[key] ?? 0;
    final now = countOf(style);
    _added.remove(key);
    _removed.remove(key);
    if (now == songs.length) {
      if (before > 0) _removed.add(key);
    } else if (now > 0 || before == 0) {
      _added.add(key);
    }
  }

  /// Ajoute les styles tapés à la main.
  void add(String typed) {
    for (final style in stylesIn(typed)) {
      if (countOf(style) == songs.length) continue;
      final key = fold(style);
      _names[key] ??= style;
      _removed.remove(key);
      if ((_counts[key] ?? 0) < songs.length) _added.add(key);
    }
  }

  /// Ce qu'il faut écrire pour [song], `null` si rien ne change.
  String? editFor(Song song) {
    final old = stylesIn(song.genre);
    final had = {for (final s in old) fold(s)};
    if (!_added.any((k) => !had.contains(k)) && !_removed.any(had.contains)) {
      return null;
    }
    return joinStyles([
      ...old.where((s) => !_removed.contains(fold(s))),
      for (final k in _added) _names[k]!,
    ]);
  }

  /// Pour l'historique : « Style : Rap, Funk · Style enlevé : Rock ».
  String get label => [
    if (_added.isNotEmpty) 'Style : ${_added.map((k) => _names[k]).join(', ')}',
    if (_removed.isNotEmpty)
      'Style enlevé : ${_removed.map((k) => _names[k]).join(', ')}',
  ].join(' · ');
}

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
