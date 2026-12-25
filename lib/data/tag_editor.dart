import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/song.dart';
import '../core/tag_edit.dart';
import '../core/title_cleaner.dart';
import 'cover_store.dart';
import 'library_controller.dart';
import 'playback.dart';
import 'playlist_controller.dart';
import 'tag_files.dart';

/// Un fichier modifié, avec de quoi le remettre comme avant.
class EditedFile {
  const EditedFile(this.id, this.name, this.backup, {this.renamed});

  factory EditedFile.fromJson(Map<String, dynamic> j) => EditedFile(
    j['id'] as String,
    j['name'] as String,
    TagBackup.fromJson(j['backup'] as Map<String, dynamic>),
    renamed: j['renamed'] as String?,
  );

  final String id;

  /// Nom du fichier : Android peut donner le même numéro à un autre fichier.
  final String name;
  final TagBackup backup;

  /// Nouveau nom du fichier, s'il a été renommé.
  final String? renamed;

  bool matches(String? fileName) =>
      fileName != null &&
      (fileName == name ||
          (renamed != null && sameFileName(fileName, renamed!)));

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'backup': backup.toJson(),
    if (renamed != null) 'renamed': renamed,
  };
}

/// Une modification faite en une fois, sur un ou plusieurs fichiers.
class EditBatch {
  const EditBatch(this.date, this.label, this.files);

  factory EditBatch.fromJson(Map<String, dynamic> j) =>
      EditBatch(DateTime.parse(j['date'] as String), j['label'] as String, [
        for (final f in j['files'] as List<dynamic>)
          EditedFile.fromJson(f as Map<String, dynamic>),
      ]);

  final DateTime date;
  final String label;
  final List<EditedFile> files;

  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'label': label,
    'files': [for (final f in files) f.toJson()],
  };
}

class EditOutcome {
  const EditOutcome({
    this.ids = const [],
    this.failed = const [],
    this.refused = false,
  });

  /// Fichiers modifiés.
  final List<String> ids;
  int get done => ids.length;

  /// Titre et raison, pour chaque fichier laissé tel quel.
  final List<(String, String)> failed;

  /// L'utilisateur n'a pas donné le droit de modifier.
  final bool refused;
}

/// Écrit les modifications dans les MP3 et sait les annuler.
class TagEditor extends ChangeNotifier {
  TagEditor(
    this.files,
    this._library,
    this._playlists,
    this._playback,
    this._prefs, {
    CoverStore? covers,
  }) : _covers = covers {
    _history = _read();
  }

  static const _key = 'edits';
  static const _kept = 30;

  final TagFiles files;
  final LibraryController _library;
  final PlaylistController _playlists;
  final Playback _playback;
  final SharedPreferences _prefs;
  final CoverStore? _covers;
  late List<EditBatch> _history;
  bool _busy = false;

  /// Avancement : fichiers traités et total, `null` au repos.
  final progress = ValueNotifier<(int, int)?>(null);

  /// De la plus récente à la plus ancienne. Seule la première s'annule.
  List<EditBatch> get history => _history;

  Future<EditOutcome> apply(
    List<Song> songs,
    TagEdit Function(Song song) editOf, {
    required String label,
    String? Function(Song song)? renameTo,
  }) async {
    final done = <EditedFile>[];
    final date = DateTime.now();
    void save() {
      if (done.isEmpty) return;
      final others = _history.where((b) => b.date != date);
      _save([
        EditBatch(date, label, [...done]),
        ...others,
      ]);
    }

    final byId = {for (final s in songs) s.id: s};
    // Un gros nettoyage enregistrerait sinon l'historique cent fois.
    final every = max(10, songs.length ~/ 40);
    final outcome = await _run([for (final s in songs) (s.id, s.title)], (
      id,
    ) async {
      final song = byId[id]!;
      final before = await files.read(id);
      final edit = editOf(song);
      final change = applyEdit(before, edit);
      final name = renameTo?.call(song);
      // Noté avant d'écrire : annulable même si l'app est fermée au milieu.
      done.add(EditedFile(id, song.fileName, change.backup, renamed: name));
      if (done.length % every == 1) save();
      try {
        if (!edit.isEmpty) {
          await files.write(id, change.tag, before.tag.length);
        }
      } catch (_) {
        done.removeLast();
        rethrow;
      }
      if (name == null) return;
      try {
        final given = await files.rename(id, name);
        _covers?.moved(song.fileName, given);
        done.last = EditedFile(
          id,
          song.fileName,
          change.backup,
          renamed: given,
        );
      } catch (e) {
        // Les infos sont bonnes : seul le nom du fichier reste l'ancien.
        debugPrint('Renommer ${song.fileName} : $e');
        done.last = EditedFile(id, song.fileName, change.backup);
      }
    });
    // Rien n'a réussi : ne pas laisser une ligne vide dans l'historique.
    if (done.isEmpty) {
      _save([..._history.where((b) => b.date != date)]);
    } else {
      save();
    }
    return outcome;
  }

