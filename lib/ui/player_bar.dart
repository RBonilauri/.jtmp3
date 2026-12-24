import 'package:material_ui/material_ui.dart';

import '../data/playback.dart';
import 'song_tile.dart';

/// Commandes du morceau en cours, en bas de l'écran.
class PlayerBar extends StatefulWidget {
  const PlayerBar({super.key, required this.playback});

  final Playback playback;

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  /// Position sous le doigt pendant qu'on déplace le curseur.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([playback, playback.position]),
      builder: (context, _) {
        final song = playback.current;
        if (song == null) return const SizedBox.shrink();
        final total = playback.duration.inMilliseconds.toDouble();
        final max = total > 0 ? total : 1.0;
        final value =
            (_dragging ?? playback.position.value.inMilliseconds.toDouble())
                .clamp(0.0, max);
        final small = TextStyle(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
        return Material(
          color: scheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Column(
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
                      IconButton(
                        tooltip: 'Précédent',
                        iconSize: 30,
                        onPressed: playback.previous,
                        icon: const Icon(Icons.skip_previous),
                      ),
                      IconButton.filled(
                        tooltip: playback.playing ? 'Pause' : 'Lecture',
                        iconSize: 32,
                        onPressed: playback.toggle,
                        icon: Icon(
                          playback.playing ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Suivant',
                        iconSize: 30,
                        onPressed: playback.next,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        formatDuration(Duration(milliseconds: value.round())),
                        style: small,
                      ),
                      Expanded(
                        child: Slider(
                          max: max,
                          value: value,
                          semanticFormatterCallback: (v) =>
                              formatDuration(Duration(milliseconds: v.round())),
                          onChanged: total > 0
                              ? (v) => setState(() => _dragging = v)
                              : null,
                          onChangeEnd: (v) async {
                            await playback.seek(
                              Duration(milliseconds: v.round()),
                            );
                            if (mounted) setState(() => _dragging = null);
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          formatDuration(playback.duration),
                          style: small,
                        ),
                      ),
                    ],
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
