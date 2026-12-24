# .jtmp3

App Android (Flutter) qui lit les MP3 du dossier Music du téléphone : morceaux, artistes, albums et playlists, tri, barre A-Z, recherche, page de lecture, liste de lecture modifiable, lecture écran éteint.

- `lib/core/` : tri, recherche, lettres (sans Flutter, testé)
- `lib/data/` : médiathèque Android, lecture (just_audio et audio_service), playlists, pochettes, mises à jour
- `lib/ui/` : écran
- `tool/android/`, `tool/configure_android.py` : partie Android, appliquée par la CI après `flutter create`

## Livrer une version

Monter le numéro dans `VERSION`, puis envoyer sur `main`. La CI teste, compile et publie une Release avec `jtmp3.apk`. L'app la détecte et propose « Mettre à jour ».

Deux conditions :

- les secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` et `ANDROID_KEY_PASSWORD` : sans eux, aucune Release n'est publiée ;
- un dépôt public : l'app consulte les Releases sans compte.
