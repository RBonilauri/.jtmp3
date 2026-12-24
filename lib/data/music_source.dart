import 'package:flutter/services.dart';

import '../core/song.dart';

/// Accès aux MP3 du téléphone.
abstract interface class MusicSource {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<void> openSettings();
  Future<List<Song>> songs();
}

/// Passe par `MainActivity.java`, qui interroge la médiathèque Android.
class AndroidMusicSource implements MusicSource {
  static const _channel = MethodChannel('fr.pickles.jtmp3/library');

  @override
  Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  @override
  Future<List<Song>> songs() async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'songs',
    );
    return [for (final row in rows ?? const []) Song.fromMap(row)];
  }
}
