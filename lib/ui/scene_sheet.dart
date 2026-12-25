import 'package:material_ui/material_ui.dart';

import '../core/visual_scene.dart';
import 'services.dart';

/// Depuis la lecture : en choisir un l'affiche à la place de la pochette.
Future<void> showVisualizer(BuildContext context) =>
    showScenes(context, display: true);

/// Choix du visualizer et changement auto.
Future<void> showScenes(BuildContext context, {bool display = false}) {
  final setting = Services.of(context).visualizer;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    // Le visualizer reste visible au-dessus de la liste.
    barrierColor: Colors.transparent,
    builder:
        (context) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.45,
          ),
          child: ValueListenableBuilder(
            valueListenable: setting.scene,
            builder:
                (context, chosen, _) => ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    const AutoSceneSwitch(padding: 20),
                    for (final scene in VisualScene.values)
                      ListTile(
                        selected: scene == chosen,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        title: Text(scene.label),
                        subtitle: Text(scene.text),
                        trailing:
                            scene == chosen ? const Icon(Icons.check) : null,
                        onTap: () {
                          setting.choose(scene);
                          if (display && !setting.value) setting.toggle();
                        },
                      ),
                  ],
                ),
          ),
        ),
  );
}

class AutoSceneSwitch extends StatelessWidget {
  const AutoSceneSwitch({super.key, this.padding = 0});

  final double padding;

  @override
  Widget build(BuildContext context) {
    final setting = Services.of(context).visualizer;
    return ValueListenableBuilder(
      valueListenable: setting.auto,
      builder:
          (context, auto, _) => SwitchListTile(
            contentPadding: EdgeInsets.symmetric(horizontal: padding),
            title: const Text('Changer à chaque morceau'),
            subtitle: const Text('Quand le visualizer est affiché'),
            value: auto,
            onChanged: (on) => setting.setAuto(on: on),
          ),
    );
  }
}
