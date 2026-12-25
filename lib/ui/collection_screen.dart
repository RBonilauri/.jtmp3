import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/group_add.dart';
import '../core/play_order.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import '../data/library_controller.dart';
import '../data/listening.dart';
import 'artist_stats.dart';
import 'cover.dart';
import 'edit_run.dart';
import 'edit_screen.dart';
import 'group_tile.dart';
import 'message.dart';
import 'player_bar.dart';
import 'selection.dart';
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

void openAutoPlaylist(BuildContext context, AutoPlaylist playlist) =>
    _open(context, AutoPlaylistScreen(playlist: playlist));

/// Playlist remplie d'après les écoutes.
class AutoPlaylistScreen extends StatelessWidget {
  const AutoPlaylistScreen({super.key, required this.playlist});

  final AutoPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final listening = Services.of(context).listening;
    return ListenableBuilder(
      listenable: listening,
      builder:
          (context, _) => _SongPage(
            title: playlist.label,
            subtitle: '',
            songs: listening.songsOf(playlist),
            empty: Message(
              title: 'Rien pour le moment',
              body: playlist.empty,
              action: 'Retour',
              onAction: () async => Navigator.of(context).pop(),
            ),
          ),
    );
  }
}

/// Morceaux d'un artiste, d'un album ou d'un style.
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key, required this.group});

  final SongGroup group;

  SongGroup? _current(LibraryController library) {
    final groups = library.allOf(group.kind);
    final same = groups.where((g) => g.id == group.id).firstOrNull;
    if (same != null || group.kind != GroupKind.album) return same;
    // Android renumérote un album modifié : le retrouver par ses morceaux.
    final ids = {for (final s in group.songs) s.id};
    int shared(SongGroup g) => g.songs.where((s) => ids.contains(s.id)).length;
    final best = groups.fold<SongGroup?>(
      null,
      (a, b) => a == null || shared(b) > shared(a) ? b : a,
    );
    return best == null || shared(best) == 0 ? null : best;
  }

  Future<void> _add(BuildContext context, SongGroup now) async {
    final editor = Services.of(context).editor;
    final songs = await Navigator.of(context).push(
      MaterialPageRoute<List<Song>>(
        builder: (_) => SongPicker(already: {for (final s in now.songs) s.id}),
      ),
    );
    if (songs == null || songs.isEmpty || !context.mounted) return;
    var keep = false;
    final others = otherArtists(now, songs).length;
    if (others > 0) {
      final answer = await showDialog<bool>(
        context: context,
        builder:
            (dialog) => AlertDialog(
              title: Text(
                others > 1
                    ? '$others morceaux ont un autre artiste'
                    : 'Ce morceau a un autre artiste',
              ),
              content: Text(
                'Mettre « ${now.subtitle} » à la place, ou garder leur artiste '
                "et faire de « ${now.title} » un album d'artistes divers ?",
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: const Text('Garder leur artiste'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text('Mettre ${now.subtitle}'),
                ),
              ],
            ),
      );
      if (answer == null || !context.mounted) return;
      keep = answer;
    }
    final edits = {
      for (final e in editsToAdd(now, songs, keepArtists: keep).entries)
        e.key.id: (e.key, e.value),
    };
    await runEdit(
      context,
      () => editor.apply(
        [for (final (song, _) in edits.values) song],
        (song) => edits[song.id]!.$2,
        label: 'Ajout à « ${now.title} »',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = Services.of(context).library;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        // Relu à chaque fois : une modification peut déplacer des morceaux.
        final now = _current(library);
        return _SongPage(
          title: now?.title ?? group.title,
          subtitle: now?.subtitle ?? '',
          actions: [
            if (now != null && !now.unknown && now.kind == GroupKind.album)
              IconButton(
                tooltip: "Modifier l'album",
                onPressed: () => openEditor(context, now.songs, album: true),
                icon: const Icon(Icons.edit_outlined),
              ),
            if (now != null && !now.unknown)
              IconButton(
                tooltip: 'Ajouter des morceaux',
                onPressed: () => _add(context, now),
                icon: const Icon(Icons.add),
              ),
          ],
          songs: now?.songs ?? const [],
          above:
              now == null || now.kind != GroupKind.artist || now.unknown
                  ? null
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ArtistStats(artist: now),
                      _Albums(
                        albums: albumsWith(now, library.allOf(GroupKind.album)),
                      ),
                      ArtistTop(artist: now),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Text(
                          'Morceaux',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
          empty: Message(
            title: 'Plus aucun morceau ici',
            body: 'Ils ont été rangés ailleurs.',
            action: 'Retour',
            onAction: () async => Navigator.of(context).pop(),
          ),
        );
      },
    );
  }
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

/// Albums d'un artiste, à faire glisser de côté.
class _Albums extends StatelessWidget {
  const _Albums({required this.albums});

  final List<SongGroup> albums;

  static const _side = 124.0;

  @override
  Widget build(BuildContext context) {
    if (albums.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    const section = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    final text = MediaQuery.textScalerOf(context).scale(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Text(
            albums.length > 1 ? 'Albums (${albums.length})' : 'Album',
            style: section,
          ),
        ),
        SizedBox(
          height: _side + 10 + 58 * text,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: albums.length,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (context, i) {
              final album = albums[i];
              final year = album.songs.map((s) => s.year).reduce(max);
              return InkWell(
                key: ValueKey('album-${album.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => openGroup(context, album),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    width: _side,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Cover(song: album.songs.first, size: _side, radius: 12),
                        const SizedBox(height: 8),
                        Text(
                          album.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            if (year > 0) '$year',
                            songCount(album.songs.length),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.3,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SongPage extends StatefulWidget {
  const _SongPage({
    required this.title,
    required this.subtitle,
    required this.songs,
    this.actions = const [],
    this.empty,
    this.above,
    this.onMove,
    this.onRemove,
  });

  final String title;
  final String subtitle;
  final List<Song> songs;
  final List<Widget> actions;
  final Widget? empty;

  /// Entre l'en-tête et les morceaux.
  final Widget? above;
  final void Function(int from, int to)? onMove;
  final void Function(Song song)? onRemove;

  @override
  State<_SongPage> createState() => _SongPageState();
}

class _SongPageState extends State<_SongPage> {
  final _selection = Selection();

  List<Song> get songs => widget.songs;

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _selection,
    builder:
        (context, _) => PopScope(
          canPop: !_selection.active,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _selection.clear();
          },
          child: _page(context),
        ),
  );

  Widget _page(BuildContext context) {
    final playback = Services.of(context).playback;
    final scheme = Theme.of(context).colorScheme;
    final active = _selection.active;
    final move = active ? null : widget.onMove;
    return Scaffold(
      appBar:
          active
              ? PreferredSize(
                preferredSize: const Size.fromHeight(kToolbarHeight),
                child: SafeArea(
                  bottom: false,
                  child: SelectionBar(selection: _selection, shown: songs),
                ),
              )
              : AppBar(
                backgroundColor: scheme.surface,
                scrolledUnderElevation: 0,
                leading: IconButton(
                  tooltip: 'Retour',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                actions: widget.actions,
              ),
      bottomNavigationBar:
          active
              ? SelectionActions(
                selection: _selection,
                songs: songs,
                onRemove:
                    widget.onRemove == null
                        ? null
                        : (chosen) => chosen.forEach(widget.onRemove!),
              )
              : const PlayerBar(),
      body: ListenableBuilder(
        listenable: playback,
        builder:
            (context, _) => CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _header(context)),
                if (widget.above != null && !active)
                  SliverToBoxAdapter(child: widget.above),
                if (songs.isEmpty)
                  SliverToBoxAdapter(child: widget.empty)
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
    return SongTile(
      song: song,
      current: playback.current?.id == song.id,
      trailing: trailing,
      checked: _selection.active ? _selection.contains(song) : null,
      onTap:
          () =>
              _selection.active
                  ? _selection.toggle(song)
                  : playback.playFrom(songs, i),
      onLongPress:
          () =>
              _selection.active
                  ? _selection.toggle(song)
                  : _selection.start(song),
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
                      widget.title,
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
                        if (widget.subtitle.isNotEmpty) widget.subtitle,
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
