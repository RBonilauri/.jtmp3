import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/edit_form.dart';
import '../core/genres.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import '../core/tag_edit.dart';
import 'cover.dart';
import 'edit_run.dart';
import 'services.dart';
import 'song_actions.dart';
import 'style_sheet.dart';

/// Ouvre la modification de [songs]. Vrai si des fichiers ont été modifiés.
/// [album] : ce sont tous les morceaux d'un album, modifiés d'un coup.
Future<bool> openEditor(
  BuildContext context,
  List<Song> songs, {
  bool album = false,
}) async =>
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => EditScreen(songs: songs, album: album),
      ),
    ) ??
    false;

/// Infos d'un ou plusieurs morceaux, écrites dans les MP3.
class EditScreen extends StatefulWidget {
  const EditScreen({super.key, required this.songs, this.album = false});

  final List<Song> songs;
  final bool album;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  late final Services _services = Services.of(context);
  List<Song> get _songs => widget.songs;
  bool get _single => _songs.length == 1 && !widget.album;

  late final _oldTitle = _single ? _songs.first.title : null;
  late final _oldArtist = common(_songs, (s) => s.artist);
  late final _oldAlbum = common(_songs, (s) => s.album);
  late final _oldYear = common(_songs, (s) => s.year == 0 ? '' : '${s.year}');

  late final _title = TextEditingController(text: _oldTitle);
  late final _artist = TextEditingController(text: _oldArtist);
  late final _album = TextEditingController(text: _oldAlbum);
  late final _year = TextEditingController(text: _oldYear);
  late final _styles = StylePick(_songs);

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    _year.dispose();
    super.dispose();
  }

  /// Tout sauf les styles, propres à chaque morceau.
  TagEdit get _edit {
    final artist = changed(_oldArtist, _artist.text);
    final album = changed(_oldAlbum, _album.text);
    return TagEdit(
      title: _single ? changed(_oldTitle, _title.text) : null,
      artist: artist,
      album: album,
      year: changed(_oldYear, _year.text),
      albumArtist: albumArtistFor(
        album,
        artist,
        _songs,
        _services.library.allOf(GroupKind.album),
      ),
    );
  }

  /// Ce qui empêche d'enregistrer, `null` si tout va bien.
  String? get _problem {
    if (_single && _title.text.trim().isEmpty) return 'Il faut un titre.';
    final year = _year.text.trim();
    if (year.isNotEmpty && year.length != 4) {
      return "L'année s'écrit avec 4 chiffres.";
    }
    return null;
  }

  Future<void> _save() async {
    final edit = _edit;
    final label = [
      if (edit.title case final v?) 'Titre : $v',
      if (edit.artist case final v?) 'Artiste : ${v.isEmpty ? 'effacé' : v}',
      if (edit.album case final v?) 'Album : ${v.isEmpty ? 'effacé' : v}',
      if (_styles.changed) _styles.label,
      if (edit.year case final v?) 'Année : ${v.isEmpty ? 'effacée' : v}',
    ].join(' · ');
    final done = await runEdit(
      context,
      () => _services.editor.apply(
        [..._songs.where((s) => !edit.isEmpty || _styles.editFor(s) != null)],
        (s) => edit.withGenre(_styles.editFor(s)),
        label: label,
      ),
    );
    if (done && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickCover() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await _services.editor.files.pickCover();
      if (path != null) _services.covers.choose(_songs, path);
    } on PlatformException {
      say(messenger, 'Cette image ne peut pas être lue.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final problem = _problem;
    final library = _services.library.sorted;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Annuler',
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.close),
        ),
        title: Text(
          widget.album
              ? "Modifier l'album"
              : _single
              ? 'Modifier le morceau'
              : 'Modifier ${_songs.length} morceaux',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          _cover(scheme),
          const SizedBox(height: 20),
          if (_single) ...[_field('Titre', _title), const SizedBox(height: 16)],
          _field(
            'Artiste',
            _artist,
            mixed: _oldArtist == null,
            offers: library.map((s) => s.artist),
          ),
          const SizedBox(height: 16),
          _field(
            'Album',
            _album,
            mixed: _oldAlbum == null,
            offers: library.map((s) => s.album),
          ),
          const SizedBox(height: 16),
          _label('Styles'),
          StyleChoice(
            styles: stylesToOffer(library),
            pick: _styles,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 16),
          _field('Année', _year, mixed: _oldYear == null, year: true),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => showAddToPlaylist(context, _songs),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Ajouter à une playlist'),
          ),
        ],
      ),
      bottomNavigationBar: Material(
        color: scheme.surfaceContainerHigh,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  problem ??
                      (_songs.length == 1
                          ? 'Écrit dans le fichier MP3. Annulable.'
                          : 'Écrit dans les ${_songs.length} fichiers MP3. '
                              'Annulable.'),
                  style: TextStyle(
                    color:
                        problem == null
                            ? scheme.onSurfaceVariant
                            : scheme.error,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed:
                      problem != null || (_edit.isEmpty && !_styles.changed)
                          ? null
                          : _save,
                  child: const Text('Enregistrer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(ColorScheme scheme) => ListenableBuilder(
    listenable: _services.covers,
    builder:
        (context, _) => Row(
          children: [
            Cover(song: _songs.first, size: 96, radius: 14),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_single)
                    Text(
                      'Un champ laissé tel quel ne change pas.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: _pickCover,
                    child: const Text('Choisir une pochette'),
                  ),
                  if (_songs.any(_services.covers.hasChosen))
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => _services.covers.choose(_songs, null),
                      child: const Text('Remettre celle du fichier'),
                    ),
                ],
              ),
            ),
          ],
        ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w500,
        color: Theme.of(context).colorScheme.secondary,
      ),
    ),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    bool mixed = false,
    bool year = false,
    Iterable<String>? offers,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final found =
        offers == null
            ? const <String>[]
            : suggestions(offers, controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(label),
        Semantics(
          label: label,
          child: TextField(
            key: Key('champ $label'),
            controller: controller,
            onChanged: (_) => setState(() {}),
            keyboardType: year ? TextInputType.number : TextInputType.text,
            inputFormatters:
                year
                    ? [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ]
                    : null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: mixed ? 'Plusieurs valeurs' : null,
              filled: true,
              fillColor: scheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (found.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 8,
              children: [
                for (final v in found)
                  ActionChip(
                    label: Text(v),
                    side: BorderSide(color: scheme.outlineVariant),
                    onPressed: () => setState(() => controller.text = v),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
