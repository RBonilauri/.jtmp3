# .jtmp3

App Android (Flutter) qui lit les MP3 du dossier Music du téléphone : tri alphabétique ou par date d'ajout, barre A-Z, recherche, lecture écran éteint.

- `lib/core/` : tri, recherche, lettres (sans Flutter, testé)
- `lib/data/` : médiathèque Android, lecture (just_audio)
- `lib/ui/` : écran
- `tool/android/`, `tool/configure_android.py` : partie Android, appliquée par la CI après `flutter create`

La CI compile l'APK : onglet Actions, artefact `jtmp3-apk`. Sans les secrets `ANDROID_KEYSTORE_*` (les mêmes noms que pour ivHelper), l'APK est signé avec une clé de débogage : il faut alors désinstaller l'app avant chaque mise à jour.
