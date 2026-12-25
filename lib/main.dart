import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/audio_playback.dart';
import 'data/cleaner.dart';
import 'data/cover_store.dart';
import 'data/github_update_source.dart';
import 'data/home_widget.dart';
import 'data/last_session.dart';
import 'data/library_controller.dart';
import 'data/listening.dart';
import 'data/listening_log.dart';
import 'data/music_search.dart';
import 'data/music_source.dart';
import 'data/natif.dart';
import 'data/playlist_controller.dart';
import 'data/sleep_timer.dart';
import 'data/sound_analysis.dart';
import 'data/sound_effects.dart';
import 'data/stats.dart';
import 'data/tag_editor.dart';
import 'data/tag_files.dart';
import 'data/theme_setting.dart';
import 'data/trash.dart';
import 'data/update_controller.dart';
import 'data/visualizer_setting.dart';
import 'ui/app.dart';
import 'ui/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final handler = await AudioService.init(
    builder: MusicHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'fr.pickles.jtmp3.lecture',
      androidNotificationChannelName: 'Lecture en cours',
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: true,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final source = AndroidMusicSource();
  final files = AndroidTagFiles();
  final library = LibraryController(source, prefs);
  final covers = AndroidCoverStore(prefs);
  final playlists = PlaylistController(prefs, library);
  final playback = AudioPlayback(handler, covers);
  final natif = AndroidNatif();
  final editor = TagEditor(
    files,
    library,
    playlists,
    playback,
    prefs,
    covers: covers,
  );
  final effects = SoundEffects(prefs, playback, natif);
  final log = ListeningLog(natif);
  final widget = HomeWidget(natif, playback, covers);
  // La liste d'abord : un bouton du widget peut attendre de la relancer.
  LastSession(natif, playback, library).start().then((_) => widget.start());
  runApp(
    JtMp3App(
      services: Services(
        library: library,
        playlists: playlists,
        playback: playback,
        editor: editor,
        cleaner: Cleaner(prefs, library, editor, covers, MusicBrainz(), natif),
        covers: covers,
        trash: Trash(source, files, library, playback),
        widget: widget,
        listening: Listening(prefs, playback, library, log),
        stats: Stats(log, library),
        effects: effects,
        sleep: SleepTimer(playback, effects),
        theme: ThemeSetting(prefs),
        visualizer: VisualizerSetting(prefs, playback),
        sound: SoundAnalysis(AndroidSoundSource()),
        update: UpdateController(GitHubUpdateSource()),
      ),
    ),
  );
}
