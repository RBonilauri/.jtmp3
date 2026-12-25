/// Visualizers proposés. Le nom de la valeur est celui du fichier dans
/// `shaders/`, et ce qui est retenu dans les réglages.
enum VisualScene {
  fleur('Fleur', "Un kaléidoscope dont les pétales s'ouvrent"),
  route(
    'Route néon',
    'Un soleil rayé, des montagnes et la route',
    trace: false,
  ),
  meduse(
    'Méduse',
    'Elle se contracte sur la grosse caisse',
    palette: 2,
    spread: 0.65,
  ),
  mosaique('Mosaïque', 'Carrés et losanges en miroir', spread: 0.6, fold: 4),
  galaxie(
    'Galaxie',
    'Deux bras autour d’un cœur qui bat',
    palette: 1,
    spread: 0.55,
  ),
  tunnel('Tunnel', 'Des hexagones qui foncent vers toi', spread: 0.5),
  vitrail('Vitrail', "Des morceaux de verre qui s'allument", spread: 0.12),
  aurore(
    'Aurore',
    'Des rideaux de lumière, tout en douceur',
    palette: 3,
    spread: 0.5,
  ),
  feux("Feux d'artifice", 'Une gerbe à chaque coup de batterie', spread: 0.25);

  const VisualScene(
    this.label,
    this.text, {
    this.palette = 0,
    this.spread = 0,
    this.fold = 0,
    this.trace = true,
  });

  final String label;
  final String text;

  /// Palette de `palette.frag`, et part de l'intensité dans la couleur.
  final int palette;
  final double spread;

  /// Nombre de parts en miroir, 0 sans miroir.
  final int fold;

  /// Chaque image reprend la précédente.
  final bool trace;

  VisualScene step(int by) => values[(index + by) % values.length];

  static VisualScene named(String? name) =>
      values.where((s) => s.name == name).firstOrNull ?? fleur;
}
