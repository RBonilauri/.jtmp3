import 'package:material_ui/material_ui.dart';

import 'cover.dart';
import 'player_controls.dart';
import 'player_screen.dart';
import 'services.dart';

/// Morceau en cours, en bas de l'écran. Un appui ouvre la page de lecture.
class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final playback = Services.of(context).playback;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final song = playback.current;
        if (song == null) {
          // Laisse libre la place des boutons du téléphone.
          return ColoredBox(
            color: scheme.surface,
            child: SizedBox(
              width: double.infinity,
              height: MediaQuery.paddingOf(context).bottom,
            ),
          );
        }
        return Material(
          color: scheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          hint: 'Ouvrir la page de lecture',
                          child: InkWell(
                            key: const Key('open-player'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => openPlayer(context),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Row(
                                children: [
                                  Cover(song: song, size: 48),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          song.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (song.artist.isNotEmpty)
                                          Text(
                                            song.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Précédent',
                        iconSize: 28,
                        onPressed: playback.previous,
                        icon: const Icon(Icons.skip_previous),
                      ),
                      PlayPauseButton(playback: playback, size: 28),
                      IconButton(
                        tooltip: 'Suivant',
                        iconSize: 28,
                        onPressed: playback.next,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: ProgressSlider(playback: playback),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
