import 'genres.dart';
import 'library_index.dart';
import 'song.dart';
import 'song_group.dart';
import 'tag_edit.dart';

/// Morceaux de [added] dont l'artiste n'est pas celui de l'album [group].
List<Song> otherArtists(SongGroup group, List<Song> added) =>
    group.kind != GroupKind.album || group.subtitle == variousArtists
        ? const []
        : [
          for (final s in added)
            if (s.artist.isNotEmpty &&
                fold(mainArtist(s.artist)) != fold(group.subtitle))
              s,
        ];

/// Modifications qui font entrer [added] dans [group].
///
/// Avec [keepArtists], un album peut réunir plusieurs artistes : tous ses
/// morceaux reçoivent alors le même artiste d'album, sinon Android et les
/// autres lecteurs le couperaient en plusieurs.
Map<Song, TagEdit> editsToAdd(
  SongGroup group,
  List<Song> added, {
  bool keepArtists = false,
}) {
  final name = group.title;
  switch (group.kind) {
    case GroupKind.artist:
      return {for (final s in added) s: TagEdit(artist: name)};
    case GroupKind.genre:
      return {
        for (final s in added)
          s: TagEdit(genre: joinStyles([...stylesIn(s.genre), name])),
      };
    case GroupKind.album:
      final several =
          group.subtitle == variousArtists ||
          keepArtists && otherArtists(group, added).isNotEmpty;
      if (several) {
        return {
          for (final s in group.songs)
            if (s.albumArtist != variousArtists)
              s: const TagEdit(albumArtist: variousArtists),
          for (final s in added)
            s: TagEdit(album: name, albumArtist: variousArtists),
        };
      }
      final others = otherArtists(group, added).toSet();
      return {
        for (final s in added)
          s: TagEdit(
            album: name,
            artist:
                group.subtitle.isNotEmpty &&
                        (s.artist.isEmpty || others.contains(s))
                    ? group.subtitle
                    : null,
          ),
      };
  }
}
