import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'services.dart';

/// Pochette carrée d'un morceau, ou une note si le MP3 n'en a pas.
class Cover extends StatefulWidget {
  const Cover({
    super.key,
    required this.song,
    this.size,
    this.large = false,
    this.radius = 8,
  });

  final Song? song;

  /// Côté ; `null` pour remplir la place donnée par le parent.
  final double? size;
  final bool large;
  final double radius;

  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  Future<String?>? _path;

  @override
  void initState() {
    super.initState();
    _load();
    _covers.addListener(_reload);
  }

  late final _covers = Services.of(context).covers;

  void _reload() => setState(_load);

  @override
  void dispose() {
    _covers.removeListener(_reload);
    super.dispose();
  }

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.song?.id != widget.song?.id ||
        old.song?.modified != widget.song?.modified) {
      _load();
    }
  }

  void _load() {
    final song = widget.song;
    _path = song == null ? null : _covers.path(song, large: widget.large);
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: FutureBuilder(
        future: _path,
        builder: (context, snapshot) {
          final path = snapshot.data;
          if (path == null) return const _NoCover();
          return Image.file(
            File(path),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            // Garde la note visible le temps de décoder l'image.
            frameBuilder:
                (_, image, frame, ready) =>
                    frame != null || ready ? image : const _NoCover(),
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const _NoCover(),
          );
        },
      ),
    ),
  );
}

class _NoCover extends StatelessWidget {
  const _NoCover();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.outlineVariant,
      child: LayoutBuilder(
        builder:
            (context, box) => Icon(
              Icons.music_note,
              size: box.biggest.shortestSide * 0.45,
              color: scheme.onSurfaceVariant,
            ),
      ),
    );
  }
}
