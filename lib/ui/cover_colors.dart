import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Couleurs de l'app, pour les morceaux sans pochette ou en noir et blanc.
const defaultColors = [Color(0xFFFFB85C), Color(0xFFE8545C), Color(0xFF4FA3C4)];

/// Trois couleurs vives de l'image, éclaircies pour ressortir sur du noir.
Future<List<Color>> coverColors(String? path) async {
  if (path == null) return defaultColors;
  try {
    final codec = await ui.instantiateImageCodec(
      await File(path).readAsBytes(),
      targetWidth: 24,
      targetHeight: 24,
    );
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData();
    image.dispose();
    codec.dispose();
    return pickColors(data!.buffer.asUint8List());
  } catch (_) {
    return defaultColors;
  }
}

/// Teintes les plus présentes parmi les pixels RGBA, bien distinctes.
List<Color> pickColors(List<int> rgba) {
  const parts = 24;
  final weights = List.filled(parts, 0.0);
  final saturations = List.filled(parts, 0.0);
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final c = HSVColor.fromColor(
      Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]),
    );
    final weight = c.saturation * c.value;
    // Un gris n'a pas vraiment de teinte.
    if (c.saturation < 0.18 || c.value < 0.15) continue;
    final part = c.hue ~/ (360 / parts) % parts;
    weights[part] += weight;
    saturations[part] = max(saturations[part], c.saturation);
  }
  final colors = <Color>[];
  for (var n = 0; n < 3; n++) {
    var best = 0;
    for (var i = 1; i < parts; i++) {
      if (weights[i] > weights[best]) best = i;
    }
    if (weights[best] < 1) break;
    colors.add(
      HSVColor.fromAHSV(
        1,
        (best + 0.5) * 360 / parts,
        saturations[best].clamp(0.45, 0.8),
        0.95,
      ).toColor(),
    );
    for (var d = -2; d <= 2; d++) {
      weights[(best + d) % parts] = 0;
    }
  }
  if (colors.isEmpty) return defaultColors;
  // Pochette d'une seule teinte : la décliner.
  final base = HSVColor.fromColor(colors.first);
  while (colors.length < 3) {
    colors.add(
      base
          .withHue((base.hue + 28 * colors.length) % 360)
          .withSaturation(base.saturation * 0.7)
          .toColor(),
    );
  }
  return colors;
}
