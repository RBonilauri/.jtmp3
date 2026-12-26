import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/library_index.dart';

/// Barre A-Z posée sur le bord droit de [child] : toucher ou glisser.
class AlphabetBar extends StatefulWidget {
  const AlphabetBar({
    super.key,
    required this.starts,
    required this.onLetter,
    required this.child,
  });

  final Map<String, int> starts;
  final ValueChanged<String> onLetter;
  final Widget child;

  /// Place prise à droite de la liste.
  static const width = 32.0;

  /// Vrai dans une liste bordée par la barre.
  static bool around(BuildContext context) =>
      context.findAncestorWidgetOfExactType<AlphabetBar>() != null;

  @override
  State<AlphabetBar> createState() => _AlphabetBarState();
}

class _AlphabetBarState extends State<AlphabetBar> {
  String? _active;

  // « … » n'apparaît que s'il y a des titres dans un autre alphabet.
  List<String> get _letters => [
    for (final l in alphabet)
      if (l != otherLetter || widget.starts.containsKey(l)) l,
  ];

  void _touch(double y, double height) {
    final letters = _letters;
    final i = (y / height * letters.length).floor().clamp(
      0,
      letters.length - 1,
    );
    if (letters[i] == _active) return;
    setState(() => _active = letters[i]);
    HapticFeedback.selectionClick();
    widget.onLetter(letters[i]);
  }

  void _release() => setState(() => _active = null);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final letters = _letters;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        Positioned(
          right: 0,
          top: 4,
          bottom: 4,
          width: AlphabetBar.width,
          child: LayoutBuilder(
            builder: (context, box) {
              final slot = box.maxHeight / letters.length;
              return RawGestureDetector(
                key: const Key('alphabet-bar'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                gestures: {
                  _EagerDrag: GestureRecognizerFactoryWithHandlers<_EagerDrag>(
                    _EagerDrag.new,
                    (drag) =>
                        drag
                          ..onDown =
                              ((d) => _touch(d.localPosition.dy, box.maxHeight))
                          ..onUpdate =
                              ((d) => _touch(d.localPosition.dy, box.maxHeight))
                          ..onEnd = ((_) => _release())
                          ..onCancel = _release,
                  ),
                },
                child: Column(
                  children: [
                    for (final l in letters)
                      SizedBox(
                        height: slot,
                        child: Center(
                          child: Text(
                            l,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: (slot * 0.72).clamp(5, 13),
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color:
                                  l == _active
                                      ? scheme.primary
                                      : widget.starts.containsKey(l)
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant.withValues(
                                        alpha: 0.45,
                                      ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        if (_active case final letter?)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Container(
                  key: const Key('alphabet-bubble'),
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    letter,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Prend le geste dès l'appui : sur la barre, un doigt un peu de travers ne
/// doit pas changer d'onglet.
class _EagerDrag extends VerticalDragGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
