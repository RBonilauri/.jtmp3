import 'dart:convert';
import 'dart:typed_data';

/// Étiquette illisible : le fichier ne doit pas être modifié.
class Id3Exception implements Exception {
  const Id3Exception(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Une information de l'étiquette, telle qu'elle est dans le fichier.
class Id3Frame {
  const Id3Frame(this.id, this.raw);
  final String id;

  /// En-tête compris.
  final Uint8List raw;
}

/// Étiquette ID3v2 (2.2, 2.3 ou 2.4) en tête d'un MP3. Ce qui n'est pas
/// modifié (pochette, paroles…) est recopié octet pour octet.
class Id3Tag {
  Id3Tag(this.major, this.frames, {this.unsynchronised = false});

  final int major;
  final List<Id3Frame> frames;

  /// 2.4 seulement : les données gardées sont en « unsynchronisation ».
  final bool unsynchronised;

  int get _header => major == 2 ? 6 : 10;

  /// Lit [region], l'étiquette complète avec son en-tête de 10 octets.
  factory Id3Tag.parse(Uint8List region) {
    if (region.length < 10 || latin1.decode(region.sublist(0, 3)) != 'ID3') {
      throw const Id3Exception('étiquette absente');
    }
    final major = region[3], flags = region[5];
    if (major < 2 || major > 4) {
      throw const Id3Exception('version d’étiquette inconnue');
    }
    if (major == 2 && flags & 0x40 != 0) {
      throw const Id3Exception('étiquette compressée');
    }
    var end = 10 + _syncsafe(region, 6);
    if (end > region.length) throw const Id3Exception('étiquette incomplète');
    var data = Uint8List.sublistView(region, 10, end);
    if (flags & 0x80 != 0 && major < 4) data = _resync(data);
    end = data.length;

    var at = 0;
    if (major > 2 && flags & 0x40 != 0) {
      if (end < 4) throw const Id3Exception('étiquette incomplète');
      at = major == 3 ? 4 + _plain(data, 0, 4) : _syncsafe(data, 0);
    }
    final header = major == 2 ? 6 : 10;
    final frames = <Id3Frame>[];
    while (at + header <= end && data[at] != 0) {
      final id = _idAt(data, at, major);
      if (id == null) throw const Id3Exception('étiquette abîmée');
      final size = _frameSize(data, at, end, major);
      final next = at + header + size;
      if (next > end) throw const Id3Exception('étiquette abîmée');
      final raw = Uint8List.fromList(Uint8List.sublistView(data, at, next));
      if (major == 4) _putSyncsafe(raw, 4, size);
      frames.add(Id3Frame(id, raw));
      at = next;
    }
    return Id3Tag(
      major,
      frames,
      unsynchronised: major == 4 && flags & 0x80 != 0,
    );
  }

  /// Ancienne étiquette ID3v1 : les 128 derniers octets du fichier. Une
  /// étiquette v2 la masque, il faut donc en reprendre le contenu.
  factory Id3Tag.fromV1(Uint8List? tail) {
    final tag = Id3Tag(3, []);
    if (tail == null ||
        tail.length != 128 ||
        latin1.decode(tail.sublist(0, 3)) != 'TAG') {
      return tag;
    }
    String field(int from, int length) {
      final text = latin1.decode(tail.sublist(from, from + length));
      final zero = text.indexOf('\u0000');
      return (zero < 0 ? text : text.substring(0, zero)).trim();
    }

    tag
      ..setText('TIT2', field(3, 30))
      ..setText('TPE1', field(33, 30))
      ..setText('TALB', field(63, 30))
      ..setText('TYER', field(93, 4));
    if (tail[125] == 0 && tail[126] != 0) tag.setText('TRCK', '${tail[126]}');
    if (tail[127] < 192) tag.setText('TCON', '(${tail[127]})');
    return tag;
  }

  /// Texte de l'information [id], `null` si absente ou illisible.
  String? text(String id) {
    final frame = frames.where((f) => f.id == id).firstOrNull;
    if (frame == null || frame.raw.length <= _header) return null;
    if (major > 2 && frame.raw[9] != 0) return null;
    final bytes = Uint8List.sublistView(frame.raw, _header + 1);
    final text = switch (frame.raw[_header]) {
      0 => latin1.decode(bytes),
      1 => _utf16(bytes, bigEndian: false),
      2 => _utf16(bytes, bigEndian: true),
      _ => utf8.decode(bytes, allowMalformed: true),
    };
    return text.replaceAll('\u0000', ' ').trim();
  }

  void remove(Iterable<String> ids) =>
      frames.removeWhere((f) => ids.contains(f.id));

  /// Remplace [id] ; un texte vide l'enlève.
  void setText(String id, String text) {
    final at = frames.indexWhere((f) => f.id == id);
    remove([id]);
    if (text.isEmpty) return;
    final body = BytesBuilder();
    if (text.codeUnits.every((c) => c < 128)) {
      body
        ..addByte(0)
        ..add(latin1.encode(text));
    } else if (major == 4) {
      body
        ..addByte(3)
        ..add(utf8.encode(text));
    } else {
      // UTF-16 : en 2.2 et 2.3, Android devine mal les accents sinon.
      body.add([1, 0xff, 0xfe]);
      for (final unit in text.codeUnits) {
        body.add([unit & 0xff, unit >> 8]);
      }
    }
    final content = body.takeBytes();
    final raw =
        Uint8List(_header + content.length)
          ..setAll(0, latin1.encode(id))
          ..setAll(_header, content);
    if (major == 2) {
      _putPlain(raw, 3, 3, content.length);
    } else if (major == 3) {
      _putPlain(raw, 4, 4, content.length);
    } else {
      _putSyncsafe(raw, 4, content.length);
    }
    frames.insert(at < 0 ? frames.length : at, Id3Frame(id, raw));
  }

  /// Octets de l'étiquette. Garde [oldLength] si le contenu y tient : seul le
  /// début du fichier change. Sinon, laisse de la place pour la fois suivante.
  Uint8List build({required int oldLength}) {
    if (frames.isEmpty) return Uint8List(0);
    final used = 10 + frames.fold<int>(0, (sum, f) => sum + f.raw.length);
    final length = used <= oldLength ? oldLength : used + 4096;
    if (length - 10 >= 1 << 28) {
      throw const Id3Exception('étiquette trop longue');
    }
    final out =
        Uint8List(length)
          ..setAll(0, latin1.encode('ID3'))
          ..[3] = major
          ..[5] = unsynchronised ? 0x80 : 0;
    _putSyncsafe(out, 6, length - 10);
    var at = 10;
    for (final f in frames) {
      out.setAll(at, f.raw);
      at += f.raw.length;
    }
    return out;
  }
}

String? _idAt(Uint8List d, int at, int major) {
  final n = major == 2 ? 3 : 4;
  if (at + n > d.length) return null;
  for (var i = at; i < at + n; i++) {
    final c = d[i];
    if (!(c >= 65 && c <= 90 || c >= 48 && c <= 57)) return null;
  }
  return latin1.decode(d.sublist(at, at + n));
}

int _frameSize(Uint8List d, int at, int end, int major) {
  if (major == 2) return _plain(d, at + 3, 3);
  if (major == 3) return _plain(d, at + 4, 4);
  // Certains logiciels écrivent des tailles 2.3 dans une étiquette 2.4.
  final plain = _plain(d, at + 4, 4);
  if (d.sublist(at + 4, at + 8).any((b) => b & 0x80 != 0)) return plain;
  final size = _syncsafe(d, at + 4);
  bool fits(int s) {
    final next = at + 10 + s;
    return next == end ||
        next < end && (d[next] == 0 || _idAt(d, next, major) != null);
  }

  return size != plain && !fits(size) && fits(plain) ? plain : size;
}

int _plain(Uint8List d, int at, int n) {
  var v = 0;
  for (var i = at; i < at + n; i++) {
    v = v << 8 | d[i];
  }
  return v;
}

int _syncsafe(Uint8List d, int at) =>
    (d[at] & 0x7f) << 21 |
    (d[at + 1] & 0x7f) << 14 |
    (d[at + 2] & 0x7f) << 7 |
    d[at + 3] & 0x7f;

void _putPlain(Uint8List d, int at, int n, int v) {
  for (var i = 0; i < n; i++) {
    d[at + i] = v >> 8 * (n - 1 - i) & 0xff;
  }
}

void _putSyncsafe(Uint8List d, int at, int v) {
  for (var i = 0; i < 4; i++) {
    d[at + i] = v >> 7 * (3 - i) & 0x7f;
  }
}

/// Enlève le zéro ajouté après chaque 0xFF.
Uint8List _resync(Uint8List d) {
  final out = BytesBuilder();
  for (var i = 0; i < d.length; i++) {
    out.addByte(d[i]);
    if (d[i] == 0xff && i + 1 < d.length && d[i + 1] == 0) i++;
  }
  return out.takeBytes();
}

String _utf16(Uint8List b, {required bool bigEndian}) {
  var at = 0;
  var big = bigEndian;
  if (b.length >= 2 && (b[0] == 0xff && b[1] == 0xfe)) {
    big = false;
    at = 2;
  } else if (b.length >= 2 && (b[0] == 0xfe && b[1] == 0xff)) {
    big = true;
    at = 2;
  }
  return String.fromCharCodes([
    for (var i = at; i + 1 < b.length; i += 2)
      big ? b[i] << 8 | b[i + 1] : b[i + 1] << 8 | b[i],
  ]);
}
