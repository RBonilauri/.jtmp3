import 'package:flutter/services.dart';

import '../core/play_order.dart';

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

class AndroidNatif implements Natif {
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
}
