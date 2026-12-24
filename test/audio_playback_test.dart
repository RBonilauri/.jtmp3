import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/play_order.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/audio_playback.dart';
import 'package:jtmp3/data/cover_store.dart';
import 'package:jtmp3/data/home_widget.dart';
import 'package:jtmp3/data/last_session.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support_natif.dart';
import 'support_tags.dart';

/// Lecteur Android simulé : tient sa propre liste, comme ExoPlayer, et
/// annonce l'index en décalé après chaque modification.
class FakePlayer extends AudioPlayerPlatform {
  FakePlayer(super.id);

  final events = StreamController<PlaybackEventMessage>.broadcast();
  List<String> uris = [];
  int current = 0;
  Duration position = Duration.zero;
  LoopModeMessage loop = LoopModeMessage.off;
  int loads = 0;
  Duration startedAt = Duration.zero;

  String get playing => uris[current];

  void emit() => events.add(
    PlaybackEventMessage(
      processingState: ProcessingStateMessage.ready,
      updateTime: DateTime.now(),
      updatePosition: position,
      bufferedPosition: position,
      duration: const Duration(minutes: 3),
      icyMetadata: null,
      currentIndex: current,
      androidAudioSessionId: null,
    ),
  );

  List<String> _uris(List<AudioSourceMessage> list) => [
    for (final m in list) (m as UriAudioSourceMessage).uri,
  ];

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    loads++;
    uris = _uris(
      (request.audioSourceMessage as ConcatenatingAudioSourceMessage).children,
    );
    current = request.initialIndex ?? 0;
    position = startedAt = request.initialPosition ?? Duration.zero;
    emit();
    return LoadResponse(duration: const Duration(minutes: 3));
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async => PlayResponse();
  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();
  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest request,
  ) async => SetSkipSilenceResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) async => SetShuffleOrderResponse();
  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async => SetAndroidAudioAttributesResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async {
    loop = request.loopMode;
    return SetLoopModeResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    current = request.index ?? current;
    position = request.position ?? Duration.zero;
    emit();
    return SeekResponse();
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
    ConcatenatingInsertAllRequest request,
  ) async {
    uris.insertAll(request.index, _uris(request.children));
    if (request.index <= current) current += request.children.length;
    Timer(const Duration(milliseconds: 5), emit);
    return ConcatenatingInsertAllResponse();
  }

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
    ConcatenatingRemoveRangeRequest request,
  ) async {
    uris.removeRange(request.startIndex, request.endIndex);
    if (request.endIndex <= current) {
      current -= request.endIndex - request.startIndex;
    }
    Timer(const Duration(milliseconds: 5), emit);
    return ConcatenatingRemoveRangeResponse();
  }

  @override
  Future<ConcatenatingMoveResponse> concatenatingMove(
    ConcatenatingMoveRequest request,
  ) async {
    final now = playing;
    uris.insert(request.newIndex, uris.removeAt(request.currentIndex));
    current = uris.indexOf(now);
    Timer(const Duration(milliseconds: 5), emit);
    return ConcatenatingMoveResponse();
  }
}

class FakePlatform extends JustAudioPlatform with MockPlatformInterfaceMixin {
  late FakePlayer player;

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async =>
      player = FakePlayer(request.id);
  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async => DisposePlayerResponse();
  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest request,
  ) async => DisposeAllPlayersResponse();
}

class NoCovers extends CoverStore {
  @override
  void choose(Iterable<Song> songs, String? path) {}
  @override
  bool hasChosen(Song song) => false;
  @override
  Future<String?> path(Song song, {required bool large}) async => null;
}

