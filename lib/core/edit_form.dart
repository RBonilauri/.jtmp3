import 'library_index.dart';
import 'song.dart';
import 'song_group.dart';

/// Valeur commune à tous les morceaux, `null` si elles diffèrent.
String? common(List<Song> songs, String Function(Song) value) {
  final values = {for (final s in songs) value(s)};
  return values.length == 1 ? values.single : null;
}

/// Modification à écrire pour un champ : `null` si rien n'a changé.
/// Champ vide au départ parce que les valeurs diffèrent : vide = ne pas changer.
String? changed(String? initial, String typed) {
  final text = typed.trim();
  if (initial == null) return text.isEmpty ? null : text;
  return text == initial.trim() ? null : text;
}

/// Artiste d'album à écrire quand [album] réunit plusieurs artistes, sinon
/// Android en ferait un album par artiste.
String? albumArtistFor(
  String? album,
  String? artist,
  List<Song> songs,
  List<SongGroup> albums,
) {
  if (album == null || album.isEmpty) return null;
  final artists = {for (final s in songs) fold(mainArtist(artist ?? s.artist))};
  if (artists.length > 1) return variousArtists;
  final same = albums.where((g) => fold(g.title) == fold(album));
  return same.length == 1 && same.single.subtitle == variousArtists
      ? variousArtists
      : null;
}

/// Valeurs proposées sous un champ : les plus fréquentes, ou celles qui
/// ressemblent à ce qui est tapé.
List<String> suggestions(Iterable<String> all, String typed, {int max = 4}) {
  final counts = <String, int>{};
  for (final v in all) {
    if (v.isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
  }
  final query = fold(typed);
  final found = [
    for (final v in counts.keys)
      if (v != typed.trim() && fold(v).contains(query)) v,
  ]..sort((a, b) {
    int start(String v) => fold(v).startsWith(query) ? 0 : 1;
    final byStart = start(a).compareTo(start(b));
    if (byStart != 0) return byStart;
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : fold(a).compareTo(fold(b));
  });
  return found.take(max).toList();
}
