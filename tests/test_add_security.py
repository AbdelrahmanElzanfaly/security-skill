import contextlib
import io
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / 'skills' / 'add-security'
sys.dont_write_bytecode = True
sys.path.insert(0, str(SKILL / 'scripts'))
import security  # noqa: E402

ANDROID = '{http://schemas.android.com/apk/res/android}'
TOOLS = '{http://schemas.android.com/tools}'
MANIFEST = '''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- <queries> and <application android:allowBackup="true"> in a comment -->
    <application
        android:label="My App"
        android:name="${applicationName}">
        <activity android:name=".MainActivity"/>
    </application>
</manifest>
'''
GRADLE = '''android {
    defaultConfig {
        applicationId = "com.acme.app" // applicationId = "com.other"
        minSdk = flutter.minSdkVersion
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
'''
PBXPROJ = '''
\t\tA /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tDEVELOPMENT_TEAM = AB12CD34EF;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 15.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.acme.ios;
\t\t\t};
\t\t\tname = Release;
\t\t};
'''
MAIN = '''import 'package:material_ui/material_ui.dart';
// registerDeviceSafety() and DeviceSafetyCover( are only words here
void main() => runApp(const MaterialApp(home: Text('https://acme.com')));
'''
COVER = '''import 'package:material_ui/material_ui.dart';
void main() {
  registerDeviceSafety();
  GetIt.instance<DeviceSafetyWatch>().start(
    DeviceSafetySettings.ofBuild(androidId: 'com.acme.app', iosId: 'com.acme.ios', isProd: isProd),
  );
  runApp(MaterialApp(
    builder: (context, child) => DeviceSafetyCover(appName: 'My App', child: child),
    home: const DeviceWarning(appName: 'My App', child: Home()),
  ));
}
'''
ROUTER = '''import 'package:material_ui/material_ui.dart';
void main() {
  registerDeviceSafety();
  GetIt.instance<DeviceSafetyWatch>().start(
    DeviceSafetySettings.ofBuild(androidId: 'com.acme.app', iosId: 'com.acme.ios', isProd: isProd),
  );
  runApp(MaterialApp.router(routerConfig: GoRouter(
    refreshListenable: GetIt.instance<DeviceSafetyGate>(),
    redirect: withDeviceSafety(splash: '/splash', guard: withDeviceChecks(splash: '/splash', guard: signIn)),
    routes: [deviceBlockedRoute(appName: 'My App')],
  )));
}
Future<void> launch() => GetIt.instance<DeviceSafetyGate>().settled;
'''


