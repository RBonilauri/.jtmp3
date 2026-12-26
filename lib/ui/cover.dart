import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import 'services.dart';

/// Pochette carrée d'un morceau, ou une note si le MP3 n'en a pas.
class Cover extends StatefulWidget {
  const Cover({
    super.key,
    required this.song,
    this.others = const [],
    this.size,
    this.large = false,
    this.radius = 8,
    this.lazy = false,
  });

  final Song? song;

  /// Essayés dans l'ordre si [song] n'a pas de pochette.
  final List<Song> others;
  List<Song> get _songs => [if (song case final song?) song, ...others];

  /// Côté ; `null` pour remplir la place donnée par le parent.
  final double? size;
  final bool large;
  final double radius;

  /// Attend un instant avant de lire les MP3 : les lignes qui ne font que
  /// passer pendant un défilement rapide ne demandent rien.
  final bool lazy;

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
    if (!listEquals(_versions(old), _versions(widget))) {
      _load();
    }
  }

  static List<(String, int)> _versions(Cover cover) => [
    for (final s in cover._songs) (s.id, s.modified),
  ];

  void _load() => _path = _first(widget._songs);

  Future<String?> _first(List<Song> songs) async {
    for (final song in songs) {
      if (widget.lazy && !_covers.isReady(song)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!mounted) return null;
      }
      final path = await _covers.path(song, large: widget.large);
      if (path != null) return path;
    }
    return null;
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
            // Une image choisie est grande : ne pas la garder entière en
            // mémoire pour une miniature.
            cacheWidth: switch (widget.size) {
              null => null,
              final size =>
                (size * MediaQuery.devicePixelRatioOf(context)).round(),
            },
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
