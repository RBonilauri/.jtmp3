import 'package:material_ui/material_ui.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/github_update_source.dart';
import 'data/library_controller.dart';
import 'data/music_source.dart';
import 'data/playback.dart';
import 'data/theme_setting.dart';
import 'data/update_controller.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'fr.pickles.jtmp3.lecture',
    androidNotificationChannelName: 'Lecture en cours',
    androidNotificationIcon: 'drawable/ic_notification',
    androidNotificationOngoing: true,
  );
  final prefs = await SharedPreferences.getInstance();
  runApp(
    JtMp3App(
      library: LibraryController(AndroidMusicSource(), prefs),
      playback: AudioPlayback(),
      theme: ThemeSetting(prefs),
      update: UpdateController(GitHubUpdateSource()),
    ),
  );
}
