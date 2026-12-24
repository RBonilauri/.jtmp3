import 'package:flutter/foundation.dart';

import '../core/app_release.dart';

/// Versions publiées et installeur d'Android.
abstract interface class UpdateSource {
  Future<String> latestReleaseJson();

  /// Télécharge l'APK puis ouvre l'installeur ; avancement de 0 à 1.
  /// Faux si Android demande d'abord d'autoriser l'installation.
  Future<bool> downloadAndInstall(
    AppRelease release,
    ValueChanged<double> onProgress,
  );

  /// Retire l'app des applis récentes, une fois l'installeur ouvert.
  Future<void> leaveForInstaller();
  Future<void> openInBrowser(Uri url);
}

class UpdateController extends ChangeNotifier {
  UpdateController(
    this._source, {
    this.build = currentBuild,
    String version = currentVersion,
  }) : version = version.isEmpty ? 'de développement' : version;

  static const _checkEvery = Duration(hours: 6);

  final UpdateSource _source;
  final int build;
  final String version;

  AppRelease? available;
  bool checking = false;
  bool downloading = false;

  /// Le téléchargement a échoué : proposer le navigateur.
  bool failed = false;
  double progress = 0;
  String? message;
  bool _dismissed = false;
  DateTime? _lastCheck;

  bool get showBanner => available != null && !_dismissed;

  /// Vérification discrète à l'ouverture et au retour dans l'app.
  Future<void> checkIfDue() async {
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last) < _checkEvery) return;
    await check();
  }

  Future<void> check() async {
    if (checking || downloading) return;
    checking = true;
    failed = false;
    message = null;
    notifyListeners();
    try {
      final release = parseLatestRelease(await _source.latestReleaseJson());
      _lastCheck = DateTime.now();
      if (release.build > build) {
        if (release.build != available?.build) _dismissed = false;
        available = release;
        message = 'Version ${release.version} disponible.';
      } else {
        available = null;
        message = "L'app est à jour.";
      }
    } catch (e) {
      debugPrint('Vérification des mises à jour : $e');
      message = 'Vérification impossible. Réessaie avec une connexion.';
    }
    checking = false;
    notifyListeners();
  }

  Future<void> install() async {
    final release = available;
    if (release == null || downloading) return;
    downloading = true;
    failed = false;
    progress = 0;
    message = null;
    _dismissed = false;
    notifyListeners();
    try {
      final opened = await _source.downloadAndInstall(release, (p) {
        // Un pas de 1 % suffit à l'affichage.
        if (p < 1 && p - progress < 0.01) return;
        progress = p;
        notifyListeners();
      });
      if (opened) {
        message = "Confirme l'installation dans la fenêtre d'Android.";
        await _source.leaveForInstaller();
      } else {
        failed = true;
        message =
            "Active l'autorisation d'installer dans les réglages ouverts, "
            'puis reviens et touche Réessayer.';
      }
    } catch (e) {
      debugPrint('Mise à jour : $e');
      failed = true;
      message = "La mise à jour n'a pas abouti : ${_reason(e)}";
    }
    downloading = false;
    notifyListeners();
  }

  /// Raison courte, pour pouvoir la signaler.
  String _reason(Object e) {
    final text = '$e'.replaceAll('\n', ' ');
    return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  }

  Future<void> openInBrowser() async {
    final release = available;
    if (release == null) return;
    try {
      await _source.openInBrowser(release.apkUrl);
    } catch (e) {
      debugPrint('Navigateur : $e');
      message = "Impossible d'ouvrir le navigateur.";
      notifyListeners();
    }
  }

  void dismiss() {
    _dismissed = true;
    notifyListeners();
  }
}
