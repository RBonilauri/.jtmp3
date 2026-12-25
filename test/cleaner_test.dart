import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/music_match.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/cleaner.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:jtmp3/data/music_search.dart';
import 'package:jtmp3/data/playlist_controller.dart';
import 'package:jtmp3/data/tag_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen_test.dart' show FakeCovers, FakePlayback;
import 'support_natif.dart';
import 'support_tags.dart';

Song song(
  String id,
  String title, {
  String artist = '',
  String album = '',
  int seconds = 200,
  String? file,
}) => Song(
  id: id,
  title: title,
  artist: artist,
  album: album,
  uri: 'content://$id',
  addedAt: DateTime(2026),
  duration: Duration(seconds: seconds),
  fileName: file ?? '$title.mp3',
);

Map<String, dynamic> recording(
  String title,
  List<(String, String)> credits, {
  int length = 200000,
  String kind = '',
  List<Map<String, dynamic>> releases = const [],
}) => {
  'title': title,
  'length': length,
  'disambiguation': kind,
  'artist-credit': [
    for (final (name, join) in credits) {'name': name, 'joinphrase': join},
  ],
  'releases': releases,
};

Map<String, dynamic> release(
  String title,
  String date,
  String type, {
  List<String> extra = const [],
}) => {
  'title': title,
  'date': date,
  'status': 'Official',
  'release-group': {
    'id': 'g-$title',
    'primary-type': type,
    'secondary-types': extra,
  },
};

class FakeSearch implements MusicSearch {
  final queries = <String>[];
  final answers = <String, List<Map<String, dynamic>>>{};
  bool offline = false;

  @override
  Future<Map<String, dynamic>> search(String query) async {
    if (offline) throw const SocketException('hors ligne');
    queries.add(query);
    for (final e in answers.entries) {
      if (query.contains(e.key)) return {'recordings': e.value};
    }
    return {'recordings': <dynamic>[]};
  }

  @override
  Future<bool> cover(String id, File file) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('résultat internet', () {
    FoundSong? match(
      List<Map<String, dynamic>> recordings, {
      String title = 'Granit',
      String artist = 'Nora Velin',
      int seconds = 200,
    }) => bestMatch(
      {'recordings': recordings},
      title: title,
      artist: artist,
      duration: Duration(seconds: seconds),
    );

    test("choisit l'album, pas la compilation ni le concert", () {
      final found = match([
        recording(
          'Granit (live)',
          [('Nora Velin', '')],
          releases: [release('En concert', '2010', 'Album')],
        ),
        recording(
          'Granit',
          [('Nora Velin', '')],
          length: 203000,
          releases: [
            release('Tubes', '2003', 'Album', extra: ['Compilation']),
            release('Granit', '2004-01-02', 'Single'),
            release('Rive gauche', '2005-05-05', 'Album'),
          ],
        ),
      ]);
      expect(found!.album, 'Rive gauche');
      expect(found.year, '2005');
      expect(found.sure, isTrue);
    });

    test('invités, sens inversé, autre artiste', () {
      final guest = match([
        recording('Granit', [('Nora Velin', ' feat. '), ('Ali', '')]),
      ]);
      expect(
        (guest!.title, guest.artist),
        ('Granit (feat. Ali)', 'Nora Velin'),
      );
      final listed = match([
        recording('Granit', [('Nora Velin', ' & '), ('Ali', '')]),
      ], title: 'Granit (feat. Ali)');
      expect(
        (listed!.title, listed.artist),
        ('Granit (feat. Ali)', 'Nora Velin'),
      );
      final swapped = match(
        [
          recording('Granit', [('Nora Velin', '')]),
        ],
        title: 'Nora Velin',
        artist: 'Granit',
      );
      expect((swapped!.title, swapped.artist), ('Granit', 'Nora Velin'));
      expect(
        match([
          recording('Granit', [('Un autre', '')]),
        ]),
        isNull,
      );
    });

    test('sans artiste : la durée doit correspondre', () {
      final list = [
        recording('Granit', [('Nora Velin', '')], length: 201000),
      ];
      expect(match(list, artist: '')!.sure, isFalse);
      expect(match(list, artist: '', seconds: 240), isNull);
    });

    test('recherche protégée des guillemets', () {
      expect(
        searchQuery('Dis "oui" (feat. Ali)', 'Nora'),
        r'recording:"Dis \"oui\"" AND artist:"Nora"',
      );
    });
  });

