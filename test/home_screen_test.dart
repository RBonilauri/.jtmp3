import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jtmp3/core/app_release.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/library_controller.dart';
import 'package:jtmp3/data/music_source.dart';
import 'package:jtmp3/data/playback.dart';
import 'package:jtmp3/data/theme_setting.dart';
import 'package:jtmp3/data/update_controller.dart';
import 'package:jtmp3/ui/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSource implements MusicSource {
  FakeSource(this.list, {this.allowed = true, this.accepts = true});
  List<Song> list;
  bool allowed;
  bool accepts;
  @override
  Future<bool> hasPermission() async => allowed;
  @override
  Future<bool> requestPermission() async => allowed = accepts;
  @override
  Future<void> openSettings() async {}
  @override
  Future<List<Song>> songs() async => list;
}

String releaseJson(int build, [String version = '1.2.0']) =>
    '{"name":".jtmp3 $version (build $build)","assets":[{"name":"jtmp3.apk",'
    '"browser_download_url":"https://example.com/jtmp3.apk"}]}';

class FakeUpdates implements UpdateSource {
  FakeUpdates({this.latest = 5, this.failInstall = false});
  int? latest;
  bool failInstall;
  bool left = false;
  Uri? opened;
  void Function(double)? report;
  Completer<void>? pending;
  @override
  Future<String> latestReleaseJson() async =>
      latest == null ? throw Exception('hors ligne') : releaseJson(latest!);
  @override
  Future<void> downloadAndInstall(
    AppRelease release,
    ValueChanged<double> onProgress,
  ) async {
    report = onProgress;
    if (failInstall) throw Exception('coupure');
    await pending?.future;
  }

  @override
  Future<void> leaveForInstaller() async => left = true;
  @override
  Future<void> openInBrowser(Uri url) async => opened = url;
}

class FakePlayback extends Playback {
  List<Song> queue = const [];
  int? index;
  @override
  bool playing = false;
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<String?> error = ValueNotifier(null);
  @override
  Song? get current => index == null ? null : queue[index!];
  @override
  Duration get duration => current?.duration ?? Duration.zero;
  @override
  Future<void> playFrom(List<Song> queue, int index) async {
    this.queue = queue;
    this.index = index;
    playing = true;
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    playing = !playing;
    notifyListeners();
  }

  @override
  Future<void> next() => playFrom(queue, index! + 1);
  @override
  Future<void> previous() => playFrom(queue, index! - 1);
  @override
  Future<void> seek(Duration p) async => position.value = p;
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
      uri: 'content://$i',
      addedAt: DateTime(2026).add(Duration(hours: i * 37 % 1000)),
      duration: Duration(seconds: 150 + i * 53 % 200),
    ),
];

Future<FakePlayback> pump(
  WidgetTester tester, {
  FakeSource? source,
  FakeUpdates? updates,
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(1160, 2576);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final prefs = await SharedPreferences.getInstance();
  final playback = FakePlayback();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('shot'),
      child: JtMp3App(
        library: LibraryController(source ?? FakeSource(songs), prefs),
        playback: playback,
        theme: ThemeSetting(prefs),
        update: UpdateController(
          updates ?? FakeUpdates(),
          build: 5,
          version: '1.1.0',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return playback;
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
    await tester.tap(find.text('Ajoutés récemment'));
    await tester.pumpAndSettle();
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
    final source = FakeSource(songs, allowed: false, accepts: false);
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
    await pump(tester, source: FakeSource([]), textScale: 2);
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

  test('Release sans APK ou sans numéro refusée', () {
    expect(parseLatestRelease(releaseJson(7)).build, 7);
    expect(
      () => parseLatestRelease('{"name":"x (build 7)","assets":[]}'),
      throwsFormatException,
    );
  });
}
