import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import '../data/cleaner.dart';
import 'delete_songs.dart';
import 'edit_run.dart';
import 'services.dart';
import 'song_tile.dart';

enum _Tab { sure, doubt, doubles, done }

/// Grand nettoyage : ce qui changerait, avant et après, puis l'écriture.
class CleanScreen extends StatefulWidget {
  const CleanScreen({super.key});

  @override
  State<CleanScreen> createState() => _CleanScreenState();
}

class _CleanScreenState extends State<CleanScreen> {
  late final Cleaner _cleaner = Services.of(context).cleaner;
  _Tab _tab = _Tab.sure;

  /// Cas sûrs décochés, et cas à vérifier cochés.
  final _off = <String>{};
  final _on = <String>{};

  /// Doublons à garder malgré tout.
  final _spared = <String>{};

  bool _checked(Proposal p) =>
      p.sure ? !_off.contains(p.song.id) : _on.contains(p.song.id);

  void _toggle(Proposal p) => setState(() {
    final set = p.sure ? _off : _on;
    if (!set.remove(p.song.id)) set.add(p.song.id);
  });

  Future<void> _apply(List<Proposal> chosen) async {
    if (await runEdit(context, () => _cleaner.apply(chosen))) _on.clear();
  }

  Future<void> _edit(Proposal p) async {
    final names = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _NameDialog(title: p.title, artist: p.artist),
    );
    if (names == null) return;
    _off.remove(p.song.id);
    _cleaner.correct(p.song, names.$1, names.$2);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _cleaner,
      builder: (context, _) {
        final all = _cleaner.proposals;
        final sure = [...all.where((p) => p.sure)];
        final doubt = [...all.where((p) => !p.sure)];
        final doubles = _cleaner.duplicates;
        final cleaned = _cleaner.cleaned;
        final shown = _tab == _Tab.sure ? sure : doubt;
        final chosen = [...shown.where(_checked)];
        final extra = [
          for (final group in doubles)
            ...group.skip(1).where((s) => !_spared.contains(s.id)),
        ];
        return Scaffold(
          appBar: AppBar(
            backgroundColor: scheme.surface,
            scrolledUnderElevation: 0,
            leading: IconButton(
              tooltip: 'Retour',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back),
            ),
            title: const Text('Nettoyer ma musique'),
          ),
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SearchCard(cleaner: _cleaner),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Renommer aussi les fichiers'),
                        subtitle: const Text('Artiste - Titre.mp3'),
                        value: _cleaner.rename,
                        onChanged: (on) => _cleaner.rename = on,
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final (tab, label, n) in [
                            (_Tab.sure, 'Sûrs', sure.length),
                            (_Tab.doubt, 'À vérifier', doubt.length),
                            (_Tab.doubles, 'Doublons', doubles.length),
                            (_Tab.done, 'Nettoyés', cleaned.length),
                          ])
                            ChoiceChip(
                              label: Text('$label ($n)'),
                              selected: _tab == tab,
                              showCheckmark: false,
                              selectedColor: scheme.secondary,
                              labelStyle: TextStyle(
                                color:
                                    _tab == tab
                                        ? scheme.onSecondary
                                        : scheme.onSurface,
                              ),
                              onSelected: (_) => setState(() => _tab = tab),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_tab == _Tab.done)
                cleaned.isEmpty
                    ? const _Empty(
                      'Les morceaux corrigés ou laissés tels quels viendront '
                      'ici et ne seront plus proposés.',
                    )
                    : SliverList.builder(
                      itemCount: cleaned.length,
                      itemBuilder: (context, i) => _cleanedRow(cleaned[i]),
                    )
              else if (_tab == _Tab.doubles)
                doubles.isEmpty
                    ? const _Empty('Aucun doublon trouvé.')
                    : SliverList.builder(
                      itemCount: doubles.length,
                      itemBuilder: (context, i) => _double(doubles[i]),
                    )
              else if (shown.isEmpty)
                _Empty(
                  _tab == _Tab.sure
                      ? 'Rien à corriger ici.'
                      : 'Rien à vérifier.',
                )
              else
                SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _row(shown[i]),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
          bottomNavigationBar:
              _tab == _Tab.done
                  ? null
                  : Material(
                    color: scheme.surfaceContainerHigh,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                        child:
                            _tab == _Tab.doubles
                                ? FilledButton(
                                  onPressed:
                                      extra.isEmpty
                                          ? null
                                          : () => deleteSongs(context, extra),
                                  child: Text(
                                    extra.isEmpty
                                        ? 'Aucun doublon coché'
                                        : 'Mettre ${extra.length} à la corbeille',
                                  ),
                                )
                                : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    FilledButton(
                                      onPressed:
                                          chosen.isEmpty
                                              ? null
                                              : () => _apply(chosen),
                                      child: Text(switch (chosen.length) {
                                        0 => 'Aucun morceau coché',
                                        1 => 'Corriger 1 morceau',
                                        final n => 'Corriger $n morceaux',
                                      }),
                                    ),
                                    if (_tab == _Tab.doubt && chosen.isNotEmpty)
                                      TextButton(
                                        onPressed: () {
                                          _cleaner.keep([
                                            for (final p in chosen) p.song,
                                          ]);
                                          _on.clear();
                                        },
                                        child: const Text(
                                          'Laisser tels quels, ne plus proposer',
                                        ),
                                      ),
                                  ],
                                ),
                      ),
                    ),
                  ),
        );
      },
    );
  }

  Widget _row(Proposal p) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(
      fontSize: 13,
      height: 1.3,
      color: scheme.onSurfaceVariant,
    );
    final before = [p.song.title, if (p.song.artist.isNotEmpty) p.song.artist];
    final added = [
      if (p.album case final album?) 'Album : $album',
      if (p.year case final year?) year,
      if (p.genre case final genre?) 'Style : $genre',
      if (p.fileName != null) 'Fichier renommé',
    ];
    return InkWell(
      onTap: () => _toggle(p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
        child: Row(
          children: [
            Checkbox(value: _checked(p), onChanged: (_) => _toggle(p)),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p.changesTags)
                    Text(
                      before.join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      semanticsLabel: 'Avant : ${before.join(', ')}',
                      style: muted.copyWith(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    p.artist.isEmpty ? 'Artiste inconnu' : p.artist,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      color: scheme.primary,
                    ),
                  ),
                  if (added.isNotEmpty) Text(added.join(' · '), style: muted),
                  if (p.why.isNotEmpty) Text(p.why, style: muted),
                ],
              ),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: 'Corriger ce morceau',
              onSelected: (run) => run(),
              itemBuilder:
                  (_) => [
                    PopupMenuItem(
                      value: () => _edit(p),
                      child: const Text('Écrire autre chose'),
                    ),
                    if (p.artist.isNotEmpty)
                      PopupMenuItem(
                        value:
                            () => _cleaner.correct(p.song, p.artist, p.title),
                        child: const Text('Inverser titre et artiste'),
                      ),
                    PopupMenuItem(
                      value: () => _cleaner.keep([p.song]),
                      child: const Text('Laisser tel quel'),
                    ),
                  ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cleanedRow(Song song) => ListTile(
    contentPadding: const EdgeInsets.only(left: 20, right: 8),
    title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(
      song.artist.isEmpty ? 'Artiste inconnu' : song.artist,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: IconButton(
      tooltip: 'Proposer de nouveau',
      onPressed: () => _cleaner.propose(song),
      icon: const Icon(Icons.replay),
    ),
  );

  Widget _double(List<Song> group) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 17, color: scheme.outlineVariant),
        for (final (i, s) in group.indexed)
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            value: i > 0 && !_spared.contains(s.id),
            onChanged:
                i == 0
                    ? null
                    : (on) => setState(() {
                      on! ? _spared.remove(s.id) : _spared.add(s.id);
                    }),
            title: Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                if (i == 0) 'Gardé',
                if (s.artist.isNotEmpty) s.artist,
                formatDuration(s.duration),
                s.fileName,
              ].join(' · '),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => _cleaner.keepDoubles(group),
            child: const Text('Tout garder'),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.cleaner});
  final Cleaner cleaner;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = cleaner.total;
    final done = cleaner.searched;
    final minutes = ((total - done) * 2 / 60).ceil();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            done >= total
                ? 'Recherche terminée. Reste à voir ce qui est proposé.'
                : done == 0 && !cleaner.searching
                ? 'Internet peut vérifier les noms et trouver albums, années, '
                    'styles et pochettes : environ $minutes min. Cherche avant '
                    'de corriger, un morceau nettoyé ne revient plus.'
                : '$done morceaux cherchés sur $total. Encore $minutes min '
                    'environ.',
          ),
          if (cleaner.problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(problem, style: TextStyle(color: scheme.primary)),
            ),
          if (done > 0 && done < total) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: done / total),
          ],
          if (done < total) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  cleaner.searching
                      ? OutlinedButton(
                        onPressed: cleaner.pauseSearch,
                        child: const Text('Mettre en pause'),
                      )
                      : FilledButton(
                        onPressed: cleaner.startSearch,
                        child: Text(
                          done == 0 ? 'Chercher sur internet' : 'Reprendre',
                        ),
                      ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.artist});
  final String title;
  final String artist;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _title = TextEditingController(text: widget.title);
  late final _artist = TextEditingController(text: widget.artist);

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Corriger'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Titre'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _artist,
            decoration: const InputDecoration(labelText: 'Artiste'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () {
          if (_title.text.trim().isEmpty) return;
          Navigator.of(context).pop((_title.text, _artist.text));
        },
        child: const Text('Valider'),
      ),
    ],
  );
}
