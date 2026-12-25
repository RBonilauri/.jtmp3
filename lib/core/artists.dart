import 'library_index.dart';
import 'song.dart';
import 'title_cleaner.dart';

/// Artistes d'un morceau, écrits « Kavinsky; Lovefoxxx » pour un duo. Jamais
/// coupé sur « & » : Simon & Garfunkel est un seul artiste.
List<String> artistsIn(String artist) =>
    _unique(withoutGuests(artist).split(';'));

/// Invités d'un morceau, d'après « feat. » dans le titre ou l'artiste.
/// [known] : artistes (en clés [fold]) dont le nom contient une virgule ou
/// un « & ».
List<String> guestsOf(Song song, [Set<String> known = const {}]) {
  final main = {for (final a in artistsIn(song.artist)) fold(a)};
  return [
    ..._unique([
      for (final text in [guestPart(song.title), guestPart(song.artist)])
        if (text != null) ...splitGuests(text, known),
    ]).where((g) => !main.contains(fold(g))),
  ];
}

List<String> _unique(Iterable<String> names) {
  final seen = <String>{};
  return [
    for (final n in names)
      if (n.trim() case final name when name.isNotEmpty && seen.add(fold(name)))
        name,
  ];
}

/// Noms courants à ne pas couper, même absents de la bibliothèque.
const _whole = {
  'tyler, the creator', 'earth, wind & fire', 'simon & garfunkel', //
  'florence and the machine', 'florence + the machine', 'bigflo & oli',
  'macklemore & ryan lewis', 'mumford & sons', 'amadou & mariam',
  'zion & lennox', 'angus & julia stone', 'crosby, stills & nash',
};
final _between = RegExp(
  r'\s*[,;]\s*(?:(?:&|et|and)\s+)?|\s+(?:&|et|and|x|\+)\s+',
  caseSensitive: false,
);

/// « Nas, Ali & Zoé » donne trois noms.
List<String> splitGuests(String text, [Set<String> known = const {}]) {
  final starts = [0];
  final ends = <int>[];
  for (final m in _between.allMatches(text)) {
    ends.add(m.start);
    starts.add(m.end);
  }
  ends.add(text.length);
  final names = <String>[];
  for (var i = 0; i < starts.length;) {
    var j = starts.length - 1;
    // Le plus long nom connu qui commence ici, sinon jusqu'au séparateur.
    for (; j > i; j--) {
      final name = fold(text.substring(starts[i], ends[j]).trim());
      if (_whole.contains(name) || known.contains(name)) break;
    }
    if (ends[j] > starts[i]) names.add(text.substring(starts[i], ends[j]));
    i = j + 1;
  }
  return _unique(names);
}

/// Titre suivi de ses invités : « Granit (feat. Ali & Nas) ».
String titleWith(String title, List<String> guests) {
  final base = withoutGuests(title);
  if (guests.isEmpty) return base;
  final list =
      guests.length == 1
          ? guests.single
          : '${guests.sublist(0, guests.length - 1).join(', ')} '
              '& ${guests.last}';
  return '$base (feat. $list)';
}
