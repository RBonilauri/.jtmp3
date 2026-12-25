import 'song.dart';

/// Morceau enregistré dans une playlist. Android peut renuméroter les
/// fichiers : titre, artiste et durée permettent alors de le retrouver.
class SongRef {
  const SongRef(this.id, this.title, this.artist, this.milliseconds);

  SongRef.of(Song s) : this(s.id, s.title, s.artist, s.duration.inMilliseconds);

  factory SongRef.fromJson(Map<String, dynamic> json) => SongRef(
    json['id'] as String,
    json['title'] as String,
    json['artist'] as String,
    json['ms'] as int,
  );

  final String id;
  final String title;
  final String artist;
  final int milliseconds;

  String get signature => '$title\n$artist\n$milliseconds';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'ms': milliseconds,
  };
}

class Playlist {
  const Playlist({required this.id, required this.name, required this.refs});

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
    id: json['id'] as String,
    name: json['name'] as String,
    refs: [
      for (final r in json['songs'] as List<dynamic>)
        SongRef.fromJson(r as Map<String, dynamic>),
    ],
  );

  static const favoritesId = 'favorites';
  static const emptyFavorites = Playlist(
    id: favoritesId,
    name: 'Favoris',
    refs: [],
  );

  final String id;
  final String name;
  final List<SongRef> refs;

  bool get isFavorites => id == favoritesId;

  Playlist copyWith({String? name, List<SongRef>? refs}) =>
      Playlist(id: id, name: name ?? this.name, refs: refs ?? this.refs);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'songs': [for (final r in refs) r.toJson()],
  };
}

/// Retrouve les morceaux du téléphone à partir de leurs références.
class SongLookup {
  SongLookup(List<Song> songs)
    : _byId = {for (final s in songs) s.id: s},
      _bySignature = {for (final s in songs) SongRef.of(s).signature: s};

  final Map<String, Song> _byId;
  final Map<String, Song> _bySignature;

  /// [edited] : morceaux dont .jtmp3 vient de changer le titre.
  Song? find(SongRef ref, {Set<String> edited = const {}}) {
    final song = _byId[ref.id];
    return song != null && (song.title == ref.title || edited.contains(ref.id))
        ? song
        : _bySignature[ref.signature];
  }

  /// Retrouve aussi un morceau dont le titre a changé, à sa durée.
  Song? findRenamed(SongRef ref) {
    final song = _byId[ref.id];
    return song != null && song.duration.inMilliseconds == ref.milliseconds
        ? song
        : find(ref);
  }
}
