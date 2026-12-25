import 'package:flutter/services.dart';

import '../core/tag_edit.dart';

/// Lecture et écriture des étiquettes dans les fichiers MP3.
abstract interface class TagFiles {
  /// Demande à Android le droit de modifier ces fichiers.
  Future<bool> requestWrite(List<String> ids);
  Future<TagBytes> read(String id);

  /// Met à la corbeille, ou en sort. Faux si l'utilisateur refuse.
  Future<bool> requestTrash(List<String> ids, {required bool trash});

  /// Efface définitivement. Faux si l'utilisateur refuse.
  Future<bool> requestDelete(List<String> ids);

  /// Remplace l'étiquette de [oldLength] octets par [tag].
  Future<void> write(String id, Uint8List tag, int oldLength);

  /// Change le nom du fichier et renvoie celui qu'Android a donné.
  Future<String> rename(String id, String name);

  /// Fait relire les fichiers par la médiathèque Android.
  Future<void> rescan(List<String> ids);

  /// Fichiers dont l'écriture a été coupée (app fermée, batterie vide).
  Future<List<String>> interrupted();
  Future<void> restore(String id);

  /// Autorisation de ne plus confirmer chaque modification.
  Future<bool> canSkipConfirmation();
  Future<void> askSkipConfirmation();

  /// Image choisie par l'utilisateur, copiée dans l'app ; `null` si annulé.
  Future<String?> pickCover();
}

class AndroidTagFiles implements TagFiles {
  static const _channel = MethodChannel('fr.pickles.jtmp3/tags');

  @override
  Future<bool> requestWrite(List<String> ids) async =>
      await _channel.invokeMethod<bool>('requestWrite', {'ids': ids}) ?? false;

  @override
  Future<bool> requestTrash(List<String> ids, {required bool trash}) async =>
      await _channel.invokeMethod<bool>(trash ? 'trash' : 'untrash', {
        'ids': ids,
      }) ??
      false;

  @override
  Future<bool> requestDelete(List<String> ids) async =>
      await _channel.invokeMethod<bool>('delete', {'ids': ids}) ?? false;

  @override
  Future<TagBytes> read(String id) async {
    final m = await _channel.invokeMapMethod<String, Object?>('read', {
      'id': id,
    });
    return TagBytes(
      tag: m!['tag']! as Uint8List,
      tail: m['tail'] as Uint8List?,
    );
  }

  @override
  Future<void> write(String id, Uint8List tag, int oldLength) =>
      _channel.invokeMethod<void>('write', {
        'id': id,
        'tag': tag,
        'oldLength': oldLength,
      });

  @override
  Future<String> rename(String id, String name) async =>
      (await _channel.invokeMethod<String>('rename', {
        'id': id,
        'name': name,
      }))!;

  @override
  Future<void> rescan(List<String> ids) =>
      _channel.invokeMethod<void>('rescan', {'ids': ids});

  @override
  Future<List<String>> interrupted() async =>
      await _channel.invokeListMethod<String>('interrupted') ?? const [];

  @override
  Future<void> restore(String id) =>
      _channel.invokeMethod<void>('restore', {'id': id});

  @override
  Future<bool> canSkipConfirmation() async =>
      await _channel.invokeMethod<bool>('canSkipConfirmation') ?? false;

  @override
  Future<void> askSkipConfirmation() =>
      _channel.invokeMethod<void>('askSkipConfirmation');

  @override
  Future<String?> pickCover() => _channel.invokeMethod<String>('pickCover');
}
