import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'delete_songs.dart';
import 'edit_screen.dart';
import 'services.dart';
import 'song_actions.dart';
import 'style_sheet.dart';

/// Morceaux cochés dans une page.
class Selection extends ChangeNotifier {
  final _ids = <String>{};
  bool _active = false;

  bool get active => _active;
  int get count => _ids.length;
  bool contains(Song song) => _ids.contains(song.id);

  /// Montre les cases, sans rien cocher.
  void begin() {
    _active = true;
    notifyListeners();
  }

  void start(Song song) {
    _active = true;
    _ids.add(song.id);
    notifyListeners();
  }

  void toggle(Song song) {
    if (!_ids.remove(song.id)) _ids.add(song.id);
    if (_ids.isEmpty) _active = false;
    notifyListeners();
  }

  /// Coche tous les [songs], ou les décoche s'ils le sont déjà.
  void toggleAll(List<Song> songs) {
    if (songs.every(contains)) {
      _ids.removeAll(songs.map((s) => s.id));
    } else {
      _ids.addAll(songs.map((s) => s.id));
    }
    notifyListeners();
  }

  void clear() {
    _active = false;
    _ids.clear();
    notifyListeners();
  }

  List<Song> of(List<Song> songs) => [...songs.where(contains)];
}

/// Haut de la page pendant une sélection. [shown] : ce que « Tout » coche.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.selection, required this.shown});

  final Selection selection;
  final List<Song> shown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = selection.count;
    final all = shown.isNotEmpty && shown.every(selection.contains);
    return Material(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Quitter la sélection',
              onPressed: selection.clear,
              icon: const Icon(Icons.close),
            ),
            Expanded(
              child: Text(
                n == 0
                    ? 'Choisis des morceaux'
                    : n > 1
                    ? '$n morceaux'
                    : '$n morceau',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => selection.toggleAll(shown),
              child: Text(all ? 'Tout décocher' : 'Tout cocher'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bas de la page pendant une sélection.
class SelectionActions extends StatelessWidget {
  const SelectionActions({
    super.key,
    required this.selection,
    required this.songs,
    this.onRemove,
    this.onTop,
  });

  final Selection selection;

  /// Tous les morceaux de la page, dans l'ordre.
  final List<Song> songs;

  /// Dans une playlist : en retire les morceaux.
  final void Function(List<Song> songs)? onRemove;

  /// Tri manuel : place les morceaux en haut de la liste.
  final void Function(List<Song> songs)? onTop;

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final chosen = selection.of(songs);
    final remove = onRemove;
    final top = onTop;
    Widget action(IconData icon, String label, VoidCallback run) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: chosen.isEmpty ? null : run,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: scheme.onSurface),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Row(
            children: [
              action(Icons.edit_outlined, 'Modifier', () async {
                if (await openEditor(context, chosen)) selection.clear();
              }),
              action(Icons.sell_outlined, 'Style', () async {
                if (await chooseStyle(context, chosen)) selection.clear();
              }),
              action(Icons.playlist_add, 'Playlist', () async {
                if (await showAddToPlaylist(context, chosen)) {
                  selection.clear();
                }
              }),
              action(Icons.playlist_play, 'Lire ensuite', () async {
                selection.clear();
                for (final song in chosen.reversed) {
                  await services.playback.playNext(song);
                }
                say(
                  messenger,
                  chosen.length > 1
                      ? 'Seront lus juste après.'
                      : 'Sera lu juste après.',
                );
              }),
              action(Icons.delete_outline, 'Supprimer', () async {
                if (await deleteSongs(context, chosen)) selection.clear();
              }),
              if (top != null)
                action(Icons.vertical_align_top, 'En haut', () {
                  selection.clear();
                  top(chosen);
                }),
              if (remove != null)
                action(Icons.remove_circle_outline, 'Retirer', () {
                  selection.clear();
                  remove(chosen);
                }),
            ],
          ),
        ),
      ),
    );
  }
}
