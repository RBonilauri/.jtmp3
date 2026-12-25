import 'package:material_ui/material_ui.dart';

import '../core/equalizer.dart';
import '../data/sleep_timer.dart';
import 'services.dart';

const _title = TextStyle(fontSize: 22, fontWeight: FontWeight.w800);

/// Partie « Son » des options.
class SoundOptions extends StatelessWidget {
  const SoundOptions({super.key});

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final effects = services.effects;
    return ListenableBuilder(
      listenable: Listenable.merge([effects, services.sleep]),
      builder:
          (context, _) => Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Égaliseur'),
                subtitle: Text(
                  effects.equalizerOn ? effects.preset.label : 'Désactivé',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showEqualizer(context),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Volume égalisé'),
                subtitle: const Text('Le même niveau pour tous les morceaux'),
                value: effects.levelOn,
                onChanged: (on) => effects.setLevel(on: on),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Minuterie de sommeil'),
                subtitle: Text(sleepLabel(services.sleep) ?? 'Désactivée'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showSleepTimer(context),
              ),
            ],
          ),
    );
  }
}

/// Temps restant à afficher, `null` sans minuterie.
String? sleepLabel(SleepTimer sleep) {
  if (sleep.atEndOfSong) return 'Fin du morceau';
  final left = sleep.remaining;
  if (left == null) return null;
  return left.inMinutes >= 1
      ? '${(left.inSeconds / 60).ceil()} min'
      : '${left.inSeconds} s';
}

/// Rappel de la minuterie sur la page de lecture.
class SleepChip extends StatelessWidget {
  const SleepChip({super.key});

  @override
  Widget build(BuildContext context) {
    final sleep = Services.of(context).sleep;
    return ListenableBuilder(
      listenable: sleep,
      builder: (context, _) {
        final label = sleepLabel(sleep);
        if (label == null) return const SizedBox.shrink();
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: TextButton.icon(
            onPressed: () => showSleepTimer(context),
            icon: const Icon(Icons.bedtime_outlined, size: 18),
            label: Text(label),
          ),
        );
      },
    );
  }
}

Future<void> _sheet(BuildContext context, Widget child) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (_) => SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: child,
            ),
          ),
    );

void showSleepTimer(BuildContext context) =>
    _sheet(context, const _SleepSheet()).ignore();

void showEqualizer(BuildContext context) =>
    _sheet(context, const _EqualizerSheet()).ignore();

class _SleepSheet extends StatelessWidget {
  const _SleepSheet();

  @override
  Widget build(BuildContext context) {
    final sleep = Services.of(context).sleep;
    return ListenableBuilder(
      listenable: sleep,
      builder: (context, _) {
        final label = sleepLabel(sleep);
        void choose(void Function() start) {
          start();
          Navigator.of(context).pop();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Minuterie de sommeil', style: _title),
            const SizedBox(height: 6),
            Text(
              label == null
                  ? 'La musique baisse doucement, puis s\'arrête.'
                  : sleep.atEndOfSong
                  ? 'La musique s\'arrêtera à la fin de ce morceau.'
                  : 'Arrêt dans $label.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in const [15, 30, 45, 60, 90])
                  OutlinedButton(
                    onPressed:
                        () => choose(
                          () => sleep.start(Duration(minutes: minutes)),
                        ),
                    child: Text('$minutes min'),
                  ),
                OutlinedButton(
                  onPressed: () => choose(sleep.startAtEndOfSong),
                  child: const Text('Fin du morceau'),
                ),
              ],
            ),
            if (label != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => choose(sleep.cancel),
                child: const Text('Arrêter la minuterie'),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _EqualizerSheet extends StatelessWidget {
  const _EqualizerSheet();

  String _hertz(double hz) =>
      hz < 1000
          ? '${hz.round()} Hz'
          : '${(hz / 1000).toStringAsFixed(hz % 1000 < 50 ? 0 : 1).replaceAll('.', ',')} kHz';

  @override
  Widget build(BuildContext context) {
    final effects = Services.of(context).effects;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: effects,
      builder: (context, _) {
        final info = effects.info;
        final gains = effects.gains;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Égaliseur', style: _title),
              value: effects.equalizerOn,
              onChanged: (on) => effects.setEqualizer(on: on),
            ),
            if (info == null)
              Text(
                effects.unsupported
                    ? "Ce téléphone ne propose pas d'égaliseur aux apps."
                    : 'Lance un morceau pour régler le son.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            else ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final preset in EqualizerPreset.values)
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: effects.equalizerOn && effects.preset == preset,
                      showCheckmark: false,
                      selectedColor: scheme.secondary,
                      labelStyle: TextStyle(
                        color:
                            effects.equalizerOn && effects.preset == preset
                                ? scheme.onSecondary
                                : scheme.onSurface,
                      ),
                      onSelected: (_) => effects.choose(preset),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final (i, hz) in info.bands.indexed)
                Row(
                  children: [
                    SizedBox(width: 72, child: Text(_hertz(hz))),
                    Expanded(
                      child: Slider(
                        min: info.min,
                        max: info.max,
                        value: gains[i],
                        label: _hertz(hz),
                        semanticFormatterCallback:
                            (v) => '${_hertz(hz)}, ${v.round()} décibels',
                        onChanged:
                            effects.equalizerOn
                                ? (v) => effects.setBand(i, v.roundToDouble())
                                : null,
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${gains[i] > 0 ? '+' : ''}${gains[i].round()} dB',
                        textAlign: TextAlign.end,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        );
      },
    );
  }
}
