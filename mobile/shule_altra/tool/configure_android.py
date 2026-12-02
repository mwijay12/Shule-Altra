#!/usr/bin/env python3
"""Apply Shule Altra's Android requirements to a Flutter 3.29.3 scaffold.

Configures minimum API level, NDK, core library desugaring (for local
notifications), app display name, runtime permissions (internet, notifications,
gallery/photos, camera), and installs the Shule Altra launcher & adaptive icons.
"""
import re
import shutil
from pathlib import Path

PERMISSIONS_BLOCK = """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-feature android:name="android.hardware.camera" android:required="false" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-feature android:name="android.hardware.microphone" android:required="false" />
    <!-- The platform recogniser runs in another process; Android 11+ requires
         this visibility declaration or queryIntentActivities returns nothing. -->
    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
    </queries>"""

DESUGARING_DEP = """dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}"""

SHARED_DEBUG_SIGNING_BLOCK = """android {
    signingConfigs {
        getByName("debug") {
            val sharedKeystore = System.getenv("SHULE_ANDROID_DEBUG_KEYSTORE")
            if (!sharedKeystore.isNullOrBlank()) {
                storeFile = file(sharedKeystore)
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
    }"""


def replace_once(text: str, old: str, new: str) -> str:
    if text.count(new) == 1 and text.count(old) == (1 if old in new else 0):
        return text  # Safe to run twice.
    if text.count(old) != 1 or new in text:
        raise ValueError(f'Unexpected Android template; cannot safely update {old!r}')
    return text.replace(old, new, 1)


def configure(gradle: str, manifest: str) -> tuple[str, str]:
    gradle = replace_once(gradle, 'minSdk = flutter.minSdkVersion', 'minSdk = 23')
    gradle = replace_once(gradle, 'ndkVersion = flutter.ndkVersion', 'ndkVersion = "27.0.12077973"')

    if 'isCoreLibraryDesugaringEnabled = true' not in gradle:
        for java_ver in ('JavaVersion.VERSION_17', 'JavaVersion.VERSION_11', 'JavaVersion.VERSION_1_8'):
            target_line = f'targetCompatibility = {java_ver}'
            if target_line in gradle:
                gradle = replace_once(
                    gradle,
                    target_line,
                    f'{target_line}\n        isCoreLibraryDesugaringEnabled = true',
                )
                break
        else:
            raise ValueError('Unexpected Android template; targetCompatibility not found for desugaring.')

    if 'SHULE_ANDROID_DEBUG_KEYSTORE' not in gradle:
        gradle = replace_once(gradle, 'android {', SHARED_DEBUG_SIGNING_BLOCK)

    if 'coreLibraryDesugaring(' not in gradle and 'flutter {' in gradle:
        gradle = gradle.rstrip() + '\n\n' + DESUGARING_DEP + '\n'

    manifest = replace_once(
        manifest,
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
        PERMISSIONS_BLOCK,
    )
    manifest = replace_once(
        manifest,
        '    <application\n',
        '    <application\n        android:allowBackup="false"\n',
    )
    manifest = re.sub(
        r'android:label="[^"]+"',
        'android:label="Shule Altra"',
        manifest,
        count=1,
    )
    fcm_channel_meta = (
        '        <meta-data\n'
        '            android:name="com.google.firebase.messaging.default_notification_channel_id"\n'
        '            android:value="shule_altra_alerts" />'
    )
    if (
        'com.google.firebase.messaging.default_notification_channel_id' not in manifest
        and '</application>' in manifest
    ):
        manifest = manifest.replace(
            '</application>',
            f'{fcm_channel_meta}\n    </application>',
            1,
        )
    return gradle, manifest


def install_dictation_bridge(root: Path) -> list[Path]:
    """Install the microphone activity over the generated one.

    Flutter's `flutter create` writes a stock MainActivity that does nothing but
    start the engine. The recogniser needs a channel on that activity, so the
    generated file is replaced by the one reviewed in `assets/dictation/`. The
    scaffold itself stays generated; only these two files are ours.
    """
    source = root / 'assets/dictation'
    if not source.exists():
        return []
    package_dir = root / 'android/app/src/main/kotlin/com/shulealtra/shule_altra_mobile'
    if not package_dir.exists():
        # The package is fixed in configure_android.PACKAGE_DIR and asserted by
        # the workflow (the Firebase client is registered against it).
        raise ValueError(f'Generated Android scaffold has no {package_dir}; refusing to guess the package.')
    written: list[Path] = []
    for name in ('DictationBridge.kt', 'MainActivity.kt'):
        origin = source / name
        if not origin.exists():
            raise ValueError(f'{origin} is missing; the microphone would be dead code.')
        target = package_dir / name
        shutil.copy2(origin, target)
        written.append(target)
    return written


def install_launcher_icons(root: Path) -> int:
    source = root / 'assets/launcher'
    target_res = root / 'android/app/src/main/res'
    if not source.exists() or not target_res.exists():
        return 0
    copied = 0
    for item in source.rglob('*'):
        if item.is_file():
            rel = item.relative_to(source)
            dest = target_res / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, dest)
            copied += 1
    return copied


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    gradle = root / 'android/app/build.gradle.kts'
    manifest = root / 'android/app/src/main/AndroidManifest.xml'
    new_gradle, new_manifest = configure(gradle.read_text(), manifest.read_text())
    gradle.write_text(new_gradle)
    manifest.write_text(new_manifest)
    copied = install_launcher_icons(root)
    bridge = install_dictation_bridge(root)
    print(
        f'Android configured: API 23 min, NDK 27, desugaring, permissions '
        f'(internet/notifications/gallery/camera/microphone), label "Shule Altra", '
        f'{copied} launcher icon resources installed, '
        f'{len(bridge)} dictation source file(s) installed.'
    )


if __name__ == '__main__':
    main()
