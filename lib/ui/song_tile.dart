import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'alphabet_bar.dart';
import 'cover.dart';
import 'services.dart';

String formatDuration(Duration d) {
  final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (d.inHours == 0) return '${d.inMinutes}:$seconds';
  final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
  return '${d.inHours}:$minutes:$seconds';
}

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.current,
    required this.onTap,
    this.onLongPress,
    this.trailing,
    this.checked,
    this.showAlbum = true,
  });

  final Song song;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Remplace la durée, dans les listes modifiables.
  final Widget? trailing;

  /// Case cochée ou non pendant une sélection, `null` sinon.
  final bool? checked;

  /// « artiste - album » plutôt que l'artiste seul.
  final bool showAlbum;

  static const _cover = 46.0;

  /// Hauteur fixe d'une ligne : la barre A-Z en déduit où défiler.
  static double extentOf(BuildContext context) =>
      20 + MediaQuery.textScalerOf(context).scale(44);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final details = [
      if (song.by.isNotEmpty) song.by,
      if (showAlbum && song.album.isNotEmpty) song.album,
    ].join(' - ');
    return Semantics(
      selected: checked ?? current,
      checked: checked,
      child: Ink(
        color: checked ?? false ? scheme.surfaceContainerHigh : null,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right:
                  trailing != null
                      ? 8
                      : AlphabetBar.around(context)
                      ? AlphabetBar.width + 4
                      : 16,
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: _cover,
                  child: switch (checked) {
                    // La case prend la place de la pochette : le texte ne
                    // bouge pas.
                    final checked? => Icon(
                      checked ? Icons.check_box : Icons.check_box_outline_blank,
                      color: checked ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    null => Stack(
                      fit: StackFit.expand,
                      children: [
                        Cover(
                          song: song,
                          others: Services.of(context).library.albumMates(song),
                          size: _cover,
                          lazy: true,
                        ),
                        if (current)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.graphic_eq,
                              size: 24,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.3,
                          fontWeight:
                              current ? FontWeight.w700 : FontWeight.w500,
                          color: current ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      if (details.isNotEmpty)
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.3,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (trailing case final trailing?)
                  trailing
                else if (song.duration > Duration.zero)
                  Text(
                    formatDuration(song.duration),
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
