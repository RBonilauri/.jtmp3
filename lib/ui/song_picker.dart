import 'package:material_ui/material_ui.dart';

import '../core/library_index.dart';
import '../core/song.dart';
import 'group_tile.dart';
import 'services.dart';

/// Choix de plusieurs morceaux à ajouter à une playlist.
class SongPicker extends StatefulWidget {
  const SongPicker({super.key, required this.already});

  /// Morceaux déjà dans la playlist : cochés et non modifiables.
  final Set<String> already;

  @override
  State<SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<SongPicker> {
  late final _all = sortSongs(
    Services.of(context).library.sorted,
    SortMode.title,
  );
  late List<Song> _visible = _all;
  final _chosen = <Song>[];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Annuler',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
        title: const Text('Ajouter des morceaux'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              onChanged: (q) => setState(() => _visible = searchSongs(_all, q)),
              decoration: InputDecoration(
                hintText: 'Titre, artiste ou album',
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _visible.length,
              itemBuilder: (context, i) {
                final song = _visible[i];
                final already = widget.already.contains(song.id);
                return CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  value: already || _chosen.contains(song),
                  onChanged:
                      already
                          ? null
                          : (on) => setState(
                            () =>
                                on! ? _chosen.add(song) : _chosen.remove(song),
                          ),
                  title: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle:
                      song.artist.isEmpty
                          ? null
                          : Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    _chosen.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_chosen),
                child: Text(
                  _chosen.isEmpty
                      ? 'Ajouter'
                      : 'Ajouter ${songCount(_chosen.length)}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