  group('nettoyage', () {
    late FakePhone phone;
    late LibraryController library;
    late TagEditor editor;
    late FakeSearch search;
    late Cleaner cleaner;

    Future<void> start(List<Song> songs) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      phone = FakePhone(songs);
      library = LibraryController(phone, prefs);
      final playlists = PlaylistController(prefs, library);
      final covers = FakeCovers();
      editor = TagEditor(
        phone,
        library,
        playlists,
        FakePlayback(),
        prefs,
        covers: covers,
      );
      search = FakeSearch();
      cleaner = Cleaner(prefs, library, editor, covers, search, FakeNatif());
      await library.load();
    }

    Song now(String id) => library.sorted.firstWhere((s) => s.id == id);

    test('écrit, renomme, puis remet tout comme avant', () async {
      await start([
        song('1', 'Nora Velin - Granit (Official Video)', file: 'x_1.mp3'),
        song('2', 'Aube', artist: 'Nora Velin', file: 'Nora Velin - Aube.mp3'),
        song('3', 'Abri', artist: 'Nora Velin', file: 'abri.mp3'),
      ]);
      expect(
        cleaner.proposals.map((p) => p.song.id),
        unorderedEquals(['1', '3']),
      );
      phone.stuck.add('3');
      final outcome = await cleaner.apply(cleaner.proposals);
      expect(outcome.done, 2);
      expect((now('1').title, now('1').artist), ('Granit', 'Nora Velin'));
      expect(now('1').fileName, 'Nora Velin - Granit.mp3');
      // Nom refusé par Android : le morceau reste utilisable.
      expect(now('3').fileName, 'abri.mp3');

      final undo = await editor.undoLast();
      expect(undo.failed, isEmpty);
      expect(now('1').title, 'Nora Velin - Granit (Official Video)');
      expect(now('1').artist, '');
      expect(now('1').fileName, 'x_1.mp3');
      expect(editor.history, isEmpty);
    });

    test('recherche : pause, reprise, hors ligne', () async {
      await start([
        song('1', 'Granit - Nora Velin', file: 'a.mp3'),
        song('2', 'Aube', artist: 'Nora Velin'),
      ]);
      search.answers['Granit'] = [
        recording(
          'Granit',
          [('Nora Velin', '')],
          releases: [release('Rive gauche', '2005', 'Album')],
        ),
      ];
      search.offline = true;
      await cleaner.startSearch();
      expect(cleaner.problem, isNotNull);
      expect(cleaner.searched, 0);
      search.offline = false;
      await cleaner.startSearch();
      expect(cleaner.problem, isNull);
      expect(cleaner.searched, 2);
      final p = cleaner.proposals.firstWhere((p) => p.song.id == '1');
      expect((p.title, p.artist, p.sure), ('Granit', 'Nora Velin', true));
      expect((p.album, p.year), ('Rive gauche', '2005'));
      // Rien n'est cherché deux fois.
      final n = search.queries.length;
      await cleaner.startSearch();
      expect(search.queries, hasLength(n));
    });

    test('corriger à la main, laisser tel quel', () async {
      await start([
        song('1', 'Granit - Nora Velin', file: 'a.mp3'),
        song('2', 'Truc - Machin', file: 'b.mp3'),
      ]);
      cleaner.correct(now('1'), 'Granit', 'Nora Velin');
      cleaner.keep(now('2'));
      final p = cleaner.proposals.single;
      expect((p.title, p.artist, p.sure), ('Granit', 'Nora Velin', true));
      cleaner.rename = false;
      expect(cleaner.proposals.single.fileName, isNull);
    });

    test('doublons : même durée, le mieux rempli gardé', () async {
      await start([
        song('1', 'Nora Velin - Granit', file: 'a.mp3'),
        song('2', 'Granit', artist: 'Nora Velin', album: 'Rive', seconds: 202),
        song('3', 'Granit', artist: 'Nora Velin', seconds: 260),
        song('4', 'Granit (Live)', artist: 'Nora Velin'),
        song('5', 'Granit', artist: 'Un autre'),
      ]);
      expect(
        [for (final g in cleaner.duplicates) g.map((s) => s.id).join()],
        ['21'],
      );
    });

    test('un vieil historique reste annulable', () {
      final file = EditedFile.fromJson({
        'id': '1',
        'name': 'a.mp3',
        'backup': {
          'major': 3,
          'had': true,
          'ids': <String>[],
          'frames': <Object>[],
        },
      });
      expect(file.matches('a.mp3'), isTrue);
      expect(file.matches('b.mp3'), isFalse);
      expect(file.backup.frames, isEmpty);
    });
  });
}
