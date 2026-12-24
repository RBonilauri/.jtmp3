import 'package:material_ui/material_ui.dart';

import '../core/library_index.dart';
import '../data/library_controller.dart';
import '../data/playback.dart';
import '../data/theme_setting.dart';
import '../data/update_controller.dart';
import 'alphabet_bar.dart';
import 'player_bar.dart';
import 'settings_sheet.dart';
import 'song_tile.dart';
import 'update_banner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.library,
    required this.playback,
    required this.theme,
    required this.update,
  });

  final LibraryController library;
  final Playback playback;
  final ThemeSetting theme;
  final UpdateController update;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  LibraryController get _library => widget.library;

  @override
  void initState() {
    super.initState();
    _refresh();
    // Au retour dans l'app : nouveaux MP3, ou accès donné dans les réglages.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    widget.playback.error.addListener(_showError);
  }

  @override
  void dispose() {
    widget.playback.error.removeListener(_showError);
    _lifecycle.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    _library.load();
    widget.update.checkIfDue();
  }

  void _showError() {
    final message = widget.playback.error.value;
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: _library,
            builder: (context, _) => Column(children: [
              _TopBar(
                count: _library.status == LibraryStatus.ready
                    ? _library.visible.length
                    : null,
                onSettings: () => showSettings(context,
                    theme: widget.theme, update: widget.update),
              ),
              UpdateBanner(update: widget.update),
              Expanded(
                  child: switch (_library.status) {
                LibraryStatus.loading => const Center(
                    child: CircularProgressIndicator(),
                  ),
                LibraryStatus.needsPermission => _Message(
                    title: 'Accès à ta musique',
                    body: _library.refused
                        ? "Android bloque l'accès. Dans les réglages, ouvre "
                            'Autorisations, puis autorise la musique.'
                        : "L'app a besoin de lire les fichiers audio du téléphone "
                            'pour afficher ton dossier Music.',
                    action: _library.refused
                        ? 'Ouvrir les réglages'
                        : "Autoriser l'accès",
                    onAction: _library.refused
                        ? _library.openSettings
                        : _library.askPermission,
                  ),
                LibraryStatus.failed => _Message(
                    title: 'Lecture du dossier impossible',
                    body: "Android n'a pas renvoyé la liste des fichiers.",
                    action: 'Réessayer',
                    onAction: _library.load,
                  ),
                LibraryStatus.ready => _content(context),
              }),
            ]),
          ),
        ),
        bottomNavigationBar: PlayerBar(playback: widget.playback),
      );

  Widget _content(BuildContext context) => Column(
        children: [
          _Header(
            library: _library,
            search: _search,
            onChanged: (text) {
              _library.setQuery(text);
              _toTop();
            },
            onSort: (mode) {
              _library.setSort(mode);
              _toTop();
            },
          ),
          Expanded(child: _list(context)),
        ],
      );

  Widget _list(BuildContext context) {
    final songs = _library.visible;
    if (songs.isEmpty) {
      return _library.sorted.isEmpty
          ? _Message(
              title: 'Aucun MP3',
              body: 'Copie des fichiers .mp3 dans le dossier Music du '
                  'téléphone, puis actualise.',
              action: 'Actualiser',
              onAction: _library.load,
            )
          : _Message(
              title: 'Aucun résultat',
              body: 'Rien ne correspond à « ${_library.query.trim()} ».',
              action: 'Effacer la recherche',
              onAction: () async {
                _search.clear();
                _library.setQuery('');
              },
            );
    }
    final extent = SongTile.extentOf(context);
    final showLetters =
        _library.sort == SortMode.title && _library.query.trim().isEmpty;
    final list = RefreshIndicator(
      onRefresh: _library.load,
      child: ListenableBuilder(
        listenable: widget.playback,
        builder: (context, _) => ListView.builder(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemExtent: extent,
          itemCount: songs.length,
          itemBuilder: (context, i) {
            final song = songs[i];
            return SongTile(
              song: song,
              current: widget.playback.current?.id == song.id,
              onTap: () {
                FocusScope.of(context).unfocus();
                // La suite est la liste entière, même après une recherche.
                final queue = _library.sorted;
                widget.playback.playFrom(queue, queue.indexOf(song));
              },
            );
          },
        ),
      ),
    );
    if (!showLetters) {
      return Scrollbar(
        controller: _scroll,
        interactive: true,
        thickness: 8,
        radius: const Radius.circular(4),
        child: list,
      );
    }
    return AlphabetBar(
      starts: _library.starts,
      onLetter: (letter) {
        final index = indexForLetter(_library.starts, letter);
        if (index == null || !_scroll.hasClients) return;
        _scroll.jumpTo(
          (index * extent).clamp(0, _scroll.position.maxScrollExtent),
        );
      },
      child: list,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.count, required this.onSettings});

  /// Nombre de titres affichés, `null` tant que la liste n'est pas prête.
  final int? count;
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
                  Text(
                    count > 1 ? '$count titres' : '$count titre',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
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

class _Header extends StatelessWidget {
  const _Header({
    required this.library,
    required this.search,
    required this.onChanged,
    required this.onSort,
  });

  final LibraryController library;
  final TextEditingController search;
  final ValueChanged<String> onChanged;
  final ValueChanged<SortMode> onSort;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: search,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Titre ou artiste',
              filled: true,
              fillColor: scheme.surfaceContainerHigh,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: library.query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer la recherche',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        search.clear();
                        onChanged('');
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (mode, label) in const [
                (SortMode.title, 'A à Z'),
                (SortMode.recent, 'Ajoutés récemment'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: library.sort == mode,
                  showCheckmark: false,
                  selectedColor: scheme.secondary,
                  labelStyle: TextStyle(
                    color: library.sort == mode
                        ? scheme.onSecondary
                        : scheme.onSurface,
                  ),
                  side: BorderSide(color: scheme.outlineVariant),
                  onSelected: (_) => onSort(mode),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String body;
  final String action;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(action)),
            ],
          ),
        ),
      );
}
