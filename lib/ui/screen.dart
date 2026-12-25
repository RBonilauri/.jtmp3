import 'package:flutter/services.dart';

const _channel = MethodChannel('fr.pickles.jtmp3/library');

/// Garde l'écran allumé, ou le laisse s'éteindre normalement.
void keepScreenOn({required bool on}) =>
    _channel.invokeMethod<void>('keepAwake', on).ignore();
