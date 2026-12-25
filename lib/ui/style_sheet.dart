import 'package:material_ui/material_ui.dart';

import '../core/edit_form.dart';
import '../core/genres.dart';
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
  final own = suggestions(
    library.expand((s) => stylesIn(s.genre)),
    '',
    max: 100,
  );
  final known = {for (final g in own) fold(g)};
  return [...own, ..._basics.where((g) => !known.contains(fold(g)))];
}

/// Choix d'un ou plusieurs styles parmi les existants, ou d'un nouveau.
class StyleChoice extends StatelessWidget {
  const StyleChoice({
    super.key,
    required this.styles,
    required this.pick,
    required this.onChanged,
  });

  final List<String> styles;
  final StylePick pick;

  /// Appelé après chaque changement de [pick].
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final known = {for (final s in styles) fold(s)};
    final all = [
      ...pick.names.where((s) => !known.contains(fold(s))),
      ...styles,
    ];
    final total = pick.songs.length;
    bool partly(String s) => pick.countOf(s) > 0 && pick.countOf(s) < total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in all)
              FilterChip(
                label: Text(partly(s) ? '$s (${pick.countOf(s)})' : s),
                selected: pick.countOf(s) == total,
                checkmarkColor: scheme.onSecondary,
                selectedColor: scheme.secondary,
                labelStyle: TextStyle(
                  color:
                      pick.countOf(s) == total
                          ? scheme.onSecondary
                          : scheme.onSurface,
                ),
                side: BorderSide(
                  color: partly(s) ? scheme.secondary : scheme.outlineVariant,
                  width: partly(s) ? 2 : 1,
                ),
                onSelected: (_) {
                  pick.toggle(s);
                  onChanged();
                },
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
                if (name == null) return;
                pick.add(name);
                onChanged();
              },
            ),
          ],
        ),
        if (all.any(partly))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Entre parenthèses : seulement sur certains morceaux.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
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

/// Change les styles des [songs]. Vrai si des fichiers ont été modifiés.
Future<bool> chooseStyle(BuildContext context, List<Song> songs) async {
  final services = Services.of(context);
  final pick = StylePick(songs);
  final save = await showModalBottomSheet<bool>(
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
                            ? 'Styles de ${songs.length} morceaux'
                            : 'Styles de « ${songs.first.title} »',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      StyleChoice(
                        styles: stylesToOffer(services.library.sorted),
                        pick: pick,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed:
                            pick.changed
                                ? () => Navigator.of(sheet).pop(true)
                                : null,
                        child: const Text('Enregistrer'),
                      ),
                    ],
                  ),
                ),
              ),
        ),
  );
  if (save != true || !context.mounted) return false;
  return runEdit(
    context,
    () => services.editor.apply(
      [...songs.where((s) => pick.editFor(s) != null)],
      (s) => TagEdit(genre: pick.editFor(s)),
      label: pick.label,
    ),
  );
}
