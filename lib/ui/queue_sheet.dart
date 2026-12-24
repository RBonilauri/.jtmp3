import 'package:material_ui/material_ui.dart';

import '../core/play_order.dart';
import 'services.dart';
import 'song_tile.dart';

Future<void> showQueue(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder:
      (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 1,
        builder: (_, scroll) => QueueSheet(scroll: scroll),
      ),
);

/// Les morceaux qui viennent après celui en cours.
class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key, required this.scroll});

  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final playback = Services.of(context).playback;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final first = (playback.index ?? -1) + 1;
        final upcoming = playback.queue.skip(first).toList();
        final n = upcoming.length;
        return CustomScrollView(
          controller: scroll,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'À suivre',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      n == 0
                          ? "C'est le dernier morceau de la liste."
                          : playback.mode == PlayMode.repeatOne
                          ? 'Le morceau en cours tourne en boucle. '
                              'La suite reprendra après.'
                          : 'Glisse la poignée pour changer l’ordre.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            SliverReorderableList(
              itemCount: n,
              itemExtent: SongTile.extentOf(context),
              onReorderItem:
                  (from, to) =>
                      playback.moveInQueue(upcoming[from], first + to),
              itemBuilder: (context, i) {
                final item = upcoming[i];
                return Material(
                  key: ObjectKey(item),
                  color: scheme.surface,
                  child: SongTile(
                    song: item.song,
                    current: false,
                    onTap: () => playback.jumpTo(item),
                    trailing: Row(
                      children: [
                        IconButton(
                          tooltip: 'Retirer de la liste de lecture',
                          onPressed: () => playback.removeFromQueue(item),
                          icon: const Icon(Icons.close),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(
                              Icons.drag_handle,
                              semanticLabel: 'Déplacer',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 24 + MediaQuery.paddingOf(context).bottom,
              ),
            ),
          ],
        );
      },
    );
  }
}
