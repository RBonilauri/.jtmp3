import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jtmp3/core/app_release.dart';
import 'package:jtmp3/core/library_index.dart';
import 'package:jtmp3/core/play_order.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/cleaner.dart';
import 'package:jtmp3/data/cover_store.dart';
import 'package:jtmp3/data/home_widget.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:jtmp3/data/listening.dart';
import 'package:jtmp3/data/listening_log.dart';
import 'package:jtmp3/data/playback.dart';
import 'package:jtmp3/data/playlist_controller.dart';
import 'package:jtmp3/data/sleep_timer.dart';
import 'package:jtmp3/data/sound_analysis.dart';
import 'package:jtmp3/data/sound_effects.dart';
import 'package:jtmp3/data/stats.dart';
import 'package:jtmp3/data/tag_editor.dart';
import 'package:jtmp3/data/theme_setting.dart';
import 'package:jtmp3/data/trash.dart';
import 'package:jtmp3/data/update_controller.dart';
import 'package:jtmp3/data/visualizer_setting.dart';
import 'package:jtmp3/ui/app.dart';
import 'package:jtmp3/ui/artist_stats.dart';
import 'package:jtmp3/ui/cover.dart';
import 'package:jtmp3/ui/group_tile.dart';
import 'package:jtmp3/ui/services.dart';
import 'package:jtmp3/ui/song_tile.dart';
import 'package:jtmp3/ui/sound_sheet.dart';
import 'package:jtmp3/core/visual_scene.dart';
import 'package:jtmp3/ui/visual_art.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cleaner_test.dart' show FakeSearch;
import 'support_natif.dart';
import 'support_sound.dart';
import 'support_stats.dart';
import 'support_tags.dart';

String releaseJson(int build, [String version = '1.2.0']) =>
    '{"name":".jtmp3 $version (build $build)","assets":[{"name":"jtmp3.apk",'
    '"browser_download_url":"https://example.com/jtmp3.apk"}]}';

class FakeUpdates implements UpdateSource {
  FakeUpdates({this.latest = 5, this.failInstall = false});
  int? latest;
  bool failInstall;
  bool left = false;
  bool canInstall = true;
  Uri? opened;
  void Function(double)? report;
  Completer<void>? pending;
  @override
  Future<String> latestReleaseJson() async =>
      latest == null ? throw Exception('hors ligne') : releaseJson(latest!);
  @override
  Future<bool> downloadAndInstall(
    AppRelease release,
    ValueChanged<double> onProgress,
  ) async {
    report = onProgress;
    if (failInstall) throw Exception('coupure');
    await pending?.future;
    return canInstall;
  }

  @override
  Future<void> leaveForInstaller() async => left = true;
  @override
  Future<void> openInBrowser(Uri url) async => opened = url;
}

class FakePlayback extends Playback {
  @override
  List<QueueItem> queue = const [];
  @override
  int? index;
  @override
  bool playing = false;
  @override
  PlayMode mode = PlayMode.auto;
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<String?> error = ValueNotifier(null);
  @override
  Duration get duration => current?.duration ?? Duration.zero;
  @override
  Duration get now => position.value;
  @override
  final ValueNotifier<int?> audioSession = ValueNotifier(null);
  double volume = 1;
  @override
  Future<void> setVolume(double v) async => volume = v;

  Future<void> _set(void Function() change) async {
    change();
    notifyListeners();
  }

  @override
  Future<void> playFrom(List<Song> songs, int index) => _set(() {
    queue = [for (final s in songs) QueueItem(s)];
    this.index = index;
    playing = true;
  });
  @override
  List<int> get originalOrder => [for (var i = 0; i < queue.length; i++) i];
  @override
  Future<void> restore(
    List<Song> songs,
    int index,
    Duration at, {
    PlayMode mode = PlayMode.auto,
    List<int>? order,
  }) => _set(() {
    queue = [for (final s in songs) QueueItem(s)];
    this.index = index;
  });
  @override
  Future<void> toggle() => _set(() => playing = !playing);
  @override
  Future<void> next() => _set(() => index = index! + 1);
  @override
  Future<void> previous() => _set(() => index = index! - 1);
  @override
  Future<void> seek(Duration p) async => position.value = p;
  @override
  Future<void> setMode(PlayMode m) => _set(() => mode = m);
  @override
  void updateSongs(Map<String, Song> byId) => _set(() {
    for (final q in queue) {
      q.song = byId[q.song.id] ?? q.song;
    }
  });
  @override
  Future<void> forget(Set<String> ids) => _set(() {
    queue = [...queue.where((q) => !ids.contains(q.song.id))];
    index = queue.isEmpty ? null : 0;
  });
  @override
  Future<void> whileReleased(Set<String> ids, Future<void> Function() action) =>
      action();
  @override
  Future<void> jumpTo(QueueItem item) =>
      _set(() => index = queue.indexOf(item));
  @override
  Future<void> playNext(Song song) =>
      _set(() => queue = [...queue]..insert(index! + 1, QueueItem(song)));
  @override
  Future<void> removeFromQueue(QueueItem item) =>
      _set(() => queue = [...queue]..remove(item));
  @override
  Future<void> moveInQueue(QueueItem item, int to) => _set(
    () =>
        queue =
            [...queue]
              ..remove(item)
              ..insert(to, item),
  );
}

/// Pochette d'essai pour un morceau sur deux, si COVER indique une image.
class FakeCovers extends CoverStore {
  FakeCovers([this.paths]);

  /// Image par morceau.
  final Map<String, String>? paths;
  final chosen = <String>{};
  @override
  void choose(Iterable<Song> songs, String? path) {
    path == null
        ? chosen.removeAll(songs.map((s) => s.id))
        : chosen.addAll(songs.map((s) => s.id));
    notifyListeners();
  }

  @override
  bool hasChosen(Song song) => chosen.contains(song.id);
  @override
  Future<String?> path(Song song, {required bool large}) async =>
      paths != null
          ? paths![song.id]
          : song.artist == 'Nora Velin'
          ? Platform.environment['COVER']
          : null;
}

