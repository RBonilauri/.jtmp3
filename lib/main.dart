import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/audio_playback.dart';
import 'data/cover_store.dart';
import 'data/github_update_source.dart';
import 'data/library_controller.dart';
import 'data/music_source.dart';
import 'data/playlist_controller.dart';
import 'data/tag_editor.dart';
import 'data/tag_files.dart';
import 'data/theme_setting.dart';
import 'data/trash.dart';
import 'data/update_controller.dart';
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
  runApp(
    JtMp3App(
      services: Services(
        library: library,
        playlists: playlists,
        playback: playback,
        editor: TagEditor(files, library, playlists, playback, prefs),
        covers: covers,
        trash: Trash(source, files, library, playback),
        theme: ThemeSetting(prefs),
        update: UpdateController(GitHubUpdateSource()),
      ),
    ),
  );
}
