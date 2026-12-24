import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/play_order.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import 'cover.dart';
import 'group_tile.dart';
import 'message.dart';
import 'player_bar.dart';
import 'services.dart';
import 'song_actions.dart';
import 'song_picker.dart';
import 'song_tile.dart';

void _open(BuildContext context, Widget page) {
  FocusScope.of(context).unfocus();
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

void openGroup(BuildContext context, SongGroup group) =>
    _open(context, GroupScreen(group: group));

void openPlaylist(BuildContext context, String id) =>
    _open(context, PlaylistScreen(id: id));

/// Morceaux d'un artiste ou d'un album.
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key, required this.group});

  final SongGroup group;

  @override
  Widget build(BuildContext context) => _SongPage(
    title: group.title,
    subtitle: group.subtitle,
    songs: group.songs,
  );
}

/// Morceaux d'une playlist, à réordonner ou retirer.
class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final playlists = Services.of(context).playlists;
    return ListenableBuilder(
      listenable: playlists,
      builder: (context, _) {
        final playlist = playlists.byId(id);
        // Playlist supprimée : la page est en train de se fermer.
        if (playlist == null) return const Scaffold();
        return _SongPage(
          title: playlist.name,
          subtitle: '',
          songs: playlists.songsOf(id),
          onMove: (from, to) => playlists.move(id, from, to),
          onRemove: (song) => playlists.remove(id, song),
          empty: Message(
            title: 'Playlist vide',
            body:
                playlist.isFavorites
                    ? 'Touche le coeur sur la page de lecture pour remplir tes '
                        'favoris.'
                    : 'Choisis les morceaux à y mettre.',
            action: 'Ajouter des morceaux',
            onAction: () => _pick(context),
          ),
          actions: [
            IconButton(
              tooltip: 'Ajouter des morceaux',
              onPressed: () => _pick(context),
              icon: const Icon(Icons.add),
            ),
            if (!playlist.isFavorites)
              PopupMenuButton<void Function()>(
                tooltip: 'Modifier la playlist',
                onSelected: (run) => run(),
                itemBuilder:
                    (_) => [
                      PopupMenuItem(
                        value: () async {
                          final name = await askPlaylistName(
                            context,
                            initial: playlist.name,
                          );
                          if (name != null) playlists.rename(id, name);
                        },
                        child: const Text('Renommer'),
                      ),
                      PopupMenuItem(
                        value: () => _delete(context, playlist.name),
                        child: const Text('Supprimer'),
                      ),
                    ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _pick(BuildContext context) async {
    final playlists = Services.of(context).playlists;
    final songs = await Navigator.of(context).push(
      MaterialPageRoute<List<Song>>(
        builder:
            (_) => SongPicker(
              already: {for (final s in playlists.songsOf(id)) s.id},
            ),
      ),
    );
    if (songs != null) playlists.add(id, songs);
  }

  Future<void> _delete(BuildContext context, String name) async {
    final playlists = Services.of(context).playlists;
    final sure = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text('Supprimer « $name » ?'),
            content: const Text('Tes MP3 restent sur le téléphone.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (sure != true) return;
    if (context.mounted) Navigator.of(context).pop();
    playlists.delete(id);
  }
}

class _SongPage extends StatelessWidget {
  const _SongPage({
    required this.title,
    required this.subtitle,
    required this.songs,
    this.actions = const [],
    this.empty,
    this.onMove,
    this.onRemove,
  });

  final String title;
  final String subtitle;
  final List<Song> songs;
  final List<Widget> actions;
  final Widget? empty;
  final void Function(int from, int to)? onMove;
  final void Function(Song song)? onRemove;

  @override
  Widget build(BuildContext context) {
    final playback = Services.of(context).playback;
    final scheme = Theme.of(context).colorScheme;
    final move = onMove;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Retour',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: actions,
      ),
      bottomNavigationBar: const PlayerBar(),
      body: ListenableBuilder(
        listenable: playback,
        builder:
            (context, _) => CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _header(context)),
                if (songs.isEmpty)
                  SliverToBoxAdapter(child: empty)
                else if (move != null)
                  SliverReorderableList(
                    itemCount: songs.length,
                    itemExtent: SongTile.extentOf(context),
                    onReorderItem: move,
                    itemBuilder:
                        (context, i) => Material(
                          key: ValueKey(songs[i].id),
                          color: scheme.surface,
                          child: _tile(
                            context,
                            i,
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
                          ),
                        ),
                  )
                else
                  SliverFixedExtentList.builder(
                    itemExtent: SongTile.extentOf(context),
                    itemCount: songs.length,
                    itemBuilder: (context, i) => _tile(context, i, null),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
      ),
    );
  }

  Widget _tile(BuildContext context, int i, Widget? trailing) {
    final playback = Services.of(context).playback;
    final song = songs[i];
    final remove = onRemove;
    return SongTile(
      song: song,
      current: playback.current?.id == song.id,
      trailing: trailing,
      onTap: () => playback.playFrom(songs, i),
      onLongPress:
          () => showSongActions(
            context,
            song,
            onRemove: remove == null ? null : () => remove(song),
          ),
    );
  }

  Widget _header(BuildContext context) {
    final playback = Services.of(context).playback;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Cover(song: songs.firstOrNull, size: 96, radius: 14),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 22,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (subtitle.isNotEmpty) subtitle,
                        songCount(songs.length),
                      ].join(' · '),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (songs.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    if (playback.mode == PlayMode.shuffle) {
                      await playback.setMode(PlayMode.auto);
                    }
                    await playback.playFrom(songs, 0);
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Lire'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await playback.setMode(PlayMode.shuffle);
                    await playback.playFrom(
                      songs,
                      Random().nextInt(songs.length),
                    );
                  },
                  icon: const Icon(Icons.shuffle),
                  label: const Text('Aléatoire'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
