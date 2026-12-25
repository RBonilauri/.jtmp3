import 'package:flutter/services.dart';

import '../core/play_order.dart';
import '../core/song.dart';

/// Partie Android disponible même sans écran ouvert (`packages/jtmp3_natif`).
abstract interface class Natif {
  /// Dossier privé de l'app.
  Future<String> filesDir();

  /// Morceau affiché par le widget ; [title] `null` si rien n'a été choisi.
  Future<void> show({
    String? title,
    String? artist,
    String? cover,
    required bool playing,
    required PlayMode mode,
  });

  /// Reçoit les boutons du widget. Renvoie celui touché avant l'ouverture.
  Future<String?> listen(void Function(String command) onCommand);

  /// Propose de poser le widget. Faux si l'écran d'accueil ne le permet pas.
  Future<bool> pin();
}

/// Effets sonores du téléphone et mesure du volume d'un morceau.
abstract interface class SoundTools {
  /// Bandes de l'égaliseur, `null` si le téléphone n'en a pas.
  Future<EqualizerInfo?> equalizer(int session);

  /// Applique les [gains] en décibels ([] : égaliseur coupé) et un renfort.
  Future<void> apply(int session, List<double> gains, double boost);

  /// Volume ressenti en LUFS, `null` s'il n'a pas pu être mesuré.
  Future<double?> loudness(Song song);
}

typedef EqualizerInfo = ({List<double> bands, double min, double max});

class AndroidNatif implements Natif, SoundTools {
  static const channel = MethodChannel('fr.pickles.jtmp3/natif');

  @override
  Future<String> filesDir() async =>
      (await channel.invokeMethod<String>('filesDir'))!;

  @override
  Future<void> show({
    String? title,
    String? artist,
    String? cover,
    required bool playing,
    required PlayMode mode,
  }) => channel.invokeMethod<void>('show', {
    'title': title,
    'artist': artist,
    'cover': cover,
    'playing': playing,
    'mode': mode.name,
  });

  @override
  Future<String?> listen(void Function(String command) onCommand) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'command') onCommand(call.arguments as String);
    });
    return channel.invokeMethod<String>('ready');
  }

  @override
  Future<bool> pin() async => await channel.invokeMethod<bool>('pin') ?? false;

  @override
  Future<EqualizerInfo?> equalizer(int session) async {
    final info = await channel.invokeMapMethod<String, Object?>('effectsInfo', {
      'session': session,
    });
    return info == null
        ? null
        : (
          bands: (info['bands']! as List<Object?>).cast<double>(),
          min: info['min']! as double,
          max: info['max']! as double,
        );
  }

  @override
  Future<void> apply(int session, List<double> gains, double boost) =>
      channel.invokeMethod<void>('effects', {
        'session': session,
        // Une liste de double typée arriverait en tableau côté Java.
        'gains': <Object>[...gains],
        'boost': boost,
      });

  @override
  Future<double?> loudness(Song song) => channel.invokeMethod<double>(
    'loudness',
    {'uri': song.uri, 'ms': song.duration.inMilliseconds},
  );
}
