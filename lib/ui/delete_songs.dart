import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'services.dart';
import 'song_actions.dart';

/// Met [songs] à la corbeille. Vrai si c'est fait.
Future<bool> deleteSongs(BuildContext context, List<Song> songs) async {
  final trash = Services.of(context).trash;
  final messenger = ScaffoldMessenger.of(context);
  final n = songs.length;
  // Sinon, Android montre sa propre demande : inutile de confirmer deux fois.
  if (await trash.files.canSkipConfirmation()) {
    if (!context.mounted) return false;
    final sure = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text(
              n > 1
                  ? 'Supprimer $n morceaux ?'
                  : 'Supprimer « ${songs.first.title} » ?',
            ),
            content: const Text(
              'Récupérable pendant 30 jours dans Options > Corbeille.',
            ),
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
    if (sure != true) return false;
  }
  try {
    if (!await trash.put(songs)) return false;
  } on PlatformException catch (e) {
    say(messenger, 'Suppression impossible : ${e.message}');
    return false;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        persist: false,
        content: Text(
          n > 1 ? '$n morceaux à la corbeille.' : 'Morceau à la corbeille.',
        ),
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () async {
            try {
              await trash.restore(songs);
            } on PlatformException catch (e) {
              say(messenger, 'Récupération impossible : ${e.message}');
            }
          },
        ),
      ),
    );
  return true;
}
