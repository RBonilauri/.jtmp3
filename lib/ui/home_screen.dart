import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/library_index.dart';
import '../core/playlist.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import '../data/library_controller.dart';
import '../data/listening.dart';
import 'collapsible.dart';
import 'collection_screen.dart';
import 'group_tile.dart';
import 'indexed_list.dart';
import 'list_bar.dart';
import 'message.dart';
import 'player_bar.dart';
import 'selection.dart';
import 'services.dart';
import 'settings_sheet.dart';
import 'stats_screen.dart';
import 'song_actions.dart';
import 'song_tile.dart';
import 'update_banner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tabs = [
    'Morceaux',
    'Artistes',
    'Albums',
    'Styles',
    'Playlists',
  ];

  final _search = TextEditingController();
  final _selection = Selection();
  final _options = HideOnScroll();
  late final Services _services = Services.of(context);
  late final AppLifecycleListener _lifecycle;

  LibraryController get _library => _services.library;

  @override
  void initState() {
    super.initState();
    _refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _repair());
    // Au retour dans l'app : nouveaux MP3, ou accès donné dans les réglages.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _services.playback.error.addListener(_showError);
  }

  @override
  void dispose() {
    _services.playback.error.removeListener(_showError);
    _lifecycle.dispose();
    _search.dispose();
    _selection.dispose();
    _options.dispose();
    super.dispose();
  }

  Future<void> _repair() async {
    final n = await _services.editor.repair();
    if (n == 0 || !mounted) return;
    say(
      ScaffoldMessenger.of(context),
      "Une modification avait été coupée : elle est terminée.",
    );
  }

  void _refresh() {
    _library.load();
    _services.update.checkIfDue();
  }

  void _showError() {
    final message = _services.playback.error.value;
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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

  /// Nombre d'éléments de chaque onglet, sans « Artiste inconnu » et autres.
  String _count(int tab) {
    String groups(List<SongGroup> all, String one, String many) {
      final n = all.where((g) => !g.unknown).length;
      return n > 1 ? '$n $many' : '$n $one';
    }

    return switch (tab) {
      1 => groups(_library.artists, 'artiste', 'artistes'),
      2 => groups(_library.albums, 'album', 'albums'),
      3 => groups(_library.genres, 'style', 'styles'),
      _ => songCount(_library.visible.length),
    };
  }

  Widget _page(BuildContext context) =>
      DefaultTabController(length: _tabs.length, child: _scaffold(context));

  Widget _scaffold(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          // Écran trop bas (paysage, très grande police) : la page défile.
          final needed = 280 + MediaQuery.textScalerOf(context).scale(160);
          return SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: SizedBox(
              height: max(box.maxHeight, needed),
              child: ListenableBuilder(
                listenable: _library,
                builder:
                    (context, _) => Column(
                      children: [
                        if (_selection.active)
                          SelectionBar(
                            selection: _selection,
                            shown: _library.visible,
                          )
                        else
                          _TopBar(
                            count:
                                _library.status == LibraryStatus.ready
                                    ? _count
                                    : null,
                            onSettings:
                                () => showSettings(
                                  context,
                                  theme: _services.theme,
                                  update: _services.update,
                                ),
                          ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: max(box.maxHeight, needed) * 0.35,
                          ),
                          child: SingleChildScrollView(
                            child: UpdateBanner(update: _services.update),
                          ),
                        ),
                        Expanded(child: _body(context)),
                      ],
                    ),
              ),
            ),
          );
        },
      ),
    ),
    bottomNavigationBar:
        _selection.active
            ? ListenableBuilder(
              listenable: _library,
              builder:
                  (context, _) => SelectionActions(
                    selection: _selection,
                    songs: _library.sorted,
                    onTop:
                        _library.sortOf() == SortMode.manual
                            ? _library.moveToTop
                            : null,
                  ),
            )
            : const PlayerBar(),
  );

  Widget _body(BuildContext context) => switch (_library.status) {
    LibraryStatus.loading => const Center(child: CircularProgressIndicator()),
    LibraryStatus.needsPermission => Message(
      title: 'Accès à ta musique',
      body:
          _library.refused
              ? "Android bloque l'accès. Dans les réglages, ouvre "
                  'Autorisations, puis autorise la musique.'
              : "L'app a besoin de lire les fichiers audio du téléphone "
                  'pour afficher ton dossier Music.',
      action: _library.refused ? 'Ouvrir les réglages' : "Autoriser l'accès",
      onAction:
          _library.refused ? _library.openSettings : _library.askPermission,
    ),
    LibraryStatus.failed => Message(
      title: 'Lecture du dossier impossible',
      body: "Android n'a pas renvoyé la liste des fichiers.",
      action: 'Réessayer',
      onAction: _library.load,
    ),
    LibraryStatus.ready when _library.sorted.isEmpty => Message(
      title: 'Aucun MP3',
      body:
          'Copie des fichiers .mp3 dans le dossier Music du '
          'téléphone, puis actualise.',
      action: 'Actualiser',
      onAction: _library.load,
    ),
    LibraryStatus.ready => _content(context),
  };

  Widget _content(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.expand(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _SearchField(library: _library, search: _search),
          ),
          Collapsible(
            shown: _options,
            child: IgnorePointer(
              ignoring: _selection.active,
              child: Opacity(
                opacity: _selection.active ? 0.4 : 1,
                child: TabBar(
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                  labelColor: scheme.primary,
                  unselectedLabelColor: scheme.onSurfaceVariant,
                  dividerColor: scheme.outlineVariant,
                  tabs: [
                    // Les cinq onglets tiennent, quelle que soit la police.
                    for (final t in _tabs)
                      Tab(height: 38, child: FittedBox(child: Text(t))),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _options.onScroll,
              child: TabBarView(
                physics:
                    _selection.active
                        ? const NeverScrollableScrollPhysics()
                        : null,
                children: [
                  _Page<Song>(
                    library: _library,
                    options: _options,
                    items: _library.visible,
                    extent: SongTile.extentOf(context),
                    letterOf:
                        (s) =>
                            _library.sortOf() == SortMode.artist
                                ? letterOfName(sortArtist(s))
                                : letterOf(s.title),
                    onClear: _clearSearch,
                    songsOf: (s) => [s],
                    onSelect: _selection.begin,
                    onMove: _selection.active ? null : _library.moveSong,
                    keyOf: (s) => s.id,
                    itemBuilder: _song,
                  ),
                  _Page<SongGroup>(
                    library: _library,
                    options: _options,
                    kind: GroupKind.artist,
                    songsOf: (g) => g.songs.isEmpty ? g.guestSongs : g.songs,
                    items: _library.artists,
                    extent: GroupTile.extentOf(context),
                    letterOf: (g) => g.letter,
                    onClear: _clearSearch,
                    itemBuilder:
                        (context, g, _) => GroupTile(
                          title: g.title,
                          subtitle: artistCount(g),
                          cover: g.songs.firstOrNull ?? g.guestSongs.first,
                          round: true,
                          onTap: () => openGroup(context, g),
                        ),
                  ),
                  _Page<SongGroup>(
                    library: _library,
                    options: _options,
                    kind: GroupKind.album,
                    songsOf: (g) => g.songs,
                    items: _library.albums,
                    extent: GroupTile.extentOf(context),
                    letterOf:
                        (g) =>
                            _library.sortOf(GroupKind.album) == SortMode.artist
                                ? letterOfName(g.subtitle)
                                : g.letter,
                    onClear: _clearSearch,
                    itemBuilder:
                        (context, g, _) => GroupTile(
                          title: g.title,
                          subtitle: [
                            if (g.subtitle.isNotEmpty) g.subtitle,
                            songCount(g.songs.length),
                          ].join(' · '),
                          cover: g.songs.first,
                          onTap: () => openGroup(context, g),
                        ),
                  ),
                  _Page<SongGroup>(
                    library: _library,
                    options: _options,
                    kind: GroupKind.genre,
                    songsOf: (g) => g.songs,
                    items: _library.genres,
                    extent: GroupTile.extentOf(context),
                    letterOf: (g) => g.letter,
                    onClear: _clearSearch,
                    itemBuilder:
                        (context, g, _) => GroupTile(
                          title: g.title,
                          subtitle: styleCount(
                            g,
                            _library.allOf(GroupKind.genre),
                          ),
                          cover: g.songs.first,
                          onTap: () => openGroup(context, g),
                        ),
                  ),
                  _Playlists(query: _library.query),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _song(BuildContext context, Song song, Widget? handle) {
    final playback = _services.playback;
    return ListenableBuilder(
      listenable: playback,
      builder:
          (context, _) => SongTile(
            song: song,
            trailing: handle,
            current: playback.current?.id == song.id,
            checked: _selection.active ? _selection.contains(song) : null,
            onLongPress:
                () =>
                    _selection.active
                        ? _selection.toggle(song)
                        : _selection.start(song),
            onTap: () {
              if (_selection.active) return _selection.toggle(song);
              FocusScope.of(context).unfocus();
              // La suite est la liste entière, même après une recherche.
              final queue = _library.sorted;
              playback.playFrom(queue, queue.indexOf(song));
            },
          ),
    );
  }

  Future<void> _clearSearch() async {
    _search.clear();
    _library.setQuery('');
  }
}

/// Un onglet : la barre d'actions, puis la liste.
class _Page<T> extends StatelessWidget {
  const _Page({
    required this.library,
    required this.options,
    required this.items,
    required this.extent,
    required this.letterOf,
    required this.itemBuilder,
    required this.onClear,
    required this.songsOf,
    this.kind,
    this.onSelect,
    this.onMove,
    this.keyOf,
  });

  final LibraryController library;
  final HideOnScroll options;

  /// Type de groupe, `null` pour les morceaux.
  final GroupKind? kind;
  final List<T> items;
  final double extent;
  final String Function(T) letterOf;
  final Widget Function(BuildContext, T, Widget? handle) itemBuilder;
  final Future<void> Function() onClear;
  final List<Song> Function(T) songsOf;
  final VoidCallback? onSelect;
  final void Function(int from, int to)? onMove;
  final String Function(T)? keyOf;

  @override
  Widget build(BuildContext context) {
    final searching = library.query.trim().isNotEmpty;
    final sort = library.sortOf(kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Collapsible(
          shown: options,
          child: ListBar(
            sort: sort,
            sorts: LibraryController.sortsFor(kind),
            onSort: (mode) => library.setSort(mode, kind),
            onSelect: onSelect,
            onPlay:
                items.isEmpty
                    ? null
                    : () => Services.of(context).playback.playAll([
                      // Un duo ou un morceau à deux styles : une seule fois.
                      ...{
                        for (final item in items)
                          for (final s in songsOf(item)) s.id: s,
                      }.values,
                    ]),
          ),
        ),
        Expanded(
          child:
              items.isEmpty
                  ? Message(
                    title: 'Aucun résultat',
                    body:
                        'Rien ici ne correspond à '
                        '« ${library.query.trim()} ».',
                    action: 'Effacer la recherche',
                    onAction: onClear,
                  )
                  : IndexedList<T>(
                    items: items,
                    extent: extent,
                    itemBuilder: itemBuilder,
                    onRefresh: library.load,
                    resetKey: (sort, library.query),
                    keyOf: keyOf,
                    // Déplacer dans une partie de la liste n'a pas de sens.
                    onMove:
                        sort == SortMode.manual && !searching ? onMove : null,
                    letterOf:
                        const [
                                  SortMode.title,
                                  SortMode.artist,
                                ].contains(sort) &&
                                !searching
                            ? letterOf
                            : null,
                  ),
        ),
      ],
    );
  }
}

class _Playlists extends StatelessWidget {
  const _Playlists({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final playlists = Services.of(context).playlists;
    final listening = Services.of(context).listening;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([playlists, listening]),
      builder: (context, _) {
        // Favoris, puis celles qui se remplissent seules, puis les autres.
        final all = playlists.playlists;
        final shown = searchEntries<Object>(
          [
            ...all.where((p) => p.isFavorites),
            ...AutoPlaylist.values,
            ...all.where((p) => !p.isFavorites),
          ],
          query,
          (p) => p is AutoPlaylist ? p.label : (p as Playlist).name,
        );
        final searching = query.trim().isNotEmpty;
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemExtent: GroupTile.extentOf(context),
          itemCount: shown.length + (searching ? 0 : 1),
          itemBuilder: (context, i) {
            if (i == shown.length) {
              return GroupTile(
                title: 'Nouvelle playlist',
                subtitle: 'Choisis un nom, puis tes morceaux',
                leading: _icon(Icons.add, scheme),
                onTap: () async {
                  final name = await askPlaylistName(context);
                  if (name == null || !context.mounted) return;
                  openPlaylist(context, playlists.create(name).id);
                },
              );
            }
            final entry = shown[i];
            if (entry is AutoPlaylist) {
              return GroupTile(
                title: entry.label,
                subtitle: songCount(listening.songsOf(entry).length),
                leading: _icon(switch (entry) {
                  AutoPlaylist.most => Icons.trending_up,
                  AutoPlaylist.recent => Icons.history,
                  AutoPlaylist.never => Icons.explore_outlined,
                }, scheme),
                onTap: () => openAutoPlaylist(context, entry),
              );
            }
            final playlist = entry as Playlist;
            final songs = playlists.songsOf(playlist.id);
            return GroupTile(
              title: playlist.name,
              subtitle: songCount(songs.length),
              cover: songs.firstOrNull,
              leading:
                  playlist.isFavorites ? _icon(Icons.favorite, scheme) : null,
              onTap: () => openPlaylist(context, playlist.id),
            );
          },
        );
      },
    );
  }

  Widget _icon(IconData icon, ColorScheme scheme) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, color: scheme.primary),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.count, required this.onSettings});

  /// Ce que montre l'onglet numéro n, `null` tant que rien n'est prêt.
  final String Function(int tab)? count;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  '.jtmp3',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: scheme.onSurface,
                  ),
                ),
                if (count case final count?)
                  AnimatedBuilder(
                    animation: DefaultTabController.of(context),
                    builder:
                        (context, _) => Text(
                          count(DefaultTabController.of(context).index),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Stats',
            onPressed: () => openStats(context),
            icon: const Icon(Icons.bar_chart),
          ),
          IconButton(
            tooltip: 'Options',
            onPressed: onSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.library, required this.search});

  final LibraryController library;
  final TextEditingController search;

  @override
  Widget build(BuildContext context) => TextField(
    controller: search,
    onChanged: library.setQuery,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: 'Titre, artiste ou album',
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      prefixIcon: const Icon(Icons.search),
      suffixIcon:
          library.query.isEmpty
              ? null
              : IconButton(
                tooltip: 'Effacer la recherche',
                icon: const Icon(Icons.close),
                onPressed: () {
                  search.clear();
                  library.setQuery('');
                },
              ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
