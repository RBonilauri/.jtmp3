import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'group_tile.dart';
import 'services.dart';

void say(ScaffoldMessengerState messenger, String text) =>
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

/// Vrai si une playlist a été choisie.
Future<bool> showAddToPlaylist(BuildContext context, List<Song> songs) async {
  if (!context.mounted) return false;
  var added = false;
  final playlists = Services.of(context).playlists;
  final messenger = ScaffoldMessenger.of(context);
  void addTo(String id, String name) {
    added = true;
    final n = playlists.add(id, songs);
    say(messenger, n == 0 ? 'Déjà dans « $name ».' : 'Ajouté à « $name ».');
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder:
        (sheet) => SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Ajouter à une playlist',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.add),
                title: const Text('Nouvelle playlist'),
                onTap: () async {
                  final name = await askPlaylistName(sheet);
                  if (name == null) return;
                  addTo(playlists.create(name).id, name);
                  if (sheet.mounted) Navigator.of(sheet).pop();
                },
              ),
              for (final p in playlists.playlists)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Icon(
                    p.isFavorites ? Icons.favorite : Icons.queue_music,
                  ),
                  title: Text(p.name),
                  subtitle: Text(songCount(playlists.songsOf(p.id).length)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    addTo(p.id, p.name);
                  },
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
  );
  return added;
}

/// Nom saisi, ou `null` si annulé.
Future<String?> askPlaylistName(BuildContext context, {String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(initial: initial),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.initial.isEmpty ? 'Nouvelle playlist' : 'Renommer la playlist',
    ),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Nom'),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(widget.initial.isEmpty ? 'Créer' : 'Renommer'),
      ),
    ],
  );
}
