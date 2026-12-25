import 'package:material_ui/material_ui.dart';

import '../data/stats.dart';
import 'message.dart';
import 'player_bar.dart';
import 'services.dart';

/// Couleurs des stats, les mêmes de jour et de nuit : le texte posé dessus
/// est choisi pour chacune.
const petrol = Color(0xFF17444B);
const petrolText = Color(0xFFD3E2E3);
const petrolBar = Color(0xFF6FA0A5);
const brick = Color(0xFFA83A1E);
const sand = Color(0xFFE9C46A);
const apricot = Color(0xFFFFB87A);
const coral = Color(0xFFD9694A);
const mist = Color(0xFF7FB3B8);
const ink = Color(0xFF12292D);

class StatsHeading extends StatelessWidget {
  const StatsHeading(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (trailing case final trailing?) trailing,
      ],
    ),
  );
}

/// Écran de stats : lit le journal, puis suit les écoutes en direct.
class StatsPage extends StatefulWidget {
  const StatsPage({
    super.key,
    required this.title,
    required this.children,
    this.bar,
  });

  final String title;

  /// Sous le titre, ne défile pas.
  final PreferredSizeWidget? bar;
  final List<Widget> Function(BuildContext context, Stats stats) children;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late final _stats = Services.of(context).stats;

  @override
  void initState() {
    super.initState();
    _stats.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      scrolledUnderElevation: 0,
      leading: IconButton(
        tooltip: 'Retour',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(
        widget.title,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      bottom: widget.bar,
    ),
    bottomNavigationBar: const PlayerBar(),
    body: ListenableBuilder(
      listenable: _stats,
      builder: (context, _) {
        if (!_stats.ready) return const SizedBox.shrink();
        if (_stats.plays.isEmpty) {
          return Message(
            title: "Pas encore d'écoutes",
            body:
                'Un morceau compte après 30 secondes écoutées, ou la moitié '
                "s'il dure moins d'une minute.",
            action: 'Retour',
            onAction: () async => Navigator.of(context).pop(),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: widget.children(context, _stats),
        );
      },
    ),
  );
}
