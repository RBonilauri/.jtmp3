import 'package:material_ui/material_ui.dart';

import '../data/cleaner.dart';
import '../data/cover_store.dart';
import '../data/home_widget.dart';
import '../data/library_controller.dart';
import '../data/listening.dart';
import '../data/playback.dart';
import '../data/playlist_controller.dart';
import '../data/sleep_timer.dart';
import '../data/sound_analysis.dart';
import '../data/sound_effects.dart';
import '../data/stats.dart';
import '../data/tag_editor.dart';
import '../data/theme_setting.dart';
import '../data/trash.dart';
import '../data/update_controller.dart';
import '../data/visualizer_setting.dart';

/// Tout ce dont les écrans ont besoin.
class Services {
  const Services({
    required this.library,
    required this.playlists,
    required this.playback,
    required this.covers,
    required this.editor,
    required this.cleaner,
    required this.trash,
    required this.widget,
    required this.listening,
    required this.stats,
    required this.effects,
    required this.sleep,
    required this.theme,
    required this.visualizer,
    required this.sound,
    required this.update,
  });

  final LibraryController library;
  final PlaylistController playlists;
  final Playback playback;
  final CoverStore covers;
  final TagEditor editor;
  final Cleaner cleaner;
  final Trash trash;
  final HomeWidget widget;
  final Listening listening;
  final Stats stats;
  final SoundEffects effects;
  final SleepTimer sleep;
  final ThemeSetting theme;
  final VisualizerSetting visualizer;
  final SoundAnalysis sound;
  final UpdateController update;

  static Services of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ServicesScope>()!.services;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final Services services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => false;
}
