import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/library_index.dart';
import 'package:jtmp3/core/play_order.dart';
import 'package:jtmp3/core/playlist.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/song_group.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:jtmp3/data/music_source.dart';
import 'package:jtmp3/data/playlist_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Song song(
  String id, {
  String? title,
  String artist = 'Nora',
  String album = 'Bleu',
  String albumId = '1',
  int track = 0,
}) => Song(
  id: id,
  title: title ?? 'Titre $id',
  artist: artist,
  uri: 'content://$id',
  addedAt: DateTime(2026),
  duration: const Duration(minutes: 3),
  album: album,
  albumId: album.isEmpty ? '' : albumId,
  track: track,
);

class Source implements MusicSource {
  Source(this.list);
  List<Song> list;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> openSettings() async {}
  @override
  Future<List<Song>> songs() async => list;
  @override
  Future<List<Song>> trashed() async => const [];
}

void main() {
  test('artistes regroupés sans tenir compte des accents ni majuscules', () {
    final groups = sortGroups(
      artistsOf([
        song('1', artist: 'Zoé'),
        song('2', artist: 'ZOE'),
        song('3', artist: ''),
        song('4', artist: 'Ali'),
      ]),
      SortMode.title,
    );
    expect(
      [for (final g in groups) (g.title, g.songs.length)],
      [('Ali', 1), ('Zoé', 2), ('Artiste inconnu', 1)],
    );
    expect(groups.last.letter, otherLetter);
  });

  test('albums : ordre des pistes, homonymes séparés', () {
    final groups = albumsOf([
      song('1', track: 2),
      song('2', track: 1),
      song('3', title: 'A sans numéro', artist: 'Ali'),
      song('4', albumId: '9', artist: 'Zoé'),
      song('6', albumId: '10', artist: 'Nora feat. Zoé'),
      song('5', album: ''),
    ]);
    expect(groups.map((g) => g.title), ['Bleu', 'Bleu', 'Album inconnu']);
    // Même artiste principal : réunis même si Android les sépare.
    final various = groups.firstWhere((g) => g.subtitle == variousArtists);
    expect(various.songs.map((s) => s.id), ['2', '1', '3', '6']);
    expect(groups.any((g) => g.subtitle == 'Zoé'), isTrue);
  });

  test('précédent : la limite des 5 secondes est comprise', () {
    expect(previousTarget(3, const Duration(seconds: 5)), 2);
    expect(previousTarget(3, const Duration(milliseconds: 5001)), isNull);
    expect(previousTarget(0, Duration.zero), isNull);
  });

  test('modes dans l’ordre demandé', () {
    expect(PlayMode.auto.next, PlayMode.shuffle);
    expect(PlayMode.shuffle.next, PlayMode.repeatOne);
    expect(PlayMode.repeatOne.next, PlayMode.auto);
  });

  test('playlists enregistrées, et retrouvées si Android renumérote', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final source = Source([song('1'), song('2'), song('3')]);
    final library = LibraryController(source, prefs);
    await library.load();
    final first = PlaylistController(prefs, library);
    final id = first.create('  Route ').id;
    expect(first.add(id, source.list), 3);
    expect(first.add(id, [source.list.first]), 0);
    first.toggleFavorite(source.list[1]);
    first.move(id, 2, 0);

    // Nouvelle ouverture, fichiers renumérotés et un fichier absent.
    source.list = [
      song('71', title: 'Titre 1'),
      song('73', title: 'Titre 3'),
      song('1', title: 'Autre chose'),
    ];
    final again = LibraryController(source, prefs);
    final second = PlaylistController(prefs, again);
    await again.load();
    expect(second.byId(id)!.name, 'Route');
    expect(second.songsOf(id).map((s) => s.id), ['73', '71']);
    expect(second.songsOf(Playlist.favoritesId), isEmpty);

    // Le fichier revient : il a gardé sa place dans les favoris.
    source.list = [...source.list, song('2')];
    await again.load();
    expect(second.isFavorite(song('2')), isTrue);
    second.remove(id, source.list.first);
    expect(second.songsOf(id).map((s) => s.id), ['73', '2']);
    second.delete(id);
    second.delete(Playlist.favoritesId);
    expect(second.playlists.single.isFavorites, isTrue);
  });

  test('playlists illisibles : on repart sans planter', () async {
    SharedPreferences.setMockInitialValues({'playlists': '[{"id":4}]'});
    final prefs = await SharedPreferences.getInstance();
    final c = PlaylistController(prefs, LibraryController(Source([]), prefs));
    expect(c.playlists.single.isFavorites, isTrue);
    expect(prefs.getString('playlists.illisible'), isNotNull);
  });
}
