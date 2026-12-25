import 'package:material_ui/material_ui.dart';

import '../core/visual_scene.dart';
import 'services.dart';

/// Choix du visualizer.
Future<void> showScenes(BuildContext context) {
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
                        onTap: () => setting.choose(scene),
                      ),
                  ],
                ),
          ),
        ),
  );
}
