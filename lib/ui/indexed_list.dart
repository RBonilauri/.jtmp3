import 'package:material_ui/material_ui.dart';

import '../core/library_index.dart';
import 'alphabet_bar.dart';

/// Longue liste à lignes de même hauteur, avec la barre A-Z à droite si
/// [letterOf] est donné, sinon une barre de défilement.
class IndexedList<T> extends StatefulWidget {
  const IndexedList({
    super.key,
    required this.items,
    required this.extent,
    required this.itemBuilder,
    required this.onRefresh,
    required this.resetKey,
    this.letterOf,
    this.onMove,
    this.keyOf,
  });

  final List<T> items;
  final double extent;

  /// `handle` est la poignée pour déplacer la ligne, si [onMove] est donné.
  final Widget Function(BuildContext context, T item, Widget? handle)
  itemBuilder;
  final Future<void> Function() onRefresh;

  /// Remonte en haut quand cette valeur change (tri, recherche).
  final Object resetKey;
  final String Function(T item)? letterOf;

  /// Déplace une ligne de `from` à `to`, une fois retirée. Demande [keyOf].
  final void Function(int from, int to)? onMove;
  final String Function(T item)? keyOf;

  @override
  State<IndexedList<T>> createState() => _IndexedListState<T>();
}

class _IndexedListState<T> extends State<IndexedList<T>>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();
  late Map<String, int> _starts = _index();

  @override
  bool get wantKeepAlive => true;

  Map<String, int> _index() => switch (widget.letterOf) {
    null => const {},
    final letter => letterStarts(widget.items.map(letter)),
  };

  @override
  void didUpdateWidget(IndexedList<T> old) {
    super.didUpdateWidget(old);
    if (!identical(old.items, widget.items) ||
        (old.letterOf == null) != (widget.letterOf == null)) {
      _starts = _index();
    }
    if (old.resetKey != widget.resetKey && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(String letter) {
    final index = indexForLetter(_starts, letter);
    if (index == null || !_scroll.hasClients) return;
    _scroll.jumpTo(
      (index * widget.extent).clamp(0, _scroll.position.maxScrollExtent),
    );
  }

  Widget _movable(void Function(int, int) move) => CustomScrollView(
    controller: _scroll,
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverReorderableList(
        itemCount: widget.items.length,
        itemExtent: widget.extent,
        onReorderItem: move,
        itemBuilder:
            (context, i) => Material(
              key: ValueKey(widget.keyOf!(widget.items[i])),
              color: Theme.of(context).colorScheme.surface,
              child: widget.itemBuilder(
                context,
                widget.items[i],
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.drag_handle, semanticLabel: 'Déplacer'),
                  ),
                ),
              ),
            ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final move = widget.onMove;
    final list = RefreshIndicator(
      onRefresh: widget.onRefresh,
      child:
          move != null
              ? _movable(move)
              : ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemExtent: widget.extent,
                itemCount: widget.items.length,
                itemBuilder:
                    (context, i) =>
                        widget.itemBuilder(context, widget.items[i], null),
              ),
    );
    if (widget.letterOf == null) {
      return Scrollbar(
        controller: _scroll,
        interactive: true,
        thickness: 8,
        radius: const Radius.circular(4),
        child: list,
      );
    }
    return AlphabetBar(starts: _starts, onLetter: _goTo, child: list);
  }
}
