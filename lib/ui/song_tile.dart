import 'package:material_ui/material_ui.dart';

import '../core/song.dart';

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
  });

  final Song song;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Remplace la durée, dans les listes modifiables.
  final Widget? trailing;

  /// Case cochée ou non pendant une sélection, `null` sinon.
  final bool? checked;

  /// Hauteur fixe d'une ligne : la barre A-Z en déduit où défiler.
  static double extentOf(BuildContext context) =>
      20 + MediaQuery.textScalerOf(context).scale(44);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
              left: 20,
              right: trailing == null ? 36 : 8,
            ),
            child: Row(
              children: [
                if (checked case final checked?) ...[
                  Icon(
                    checked ? Icons.check_box : Icons.check_box_outline_blank,
                    color: checked ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 14),
                ] else if (current) ...[
                  Icon(Icons.graphic_eq, size: 20, color: scheme.primary),
                  const SizedBox(width: 12),
                ],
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
                      if (song.artist.isNotEmpty)
                        Text(
                          song.artist,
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
