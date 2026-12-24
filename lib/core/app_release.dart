import 'dart:convert';

/// Numéro de build fixé par la CI ; 0 pour une compilation locale.
const currentBuild = int.fromEnvironment('BUILD_NUMBER');

/// Version affichée, fixée par la CI d'après le fichier `VERSION`.
const currentVersion = String.fromEnvironment('VERSION_NAME');

/// Une version publiée sur GitHub avec son APK.
class AppRelease {
  const AppRelease({
    required this.build,
    required this.version,
    required this.apkUrl,
    this.size = 0,
  });

  final int build;
  final String version;
  final Uri apkUrl;

  /// Taille de l'APK en octets, 0 si inconnue.
  final int size;
}

final _title = RegExp(r'(\d+\.\d+\.\d+) \(build (\d+)\)');

/// Lit la réponse `releases/latest` de GitHub. Le titre porte la version et le
/// build : « .jtmp3 1.1.0 (build 2) ». Lève [FormatException] sinon.
AppRelease parseLatestRelease(String source) {
  final root = jsonDecode(source);
  if (root case {'name': String name, 'assets': List<Object?> assets}) {
    final match = _title.firstMatch(name);
    for (final asset in assets) {
      if (asset case {
        'name': String file,
        'browser_download_url': String url,
      } when match != null && file.endsWith('.apk')) {
        return AppRelease(
          build: int.parse(match[2]!),
          version: match[1]!,
          apkUrl: Uri.parse(url),
          size: switch (asset['size']) {
            final int size => size,
            _ => 0,
          },
        );
      }
    }
  }
  throw const FormatException('Release sans version ou sans APK');
}
