import 'song.dart';

enum SortMode { recent, title, artist, count, manual }

/// Repère des titres qui commencent par un chiffre ou un symbole (en tête).
const symbolLetter = '#';

/// Repère des titres dans un autre alphabet, japonais par exemple (à la fin).
const otherLetter = '…';

final List<String> alphabet = [
  symbolLetter,
  for (var c = 65; c <= 90; c++) String.fromCharCode(c),
  otherLetter,
];

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae', //
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'œ': 'oe', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss', //
  '’': "'",
};
final _combining = RegExp('[\u0300-\u036f]');

/// Minuscules sans accents, pour trier et chercher.
String fold(String text) =>
    text
        .toLowerCase()
        .split('')
        .map((c) => _accents[c] ?? c)
        .join()
        .replaceAll(_combining, '')
        .trim();

/// Lettre de la barre de droite sous laquelle ranger [title].
String letterOf(String title) {
  final folded = fold(title);
  if (folded.isEmpty) return symbolLetter;
  final code = folded.runes.first;
  if (code >= 97 && code <= 122) return String.fromCharCode(code - 32);
  return code < 0x250 || (code >= 0x2000 && code < 0x2e80)
      ? symbolLetter
      : otherLetter;
}

/// Trie [items] par titre, ou du plus récent au plus ancien.
List<T> sortEntries<T>(
  List<T> items,
  SortMode mode, {
  required String Function(T) title,
  required String Function(T) letter,
  required DateTime Function(T) date,
  required String Function(T) id,
}) {
  final keyed = [
    for (final item in items)
      (
        item: item,
        rank: alphabet.indexOf(letter(item)),
        key: fold(title(item)),
      ),
  ];
  keyed.sort((a, b) {
    if (mode == SortMode.recent) {
      final byDate = date(b.item).compareTo(date(a.item));
      if (byDate != 0) return byDate;
    }
    final byLetter = a.rank.compareTo(b.rank);
    if (byLetter != 0) return byLetter;
    final byTitle = a.key.compareTo(b.key);
    return byTitle != 0 ? byTitle : id(a.item).compareTo(id(b.item));
  });
  return [for (final k in keyed) k.item];
}

List<Song> sortSongs(List<Song> songs, SortMode mode) {
  final sorted = sortEntries(
    songs,
    mode,
    title: (s) => s.title,
    letter: (s) => letterOf(s.title),
    date: (s) => s.addedAt,
    id: (s) => s.id,
  );
  return mode == SortMode.artist ? sortByName(sorted, sortArtist) : sorted;
}

/// Artiste pour le tri. Sans étiquette, « Kavinsky - Nightcall » donne
/// Kavinsky ; vide si rien ne l'indique.
String sortArtist(Song song) {
  if (song.artist.isNotEmpty) return song.artist;
  final cut = song.title.indexOf(' - ');
  return cut > 0 ? song.title.substring(0, cut) : '';
}

/// Lettre d'un nom, qui range les noms vides tout à la fin.
String letterOfName(String name) => name.isEmpty ? otherLetter : letterOf(name);

/// Range par [name] et garde l'ordre actuel entre noms égaux.
List<T> sortByName<T>(List<T> items, String Function(T) name) {
  final keyed = [
    for (final (i, item) in items.indexed)
      (
        item: item,
        place: i,
        empty: name(item).isEmpty ? 1 : 0,
        rank: alphabet.indexOf(letterOfName(name(item))),
        key: fold(name(item)),
      ),
  ];
  keyed.sort((a, b) {
    for (final c in [
      a.empty - b.empty,
      a.rank - b.rank,
      a.key.compareTo(b.key),
    ]) {
      if (c != 0) return c;
    }
    return a.place - b.place;
  });
  return [for (final k in keyed) k.item];
}

/// Éléments dont [text] contient tous les mots de [query].
List<T> searchEntries<T>(List<T> items, String query, String Function(T) text) {
  final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return items;
  return items.where((item) {
    final folded = fold(text(item));
    return words.every(folded.contains);
  }).toList();
}

/// Recherche dans le titre, l'artiste et l'album.
List<Song> searchSongs(List<Song> songs, String query) =>
    searchEntries(songs, query, (s) => '${s.title} ${s.artist} ${s.album}');

/// Position du premier élément de chaque lettre, liste triée par titre.
Map<String, int> letterStarts(Iterable<String> letters) {
  final starts = <String, int>{};
  var i = 0;
  for (final letter in letters) {
    starts.putIfAbsent(letter, () => i);
    i++;
  }
  return starts;
}

/// Où aller pour [letter] : la lettre, sinon la suivante, sinon la dernière.
int? indexForLetter(Map<String, int> starts, String letter) {
  if (starts.isEmpty) return null;
  for (var i = alphabet.indexOf(letter); i < alphabet.length; i++) {
    final start = starts[alphabet[i]];
    if (start != null) return start;
  }
  return starts.values.last;
}
