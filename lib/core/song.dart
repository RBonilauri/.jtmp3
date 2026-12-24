/// Un MP3 du dossier Music.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.uri,
    required this.addedAt,
    required this.duration,
  });

  final String id;
  final String title;

  /// Vide si le fichier n'indique pas d'artiste.
  final String artist;

  /// Adresse `content://` donnée par Android.
  final String uri;
  final DateTime addedAt;
  final Duration duration;

  factory Song.fromMap(Map<Object?, Object?> map) {
    final artist = (map['artist'] as String? ?? '').trim();
    return Song(
      id: '${map['id']}',
      title: (map['title'] as String? ?? '').trim(),
      artist: artist == '<unknown>' ? '' : artist,
      uri: map['uri']! as String,
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        ((map['added'] as num?)?.toInt() ?? 0) * 1000,
      ),
      duration: Duration(
        milliseconds: (map['duration'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}
