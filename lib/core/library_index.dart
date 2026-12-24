import 'song.dart';

enum SortMode { title, recent }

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
String fold(String text) => text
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

List<Song> sortSongs(List<Song> songs, SortMode mode) {
  final keyed = [
    for (final s in songs)
      (song: s, rank: alphabet.indexOf(letterOf(s.title)), key: fold(s.title)),
  ];
  keyed.sort((a, b) {
    if (mode == SortMode.recent) {
      final byDate = b.song.addedAt.compareTo(a.song.addedAt);
      if (byDate != 0) return byDate;
    }
    final byLetter = a.rank.compareTo(b.rank);
    if (byLetter != 0) return byLetter;
    final byTitle = a.key.compareTo(b.key);
    return byTitle != 0 ? byTitle : a.song.id.compareTo(b.song.id);
  });
  return [for (final k in keyed) k.song];
}

/// Morceaux dont le titre ou l'artiste contient tous les mots de [query].
List<Song> searchSongs(List<Song> songs, String query) {
  final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return songs;
  return songs.where((s) {
    final text = fold('${s.title} ${s.artist}');
    return words.every(text.contains);
  }).toList();
}

/// Position du premier morceau de chaque lettre, liste triée par titre.
Map<String, int> letterStarts(List<Song> sorted) {
  final starts = <String, int>{};
  for (var i = 0; i < sorted.length; i++) {
    starts.putIfAbsent(letterOf(sorted[i].title), () => i);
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
