import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/equalizer.dart';
import 'package:jtmp3/core/library_index.dart';
import 'package:jtmp3/core/play_order.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:jtmp3/data/listening.dart';
import 'package:jtmp3/data/listening_log.dart';
import 'package:jtmp3/data/sleep_timer.dart';
import 'package:jtmp3/data/sound_effects.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen_test.dart' show FakePlayback;
import 'support_natif.dart';
import 'support_tags.dart';

Song song(String id, {String? title, String artist = '', int seconds = 180}) =>
    Song(
      id: id,
      title: title ?? id,
      artist: artist,
      uri: 'content://$id',
      addedAt: DateTime(2026),
      duration: Duration(seconds: seconds),
    );

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('tri par artiste, deviné dans le titre si besoin', () {
    final sorted = sortSongs([
      song('1', title: 'Sans rien'),
      song('2', title: 'Kavinsky - Nightcall'),
      song('3', title: 'Zeste', artist: 'Élan'),
      song('4', title: 'Abri', artist: 'Élan'),
      song('5', title: 'Fin', artist: '50 Ohms'),
    ], SortMode.artist);
    expect(sorted.map((s) => s.id), ['5', '4', '3', '2', '1']);
  });

  test('égaliseur : bandes différentes selon le téléphone', () {
    expect(EqualizerPreset.bass.gainAt(30), 6);
    expect(EqualizerPreset.bass.gainAt(230), 4);
    expect(EqualizerPreset.bass.gainAt(118), closeTo(5, 0.1));
    expect(EqualizerPreset.treble.gainAt(20000), 6);
    expect(levelGain(-8), -6);
    expect(levelGain(-30), 6);
  });

  test('volume égalisé : baisse les forts, renforce les faibles', () async {
    final playback = FakePlayback()..audioSession.value = 1;
    final tools = FakeTools(levels: {'fort': -8, 'faible': -18});
    final effects = SoundEffects(prefs, playback, tools);
    await playback.playFrom([song('fort'), song('faible'), song('muet')], 0);
    await settle();
    expect(playback.volume, 1);
    expect(tools.measured, isEmpty);

    effects.setLevel(on: true);
    await settle();
    // Le suivant est mesuré d'avance ; un échec n'est pas retenté.
    expect(tools.measured, ['fort', 'faible', 'muet']);
    expect(playback.volume, closeTo(0.5, 0.01));
    expect(tools.applied.last.$2, 0);
    await playback.next();
    await settle();
    expect(playback.volume, 1);
    expect(tools.applied.last.$2, 4);
    await playback.next();
    await settle();
    expect(playback.volume, 1);
    expect(tools.applied.last.$2, 0);

    // Retenu : rien à remesurer à l'ouverture suivante.
    final later = FakeTools();
    SoundEffects(prefs, playback, later);
    await playback.previous();
    await playback.previous();
    await settle();
    expect(later.measured, isNot(contains('fort')));
    expect(playback.volume, closeTo(0.5, 0.01));
  });

  test(
    'égaliseur : réglage à la main retenu, téléphone sans égaliseur',
    () async {
      final playback = FakePlayback()..audioSession.value = 1;
      final tools = FakeTools();
      final effects = SoundEffects(prefs, playback, tools);
      await settle();
      effects.choose(EqualizerPreset.rock);
      effects.setBand(2, 8);
      expect(effects.preset, EqualizerPreset.custom);
      expect(tools.applied.last.$1, [4, 2, 8, 2, 4]);
      effects.setEqualizer(on: false);
      expect(tools.applied.last.$1, isEmpty);
      final again = SoundEffects(prefs, playback, FakeTools());
      await settle();
      expect(again.gains, [4, 2, 8, 2, 4]);
      expect(again.equalizerOn, isFalse);

      final without = SoundEffects(
        prefs,
        playback,
        FakeTools(supported: false),
      );
      await settle();
      expect(without.unsupported, isTrue);
      expect(without.gains, isEmpty);
    },
  );

  test('minuterie : baisse, arrête, puis rend le volume', () async {
    final playback = FakePlayback();
    final effects = SoundEffects(prefs, playback, FakeTools());
    var time = DateTime(2026);
    final sleep = SleepTimer(playback, effects, clock: () => time);
    await playback.playFrom([song('a'), song('b')], 0);
    sleep.start(const Duration(minutes: 15));
    time = time.add(const Duration(minutes: 14, seconds: 55));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(playback.volume, closeTo(0.5, 0.01));
    expect(playback.playing, isTrue);
    time = time.add(const Duration(seconds: 6));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(playback.playing, isFalse);
    expect(playback.volume, 1);
    expect(sleep.active, isFalse);
  });

  test('minuterie : fin du morceau, même après en avoir changé', () async {
    final playback = FakePlayback();
    final effects = SoundEffects(prefs, playback, FakeTools());
    final sleep = SleepTimer(playback, effects);
    await playback.playFrom([song('a'), song('b'), song('c')], 0);
    sleep.startAtEndOfSong();
    playback.position.value = const Duration(seconds: 90);
    await playback.next();
    playback.position.value = const Duration(seconds: 100);
    expect(playback.playing, isTrue);
    playback.position.value = const Duration(milliseconds: 179800);
    await settle();
    expect(playback.playing, isFalse);
    expect(playback.current!.id, 'c');
    expect(sleep.active, isFalse);
  });

  test('écoutes : passer un titre ne compte pas', () async {
    final songs = [song('a'), song('b'), song('court', seconds: 20)];
    final library = LibraryController(FakePhone(songs), prefs);
    await library.load();
    final playback = FakePlayback();
    final listening = Listening(prefs, playback, library);
    List<String> ids(AutoPlaylist p) => [
      for (final s in listening.songsOf(p)) s.id,
    ];
    void listen(int from, int to) {
      for (var s = from; s <= to; s++) {
        playback.position.value = Duration(seconds: s);
      }
    }

    expect(ids(AutoPlaylist.never), ['a', 'b', 'court']);
    await playback.playFrom(songs, 0);
    listen(0, 12);
    playback.position.value = const Duration(seconds: 170);
    expect(ids(AutoPlaylist.most), isEmpty);
    await playback.jumpTo(playback.queue[1]);
    listen(0, 60);
    await playback.jumpTo(playback.queue[2]);
    listen(0, 11);
    expect(ids(AutoPlaylist.recent), ['court', 'b']);
    // En boucle : une deuxième écoute.
    await playback.setMode(PlayMode.repeatOne);
    listen(0, 11);
    expect(ids(AutoPlaylist.most), ['court', 'b']);
    expect(ids(AutoPlaylist.never), ['a']);
    final again = Listening(prefs, FakePlayback(), library);
    expect(again.songsOf(AutoPlaylist.most).first.id, 'court');
  });

  test("journal d'écoute : durée, passages rapides, ligne coupée", () async {
    final dir = Directory.systemTemp.createTempSync('jtmp3');
    addTearDown(() => dir.deleteSync(recursive: true));
    final songs = [song('a', artist: 'Nora'), song('b'), song('c')];
    final library = LibraryController(FakePhone(songs), prefs);
    await library.load();
    final playback = FakePlayback();
    final log = ListeningLog(FakeNatif(dir: dir.path));
    Listening(prefs, playback, library, log);
    void listen(int to) {
      for (var s = 0; s <= to; s++) {
        playback.position.value = Duration(seconds: s);
      }
    }

    await playback.playFrom(songs, 0);
    listen(50);
    await settle();
    await playback.toggle();
    await playback.toggle();
    playback.position.value = const Duration(seconds: 52);
    await playback.jumpTo(playback.queue[1]);
    listen(1);
    await log.read();
    File(
      '${dir.path}/ecoutes.jsonl',
    ).writeAsStringSync('\n{"at":12', mode: FileMode.append);
    await playback.jumpTo(playback.queue[2]);
    listen(10);
    await settle();
    await playback.toggle();
    await log.read();
    final found = await ListeningLog(FakeNatif(dir: dir.path)).read();
    // « b » n'a duré qu'une seconde.
    expect(found.map((l) => l.id), ['a', 'c']);
    // Le premier signal, à 1 s, sert de point de départ.
    expect(found.first.listened, const Duration(seconds: 51));
    expect(found.first.artist, 'Nora');
    expect(found.last.listened, const Duration(seconds: 10));
  });
}
