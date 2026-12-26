import 'package:material_ui/material_ui.dart';

import '../core/library_index.dart';

/// Barre au-dessus d'une liste : tout lire, trier, sélectionner.
class ListBar extends StatelessWidget {
  const ListBar({
    super.key,
    required this.sort,
    required this.sorts,
    required this.onSort,
    required this.onPlay,
    required this.onShuffle,
    this.onSelect,
  });

  final SortMode sort;
  final List<SortMode> sorts;
  final void Function(SortMode mode) onSort;

  /// `null` si la liste est vide.
  final VoidCallback? onPlay;

  /// Passe en aléatoire et lance un morceau au hasard.
  final VoidCallback? onShuffle;

  /// `null` si la liste ne se sélectionne pas.
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: TextButton.icon(
                    onPressed: onPlay,
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurface,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: Icon(
                      Icons.play_circle,
                      size: 28,
                      color: scheme.primary,
                    ),
                    label: const Text(
                      'Tout lire',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Lecture aléatoire',
                  onPressed: onShuffle,
                  color: scheme.primary,
                  icon: const Icon(Icons.shuffle),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Trier',
            onPressed: () async {
              final mode = await showSortSheet(context, sort, sorts);
              if (mode != null) onSort(mode);
            },
            icon: const Icon(Icons.swap_vert),
          ),
          if (onSelect != null)
            IconButton(
              tooltip: 'Sélectionner',
              onPressed: onSelect,
              icon: const Icon(Icons.checklist),
            ),
        ],
      ),
    );
  }
}

/// Tri confirmé, ou `null` si annulé.
Future<SortMode?> showSortSheet(
  BuildContext context,
  SortMode current,
  List<SortMode> sorts,
) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<SortMode>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _SortSheet(current: current, sorts: sorts),
  );
}

class _SortSheet extends StatefulWidget {
  const _SortSheet({required this.current, required this.sorts});

  final SortMode current;
  final List<SortMode> sorts;

  @override
  State<_SortSheet> createState() => _SortSheetState();
}

class _SortSheetState extends State<_SortSheet> {
  late SortMode _chosen = widget.current;

  String _label(SortMode mode) => switch (mode) {
    SortMode.recent => "Date d'ajout",
    SortMode.title =>
      widget.sorts.contains(SortMode.manual) ? 'Titre du morceau' : 'Nom',
    SortMode.artist => 'Artiste',
    SortMode.count => 'Nombre de morceaux',
    SortMode.manual => 'Trier manuellement',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Trier par',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final (i, mode) in widget.sorts.indexed) ...[
              if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
              Semantics(
                inMutuallyExclusiveGroup: true,
                checked: mode == _chosen,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_label(mode)),
                  subtitle:
                      mode == SortMode.manual
                          ? const Text('Avec la poignée à droite des morceaux')
                          : null,
                  trailing: Icon(
                    mode == _chosen
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color:
                        mode == _chosen
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                  ),
                  onTap: () => setState(() => _chosen = mode),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_chosen),
                    child: const Text('Confirmer'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
