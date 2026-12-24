import 'package:material_ui/material_ui.dart';

import '../core/edit_form.dart';
import '../core/library_index.dart';
import '../core/song.dart';
import '../core/tag_edit.dart';
import 'edit_run.dart';
import 'services.dart';

/// Proposés tant que la bibliothèque n'a pas les siens.
const _basics = [
  'Rap', 'R&B', 'Pop', 'Rock', 'Électro', 'Chanson', 'Jazz', 'Classique', //
  'Reggae', 'Afro', 'Latino', 'Metal', 'J-pop', 'Bande originale',
];

/// Styles à proposer : ceux de la bibliothèque, puis les courants.
List<String> stylesToOffer(List<Song> library) {
  final own = suggestions(library.map((s) => s.genre), '', max: 100);
  final known = {for (final g in own) fold(g)};
  return [...own, ..._basics.where((g) => !known.contains(fold(g)))];
}

/// Choix d'un style parmi les existants, ou d'un nouveau.
class StyleChoice extends StatelessWidget {
  const StyleChoice({
    super.key,
    required this.styles,
    required this.value,
    required this.onChanged,
  });

  final List<String> styles;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = [
      if (value.isNotEmpty && !styles.contains(value)) value,
      ...styles,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final s in all)
          ChoiceChip(
            label: Text(s),
            selected: s == value,
            showCheckmark: false,
            selectedColor: scheme.secondary,
            labelStyle: TextStyle(
              color: s == value ? scheme.onSecondary : scheme.onSurface,
            ),
            side: BorderSide(color: scheme.outlineVariant),
            onSelected: (on) => onChanged(on ? s : ''),
          ),
        ActionChip(
          avatar: const Icon(Icons.add),
          label: const Text('Nouveau style'),
          side: BorderSide(color: scheme.outlineVariant),
          onPressed: () async {
            final name = await showDialog<String>(
              context: context,
              builder: (_) => const _NewStyle(),
            );
            if (name != null) onChanged(name);
          },
        ),
      ],
    );
  }
}

class _NewStyle extends StatefulWidget {
  const _NewStyle();
  @override
  State<_NewStyle> createState() => _NewStyleState();
}

class _NewStyleState extends State<_NewStyle> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nouveau style'),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Nom'),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Choisir')),
    ],
  );
}

/// Donne un style aux [songs]. Vrai si des fichiers ont été modifiés.
Future<bool> chooseStyle(BuildContext context, List<Song> songs) async {
  final services = Services.of(context);
  final initial = common(songs, (s) => s.genre);
  var value = initial ?? '';
  final chosen = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder:
        (sheet) => StatefulBuilder(
          builder:
              (context, setState) => SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        songs.length > 1
                            ? 'Style de ${songs.length} morceaux'
                            : 'Style de « ${songs.first.title} »',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      StyleChoice(
                        styles: stylesToOffer(services.library.sorted),
                        value: value,
                        onChanged: (v) => setState(() => value = v),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed:
                            changed(initial, value) == null
                                ? null
                                : () => Navigator.of(sheet).pop(value),
                        child: const Text('Enregistrer'),
                      ),
                    ],
                  ),
                ),
              ),
        ),
  );
  if (chosen == null || !context.mounted) return false;
  return runEdit(
    context,
    () => services.editor.apply(
      songs,
      (_) => TagEdit(genre: chosen),
      label: chosen.isEmpty ? 'Style effacé' : 'Style : $chosen',
    ),
  );
}