const _words = [
  'Aube', 'Bitume', 'Cascade', 'Dérive', 'Éclipse', 'Faubourg', 'Granit', //
  'Horizon', 'Indigo', 'Jachère', 'Lagune', 'Mirage', 'Nébuleuse', 'Orage',
  'Passerelle', 'Rivage', 'Sillage', 'Tournesol', 'Vertige', 'Zénith',
];
const _ends = ['', ' de nuit', ' (live)', ' bleu', ' sans fin', ' à deux'];
const _artists = ['Les Quais', 'Nora Velin', '', 'Atlas Mineur'];

final songs = [
  for (var i = 0; i < _words.length * _ends.length; i++)
    Song(
      id: '$i',
      title: _words[i % _words.length] + _ends[i ~/ _words.length],
      artist: _artists[i % 4],
      album: const ['Rive gauche', 'Phares', '', 'Mineur'][i % 4],
      albumId: '${i % 4}',
      uri: 'content://$i',
      fileName: '$i.mp3',
      addedAt: DateTime(2026).add(Duration(hours: i * 37 % 1000)),
      duration: Duration(seconds: 150 + i * 53 % 200),
    ),
];

Future<FakePlayback> pump(
  WidgetTester tester, {
  FakePhone? source,
  FakeUpdates? updates,
  FakeNatif? natif,
  FakeSound? sound,
  FakeCovers? covers,
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  List<Listen> listens = const [],
}) async {
  tester.view.physicalSize = const Size(1160, 2576);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final prefs = await SharedPreferences.getInstance();
  final playback = FakePlayback();
  final phone = source ?? FakePhone(songs);
  final library = LibraryController(phone, prefs);
  final playlists = PlaylistController(prefs, library);
  final effects = SoundEffects(prefs, playback, FakeTools());
  final editor = TagEditor(phone, library, playlists, playback, prefs);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('shot'),
      child: JtMp3App(
        services: Services(
          library: library,
          playlists: playlists,
          editor: editor,
          cleaner: Cleaner(
            prefs,
            library,
            editor,
            FakeCovers(),
            FakeSearch(),
            FakeNatif(),
          ),
          playback: playback,
          covers: covers ?? FakeCovers(),
          trash: Trash(phone, phone, library, playback),
          widget: HomeWidget(natif ?? FakeNatif(), playback, FakeCovers()),
          listening: Listening(prefs, playback, library),
          stats: Stats(
            FakeLog(listens),
            library,
            clock: () => DateTime(2026, 12, 25, 13),
          ),
          effects: effects,
          sleep: SleepTimer(playback, effects),
          theme: ThemeSetting(prefs),
          visualizer: VisualizerSetting(prefs, playback),
          sound: SoundAnalysis(sound ?? FakeSound()),
          update: UpdateController(
            updates ?? FakeUpdates(),
            build: 5,
            version: '1.1.0',
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return playback;
}

Future<void> sortBy(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Trier'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.tap(find.text('Confirmer'));
  await tester.pumpAndSettle();
}

Future<void> openPlaylists(WidgetTester tester) async {
  await tester.tap(find.text('Playlists'));
}

/// Laisse le temps aux images de se décoder.
Future<void> images(WidgetTester tester) async {
  if (Platform.environment['COVER'] == null) return;
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
  }
}

/// Enregistre une capture si SHOTS indique un dossier.
Future<void> shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final box = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('shot')),
  );
  await tester.runAsync(() async {
    final image = await box.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    final fonts = Platform.environment['FONTS'];
    if (fonts == null) return;
    for (final (family, files) in [
      ('Roboto', ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']),
      ('MaterialIcons', ['MaterialIcons-Regular']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        final ext = family == 'Roboto' ? 'ttf' : 'otf';
        loader.addFont(
          File('$fonts/$f.$ext').readAsBytes().then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('glisser sur la barre A-Z amène à la bonne lettre', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Aube'), findsOneWidget);
    final bar = tester.getRect(find.byKey(const Key('alphabet-bar')));
    // 27 repères (#, A-Z) : M est le 14e.
    final gesture = await tester.startGesture(
      Offset(bar.center.dx, bar.top + bar.height * 2.5 / 27),
    );
    await gesture.moveTo(
      Offset(bar.center.dx, bar.top + bar.height * 13.5 / 27),
    );
    await tester.pump();
    expect(find.byKey(const Key('alphabet-bubble')), findsOneWidget);
    final top = tester.getTopLeft(find.byType(ListView)).dy;
    expect(tester.getTopLeft(find.text('Mirage')).dy, closeTo(top, 30));
    await shot(tester, 'alphabet');
    await gesture.up();
    await tester.pump();
    expect(find.byKey(const Key('alphabet-bubble')), findsNothing);
  });

  testWidgets('un simple appui sur une lettre suffit', (tester) async {
    await pump(tester);
    final bar = tester.getRect(find.byKey(const Key('alphabet-bar')));
    await tester.tapAt(Offset(bar.center.dx, bar.bottom - 3));
    await tester.pumpAndSettle();
    expect(find.text('Zénith'), findsOneWidget);
    expect(find.byKey(const Key('alphabet-bubble')), findsNothing);
  });

  testWidgets('tri par date : sans lettres, et choix retenu', (tester) async {
    await pump(tester);
    await sortBy(tester, "Date d'ajout");
    expect(find.byKey(const Key('alphabet-bar')), findsNothing);
    final newest = songs.reduce((a, b) => a.addedAt.isAfter(b.addedAt) ? a : b);
    final top = tester.getTopLeft(find.byType(ListView)).dy;
    expect(tester.getTopLeft(find.text(newest.title)).dy, closeTo(top, 30));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('sort'), 'recent');
    await shot(tester, 'recent');
  });

  testWidgets('chercher, lancer, puis continuer dans toute la liste', (
    tester,
  ) async {
    final playback = await pump(tester);
    await tester.enterText(find.byType(TextField), 'eclipse');
    await tester.pumpAndSettle();
    expect(find.text('6 titres'), findsOneWidget);
    await shot(tester, 'recherche');
    await tester.tap(find.text('Éclipse bleu'));
    await tester.pumpAndSettle();
    expect(playback.current!.title, 'Éclipse bleu');
    expect(playback.queue.length, songs.length);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Lecture'), findsOneWidget);
  });

  testWidgets('lecteur en bas, thème clair', (tester) async {
    final playback = await pump(tester, brightness: Brightness.light);
    await tester.tap(find.text('Aube de nuit'));
    playback.position.value = const Duration(seconds: 71);
    await tester.pumpAndSettle();
    expect(find.text('1:11'), findsOneWidget);
    await shot(tester, 'clair');
    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(playback.position.value, isNot(const Duration(seconds: 71)));
  });

  testWidgets('demande puis refus de l\'autorisation', (tester) async {
    final source =
        FakePhone(songs)
          ..allowed = false
          ..grants = false;
    await pump(tester, source: source);
    await tester.tap(find.text("Autoriser l'accès"));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir les réglages'), findsOneWidget);
    // Accès donné dans les réglages, puis retour dans l'app.
    source.allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsOneWidget);
  });

  testWidgets('dossier vide et grande police sans débordement', (tester) async {
    await pump(tester, source: FakePhone([]), textScale: 2);
    expect(find.text('Aucun MP3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    final playback = await pump(tester, textScale: 2);
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('mode nuit choisi dans les options et retenu', (tester) async {
    await pump(tester, brightness: Brightness.light);
    Brightness shown() =>
        Theme.of(tester.element(find.byType(ListView))).brightness;
    expect(shown(), Brightness.light);
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    expect(find.text("L'app est à jour."), findsOneWidget);
    await tester.tap(find.text('Nuit'));
    await tester.pumpAndSettle();
    expect(shown(), Brightness.dark);
    await shot(tester, 'options');
    final prefs = await SharedPreferences.getInstance();
    expect(ThemeSetting(prefs).value, ThemeMode.dark);
  });

  testWidgets('nouvelle version : bannière, avancement, installeur', (
    tester,
  ) async {
    final updates = FakeUpdates(latest: 6)..pending = Completer();
    await pump(tester, updates: updates);
    expect(find.text('Version 1.2.0 disponible'), findsOneWidget);
    await shot(tester, 'maj');
    await tester.tap(find.text('Mettre à jour'));
    await tester.pump();
    updates.report!(0.42);
    await tester.pump();
    expect(find.text('Téléchargement : 42 %'), findsOneWidget);
    await shot(tester, 'telechargement');
    expect(updates.left, isFalse);
    updates.pending!.complete();
    await tester.pumpAndSettle();
    expect(updates.left, isTrue);
  });

  testWidgets('échec : navigateur proposé, app toujours là', (tester) async {
    final updates = FakeUpdates(latest: 6, failInstall: true);
    await pump(tester, updates: updates, textScale: 2);
    await tester.tap(find.text('Mettre à jour'));
    await tester.pumpAndSettle();
    expect(updates.left, isFalse);
    await tester.ensureVisible(find.text('Via le navigateur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Via le navigateur'));
    expect(updates.opened, Uri.parse('https://example.com/jtmp3.apk'));
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    expect(find.text('Installer la version 1.2.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hors ligne : pas de bannière, message dans les options', (
    tester,
  ) async {
    await pump(tester, updates: FakeUpdates(latest: null));
    expect(find.text('Mettre à jour'), findsNothing);
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vérification impossible'), findsOneWidget);
  });

  testWidgets('page de lecture : cinq boutons, mode et favori', (tester) async {
    final playback = await pump(tester);
    await tester.tap(find.text('Bitume'));
    playback.position.value = const Duration(seconds: 71);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    expect(find.text('Lecture auto'), findsOneWidget);
    expect(find.text('1:11'), findsOneWidget);
    await images(tester);
    await shot(tester, 'lecture');
    for (final label in ['Aléatoire', 'Musique en boucle', 'Lecture auto']) {
      await tester.tap(find.byTooltip(playback.mode.label));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Retirer des favoris'), findsOneWidget);
    await tester.tap(find.byTooltip('Suivant'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ajouter aux favoris'), findsOneWidget);
    await tester.fling(find.byTooltip('Fermer'), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Liste de lecture'), findsNothing);
    await openPlaylists(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoris'));
    await tester.pumpAndSettle();
    expect(find.text('Bitume'), findsOneWidget);
  });

  testWidgets('liste de lecture : suite, retirer, déplacer, y aller', (
    tester,
  ) async {
    final playback = await pump(tester);
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Liste de lecture'));
    await tester.pumpAndSettle();
    await shot(tester, 'file');
    await tester.tap(find.byTooltip('Retirer de la liste de lecture').first);
    await tester.pumpAndSettle();
    expect(playback.queue[1].song.title, songs[2].title);
    final handle = find.byIcon(Icons.drag_handle).first;
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(playback.queue[1].song.title, songs[3].title);
    expect(playback.queue[2].song.title, songs[2].title);
    await tester.tap(find.text(songs[4].title));
    await tester.pumpAndSettle();
    expect(playback.current!.title, songs[4].title);
  });

  testWidgets('glisser entre onglets, ouvrir un album et le lire', (
    tester,
  ) async {
    final playback = await pump(tester);
    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text('Artiste inconnu'), findsOneWidget);
    await images(tester);
    await shot(tester, 'artistes');
    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phares'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lire'));
    await tester.pumpAndSettle();
    await images(tester);
    await shot(tester, 'album');
    expect(playback.queue.length, 30);
    expect(playback.queue.every((i) => i.song.album == 'Phares'), isTrue);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('stats : tous les écrans, texte x$scale', (tester) async {
      await pump(tester, listens: fakeListens(songs), textScale: scale);
      Future<void> see(String text) async {
        for (var i = 0; i < 30 && find.text(text).evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -200));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text(text).first);
        await tester.pumpAndSettle();
      }

      Future<void> tapOn(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byTooltip('Stats'));
      await tester.pumpAndSettle();
      expect(find.text('Cette semaine'), findsOneWidget);
      await tapOn('Mois');
      expect(find.text('Décembre 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Période précédente'));
      await tester.pumpAndSettle();
      expect(find.text('Novembre 2026'), findsOneWidget);
      await tapOn('Tout');
      await see('Voir tout');
      await tester.tap(find.text('Voir tout').first);
      await tester.pumpAndSettle();
      expect(find.text('Classements'), findsOneWidget);
      for (final tab in ['Morceaux', 'Albums', 'Styles', 'Artistes']) {
        await tapOn(tab);
      }
      await tapOn('Par temps');
      expect(find.text('Par écoutes'), findsOneWidget);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await see("Mes habitudes d'écoute");
      await tapOn("Mes habitudes d'écoute");
      expect(find.textContaining('Surtout '), findsOneWidget);
      await see('Ta plus longue séance');
      await see('Le plus écouté en boucle');
      await see('Ton oiseau de nuit');
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await see('Rétro : novembre 2026');
      await tapOn('Rétro : novembre 2026');
      expect(find.text('Ton mois de novembre'), findsOneWidget);
      while (find.text('Suivant').evaluate().isNotEmpty) {
        await tapOn('Suivant');
      }
      expect(find.text('Ta plus grosse journée'), findsOneWidget);
      await tapOn('Terminer');
      expect(find.text('Rétro : novembre 2026'), findsOneWidget);
    });
  }

  testWidgets("stats dans la page d'un artiste", (tester) async {
    await pump(tester, listens: fakeListens(songs));
    await tester.tap(find.text('Artistes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nora Velin'));
    await tester.pumpAndSettle();
    expect(find.text('de tes artistes'), findsOneWidget);
    expect(find.textContaining('Première écoute le'), findsOneWidget);
    expect(find.text('Tes plus écoutés'), findsOneWidget);
  });

  testWidgets("image d'un artiste : son album le plus écouté", (tester) async {
    Song song(String id, String title, String album) => Song(
      id: id,
      title: title,
      artist: 'Ali',
      album: album,
      albumId: album,
      uri: id,
      fileName: '$id.mp3',
      addedAt: DateTime(2026),
      duration: const Duration(minutes: 3),
    );
    final all = [
      song('1', 'Aube', ''),
      song('2', 'Bitume', 'Phares'),
      song('3', 'Cascade', 'Rive gauche'),
      song('4', 'Dérive', 'Rive gauche'),
    ];
    // « Aube » vient en premier mais n'a pas d'image, « Cascade » non plus.
    await pump(
      tester,
      source: FakePhone(all),
      covers: FakeCovers({'2': '/phares.png', '4': '/rive.png'}),
      listens: [
        for (final (i, s) in [all[1], all[2], all[3]].indexed)
          Listen.of(s, DateTime(2026, 12, 24, 10 + i), s.duration),
      ],
    );
    await tester.tap(find.text('Artistes'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GroupTile, 'Ali'));
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(
      find.descendant(
        of: find.byType(ArtistCover),
        matching: find.byType(Image),
      ),
    );
    final file = (image.image as ResizeImage).imageProvider as FileImage;
    expect(file.file.path, '/rive.png');
  });

  testWidgets('stats vides', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Stats'));
    await tester.pumpAndSettle();
    expect(find.text("Pas encore d'écoutes"), findsOneWidget);
  });

  testWidgets("albums dans la page d'un artiste", (tester) async {
    final playback = await pump(tester);
    await tester.tap(find.text('Artistes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nora Velin'));
    await tester.pumpAndSettle();
    expect(find.text('Album'), findsOneWidget);
    expect(find.text('Morceaux'), findsOneWidget);
    await tester.tap(find.text('Phares'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lire'));
    await tester.pumpAndSettle();
    expect(playback.queue.every((q) => q.song.album == 'Phares'), isTrue);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Album'), findsOneWidget);
  });

  testWidgets('créer une playlist, choisir des morceaux, supprimer', (
    tester,
  ) async {
    await pump(tester);
    await openPlaylists(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouvelle playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Voiture');
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter des morceaux'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aube'));
    await tester.tap(find.text('Aube bleu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter 2 titres'));
    await tester.pumpAndSettle();
    expect(find.text('2 titres'), findsOneWidget);
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('1 titre'), findsOneWidget);
    await tester.tap(find.byTooltip('Modifier la playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Voiture'), findsNothing);
    expect(find.text('Favoris'), findsOneWidget);
  });

  testWidgets('appui long : lire ensuite et ajout à une nouvelle playlist', (
    tester,
  ) async {
    final playback = await pump(tester);
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Aube bleu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lire ensuite'));
    await tester.pumpAndSettle();
    expect(playback.queue[1].song.title, 'Aube bleu');
    await tester.longPress(find.text('Aube bleu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouvelle playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Sport');
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouté à « Sport ».'), findsOneWidget);
  });

  testWidgets('page de lecture sans débordement : grande police, paysage', (
    tester,
  ) async {
    final playback = await pump(tester, textScale: 2);
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(2576, 1160);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil en paysage sans débordement', (tester) async {
    final playback = await pump(tester, updates: FakeUpdates(latest: 6));
    await playback.playFrom(songs, 0);
    tester.view.physicalSize = const Size(2576, 1160);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('plusieurs morceaux : artiste et style écrits, puis annulés', (
    tester,
  ) async {
    final phone = FakePhone(songs);
    await pump(tester, source: phone);
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aube (live)'));
    await tester.tap(find.text('Bitume'));
    await tester.pumpAndSettle();
    expect(find.text('3 morceaux'), findsOneWidget);
    await shot(tester, 'selection');
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('Plusieurs valeurs'), findsWidgets);
    await tester.enterText(
      find.byKey(const Key('champ Artiste')),
      'Nora Vélin',
    );
    await tester.pumpAndSettle();
    await images(tester);
    await shot(tester, 'modifier');
    await tester.scrollUntilVisible(
      find.text('Rap'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Rap'));
    await tester.tap(find.text('Pop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('3 morceaux modifiés.'), findsOneWidget);
    expect(find.textContaining('Nora Vélin'), findsNWidgets(3));
    Song seen(String title) => phone.seen.firstWhere((s) => s.title == title);
    expect(seen('Aube').genre, 'Rap; Pop');
    // Les albums différents n'ont pas été touchés.
    expect(seen('Aube').album, 'Rive gauche');
    expect(seen('Bitume').album, 'Phares');

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(seen('Aube').artist, 'Les Quais');
    expect(seen('Aube').genre, '');
    expect(find.textContaining('Nora Vélin'), findsNothing);
  });

  testWidgets("modifier l'album change tous ses morceaux", (tester) async {
    final phone = FakePhone(songs);
    await pump(tester, source: phone);
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phares'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Modifier l'album"));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('champ Titre')), findsNothing);
    await tester.enterText(find.byKey(const Key('champ Album')), 'Balises');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(phone.seen.where((s) => s.album == 'Balises').length, 30);
    expect(phone.seen.where((s) => s.album == 'Phares'), isEmpty);
    expect(phone.seen.where((s) => s.album == 'Mineur').length, 30);
    // La page de l'album suit le nouveau nom.
    expect(find.text('Balises'), findsOneWidget);
  });

  testWidgets('titre corrigé : playlist et lecture en cours suivent', (
    tester,
  ) async {
    final playback = await pump(tester);
    await tester.tap(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await tester.tap(find.byTooltip('Modifier les infos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('champ Titre')), '');
    await tester.pumpAndSettle();
    expect(find.text('Il faut un titre.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('champ Titre')), 'Aurore');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(playback.current!.title, 'Aurore');
    expect(find.byTooltip('Retirer des favoris'), findsOneWidget);
  });

  testWidgets('refus d’Android et fichier impossible à écrire', (tester) async {
    final phone = FakePhone(songs)..accepts = false;
    await pump(tester, source: phone);
    Future<void> style() async {
      await tester.tap(find.text('Style'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rap'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
    }

    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aube bleu'));
    await tester.pumpAndSettle();
    await style();
    expect(find.textContaining("Rien n'a été modifié"), findsOneWidget);
    expect(phone.seen.every((s) => s.genre.isEmpty), isTrue);

    phone
      ..accepts = true
      ..broken.add(phone.seen.firstWhere((s) => s.title == 'Aube').id);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await style();
    expect(find.text('1 fichier laissé tel quel'), findsOneWidget);
    expect(find.textContaining('carte pleine'), findsOneWidget);
    await tester.tap(find.text('Compris'));
    await tester.pumpAndSettle();
    expect(phone.seen.where((s) => s.genre == 'Rap').single.title, 'Aube bleu');
    // Seul le fichier modifié est dans l'historique.
    final prefs = await SharedPreferences.getInstance();
    expect('"id":'.allMatches(prefs.getString('edits')!).length, 1);
  });

  testWidgets('écriture coupée terminée à l’ouverture', (tester) async {
    final phone = FakePhone(songs)..cut = ['3'];
    await pump(tester, source: phone);
    expect(phone.cut, isEmpty);
    expect(phone.asked, 1);
    expect(find.textContaining('elle est terminée'), findsOneWidget);
  });

  testWidgets('retour quitte la sélection, tout cocher suit la recherche', (
    tester,
  ) async {
    await pump(tester);
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bitume');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tout cocher'));
    await tester.pumpAndSettle();
    expect(find.text('7 morceaux'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('7 morceaux'), findsNothing);
    expect(find.byTooltip('Options'), findsOneWidget);
  });

  testWidgets('autorisation d’installer manquante : on reste dans l’app', (
    tester,
  ) async {
    final updates = FakeUpdates(latest: 6)..canInstall = false;
    await pump(tester, updates: updates);
    await tester.tap(find.text('Mettre à jour'));
    await tester.pumpAndSettle();
    expect(updates.left, isFalse);
    expect(find.textContaining("Active l'autorisation"), findsOneWidget);
    updates.canInstall = true;
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(updates.left, isTrue);
  });

  testWidgets('la liste et la barre A-Z évitent les boutons du téléphone', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 144);
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    await pump(tester);
    final limit = 2576 / 3 - 48;
    expect(
      tester.getRect(find.byKey(const Key('alphabet-bar'))).bottom,
      lessThanOrEqualTo(limit),
    );
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(limit + 0.1),
    );
  });

  testWidgets('les options se cachent en descendant et reviennent', (
    tester,
  ) async {
    await pump(tester);
    double top() => tester.getTopLeft(find.byType(ListView)).dy;
    final open = top();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(top(), lessThan(open - 60));
    await tester.drag(find.byType(ListView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(top(), open);

    // Cachées, puis recherche : elles reviennent avec le haut de la liste.
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nora');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(top(), open);
  });

  testWidgets('artiste pris dans le titre', (tester) async {
    final phone = FakePhone([
      Song(
        id: '1',
        title: 'Nora Velin - Granit',
        artist: '',
        uri: '1',
        fileName: '1.mp3',
        addedAt: DateTime(2026),
        duration: const Duration(minutes: 3),
      ),
    ]);
    await pump(tester, source: phone);
    await tester.longPress(find.text('Nora Velin - Granit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Depuis le titre'));
    await tester.pumpAndSettle();
    // Plus de tiret : le bouton a fini son travail.
    expect(find.text('Depuis le titre'), findsNothing);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(phone.seen.single.title, 'Granit');
    expect(phone.seen.single.artist, 'Nora Velin');
  });

  testWidgets('featurings, duos et sous-styles', (tester) async {
    Song song(String id, String title, String artist, String genre) => Song(
      id: id,
      title: title,
      artist: artist,
      genre: genre,
      uri: id,
      fileName: '$id.mp3',
      addedAt: DateTime(2026),
      duration: const Duration(minutes: 3),
    );
    final phone = FakePhone([
      song('1', 'Aube', 'Nora Velin', 'Rock alternatif'),
      song('2', 'Bitume (feat. Zoé & Ali)', 'Nora Velin', 'Punk'),
      song('3', 'Cascade', 'Ali', 'Rock'),
      song('4', 'Dérive', 'Ali; Nora Velin', 'Rap'),
    ]);
    await pump(tester, source: phone);
    expect(find.text('Ali & Nora Velin'), findsOneWidget);
    Future<void> tapOn(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    // Aube : ajouter Ali en invité depuis son propre champ.
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tapOn(find.text('Modifier'));
    await tester.enterText(find.byKey(const Key('champ Featuring')), 'Ali; Bo');
    await tester.pumpAndSettle();
    await tapOn(find.text('Enregistrer'));
    expect(phone.seen.first.title, 'Aube (feat. Ali & Bo)');
    expect(phone.seen.first.artist, 'Nora Velin');

    await tapOn(find.text('Artistes'));
    expect(find.text('2 titres · 2 featurings'), findsOneWidget);
    // Bo et Zoé n'ont aucun morceau à eux.
    expect(find.text('Bo'), findsNothing);
    await tapOn(find.text('2 titres · 2 featurings'));
    expect(find.text('En featuring'), findsOneWidget);
    expect(find.text('Bitume (feat. Zoé & Ali)'), findsOneWidget);
    await tapOn(find.byTooltip('Retour'));
    await tester.enterText(find.byType(TextField), 'zoé');
    await tester.pumpAndSettle();
    await tapOn(find.text('1 featuring'));
    expect(find.text('Bitume (feat. Zoé & Ali)'), findsOneWidget);
    expect(find.text('Morceaux'), findsNothing);
    await tapOn(find.byTooltip('Retour'));
    await tapOn(find.byTooltip('Effacer la recherche'));

    await tapOn(find.text('Styles'));
    expect(find.text('3 titres · 2 sous-styles'), findsOneWidget);
    expect(find.text('Punk'), findsNothing);
    await tapOn(find.text('Rock'));
    expect(find.text('Cascade'), findsOneWidget);
    await tapOn(find.text('Punk (1)'));
    expect(find.text('Cascade'), findsNothing);
    expect(find.text('Bitume (feat. Zoé & Ali)'), findsOneWidget);
    // Punk devient un grand style.
    await tapOn(find.byTooltip('Options du style'));
    await tapOn(find.text('Ranger « Punk » ailleurs'));
    await tapOn(find.text("Rien, c'est un grand style"));
    expect(find.text('Punk (1)'), findsNothing);
    await tapOn(find.byTooltip('Retour'));
    expect(find.text('Punk'), findsOneWidget);
  });

  testWidgets('lire un artiste avec ou sans ses featurings', (tester) async {
    Song song(String id, String title, String artist) => Song(
      id: id,
      title: title,
      artist: artist,
      uri: id,
      fileName: '$id.mp3',
      addedAt: DateTime(2026),
      duration: const Duration(minutes: 3),
    );
    final phone = FakePhone([
      song('1', 'Aube', 'Ali'),
      song('2', 'Bitume', 'Ali'),
      song('3', 'Cascade (feat. Ali)', 'Nora Velin'),
      song('4', 'Dérive (feat. Ali)', 'Nora Velin'),
    ]);
    final playback = await pump(tester, source: phone);
    Future<void> tapOn(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    String queue() => [for (final q in playback.queue) q.song.id].join();
    Finder tile(String title) =>
        find.descendant(of: find.byType(SongTile), matching: find.text(title));
    final chip = find.widgetWithText(FilterChip, 'Featurings');

    await tapOn(find.text('Artistes'));
    await tapOn(find.text('2 titres · 2 featurings'));
    // Par défaut, tout s'enchaîne.
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    await tapOn(find.text('Lire'));
    expect((queue(), playback.index), ('1234', 0));
    await tapOn(tile('Dérive (feat. Ali)'));
    expect((queue(), playback.index), ('1234', 3));
    await tapOn(tile('Bitume'));
    expect((queue(), playback.index), ('1234', 1));
    await tapOn(find.text('Aléatoire'));
    expect(queue(), hasLength(4));
    await shot(tester, 'featurings');

    await tapOn(chip);
    expect(tester.widget<FilterChip>(chip).selected, isFalse);
    await tapOn(find.text('Lire'));
    expect(queue(), '12');
    await tapOn(tile('Dérive (feat. Ali)'));
    expect((queue(), playback.index), ('34', 1));

    // Retenu à la prochaine ouverture, et caché sans featuring.
    final prefs = await SharedPreferences.getInstance();
    expect(LibraryController(phone, prefs).withGuests, isFalse);
    await tapOn(find.byTooltip('Retour'));
    await tapOn(find.widgetWithText(GroupTile, 'Nora Velin'));
    expect(chip, findsNothing);
  });

  testWidgets('style ajouté sans perdre ceux des autres', (tester) async {
    Song song(String id, String title, String genre) => Song(
      id: id,
      title: title,
      artist: 'Nora Velin',
      genre: genre,
      uri: id,
      fileName: '$id.mp3',
      addedAt: DateTime(2026),
      duration: const Duration(minutes: 3),
    );
    final phone = FakePhone([
      song('1', 'Aube', 'Rock'),
      song('2', 'Bitume', 'Jazz'),
    ]);
    await pump(tester, source: phone);
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bitume'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    expect(find.text('Rock (1)'), findsOneWidget);
    await tester.tap(find.text('Rap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect([for (final s in phone.seen) s.genre], ['Rock; Rap', 'Jazz; Rap']);
    // Rangés dans chacun de leurs styles.
    await tester.tap(find.text('Styles'));
    await tester.pumpAndSettle();
    for (final style in ['Rock', 'Jazz', 'Rap']) {
      expect(find.text(style), findsOneWidget);
    }
    expect(find.text('2 titres'), findsWidgets);
  });

  testWidgets('message « modifié » : disparaît seul après 5 secondes', (
    tester,
  ) async {
    await pump(tester);
    await tester.longPress(find.text('Aube'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Morceau modifié.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Morceau modifié.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Morceau modifié.'), findsNothing);
  });

  Future<void> addFromPage(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip('Ajouter des morceaux'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, title);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter 1 titre'));
    await tester.pumpAndSettle();
  }

  testWidgets('ajouter depuis la page d’un artiste', (tester) async {
    final phone = FakePhone(songs);
    await pump(tester, source: phone);
    await tester.tap(find.text('Artistes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nora Velin'));
    await tester.pumpAndSettle();
    await addFromPage(tester, 'cascade bleu');
    expect(find.textContaining('31 titres'), findsOneWidget);
    expect(
      phone.seen.firstWhere((s) => s.title == 'Cascade bleu').artist,
      'Nora Velin',
    );
  });

  for (final keep in [false, true]) {
    testWidgets('ajouter à un album, artiste ${keep ? 'gardé' : 'remplacé'}', (
      tester,
    ) async {
      final phone = FakePhone(songs);
      await pump(tester, source: phone);
      await tester.tap(find.text('Albums'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phares'));
      await tester.pumpAndSettle();
      // « Aube » est des Quais ; l'album est de Nora Velin.
      await addFromPage(tester, 'aube sans fin');
      expect(find.text('Ce morceau a un autre artiste'), findsOneWidget);
      await tester.tap(
        find.text(keep ? 'Garder leur artiste' : 'Mettre Nora Velin'),
      );
      await tester.pumpAndSettle();
      final song = phone.seen.firstWhere((s) => s.title == 'Aube sans fin');
      expect(song.album, 'Phares');
      expect(song.artist, keep ? 'Les Quais' : 'Nora Velin');
      expect(
        find.textContaining(
          '${keep ? 'Artistes divers' : 'Nora Velin'} · 31 titres',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('supprimer, annuler, puis récupérer dans la corbeille', (
    tester,
  ) async {
    final phone = FakePhone(songs);
    await pump(tester, source: phone);
    Future<void> remove() async {
      await tester.longPress(find.text('Aube'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
    }

    phone.accepts = false;
    await remove();
    expect(phone.bin, isEmpty);
    expect(find.text('1 morceau'), findsOneWidget);
    phone.accepts = true;
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsNothing);
    expect(find.text('119 titres'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsOneWidget);

    // Android ne confirme plus : l'app doit le faire elle-même.
    phone.skipConfirmation = true;
    await remove();
    expect(find.text('Supprimer « Aube » ?'), findsOneWidget);
    expect(phone.bin, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(phone.bin.single.title, 'Aube');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Corbeille'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Corbeille'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vider'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(phone.bin.length, 1);
    await tester.tap(find.text('Récupérer'));
    await tester.pumpAndSettle();
    expect(find.text('Corbeille vide'), findsOneWidget);
    expect(phone.seen.length, songs.length);
  });

  testWidgets("nombre d'artistes, d'albums et de styles", (tester) async {
    await pump(tester);
    expect(find.text('120 titres'), findsOneWidget);
    await tester.tap(find.text('Artistes'));
    await tester.pumpAndSettle();
    // Sans « Artiste inconnu » ni « Sans album ».
    expect(find.text('3 artistes'), findsOneWidget);
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    expect(find.text('3 albums'), findsOneWidget);
  });

  testWidgets('visualizer : changement auto dans les options', (tester) async {
    final playback = await pump(tester);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('visualizer', true);
    final setting = VisualizerSetting(prefs, playback);
    addTearDown(setting.dispose);
    await playback.playFrom(songs, 0);
    await playback.jumpTo(playback.queue[1]);
    expect(setting.scene.value, VisualScene.fleur);
    setting.setAuto(on: true);
    await playback.jumpTo(playback.queue[2]);
    expect(setting.scene.value, VisualScene.route);
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Changer à chaque morceau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Changer à chaque morceau'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('visualizer.auto'), isTrue);
  });

  testWidgets('visualizer depuis le menu de lecture', (tester) async {
    // Chargé hors du temps simulé, sinon il n'arrive jamais.
    await tester.runAsync(() => VisualArt.load(VisualScene.fleur));
    final playback = await pump(tester, sound: FakeSound());
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Son, visualizer et minuterie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visualizer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Changer à chaque morceau'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('visualizer.auto'), isTrue);
    expect(prefs.getBool('visualizer'), isNot(true));
    // En choisir un l'affiche.
    await tester.tap(find.text('Fleur'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(prefs.getBool('visualizer'), isTrue);
    expect(find.byTooltip('Plein écran'), findsOneWidget);
    await playback.toggle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('visualizer à la place de la pochette', (tester) async {
    final sound = FakeSound();
    final playback = await pump(tester, sound: sound);
    await playback.playFrom(songs, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    expect(sound.started, isEmpty);

    await tester.tap(find.byTooltip('Voir le visualizer'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(sound.started, hasLength(1));
    sound.send(0, loudFrames(500));
    // Les programmes graphiques se chargent hors du temps simulé.
    await tester.runAsync(() => VisualArt.load(VisualScene.fleur));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final painting = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is ArtPainter,
    );
    expect(painting, findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(VisualizerSetting(prefs).value, isTrue);

    // Un autre visualizer, retenu.
    await tester.tap(find.byTooltip('Changer de visualizer'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Route néon'));
    await tester.runAsync(() => VisualArt.load(VisualScene.route));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(painting, findsOneWidget);
    expect(VisualizerSetting(prefs).scene.value, VisualScene.route);
    await tester.tapAt(const Offset(200, 40));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Plein écran, puis retour sans perdre l'analyse.
    await tester.tap(find.byTooltip('Plein écran'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final full = find.byKey(const Key('full-screen'));
    expect(full, findsOneWidget);
    await tester.fling(full, const Offset(-300, 0), 1000);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Méduse'), findsOneWidget);
    await tester.runAsync(() => VisualArt.load(VisualScene.meduse));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(full);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(full, findsNothing);
    expect(sound.stops, 0);

    // En pause plus rien ne bouge ; toucher rend la pochette.
    await playback.toggle();
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getTopLeft(find.byKey(const Key('cover'))) + const Offset(60, 60),
    );
    await tester.pumpAndSettle();
    expect(painting, findsNothing);
    expect(sound.stops, 1);
  });

  testWidgets('tout lire suit le mode en cours', (tester) async {
    final playback = await pump(tester);
    await tester.tap(find.text('Tout lire'));
    await tester.pumpAndSettle();
    expect(playback.queue, hasLength(songs.length));
    expect(playback.current!.title, 'Aube');
    await tester.enterText(find.byType(TextField), 'nora');
    await tester.pumpAndSettle();
    await playback.setMode(PlayMode.shuffle);
    await tester.tap(find.text('Tout lire'));
    await tester.pumpAndSettle();
    expect(playback.queue, hasLength(30));
    expect(playback.queue.every((q) => q.song.artist == 'Nora Velin'), isTrue);
  });

  testWidgets('le bouton aléatoire passe en aléatoire et lance la liste', (
    tester,
  ) async {
    final playback = await pump(tester);
    expect(playback.mode, isNot(PlayMode.shuffle));
    await tester.enterText(find.byType(TextField), 'nora');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lecture aléatoire'));
    await tester.pumpAndSettle();
    expect(playback.mode, PlayMode.shuffle);
    expect(playback.queue, hasLength(30));
    expect(playback.current!.artist, 'Nora Velin');
  });

  testWidgets("une ligne montre l'album, sauf dans sa page, et garde la "
      'durée au bord', (tester) async {
    await pump(tester);
    final tile = find.byType(SongTile).first;
    double gap() =>
        tester.getSize(find.byType(Scaffold).first).width -
        tester
            .getTopRight(
              find.descendant(of: tile, matching: find.byType(Text)).last,
            )
            .dx;
    expect(find.descendant(of: tile, matching: find.byType(Cover)), findsOne);
    expect(find.text('Les Quais - Rive gauche'), findsWidgets);
    // Triés par titre : la barre A-Z garde sa place.
    expect(gap(), 36);
    await sortBy(tester, "Date d'ajout");
    expect(gap(), 16);

    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rive gauche'));
    await tester.pumpAndSettle();
    expect(find.text('Les Quais - Rive gauche'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SongTile),
        matching: find.text('Les Quais'),
      ),
      findsWidgets,
    );
  });

  testWidgets('annuler le tri ne change rien', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Trier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Artiste'));
    await tester.pump();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsOneWidget);
    await sortBy(tester, 'Artiste');
    expect(find.text('Aube'), findsNothing);
    expect(find.textContaining('Atlas Mineur'), findsWidgets);
    // Les lettres suivent les artistes.
    expect(find.byKey(const Key('alphabet-bar')), findsOneWidget);
  });

  testWidgets('tri manuel : déplacer, monter en haut, retenir', (tester) async {
    await pump(tester);
    await sortBy(tester, 'Trier manuellement');
    expect(find.text('Aube'), findsOneWidget);
    final handles = find.byIcon(Icons.drag_handle);
    final height = SongTile.extentOf(tester.element(find.text('Aube')));
    final drag = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(Offset(0, height * 2.2 / 6));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await drag.up();
    await tester.pumpAndSettle();
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('Aube'), greaterThan(y('Aube (live)')));

    await tester.tap(find.byTooltip('Sélectionner'));
    await tester.pumpAndSettle();
    expect(find.text('Choisis des morceaux'), findsOneWidget);
    await tester.tap(find.text('Aube de nuit'));
    await tester.pump();
    await tester.tap(find.text('En haut'));
    await tester.pumpAndSettle();
    expect(y('Aube de nuit'), lessThan(y('Aube bleu')));
    expect(y('Aube de nuit'), lessThan(y('Aube')));

    // Retrouvé à l'ouverture suivante, avec les nouveaux MP3 en premier.
    final prefs = await SharedPreferences.getInstance();
    final fresh = Song(
      id: 'neuf',
      title: 'Zz neuf',
      artist: '',
      uri: 'content://neuf',
      addedAt: DateTime(2027),
      duration: const Duration(minutes: 2),
    );
    final again = LibraryController(FakePhone([...songs, fresh]), prefs);
    await again.load();
    expect(again.sortOf(), SortMode.manual);
    expect(again.sorted.first.title, 'Zz neuf');
    expect(again.sorted[1].title, 'Aube de nuit');
    expect(again.sorted, hasLength(songs.length + 1));
  });

  testWidgets('chaque onglet garde son tri', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Sélectionner'), findsNothing);
    await sortBy(tester, 'Nombre de morceaux');
    await tester.tap(find.text('Morceaux'));
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsOneWidget);
    expect(find.byKey(const Key('alphabet-bar')), findsOneWidget);
  });

  testWidgets('playlists automatiques', (tester) async {
    final playback = await pump(tester);
    await openPlaylists(tester);
    await tester.pumpAndSettle();
    expect(find.text('Jamais écoutés'), findsOneWidget);
    await playback.playFrom(songs, 0);
    for (var s = 0; s <= 32; s++) {
      playback.position.value = Duration(seconds: s);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Les plus écoutés'));
    await tester.pumpAndSettle();
    expect(find.byType(SongTile), findsOneWidget);
    expect(find.text(songs[0].title), findsWidgets);
  });

  testWidgets('égaliseur et minuterie depuis la page de lecture', (
    tester,
  ) async {
    final playback = await pump(tester);
    await playback.playFrom(songs, 0);
    playback.audioSession.value = 7;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Son, visualizer et minuterie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Égaliseur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basses'));
    await tester.pumpAndSettle();
    expect(find.text('+6 dB'), findsOneWidget);
    expect(playback.volume, lessThan(1));
    await tester.tapAt(const Offset(180, 40));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Son, visualizer et minuterie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minuterie de sommeil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 min'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('30 min'), findsWidgets);
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(find.byType(SleepChip));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Arrêter la minuterie'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bedtime_outlined), findsNothing);
    expect(playback.playing, isTrue);
  });

  testWidgets('grand nettoyage : avant, après, corriger', (tester) async {
    final phone = FakePhone([
      Song(
        id: '1',
        title: 'Les Quais - Aube (Official Video)',
        artist: 'Les Quais',
        uri: 'content://1',
        fileName: 'telecharge.mp3',
        addedAt: DateTime(2026),
        duration: const Duration(minutes: 3),
      ),
      Song(
        id: '2',
        title: 'Machin - Truc',
        artist: '',
        uri: 'content://2',
        fileName: 'Machin - Truc.mp3',
        addedAt: DateTime(2026),
        duration: const Duration(minutes: 4),
      ),
    ]);
    await pump(tester, source: phone);
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Nettoyer ma musique'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nettoyer ma musique'));
    await tester.pumpAndSettle();
    expect(find.text('Sûrs (1)'), findsOneWidget);
    expect(find.text('À vérifier (1)'), findsOneWidget);
    await tester.tap(find.text('Corriger 1 morceau'));
    await tester.pumpAndSettle();
    expect(phone.seen.first.title, 'Aube');
    expect(phone.seen.first.fileName, 'Les Quais - Aube.mp3');
    await tester.tap(find.text('Nettoyés (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Aube'), findsOneWidget);
    expect(find.byTooltip('Proposer de nouveau'), findsOneWidget);

    await tester.tap(find.text('À vérifier (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun morceau coché'), findsOneWidget);
    await tester.tap(find.byTooltip('Corriger ce morceau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inverser titre et artiste'));
    await tester.pumpAndSettle();
    // Confirmé à la main : il passe dans les cas sûrs.
    expect(find.text('Sûrs (1)'), findsOneWidget);
    await tester.tap(find.text('Doublons (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun doublon trouvé.'), findsOneWidget);
  });

  testWidgets('ajout du widget, ou marche à suivre', (tester) async {
    final natif = FakeNatif()..canPin = false;
    await pump(tester, natif: natif);
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ajouter le widget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter le widget'));
    await tester.pumpAndSettle();
    expect(natif.pins, 1);
    expect(find.textContaining('puis Widgets'), findsOneWidget);
  });

  test('Release sans APK ou sans numéro refusée', () {
    expect(parseLatestRelease(releaseJson(7)).build, 7);
    expect(
      () => parseLatestRelease('{"name":"x (build 7)","assets":[]}'),
      throwsFormatException,
    );
  });
}
