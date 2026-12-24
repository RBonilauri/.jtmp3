import 'package:material_ui/material_ui.dart';

import 'edit_run.dart';
import 'message.dart';
import 'services.dart';

/// Modifications faites dans les MP3, à annuler de la dernière à la première.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = Services.of(context).editor;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Retour',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Modifications'),
      ),
      body: ListenableBuilder(
        listenable: editor,
        builder: (context, _) {
          final history = editor.history;
          if (history.isEmpty) {
            return Message(
              title: 'Aucune modification',
              body: 'Les changements faits dans tes MP3 apparaîtront ici.',
              action: 'Retour',
              onAction: () async => Navigator.of(context).pop(),
            );
          }
          return ListView.separated(
            itemCount: history.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final batch = history[i];
              final d = batch.date;
              String two(int n) => n.toString().padLeft(2, '0');
              final n = batch.files.length;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  batch.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${n > 1 ? '$n morceaux' : '1 morceau'} · '
                  '${two(d.day)}/${two(d.month)} à ${two(d.hour)}:${two(d.minute)}',
                ),
                // Dans l'ordre : la dernière peut dépendre des précédentes.
                trailing:
                    i > 0
                        ? null
                        : FilledButton(
                          onPressed:
                              () => runEdit(
                                context,
                                editor.undoLast,
                                undoable: false,
                              ),
                          child: const Text('Annuler'),
                        ),
              );
            },
          );
        },
      ),
    );
  }
}