class ProjectTests(unittest.TestCase):
    """Against a small Flutter project in a temporary folder."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.project = Path(temp.name).resolve() / 'my app'
        self.write('pubspec.yaml', 'name: my_app\ndependencies:\n  flutter:\n    sdk: flutter\n  get_it: ^9.3.0\n\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n')
        self.write('lib/main.dart', MAIN)
        self.write('android/app/build.gradle.kts', GRADLE)
        self.write(security.MANIFEST, MANIFEST)
        self.write('ios/Runner.xcodeproj/project.pbxproj', PBXPROJ)
        self.write('.gitignore', 'build/')
        subprocess.run(['git', 'init', '-q'], cwd=self.project, check=True)

    def write(self, path, text):
        target = self.project / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    def snapshot(self):
        return {p.relative_to(self.project).as_posix(): p.read_bytes()
                for p in self.project.rglob('*') if p.is_file() and '.git' not in p.relative_to(self.project).parts}

    def install(self, **options):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            security.install(self.project, **options)
        return output.getvalue()

    def missing(self):
        return [what for state, what in security.check(self.project) if state == 'missing']

    def test_detects_the_project(self):
        report = security.detect(self.project)
        self.assertEqual((report['kind'], report['name'], report['material'], report['already_added']), ('flutter', 'My App', 'material_ui', False))
        self.assertEqual((report['android_ids'], report['ios_ids'], report['apple_teams']), ({'': 'com.acme.app'}, {'': 'com.acme.ios'}, ['AB12CD34EF']))
        self.assertEqual((report['stop'], report['r8'], report['ios_target']), ([], True, 15))

    def test_reads_native_flavors(self):
        flavored = GRADLE.replace('buildTypes', 'productFlavors {\n        create("dev") { applicationIdSuffix = ".dev" }\n        create("prod") { }\n    }\n    buildTypes')
        self.write('android/app/build.gradle.kts', flavored)
        report = security.detect(self.project)
        self.assertEqual(report['android_ids'], {'dev': 'com.acme.app.dev', 'prod': 'com.acme.app'})
        self.assertEqual(report['customer_build_clues']['native_flavors'], ['dev', 'prod'])

    def test_names_what_stands_in_the_way(self):
        self.write('android/app/build.gradle.kts', GRADLE.replace('flutter.minSdkVersion', '21').replace('release {', 'release {\n            isMinifyEnabled = false'))
        self.write('ios/Runner.xcodeproj/project.pbxproj', PBXPROJ.replace('15.0', '13.0'))
        self.write('pubspec.yaml', 'name: my_app\ndependencies:\n  flutter:\n    sdk: flutter\n  freerasp: ^9.0.0\n')
        stop = ' '.join(security.detect(self.project)['stop'])
        for words in ('minSdk is 21', 'target is 13', 'R8 is off', 'freeRASP checks of its own'):
            self.assertIn(words, stop)

    def test_leaves_a_project_that_is_not_an_app(self):
        shutil.rmtree(self.project / 'android')
        shutil.rmtree(self.project / 'ios')
        self.assertEqual(security.detect(self.project)['kind'], 'other')
        with self.assertRaises(security.Refusal):
            self.install()

    def test_a_dry_run_writes_nothing(self):
        before = self.snapshot()
        self.assertIn('would add: packages/device_safety/pubspec.yaml', self.install(dry_run=True))
        self.assertEqual(self.snapshot(), before)

    def test_installs_once(self):
        output = self.install()
        after = self.snapshot()
        self.assertNotIn('next:', output)
        self.assertIn('  device_safety:\n    path: packages/device_safety\n', (self.project / 'pubspec.yaml').read_text())
        self.assertIn('/device_safety.json', (self.project / '.gitignore').read_text().splitlines())
        self.assertTrue((self.project / 'packages/device_safety/lib/testing.dart').is_file())
        self.assertFalse((self.project / 'packages/device_safety/test').exists())
        self.assertIn('Nothing to change.', self.install())
        self.assertEqual(self.snapshot(), after)

    def test_keeps_a_package_the_project_changed(self):
        self.install()
        changed = self.project / 'packages/device_safety/lib/device_safety.dart'
        changed.write_text('// ours\n')
        with self.assertRaises(security.Refusal):
            self.install()
        self.assertEqual(changed.read_text(), '// ours\n')
        self.install(replace=True)
        self.assertNotEqual(changed.read_text(), '// ours\n')

    def test_gives_the_package_the_apps_material(self):
        self.write('lib/main.dart', MAIN.replace(security.NEW_MATERIAL, security.OLD_MATERIAL))
        self.install()
        package = self.project / 'packages/device_safety'
        code = '\n'.join(path.read_text() for path in package.rglob('*.dart'))
        self.assertIn(security.OLD_MATERIAL, code)
        self.assertNotIn('material_ui', code + (package / 'pubspec.yaml').read_text())
        self.assertFalse([what for what in self.missing() if 'Material' in what])

    def test_the_manifest_is_right_and_stays_xml(self):
        self.install()
        root = ET.fromstring((self.project / security.MANIFEST).read_text())
        removed = {item.get(ANDROID + 'name') for item in root.iter('uses-permission') if item.get(TOOLS + 'node') == 'remove'}
        self.assertEqual(removed, set(security.PERMISSIONS))
        application = root.find('application')
        self.assertEqual((application.get(ANDROID + 'allowBackup'), application.get(ANDROID + 'dataExtractionRules')), ('false', '@xml/data_extraction_rules'))
        self.assertEqual(len(root.findall('queries/intent')), 4)
        ET.fromstring((self.project / security.RULES).read_text())

    def test_the_manifest_keeps_what_the_app_uses(self):
        self.write(security.MANIFEST, MANIFEST.replace('android:label', 'android:allowBackup="true"\n        android:label').replace('    <application\n', '''    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.SENDTO"/>
            <data android:scheme="sms"/>
        </intent>
    </queries>
    <application
'''))
        output = self.install()
        root = ET.fromstring((self.project / security.MANIFEST).read_text())
        self.assertIn('RECEIVE_BOOT_COMPLETED: left as it is', output)
        self.assertIn('SENDTO in <queries>: left as it is', output)
        self.assertEqual(len(root.findall('queries')), 1)
        self.assertEqual(len(root.findall('queries/intent')), 4)
        self.assertEqual(root.find('application').get(ANDROID + 'allowBackup'), 'false')
        self.assertIn('Nothing to change.', self.install())

    def test_the_backup_rules_leave_nothing_in(self):
        self.install()
        rules = self.project / security.RULES
        self.assertEqual(security.rules_gaps(rules.read_text()), [])
        rules.write_text(re.sub(r'\n *<exclude domain="device_\w+" path="."/>', '', rules.read_text()))
        self.assertIn('cloud-backup: device_root, device_file, device_database, device_sharedpref', self.install())
        looks = ' '.join(what for state, what in security.check(self.project) if state == 'look')
        self.assertIn('device-transfer: device_root', looks)

    def test_the_backup_can_stay(self):
        self.install(backup_off=False)
        root = ET.fromstring((self.project / security.MANIFEST).read_text())
        self.assertIsNone(root.find('application').get(ANDROID + 'allowBackup'))
        self.assertFalse((self.project / security.RULES).exists())

    def test_check_says_what_the_code_lacks(self):
        self.install()
        missing = ' '.join(self.missing())
        for words in ('Nothing registers', 'Nothing starts', 'Nothing shows the blocked page'):
            self.assertIn(words, missing)

    def test_check_accepts_the_cover_and_the_router(self):
        self.install()
        for code in (COVER, ROUTER):
            self.write('lib/main.dart', code)
            self.assertEqual(self.missing(), [])

    def test_check_finds_half_a_router_and_a_wrong_id(self):
        self.install()
        self.write('lib/main.dart', ROUTER.replace("deviceBlockedRoute(appName: 'My App')", '').replace('.settled', '').replace("iosId: 'com.acme.ios'", "iosId: 'com.acme.app'"))
        missing = ' '.join(self.missing())
        for words in ('no deviceBlockedRoute', 'settled', 'iosId is com.acme.app'):
            self.assertIn(words, missing)

    def test_check_reads_the_values_without_saying_them(self):
        self.install()
        self.write('lib/main.dart', COVER)
        shutil.copy(self.project / security.EXAMPLE, self.project / security.VALUES)
        self.assertIn('DEVICE_SECURITY_MAIL, DEVICE_SECURITY_IOS_TEAM, DEVICE_SECURITY_ANDROID_CERTS', ' '.join(self.missing()))
        self.write(security.VALUES, '{"DEVICE_SECURITY_MAIL": "private@acme.com", "DEVICE_SECURITY_IOS_TEAM": "T", "DEVICE_SECURITY_ANDROID_CERTS": "H"}')
        self.assertEqual(self.missing(), [])
        self.assertNotIn('private@acme.com', str(security.check(self.project)))

    def test_the_audit_builds_what_testers_get(self):
        self.install(audit=True, audit_args='--flavor dev "--dart-define=NAME=My App"')
        script = self.project / security.AUDIT
        self.assertIn("build_args=(--flavor dev '--dart-define=NAME=My App')", script.read_text())
        self.assertTrue(script.stat().st_mode & 0o100)
        subprocess.run(['bash', '-n', str(script)], check=True)
        if shutil.which('shellcheck'):
            subprocess.run(['shellcheck', str(script)], check=True)

    def test_the_command_line_takes_the_audits_arguments(self):
        for given in (['--audit-args', '--dart-define=FLAVOR=dev'], ['--audit-args=--dart-define=FLAVOR=dev']):
            subprocess.run([sys.executable, str(SKILL / 'scripts/security.py'), 'install', str(self.project), '--audit', *given], check=True, capture_output=True)
            self.assertIn('build_args=(--dart-define=FLAVOR=dev)', (self.project / security.AUDIT).read_text())

    def test_refuses_a_link_out_of_the_project(self):
        outside = self.project.parent / 'outside'
        outside.mkdir()
        (self.project / 'packages').symlink_to(outside, target_is_directory=True)
        with self.assertRaises(security.Refusal):
            self.install()
        self.assertEqual(list(outside.iterdir()), [])


class ContentTests(unittest.TestCase):
    def test_names_no_machine_person_or_project(self):
        allowed = {'security@example.com'}
        for path in ROOT.rglob('*'):
            if not path.is_file() or {'.git', 'dist', '__pycache__'} & set(path.relative_to(ROOT).parts) or path == Path(__file__).resolve():
                continue
            text = path.read_text(encoding='utf-8')
            with self.subTest(path.relative_to(ROOT).as_posix()):
                self.assertNotRegex(text, r'/Users/\w|/home/\w')
                found = set(re.findall(r'[\w.+-]+@[\w-]+\.(?:com|net|org|io|co)\b', text)) - allowed
                self.assertEqual({address for address in found if not re.search(r'@(example|reports?|bank|mail|acme)\b', address)}, set())

    def test_the_files_a_step_names_are_there(self):
        for path in (SKILL / 'SKILL.md', *(SKILL / 'references').glob('*.md')):
            for link in re.findall(r'\]\(([^)#:]+)\)', path.read_text()):
                self.assertTrue((path.parent / link).is_file(), link)

    def test_the_package_is_whole_and_clean(self):
        package = SKILL / 'assets/device_safety'
        self.assertTrue((package / 'test').is_dir())
        for name in ('.dart_tool', 'build', 'pubspec.lock'):
            self.assertFalse((package / name).exists(), name)


if __name__ == '__main__':
    unittest.main()
