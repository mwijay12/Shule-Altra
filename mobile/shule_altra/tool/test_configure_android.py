import unittest
from configure_android import configure


class AndroidConfigurationTest(unittest.TestCase):
    def setUp(self):
        self.gradle = (
            'android {\n'
            '    ndkVersion = flutter.ndkVersion\n'
            '    compileOptions {\n'
            '        sourceCompatibility = JavaVersion.VERSION_11\n'
            '        targetCompatibility = JavaVersion.VERSION_11\n'
            '    }\n'
            '    defaultConfig { minSdk = flutter.minSdkVersion }\n'
            '}\n'
            'flutter {\n'
            '    source = "../.."\n'
            '}\n'
        )
        self.manifest = (
            '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <application\n'
            '        android:label="shule_altra_mobile"\n'
            '    />\n'
            '</manifest>'
        )

    def test_requirements_and_idempotence(self):
        gradle, manifest = configure(self.gradle, self.manifest)
        self.assertIn('minSdk = 23', gradle)
        self.assertIn('ndkVersion = "27.0.12077973"', gradle)
        self.assertIn('isCoreLibraryDesugaringEnabled = true', gradle)
        self.assertIn('SHULE_ANDROID_DEBUG_KEYSTORE', gradle)
        self.assertIn('coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")', gradle)
        self.assertIn('android.permission.INTERNET', manifest)
        self.assertIn('android.permission.POST_NOTIFICATIONS', manifest)
        self.assertIn('android.permission.READ_MEDIA_IMAGES', manifest)
        self.assertIn('android.permission.READ_EXTERNAL_STORAGE', manifest)
        self.assertIn('android.permission.CAMERA', manifest)
        self.assertIn('android:allowBackup="false"', manifest)
        self.assertIn('android:label="Shule Altra"', manifest)
        self.assertEqual((gradle, manifest), configure(gradle, manifest))

    def test_microphone_permission_and_recogniser_visibility(self):
        _, manifest = configure(self.gradle, self.manifest)
        self.assertIn('android.permission.RECORD_AUDIO', manifest)
        self.assertIn('android.hardware.microphone', manifest)
        # Android 11+ hides recognition services without this declaration, and a
        # hidden service looks exactly like a phone that cannot dictate.
        self.assertIn('<queries>', manifest)
        self.assertIn('android.speech.RecognitionService', manifest)
        # Running twice must not duplicate the queries block or the permission.
        gradle, again = configure(self.gradle, manifest)
        self.assertEqual(manifest.count('RECORD_AUDIO'), again.count('RECORD_AUDIO'))
        self.assertEqual(again.count('<queries>'), 1)
        self.assertEqual((gradle, again), configure(gradle, again))

    def test_unknown_template_fails_closed(self):
        with self.assertRaises(ValueError):
            configure(self.gradle.replace('flutter.minSdkVersion', '22'), self.manifest)

    def test_fcm_default_channel_metadata_injected_idempotently(self):
        full_manifest = (
            '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <application\n'
            '        android:label="shule_altra_mobile">\n'
            '        <activity android:name=".MainActivity" />\n'
            '    </application>\n'
            '</manifest>'
        )
        gradle, manifest = configure(self.gradle, full_manifest)
        self.assertIn('com.google.firebase.messaging.default_notification_channel_id', manifest)
        self.assertIn('android:value="shule_altra_alerts"', manifest)
        self.assertEqual((gradle, manifest), configure(gradle, manifest))

    def test_java17_template_enables_desugaring(self):
        java17_gradle = self.gradle.replace('JavaVersion.VERSION_11', 'JavaVersion.VERSION_17')
        gradle, _ = configure(java17_gradle, self.manifest)
        self.assertIn('targetCompatibility = JavaVersion.VERSION_17', gradle)
        self.assertIn('isCoreLibraryDesugaringEnabled = true', gradle)


if __name__ == '__main__':
    unittest.main()
