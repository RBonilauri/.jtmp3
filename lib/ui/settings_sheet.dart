import 'package:material_ui/material_ui.dart';

import '../data/theme_setting.dart';
import '../data/update_controller.dart';

Future<void> showSettings(
  BuildContext context, {
  required ThemeSetting theme,
  required UpdateController update,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => SettingsSheet(theme: theme, update: update),
);

/// Options : affichage et version de l'app.
class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key, required this.theme, required this.update});

  final ThemeSetting theme;
  final UpdateController update;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const section = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Options',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            const Text('Affichage', style: section),
            const SizedBox(height: 10),
            ValueListenableBuilder(
              valueListenable: theme,
              builder:
                  (context, mode, _) => SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: scheme.secondary,
                      selectedForegroundColor: scheme.onSecondary,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('Auto'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Jour'),
                      ),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Nuit')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => theme.choose(s.first),
                  ),
            ),
            const SizedBox(height: 28),
            ListenableBuilder(
              listenable: update,
              builder:
                  (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Version ${update.version}', style: section),
                      if (update.message case final message?) ...[
                        const SizedBox(height: 4),
                        Text(
                          message,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (update.available case final release?)
                        FilledButton(
                          onPressed:
                              update.downloading
                                  ? null
                                  : () {
                                    // La bannière de l'accueil montre l'avancement.
                                    Navigator.of(context).pop();
                                    update.install();
                                  },
                          child: Text(
                            'Installer la version ${release.version}',
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: update.checking ? null : update.check,
                          child: Text(
                            update.checking
                                ? 'Vérification…'
                                : 'Vérifier les mises à jour',
                          ),
                        ),
                    ],
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
