import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import '../core/song_group.dart';
import 'cover.dart';

String songCount(int n) => n > 1 ? '$n titres' : '$n titre';

String artistCount(SongGroup g) => [
  if (g.songs.isNotEmpty) songCount(g.songs.length),
  if (g.guestSongs.isNotEmpty)
    '${g.guestSongs.length} featuring${g.guestSongs.length > 1 ? 's' : ''}',
].join(' · ');

String styleCount(SongGroup g, List<SongGroup> all) {
  final n = all.where((s) => s.parent == g.id && s.id != g.id).length;
  return [
    songCount(g.songs.length),
    if (n > 0 && !g.unknown) '$n sous-style${n > 1 ? 's' : ''}',
  ].join(' · ');
}

/// Ligne avec pochette : artiste, album ou playlist.
class GroupTile extends StatelessWidget {
  const GroupTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.cover,
    this.leading,
    this.round = false,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Morceau dont on montre la pochette.
  final Song? cover;

  /// Remplace la pochette.
  final Widget? leading;
  final bool round;

  static double extentOf(BuildContext context) =>
      28 + MediaQuery.textScalerOf(context).scale(44);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 20, right: 36),
        child: Row(
          children: [
            leading ?? Cover(song: cover, size: 52, radius: round ? 26 : 8),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    subtitle,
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
          ],
        ),
      ),
    );
  }
}
