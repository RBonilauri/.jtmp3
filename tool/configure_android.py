"""Adapte le projet Android généré par `flutter create` : nom, autorisations,
lecture en arrière-plan, accès au dossier Music et icônes."""
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
MAIN = ROOT / 'android/app/src/main'

PERMISSIONS = '''    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.MANAGE_MEDIA"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
'''
SERVICES = '''        <provider android:name=".ApkProvider"
            android:authorities="${applicationId}.apk"
            android:exported="false"
            android:grantUriPermissions="true"/>
        <service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService"/>
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON"/>
            </intent-filter>
        </receiver>
'''


def replace_once(text, old, new):
    assert text.count(old) == 1, f'{old!r} trouvé {text.count(old)} fois'
    return text.replace(old, new)


manifest = MAIN / 'AndroidManifest.xml'
xml = manifest.read_text(encoding='utf-8')
xml = replace_once(xml, 'android:label="jtmp3"', 'android:label=".jtmp3"')
xml = replace_once(xml, '    <application\n', PERMISSIONS + '    <application\n')
xml = replace_once(xml, '    </application>', SERVICES + '    </application>')
# Une seule fiche dans les applis récentes, même ouverte depuis l'installeur.
xml = replace_once(xml, 'android:launchMode="singleTop"', 'android:launchMode="singleTask"')
manifest.write_text(xml, encoding='utf-8')

for kt in MAIN.rglob('MainActivity.kt'):
    kt.unlink()
java = MAIN / 'java/fr/pickles/jtmp3'
java.mkdir(parents=True, exist_ok=True)
for source in (ROOT / 'tool/android').glob('*.java'):
    shutil.copy(source, java)
shutil.copytree(ROOT / 'tool/android/res', MAIN / 'res', dirs_exist_ok=True)
print('Projet Android configuré.')
