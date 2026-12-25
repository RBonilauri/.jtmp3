import 'package:material_ui/material_ui.dart';

import '../data/theme_setting.dart';
import '../data/update_controller.dart';
import 'clean_screen.dart';
import 'history_screen.dart';
import 'scene_sheet.dart';
import 'services.dart';
import 'song_actions.dart';
import 'sound_sheet.dart';
import 'trash_screen.dart';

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
            const Text('Son', style: section),
            const SoundOptions(),
            const SizedBox(height: 28),
            const Text('Visualizer', style: section),
            const _VisualizerOptions(),
            const SizedBox(height: 28),
            const Text("Écran d'accueil", style: section),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ajouter le widget'),
              subtitle: const Text('Morceau en cours et commandes'),
              trailing: const Icon(Icons.add),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final widget = Services.of(context).widget;
                Navigator.of(context).pop();
                if (!await widget.pin()) {
                  say(
                    messenger,
                    "Appuie longuement sur l'écran d'accueil, puis Widgets, "
                    'et cherche .jtmp3.',
                  );
                }
              },
            ),
            const SizedBox(height: 28),
            const Text('Mes fichiers MP3', style: section),
            const _FileOptions(),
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

class _VisualizerOptions extends StatelessWidget {
  const _VisualizerOptions();

  @override
  Widget build(BuildContext context) {
    final setting = Services.of(context).visualizer;
    return Column(
      children: [
        ValueListenableBuilder(
          valueListenable: setting.scene,
          builder:
              (context, scene, _) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Visualizer choisi'),
                subtitle: Text(scene.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showScenes(context),
              ),
        ),
        ValueListenableBuilder(
          valueListenable: setting.auto,
          builder:
              (context, auto, _) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Changer à chaque morceau'),
                subtitle: const Text('Quand le visualizer est affiché'),
                value: auto,
                onChanged: (on) => setting.setAuto(on: on),
              ),
        ),
      ],
    );
  }
}

class _FileOptions extends StatefulWidget {
  const _FileOptions();

  @override
  State<_FileOptions> createState() => _FileOptionsState();
}

class _FileOptionsState extends State<_FileOptions> {
  late final _files = Services.of(context).editor.files;
  late final AppLifecycleListener _lifecycle;
  bool? _direct;

  @override
  void initState() {
    super.initState();
    _check();
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final direct = await _files.canSkipConfirmation();
    if (mounted) setState(() => _direct = direct);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Nettoyer ma musique'),
        subtitle: const Text('Titres, artistes, albums et doublons'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          final navigator = Navigator.of(context)..pop();
          navigator.push(
            MaterialPageRoute<void>(builder: (_) => const CleanScreen()),
          );
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Modifications faites'),
        subtitle: const Text('Voir et annuler'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          final navigator = Navigator.of(context)..pop();
          navigator.push(
            MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
          );
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Corbeille'),
        subtitle: const Text('Récupérer un morceau supprimé'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          final navigator = Navigator.of(context)..pop();
          navigator.push(
            MaterialPageRoute<void>(builder: (_) => const TrashScreen()),
          );
        },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Modifier sans confirmer à chaque fois'),
        subtitle: const Text('Se règle dans Android'),
        value: _direct ?? false,
        onChanged: _direct == null ? null : (_) => _files.askSkipConfirmation(),
      ),
    ],
  );
}
