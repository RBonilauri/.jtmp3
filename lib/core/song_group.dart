import 'artists.dart';
import 'genres.dart';
import 'library_index.dart';
import 'song.dart';

/// Artiste affiché pour un album à plusieurs artistes.
const variousArtists = 'Artistes divers';

enum GroupKind { artist, album, genre }

/// Un artiste, un album ou un style avec ses morceaux.
class SongGroup {
  SongGroup({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.songs,
    required this.unknown,
    this.guestSongs = const [],
    this.parent = '',
  });

  final GroupKind kind;
  final String id;
  final String title;

  /// Artiste pour un album, vide pour un artiste.
  final String subtitle;
  final List<Song> songs;

  /// Morceaux où l'artiste est seulement invité.
  final List<Song> guestSongs;

  /// Pour un sous-style, l'identifiant de son grand style.
  final String parent;

  /// Morceaux sans artiste, album ou style : rangés à la fin.
  final bool unknown;

  String get letter => unknown ? otherLetter : letterOf(title);
  late final DateTime addedAt = [
    ...songs,
    ...guestSongs,
  ].map((s) => s.addedAt).reduce((a, b) => a.isAfter(b) ? a : b);
}

Map<String, List<Song>> _groupBy(List<Song> songs, String Function(Song) key) {
  final groups = <String, List<Song>>{};
  for (final song in songs) {
    (groups[key(song)] ??= []).add(song);
  }
  return groups;
}

/// Un duo est rangé chez ses deux artistes. Un artiste seulement invité a
/// aussi son groupe, avec `songs` vide.
List<SongGroup> artistsOf(List<Song> songs) {
  final names = <String, String>{};
  final own = <String, List<Song>>{};
  final guest = <String, List<Song>>{};
  for (final s in songs) {
    final artists = artistsIn(s.artist);
    for (final a in artists.isEmpty ? const [''] : artists) {
      names[fold(a)] ??= a;
      (own[fold(a)] ??= []).add(s);
    }
  }
  final known = {...own.keys};
  for (final s in songs) {
    for (final g in guestsOf(s, known)) {
      names[fold(g)] ??= g;
      (guest[fold(g)] ??= []).add(s);
    }
  }
  return [
    for (final MapEntry(key: id, value: name) in names.entries)
      SongGroup(
        id: id,
        kind: GroupKind.artist,
        title: id.isEmpty ? 'Artiste inconnu' : name,
        subtitle: '',
        songs: sortSongs(own[id] ?? const [], SortMode.title),
        guestSongs: sortSongs(guest[id] ?? const [], SortMode.title),
        unknown: id.isEmpty,
      ),
  ];
}

/// Albums de [albums] où joue l'artiste, du plus récent au plus ancien.
List<SongGroup> albumsWith(SongGroup artist, List<SongGroup> albums) {
  final ids = {for (final s in artist.songs) s.id};
  int year(SongGroup g) => g.songs.fold(0, (y, s) => s.year > y ? s.year : y);
  return [
    ...albums.where(
      (g) => !g.unknown && g.songs.any((s) => ids.contains(s.id)),
    ),
  ]..sort((a, b) {
    final byYear = year(b) - year(a);
    return byYear != 0 ? byYear : fold(a.title).compareTo(fold(b.title));
  });
}

/// Un morceau à plusieurs styles est rangé dans chacun, et une seule fois
/// dans chaque grand style.
List<SongGroup> genresOf(
  List<Song> songs, [
  StyleTree tree = const StyleTree(),
]) {
  final names = <String, String>{};
  final parents = <String, String>{};
  final found = <String, List<Song>>{};
  for (final s in songs) {
    final styles = stylesIn(s.genre);
    final keys = <String>{if (styles.isEmpty) ''};
    for (final style in styles) {
      final root = tree.rootOf(style);
      final key = fold(style);
      names[key] ??= style;
      names[fold(root)] ??= root;
      if (fold(root) != key) parents[key] = fold(root);
      keys
        ..add(key)
        ..add(fold(root));
    }
    for (final key in keys) {
      (found[key] ??= []).add(s);
    }
  }
  return [
    for (final MapEntry(:key, value: list) in found.entries)
      SongGroup(
        kind: GroupKind.genre,
        id: key,
        title: key.isEmpty ? 'Sans style' : names[key]!,
        subtitle: '',
        songs: sortSongs(list, SortMode.title),
        unknown: key.isEmpty,
        parent: parents[key] ?? '',
      ),
  ];
}

/// Artiste sans ses invités : « Nora Velin feat. Ali » donne « Nora Velin ».
String mainArtist(String artist) =>
    artist
        .split(
          RegExp(r'\s*[,;&/]\s*|\s+(?:feat|ft)\b\.?', caseSensitive: false),
        )
        .first;

List<SongGroup> albumsOf(List<Song> songs) {
  final groups = <SongGroup>[];
  for (final MapEntry(:key, value: list)
      in _groupBy(songs, (s) => fold(s.album)).entries) {
    if (key.isEmpty) {
      groups.add(_album('', 'Album inconnu', '', list, unknown: true));
      continue;
    }
    for (final album in _sameAlbum(list)) {
      groups.add(
        _album(
          album.first.albumId,
          album.first.album,
          _albumArtist(album),
          album,
        ),
      );
    }
  }
  return groups;
}

SongGroup _album(
  String id,
  String title,
  String artist,
  List<Song> songs, {
  bool unknown = false,
}) => SongGroup(
  kind: GroupKind.album,
  id: id,
  title: title,
  subtitle: artist,
  songs: _byTrack(songs),
  unknown: unknown,
);

/// Sépare les albums qui portent le même nom. Deux morceaux vont ensemble si
/// Android les met dans le même album, ou s'ils ont le même artiste.
List<List<Song>> _sameAlbum(List<Song> songs) {
  final groups = <({Set<String> keys, List<Song> songs})>[];
  for (final song in songs) {
    final keys = {
      'album ${song.albumId}',
      if (song.artist.isNotEmpty) 'artiste ${fold(mainArtist(song.artist))}',
    };
    final merged = (keys: keys, songs: [song]);
    groups.removeWhere((g) {
      if (g.keys.intersection(keys).isEmpty) return false;
      merged.keys.addAll(g.keys);
      merged.songs.insertAll(0, g.songs);
      return true;
    });
    groups.add(merged);
  }
  return [for (final g in groups) g.songs];
}

String _albumArtist(List<Song> songs) =>
    songs.map((s) => fold(mainArtist(s.artist))).toSet().length == 1
        ? mainArtist(songs.first.artist)
        : variousArtists;

/// Ordre des pistes ; celles sans numéro viennent après, par titre.
List<Song> _byTrack(List<Song> songs) {
  final sorted = sortSongs(songs, SortMode.title);
  return [
    ...sorted.where((s) => s.track > 0).toList()
      ..sort((a, b) => a.track.compareTo(b.track)),
    ...sorted.where((s) => s.track <= 0),
  ];
}

List<SongGroup> sortGroups(List<SongGroup> groups, SortMode mode) {
  final sorted = sortEntries(
    groups,
    mode,
    title: (g) => g.title,
    letter: (g) => g.letter,
    date: (g) => g.addedAt,
    id: (g) => g.id,
  );
  if (mode == SortMode.artist) return sortByName(sorted, (g) => g.subtitle);
  if (mode == SortMode.count) {
    final places = {for (final (i, g) in sorted.indexed) g: i};
    sorted.sort((a, b) {
      final bySize = b.songs.length - a.songs.length;
      return bySize != 0 ? bySize : places[a]! - places[b]!;
    });
  }
  return sorted;
}