  Future<EditOutcome> undoLast() async {
    if (_history.isEmpty) return const EditOutcome();
    final batch = _history.first;
    final byId = {for (final f in batch.files) f.id: f};
    final current = {for (final s in _library.sorted) s.id: s};
    final restored = <String>{};
    final outcome = await _run(
      [
        for (final f in batch.files)
          if (f.matches(current[f.id]?.fileName)) (f.id, current[f.id]!.title),
      ],
      (id) async {
        final file = byId[id]!;
        final now = current[id]!.fileName;
        if (file.backup.ids.isNotEmpty) {
          final before = await files.read(id);
          await files.write(
            id,
            applyBackup(before, file.backup),
            before.tag.length,
          );
        }
        if (now != file.name) {
          _covers?.moved(now, await files.rename(id, file.name));
        }
        restored.add(id);
      },
    );
    if (outcome.refused) return outcome;
    // Les fichiers non remis restent annulables, sauf s'ils ont disparu.
    final left = [
      for (final f in batch.files)
        if (!restored.contains(f.id) && f.matches(current[f.id]?.fileName)) f,
    ];
    _save([
      if (left.isNotEmpty) EditBatch(batch.date, batch.label, left),
      ..._history.skip(1),
    ]);
    return outcome;
  }

  /// Termine les écritures coupées par une fermeture de l'app.
  Future<int> repair() async {
    if (_busy) return 0;
    try {
      final ids = await files.interrupted();
      if (ids.isEmpty) return 0;
      final outcome = await _run([
        for (final id in ids) (id, id),
      ], files.restore);
      return outcome.done;
    } catch (e) {
      debugPrint('Réparation : $e');
      return 0;
    }
  }

  Future<EditOutcome> _run(
    List<(String, String)> items,
    Future<void> Function(String id) change,
  ) async {
    if (_busy || items.isEmpty) return const EditOutcome();
    _busy = true;
    final done = <String>[];
    final failed = <(String, String)>[];
    try {
      final ids = [for (final (id, _) in items) id];
      if (!await files.requestWrite(ids)) {
        return const EditOutcome(refused: true);
      }
      progress.value = (0, items.length);
      for (final (id, title) in items) {
        // Le lecteur ne lâche le fichier que s'il est en cours ou juste après.
        await _playback.whileReleased({id}, () async {
          try {
            await change(id);
            done.add(id);
          } catch (e) {
            debugPrint('Écriture de $title : $e');
            failed.add((title, _reason(e)));
          }
        });
        progress.value = (done.length + failed.length, items.length);
      }
      if (done.isNotEmpty) {
        await files.rescan(done);
        await _playlists.follow(done.toSet(), _library.load);
        _playback.updateSongs({for (final s in _library.sorted) s.id: s});
      }
      return EditOutcome(ids: done, failed: failed);
    } on PlatformException catch (e) {
      return EditOutcome(
        ids: done,
        failed: [...failed, ('Autorisation', _reason(e))],
      );
    } finally {
      _busy = false;
      progress.value = null;
    }
  }

  String _reason(Object e) =>
      e is PlatformException ? e.message ?? 'fichier inaccessible' : '$e';

  List<EditBatch> _read() {
    final source = _prefs.getString(_key);
    if (source == null) return const [];
    try {
      return [
        for (final b in jsonDecode(source) as List<dynamic>)
          EditBatch.fromJson(b as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('Historique illisible : $e');
      return const [];
    }
  }

  void _save(List<EditBatch> history) {
    _history = history.take(_kept).toList();
    _prefs
        .setString(_key, jsonEncode([for (final b in _history) b.toJson()]))
        .ignore();
    notifyListeners();
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }
}
