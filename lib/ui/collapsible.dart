import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Cache des options quand on descend dans une liste, et les remet dès qu'on
/// remonte un peu ou qu'on revient en haut.
class HideOnScroll extends ValueNotifier<bool> {
  HideOnScroll() : super(true);

  bool onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.forward) {
        value = true;
      } else if (n.direction == ScrollDirection.reverse &&
          n.metrics.maxScrollExtent > 300) {
        value = false;
      }
    } else if (n is ScrollUpdateNotification && n.metrics.pixels <= 0) {
      show();
    }
    return false;
  }

  void show() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // En pleine construction de l'écran : attendre la fin de l'image.
      SchedulerBinding.instance.addPostFrameCallback((_) => value = true);
    } else {
      value = true;
    }
  }
}

class Collapsible extends StatelessWidget {
  const Collapsible({super.key, required this.shown, required this.child});

  final ValueListenable<bool> shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: shown,
    child: child,
    builder:
        (context, shown, child) => ExcludeSemantics(
          excluding: !shown,
          child: ExcludeFocus(
            excluding: !shown,
            child: ClipRect(
              child: AnimatedAlign(
                alignment: AlignmentDirectional.bottomStart,
                heightFactor: shown ? 1 : 0,
                duration:
                    MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: child,
              ),
            ),
          ),
        ),
  );
}
