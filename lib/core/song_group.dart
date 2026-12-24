import 'library_index.dart';
import 'song.dart';

/// Un artiste ou un album avec ses morceaux.
class SongGroup {
  SongGroup({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.songs,
    required this.unknown,
  });

  final String id;
  final String title;

  /// Artiste pour un album, vide pour un artiste.
  final String subtitle;
  final List<Song> songs;

  /// Morceaux sans artiste ou sans album : rangés à la fin.
  final bool unknown;

  String get letter => unknown ? otherLetter : letterOf(title);
  late final DateTime addedAt = songs
      .map((s) => s.addedAt)
      .reduce((a, b) => a.isAfter(b) ? a : b);
}

Map<String, List<Song>> _groupBy(List<Song> songs, String Function(Song) key) {
  final groups = <String, List<Song>>{};
  for (final song in songs) {
    (groups[key(song)] ??= []).add(song);
  }
  return groups;
}

List<SongGroup> artistsOf(List<Song> songs) => [
  for (final MapEntry(:key, value: list)
      in _groupBy(songs, (s) => fold(s.artist)).entries)
    SongGroup(
      id: key,
      title: key.isEmpty ? 'Artiste inconnu' : list.first.artist,
      subtitle: '',
      songs: sortSongs(list, SortMode.title),
      unknown: key.isEmpty,
    ),
];

List<SongGroup> albumsOf(List<Song> songs) => [
  for (final MapEntry(:key, value: list)
      in _groupBy(songs, (s) => s.album.isEmpty ? '' : s.albumId).entries)
    SongGroup(
      id: key,
      title: key.isEmpty ? 'Album inconnu' : list.first.album,
      subtitle: key.isEmpty ? '' : _albumArtist(list),
      songs: _byTrack(list),
      unknown: key.isEmpty,
    ),
];

String _albumArtist(List<Song> songs) =>
    songs.map((s) => fold(s.artist)).toSet().length == 1
        ? songs.first.artist
        : 'Artistes divers';

/// Ordre des pistes ; celles sans numéro viennent après, par titre.
List<Song> _byTrack(List<Song> songs) {
  final sorted = sortSongs(songs, SortMode.title);
  return [
    ...sorted.where((s) => s.track > 0).toList()
      ..sort((a, b) => a.track.compareTo(b.track)),
    ...sorted.where((s) => s.track <= 0),
  ];
}

List<SongGroup> sortGroups(List<SongGroup> groups, SortMode mode) =>
    sortEntries(
      groups,
      mode,
      title: (g) => g.title,
      letter: (g) => g.letter,
      date: (g) => g.addedAt,
      id: (g) => g.id,
    );
