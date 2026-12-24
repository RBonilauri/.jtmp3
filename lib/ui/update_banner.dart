import 'package:material_ui/material_ui.dart';

import '../data/update_controller.dart';

/// « Nouvelle version » en haut de l'accueil, avec l'avancement.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.update});

  final UpdateController update;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: update,
      builder: (context, _) {
        final release = update.available;
        if (release == null || !update.showBanner) {
          return const SizedBox.shrink();
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                update.downloading
                    ? 'Téléchargement : ${(update.progress * 100).round()} %'
                    : 'Version ${release.version} disponible',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (update.downloading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                    value: update.progress > 0 ? update.progress : null,
                    backgroundColor: scheme.outlineVariant,
                  ),
                )
              else ...[
                if (update.failed && update.message != null)
                  Text(
                    update.message!,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    if (update.failed)
                      TextButton(
                        onPressed: update.openInBrowser,
                        child: const Text('Via le navigateur'),
                      )
                    else
                      TextButton(
                        onPressed: update.dismiss,
                        child: const Text('Plus tard'),
                      ),
                    FilledButton(
                      onPressed: update.install,
                      child: Text(
                        update.failed ? 'Réessayer' : 'Mettre à jour',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
