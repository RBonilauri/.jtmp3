import 'package:material_ui/material_ui.dart';

import '../core/play_order.dart';
import '../core/song.dart';
import 'edit_screen.dart';
import 'player_controls.dart';
import 'queue_sheet.dart';
import 'scene_sheet.dart';
import 'services.dart';
import 'song_actions.dart';
import 'sound_sheet.dart';
import 'visualizer.dart';

Future<void> openPlayer(BuildContext context) {
  FocusScope.of(context).unfocus();
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => const PlayerScreen(),
      transitionsBuilder:
          (_, animation, _, child) => SlideTransition(
            position: animation
                .drive(CurveTween(curve: Curves.easeOutCubic))
                .drive(Tween(begin: const Offset(0, 1), end: Offset.zero)),
            child: child,
          ),
    ),
  );
}

/// Page de lecture : pochette, avancement et cinq boutons.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final playback = services.playback;
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          // Glisser vers le bas referme la page.
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 300) Navigator.of(context).pop();
          },
          child: ListenableBuilder(
            listenable: Listenable.merge([playback, services.playlists]),
            builder: (context, _) {
              final song = playback.current;
              if (song == null) return const SizedBox.shrink();
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Fermer',
                          iconSize: 32,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.keyboard_arrow_down),
                        ),
                        const Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SleepChip(),
                          ),
                        ),
                        ListenableBuilder(
                          listenable: services.visualizer,
                          builder: (context, _) {
                            final on = services.visualizer.value;
                            return IconButton(
                              tooltip:
                                  on
                                      ? 'Voir la pochette'
                                      : 'Voir le visualizer',
                              isSelected: on,
                              onPressed: services.visualizer.toggle,
                              selectedIcon: const Icon(Icons.image_outlined),
                              icon: const Icon(Icons.graphic_eq),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Modifier les infos',
                          onPressed: () => openEditor(context, [song]),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Ajouter à une playlist',
                          onPressed: () => showAddToPlaylist(context, [song]),
                          icon: const Icon(Icons.playlist_add),
                        ),
                        PopupMenuButton<void Function(BuildContext)>(
                          tooltip: 'Son, visualizer et minuterie',
                          onSelected: (open) => open(context),
                          itemBuilder:
                              (_) => const [
                                PopupMenuItem(
                                  value: showSleepTimer,
                                  child: Text('Minuterie de sommeil'),
                                ),
                                PopupMenuItem(
                                  value: showEqualizer,
                                  child: Text('Égaliseur'),
                                ),
                                PopupMenuItem(
                                  value: showVisualizer,
                                  child: Text('Visualizer'),
                                ),
                              ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: _body(context, song)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Song song) => LayoutBuilder(
    builder: (context, box) {
      final cover = Center(
        child: AspectRatio(aspectRatio: 1, child: VisualizerCover(song: song)),
      );
      final controls = _Controls(song: song);
      if (box.maxWidth > box.maxHeight) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Row(
            children: [
              Expanded(child: cover),
              const SizedBox(width: 32),
              Expanded(
                child: Center(child: SingleChildScrollView(child: controls)),
              ),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          children: [
            Expanded(child: cover),
            const SizedBox(height: 28),
            controls,
          ],
        ),
      );
    },
  );
}

class _Controls extends StatelessWidget {
  const _Controls({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final playback = services.playback;
    final scheme = Theme.of(context).colorScheme;
    final favorite = services.playlists.isFavorite(song);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (song.artist.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        song.by,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: favorite ? 'Retirer des favoris' : 'Ajouter aux favoris',
              iconSize: 28,
              isSelected: favorite,
              onPressed: () => services.playlists.toggleFavorite(song),
              selectedIcon: Icon(Icons.favorite, color: scheme.primary),
              icon: const Icon(Icons.favorite_border),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ProgressSlider(playback: playback, timesBelow: true),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: playback.mode.label,
              iconSize: 28,
              color:
                  playback.mode == PlayMode.auto
                      ? scheme.onSurface
                      : scheme.primary,
              onPressed: () => playback.setMode(playback.mode.next),
              icon: Icon(switch (playback.mode) {
                PlayMode.auto => Icons.trending_flat,
                PlayMode.shuffle => Icons.shuffle,
                PlayMode.repeatOne => Icons.repeat_one,
              }),
            ),
            IconButton(
              tooltip: 'Précédent',
              iconSize: 40,
              onPressed: playback.previous,
              icon: const Icon(Icons.skip_previous),
            ),
            PlayPauseButton(playback: playback, size: 48),
            IconButton(
              tooltip: 'Suivant',
              iconSize: 40,
              onPressed: playback.next,
              icon: const Icon(Icons.skip_next),
            ),
            IconButton(
              tooltip: 'Liste de lecture',
              iconSize: 28,
              onPressed: () => showQueue(context),
              icon: const Icon(Icons.queue_music),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          playback.mode.label,
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
