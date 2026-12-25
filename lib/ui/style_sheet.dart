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
  'Funk', 'Reggae', 'Afro', 'Latino', 'Metal', 'J-pop', 'Bande originale',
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
    final tree = Services.of(context).library.styles;
    final names = <String, String>{
      for (final s in [...pick.names, ...styles, ..._basics]) fold(s): s,
    };
    // Les grands styles, y compris ceux dont seul un sous-style est connu.
    final roots = <String, String>{};
    final children = <String, Map<String, String>>{};
    for (final s in [...styles, ...pick.names]) {
      final root = tree.rootOf(s);
      roots[fold(root)] ??= names[fold(root)] ?? root;
      if (fold(root) != fold(s)) (children[fold(root)] ??= {})[fold(s)] = s;
    }
    for (final MapEntry(:key, :value) in subStyles.entries) {
      for (final s in value) {
        if (fold(tree.rootOf(s)) == fold(key)) {
          (children[fold(key)] ??= {})[fold(s)] ??= s;
        }
      }
    }
    final total = pick.songs.length;
    bool partly(String s) => pick.countOf(s) > 0 && pick.countOf(s) < total;
    Widget chip(String s) {
      final all = pick.countOf(s) == total;
      return FilterChip(
        label: Text(partly(s) ? '$s (${pick.countOf(s)})' : s),
        selected: all,
        checkmarkColor: scheme.onSecondary,
        selectedColor: scheme.secondary,
        labelStyle: TextStyle(
          color: all ? scheme.onSecondary : scheme.onSurface,
        ),
        side: BorderSide(
          color: partly(s) ? scheme.secondary : scheme.outlineVariant,
          width: partly(s) ? 2 : 1,
        ),
        onSelected: (_) {
          pick.toggle(s);
          onChanged();
        },
      );
    }

    final muted = TextStyle(fontSize: 13, color: scheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in roots.values) chip(s),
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
        // Les sous-styles seulement pour les grands styles en jeu.
        for (final MapEntry(:key, value: root) in roots.entries)
          if (children[key]?.values.toList() case final subs?
              when pick.countOf(root) > 0 ||
                  subs.any((s) => pick.countOf(s) > 0)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text('Préciser : $root', style: muted),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [for (final s in subs) chip(s)],
            ),
          ],
        if (pick.names.any(partly))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Entre parenthèses : seulement sur certains morceaux.',
              style: muted,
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
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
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
                      Flexible(
                        child: SingleChildScrollView(
                          child: StyleChoice(
                            styles: stylesToOffer(services.library.sorted),
                            pick: pick,
                            onChanged: () => setState(() {}),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Toujours visible, même avec beaucoup de styles.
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