final songs = [
  for (final t in ['a', 'b', 'c', 'd', 'e', 'f'])
    Song(
      id: t,
      title: t,
      artist: '',
      uri: 'content://$t',
      addedAt: DateTime(2026),
      duration: const Duration(minutes: 3),
    ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakePlatform platform;
  late MusicHandler handler;
  late AudioPlayback playback;

  setUp(() {
    JustAudioPlatform.instance = platform = FakePlatform();
    handler = MusicHandler();
    playback = AudioPlayback(handler, NoCovers());
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));
  String order() => playback.queue.map((i) => i.song.title).join();

  /// La file affichée et celle du lecteur doivent toujours être les mêmes.
  void expectInSync() {
    expect([for (final i in playback.queue) i.song.uri], platform.player.uris);
    expect(playback.current!.uri, platform.player.playing);
  }

  test('lecture depuis un morceau, suivant, retour au premier', () async {
    await playback.playFrom(songs, 4);
    await settle();
    expect(playback.current!.title, 'e');
    expect(handler.mediaItem.value!.title, 'e');
    await handler.skipToNext();
    await settle();
    expect(playback.current!.title, 'f');
    await playback.next();
    await settle();
    expect(playback.current!.title, 'a');
  });

  test('précédent : début après 5 s, morceau d’avant sinon', () async {
    await playback.playFrom(songs, 2);
    await settle();
    await playback.seek(const Duration(seconds: 40));
    await settle();
    // Depuis la notification, comme depuis l'app.
    await handler.skipToPrevious();
    await settle();
    expect(playback.current!.title, 'c');
    expect(platform.player.position, Duration.zero);
    await handler.skipToPrevious();
    await settle();
    expect(playback.current!.title, 'b');
  });

  test('aléatoire puis retour : même morceau, son jamais coupé', () async {
    await playback.playFrom(songs, 2);
    await settle();
    final shown = <String>{};
    playback.addListener(() => shown.add(playback.current!.title));
    await playback.setMode(PlayMode.shuffle);
    await settle();
    expect(playback.current!.title, 'c');
    expect(playback.index, 0);
    expect(order().split('')..sort(), ['a', 'b', 'c', 'd', 'e', 'f']);
    expectInSync();

    await playback.setMode(PlayMode.repeatOne);
    await settle();
    expect(order(), 'abcdef');
    expect(playback.index, 2);
    expect(platform.player.loop, LoopModeMessage.one);
    expectInSync();

    // « Suivant » avance même quand le morceau tourne en boucle.
    await playback.next();
    await settle();
    expect(playback.current!.title, 'd');
    await playback.setMode(PlayMode.auto);
    await settle();
    expect(platform.player.loop, LoopModeMessage.off);
    expect(platform.player.loads, 1);
    expect(shown, {'c', 'd'});
  });

  test('appuis rapides sur le mode : le dernier gagne', () async {
    await playback.playFrom(songs, 3);
    await settle();
    playback.setMode(PlayMode.shuffle).ignore();
    playback.setMode(PlayMode.repeatOne).ignore();
    await playback.setMode(PlayMode.auto);
    await settle();
    expect(order(), 'abcdef');
    expect(playback.current!.title, 'd');
    expectInSync();
  });

  test('file : lire ensuite, déplacer, retirer, y aller', () async {
    await playback.playFrom(songs, 1);
    await settle();
    await playback.playNext(songs[5]);
    await settle();
    expect(order(), 'abfcdef');
    expectInSync();
    await playback.moveInQueue(playback.queue[6], 2);
    await settle();
    expect(order(), 'abffcde');
    await playback.removeFromQueue(playback.queue[2]);
    await settle();
    expect(order(), 'abfcde');
    expectInSync();
    // Le morceau en cours ne se retire pas.
    await playback.removeFromQueue(playback.queue[1]);
    expect(order(), 'abfcde');
    await playback.jumpTo(playback.queue[4]);
    await settle();
    expect(playback.current!.title, 'd');
    // Morceau déjà passé retiré : la place en cours suit.
    await playback.removeFromQueue(playback.queue[0]);
    await settle();
    expect(playback.current!.title, 'd');
    expectInSync();
  });

  test('ajout en aléatoire conservé au retour en lecture auto', () async {
    await playback.playFrom(songs, 0);
    await playback.setMode(PlayMode.shuffle);
    await settle();
    await playback.playNext(songs[3]);
    await settle();
    expect(playback.queue[1].song.title, 'd');
    await playback.setMode(PlayMode.repeatOne);
    await settle();
    expect(order(), 'adbcdef');
    expectInSync();
  });

  test(
    'écriture du morceau en cours : lâché, puis repris au même endroit',
    () async {
      await playback.playFrom(songs, 1);
      await playback.seek(const Duration(seconds: 40));
      await settle();
      final before = platform.player;
      var ran = false;
      await playback.whileReleased({'b'}, () async {
        ran = true;
        // La notification ne doit pas disparaître pendant l'écriture.
        expect(handler.playbackState.value.playing, isTrue);
      });
      await settle();
      expect(ran, isTrue);
      expect(identical(platform.player, before), isFalse);
      expect(playback.playing, isTrue);
      expect(playback.current!.title, 'b');
      expect(platform.player.startedAt.inSeconds, inInclusiveRange(40, 42));

      // Un morceau plus loin dans la file ne coupe rien.
      final now = platform.player;
      await playback.whileReleased({'f'}, () async {});
      expect(identical(platform.player, now), isTrue);

      playback.updateSongs({'b': songs[5]});
      expect(playback.current!.title, 'f');
      expect(handler.mediaItem.value!.title, 'f');
    },
  );

  test('morceaux supprimés : file nettoyée, on passe au suivant', () async {
    await playback.playFrom(songs, 1);
    await settle();
    await playback.forget({'a', 'b', 'c'});
    await settle();
    expect(order(), 'def');
    expect(playback.current!.title, 'd');
    expect(playback.playing, isTrue);
    expectInSync();
    await playback.forget({'e'});
    await settle();
    expect(playback.current!.title, 'd');
    await playback.forget({'d', 'f'});
    await settle();
    expect(playback.queue, isEmpty);
    expect(playback.current, isNull);
    // On peut relancer autre chose ensuite.
    await playback.playFrom(songs, 0);
    await settle();
    expect(playback.current!.title, 'a');
    expect(playback.playing, isTrue);
  });

  test('widget : app fermée, la lecture reprend où elle en était', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('jtmp3');
    addTearDown(() => dir.deleteSync(recursive: true));
    LibraryController library(List<Song> list) =>
        LibraryController(FakePhone(list), prefs);

    await LastSession(
      FakeNatif(dir: dir.path),
      playback,
      library(songs),
    ).start();
    expect(playback.queue, isEmpty);
    await playback.playFrom(songs, 1);
    await playback.playNext(songs[5]);
    await playback.next();
    await playback.seek(const Duration(seconds: 50));
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    await playback.pause();
    await settle();

    // Nouveau démarrage, provoqué par le bouton lecture du widget.
    handler = MusicHandler();
    playback = AudioPlayback(handler, NoCovers());
    final natif = FakeNatif(dir: dir.path, waiting: 'toggle');
    final after = library([
      for (final s in songs)
        if (s.id != 'd') s,
    ]);
    await LastSession(natif, playback, after).start();
    expect(order(), 'abfcdef');
    expect(playback.playing, isFalse);
    await HomeWidget(natif, playback, NoCovers()).start();
    await settle();
    expect(playback.current!.title, 'f');
    expect(playback.playing, isTrue);
    expect(platform.player.startedAt.inSeconds, inInclusiveRange(50, 52));
    expect(natif.shown.last, ('f', '', true));

    // La bibliothèque arrive ensuite : le morceau supprimé est oublié.
    await after.load();
    await settle();
    expect(order(), 'abfcef');
    expect(playback.current!.title, 'f');

    natif.press!('next');
    await settle();
    expect(playback.current!.title, 'c');
    natif.press!('previous');
    await settle();
    expect(playback.current!.title, 'f');
    natif.press!('toggle');
    await settle();
    expect(playback.playing, isFalse);
    expect(natif.shown.last, ('f', '', false));
  });

  test('widget : le mode change et survit à la fermeture', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('jtmp3');
    addTearDown(() => dir.deleteSync(recursive: true));
    LibraryController library() => LibraryController(FakePhone(songs), prefs);
    var natif = FakeNatif(dir: dir.path);
    await LastSession(natif, playback, library()).start();
    await HomeWidget(natif, playback, NoCovers()).start();
    await playback.playFrom(songs, 2);
    await settle();
    expect(natif.mode, PlayMode.auto);
    natif.press!('mode');
    await settle();
    expect(natif.mode, PlayMode.shuffle);
    expect(playback.current!.title, 'c');
    final shuffled = order();
    await Future<void>.delayed(const Duration(milliseconds: 1000));

    handler = MusicHandler();
    playback = AudioPlayback(handler, NoCovers());
    natif = FakeNatif(dir: dir.path);
    await LastSession(natif, playback, library()).start();
    await HomeWidget(natif, playback, NoCovers()).start();
    await settle();
    expect(natif.mode, PlayMode.shuffle);
    expect(order(), shuffled);
    natif.press!('mode');
    await settle();
    expect(natif.mode, PlayMode.repeatOne);
    expect(order(), 'abcdef');
    expect(playback.current!.title, 'c');
    natif.press!('mode');
    await settle();
    expect(natif.mode, PlayMode.auto);
  });

  test('session abîmée : on démarre sans planter', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('jtmp3');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/session').createSync();
    File('${dir.path}/session/file.json').writeAsStringSync('[{');
    File('${dir.path}/session/place.json').writeAsStringSync('{}');
    await LastSession(
      FakeNatif(dir: dir.path),
      playback,
      LibraryController(FakePhone(songs), prefs),
    ).start();
    expect(playback.queue, isEmpty);
    await playback.playFrom(songs, 0);
    await settle();
    expect(playback.current!.title, 'a');
  });

  test('« Lire ensuite » sans rien en cours lance le morceau', () async {
    await playback.playNext(songs[2]);
    await settle();
    expect(playback.current!.title, 'c');
  });
}
