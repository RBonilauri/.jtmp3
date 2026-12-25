import 'package:material_ui/material_ui.dart';

import '../data/tag_editor.dart';
import 'screen.dart';
import 'services.dart';
import 'song_actions.dart';

/// Lance une écriture avec son avancement, puis montre le résultat.
/// Renvoie vrai si au moins un fichier a été modifié.
Future<bool> runEdit(
  BuildContext context,
  Future<EditOutcome> Function() edit, {
  bool undoable = true,
}) async {
  final editor = Services.of(context).editor;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: ValueListenableBuilder(
              valueListenable: editor.progress,
              builder:
                  (context, progress, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LinearProgressIndicator(
                        value:
                            progress == null ? null : progress.$1 / progress.$2,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        progress == null
                            ? "En attente de l'accord d'Android"
                            : 'Écriture : ${progress.$1} sur ${progress.$2}',
                      ),
                    ],
                  ),
            ),
          ),
        ),
  );
  navigator.push(dialog).ignore();
  // Écran éteint, Android pourrait couper une longue écriture.
  keepScreenOn(on: true);
  final outcome = await edit();
  keepScreenOn(on: false);
  if (dialog.isActive) navigator.removeRoute(dialog);

  if (outcome.refused) {
    say(messenger, "Rien n'a été modifié : Android n'a pas eu ton accord.");
    return false;
  }
  if (outcome.failed.isNotEmpty && context.mounted) {
    await showDialog<void>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text(
              outcome.failed.length > 1
                  ? '${outcome.failed.length} fichiers laissés tels quels'
                  : '1 fichier laissé tel quel',
            ),
            content: SingleChildScrollView(
              child: Text(
                [
                  for (final (title, reason) in outcome.failed.take(20))
                    '$title : $reason',
                  if (outcome.failed.length > 20) '…',
                ].join('\n\n'),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(),
                child: const Text('Compris'),
              ),
            ],
          ),
    );
  }
  final n = outcome.done;
  if (n == 0) return false;
  if (!context.mounted) return true;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        // Sans cela, un message avec un bouton reste affiché.
        persist: false,
        content: Text(
          undoable
              ? (n > 1 ? '$n morceaux modifiés.' : 'Morceau modifié.')
              : (n > 1
                  ? '$n morceaux remis comme avant.'
                  : 'Remis comme avant.'),
        ),
        action:
            undoable
                ? SnackBarAction(
                  label: 'Annuler',
                  onPressed: () {
                    if (navigator.mounted) {
                      runEdit(
                        navigator.context,
                        editor.undoLast,
                        undoable: false,
                      );
                    }
                  },
                )
                : null,
      ),
    );
  return true;
}
