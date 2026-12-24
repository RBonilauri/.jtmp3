import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'message.dart';
import 'services.dart';
import 'song_actions.dart';

/// Morceaux supprimés, à récupérer ou à effacer pour de bon.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  late final _trash = Services.of(context).trash;
  List<Song>? _songs;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final songs = await _trash.list();
    if (!mounted) return;
    setState(() {
      _songs = songs;
      _failed = songs == null;
    });
  }

  Future<void> _run(Future<bool> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await action()) say(messenger, done);
    } on PlatformException catch (e) {
      say(messenger, 'Impossible : ${e.message}');
    }
    await _load();
  }

  Future<void> _empty(List<Song> songs) async {
    final n = songs.length;
    final sure = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: const Text('Vider la corbeille ?'),
            content: Text(
              n > 1
                  ? '$n morceaux seront effacés définitivement.'
                  : 'Ce morceau sera effacé définitivement.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: const Text('Effacer'),
              ),
            ],
          ),
    );
    if (sure == true) await _run(() => _trash.empty(songs), 'Corbeille vidée.');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final songs = _songs;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Retour',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Corbeille'),
        actions: [
          if (songs != null && songs.isNotEmpty)
            TextButton(
              onPressed: () => _empty(songs),
              child: const Text('Vider'),
            ),
        ],
      ),
      body:
          _failed
              ? Message(
                title: 'Corbeille illisible',
                body: "Android n'a pas renvoyé la liste.",
                action: 'Réessayer',
                onAction: _load,
              )
              : songs == null
              ? const Center(child: CircularProgressIndicator())
              : songs.isEmpty
              ? Message(
                title: 'Corbeille vide',
                body: 'Un morceau supprimé reste ici 30 jours.',
                action: 'Retour',
                onAction: () async => Navigator.of(context).pop(),
              )
              : ListView.builder(
                itemCount: songs.length,
                itemBuilder: (context, i) {
                  final song = songs[i];
                  return ListTile(
                    contentPadding: const EdgeInsets.only(left: 20, right: 12),
                    title: Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: song.artist.isEmpty ? null : Text(song.artist),
                    trailing: TextButton(
                      onPressed:
                          () => _run(
                            () => _trash.restore([song]),
                            'Morceau récupéré.',
                          ),
                      child: const Text('Récupérer'),
                    ),
                  );
                },
              ),
    );
  }
}
