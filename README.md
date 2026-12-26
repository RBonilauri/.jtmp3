# .jtmp3

App Android (Flutter) qui lit les MP3 du dossier Music du téléphone : morceaux, artistes, albums et playlists, tri, barre A-Z, recherche, page de lecture, liste de lecture modifiable, lecture écran éteint.

- `lib/core/` : tri, recherche, lettres (sans Flutter, testé)
- `lib/data/` : médiathèque Android, lecture (just_audio et audio_service), playlists, pochettes, mises à jour
- `lib/ui/` : écran
- `tool/android/`, `tool/configure_android.py` : partie Android, appliquée par la CI après `flutter create`

## Modifier les MP3

`lib/core/id3.dart` lit et écrit les étiquettes ID3 2.2, 2.3 et 2.4 ; tout ce qui n'est pas modifié est recopié tel quel, et une étiquette abîmée est refusée. `tool/android/TagFiles.java` écrit dans le fichier : si sa taille change, une copie complète est d'abord faite dans l'app, pour réparer une écriture coupée. `lib/data/tag_editor.dart` garde de quoi annuler les 30 dernières modifications.

## Visualizer

`SoundReader.java` décode le MP3 à côté de la lecture (pas de micro, aucune autorisation) et `SoundAnalyzer.java` y cherche batterie, basse, accords et mélodie 50 fois par seconde. `lib/core/sound_track.dart` relit ces images et `lib/ui/visual_art.dart` les donne à la scène choisie (`lib/core/visual_scene.dart`, un fichier par scène dans `shaders/`). Fleur a son propre dessin dans `lib/ui/flower.dart`. `tool/SoundCheck.java` vérifie l'analyse sur un morceau fabriqué.

## Stats

`lib/data/listening_log.dart` note chaque écoute (morceau, début, durée) dans `ecoutes.jsonl`, sur le téléphone seulement. `lib/core/stats.dart` en tire périodes, classements et habitudes. Un morceau compte après 30 secondes écoutées, ou la moitié s'il dure moins d'une minute ; coupé avant, il ne sert qu'à « Le plus souvent passé ».

## Artistes et styles

Un champ de fichier peut contenir plusieurs noms séparés par un point-virgule : « Rap; Funk », « Kavinsky; Lovefoxxx » pour un duo. Les invités restent dans le titre, « (feat. ...) » (`lib/core/artists.dart`). Les sous-styles sont rattachés à leur grand style d'après leur nom (`StyleTree` dans `lib/core/genres.dart`), sauf choix fait dans l'app. Sur la page d'un artiste, « Lire », « Aléatoire » et un appui sur un morceau incluent ses featurings, sauf si le bouton « Featurings » est éteint (`withGuests`, un seul choix pour tous les artistes).

## Grand nettoyage

`lib/core/title_cleaner.dart` propose titre et artiste (le nom autour du tiret n'est enlevé que s'il est l'artiste du fichier, ou s'il n'y en a pas), `lib/core/music_match.dart` choisit la bonne réponse de MusicBrainz (une demande par seconde, voir `lib/data/music_search.dart`), et `lib/data/cleaner.dart` réunit le tout. La recherche essaie le nom exact, puis une écriture proche (toujours « À vérifier »). Un morceau corrigé ou laissé tel quel est marqué nettoyé et n'est plus proposé, sauf si le nettoyage est annulé. Rien n'est écrit sans accord, et tout s'annule dans « Modifications faites », nom du fichier compris.

## Livrer une version

Monter le numéro dans `VERSION`, puis envoyer sur `main`. La CI teste, compile et publie une Release avec `jtmp3.apk`. L'app la détecte et propose « Mettre à jour ».

Deux conditions :

- les secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` et `ANDROID_KEY_PASSWORD` : sans eux, aucune Release n'est publiée ;
- un dépôt public : l'app consulte les Releases sans compte.
