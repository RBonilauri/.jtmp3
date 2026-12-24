import 'package:material_ui/material_ui.dart';

import '../data/playback.dart';
import 'song_tile.dart';

/// Curseur d'avancement avec le temps écoulé et la durée.
class ProgressSlider extends StatefulWidget {
  const ProgressSlider({
    super.key,
    required this.playback,
    this.timesBelow = false,
  });

  final Playback playback;
  final bool timesBelow;

  @override
  State<ProgressSlider> createState() => _ProgressSliderState();
}

class _ProgressSliderState extends State<ProgressSlider> {
  /// Position sous le doigt pendant qu'on déplace le curseur.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    final style = TextStyle(
      fontSize: widget.timesBelow ? 13 : 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ListenableBuilder(
      listenable: Listenable.merge([playback, playback.position]),
      builder: (context, _) {
        final total = playback.duration.inMilliseconds.toDouble();
        final max = total > 0 ? total : 1.0;
        final value = (_dragging ??
                playback.position.value.inMilliseconds.toDouble())
            .clamp(0.0, max);
        final elapsed = Text(
          formatDuration(Duration(milliseconds: value.round())),
          style: style,
        );
        final length = Text(formatDuration(playback.duration), style: style);
        final slider = Slider(
          max: max,
          value: value,
          padding:
              widget.timesBelow
                  ? const EdgeInsets.symmetric(vertical: 12)
                  : null,
          semanticFormatterCallback:
              (v) => formatDuration(Duration(milliseconds: v.round())),
          onChanged: total > 0 ? (v) => setState(() => _dragging = v) : null,
          onChangeEnd: (v) async {
            await playback.seek(Duration(milliseconds: v.round()));
            if (mounted) setState(() => _dragging = null);
          },
        );
        if (widget.timesBelow) {
          return Column(
            children: [
              slider,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [elapsed, length],
              ),
            ],
          );
        }
        return Row(
          children: [
            elapsed,
            Expanded(child: slider),
            Padding(padding: const EdgeInsets.only(right: 8), child: length),
          ],
        );
      },
    );
  }
}

class PlayPauseButton extends StatelessWidget {
  const PlayPauseButton({
    super.key,
    required this.playback,
    required this.size,
  });

  final Playback playback;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: playback.playing ? 'Pause' : 'Lecture',
    iconSize: size,
    onPressed: playback.toggle,
    icon: Icon(playback.playing ? Icons.pause : Icons.play_arrow),
  );
}
