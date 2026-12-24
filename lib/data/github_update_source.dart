import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../core/app_release.dart';
import 'update_controller.dart';

/// Releases publiées par la CI, installées par l'installeur d'Android.
class GitHubUpdateSource implements UpdateSource {
  static final _latest = Uri.parse(
    'https://api.github.com/repos/RBonilauri/.jtmp3/releases/latest',
  );
  static const _channel = MethodChannel('fr.pickles.jtmp3/library');

  @override
  Future<String> latestReleaseJson() async {
    final response = await http
        .get(_latest, headers: {'Accept': 'application/vnd.github+json'})
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    return response.body;
  }

  @override
  Future<bool> downloadAndInstall(
    AppRelease release,
    ValueChanged<double> onProgress,
  ) async {
    final path = await _channel.invokeMethod<String>('apkPath');
    final apk = File(path!);
    final version = File('$path.version');
    // Déjà téléchargé : l'autorisation d'installer manquait la première fois.
    final ready =
        release.size > 0 &&
        apk.existsSync() &&
        apk.lengthSync() == release.size &&
        version.existsSync() &&
        version.readAsStringSync() == '${release.build}';
    if (!ready) {
      if (version.existsSync()) version.deleteSync();
      await _download(release.apkUrl, apk, onProgress);
      version.writeAsStringSync('${release.build}');
    }
    onProgress(1);
    return await _channel.invokeMethod<bool>('installApk') ?? false;
  }

  Future<void> _download(
    Uri url,
    File file,
    ValueChanged<double> onProgress,
  ) async {
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', url));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        // Sans données pendant 30 s, on abandonne au lieu d'attendre toujours.
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) {
        throw const HttpException('téléchargement incomplet');
      }
    } finally {
      client.close();
    }
  }

  @override
  Future<void> leaveForInstaller() => _channel.invokeMethod<void>('closeTask');

  @override
  Future<void> openInBrowser(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('navigateur indisponible');
    }
  }
}
