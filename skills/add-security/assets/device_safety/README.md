# device_safety

Stops an app that runs somewhere it cannot trust: under a hooking tool or a
debugger, modified, or on an unsafe phone. It comes with the page that says so
and the router's guard that keeps the app on it.

The checks are [freeRASP](https://pub.dev/packages/freerasp)'s, native code on
both platforms, which **reports what it finds to Talsec, its maker**. On
Android the package also looks for Frida itself, every 2 seconds.

| Found | The build customers get | Any other build with the checks |
|---|---|---|
| A hooking tool, a modified app, a debugger | stops, closes after 2 s | the same |
| The app's data copied from another phone | stops, closes after 10 s | the same |
| An Android build that is not obfuscated | stops, closes after 10 s | the same |
| Checks that did not start, or did not finish in time | stops, closes after 10 s | the same |
| A rooted or jailbroken phone | stops, closes after 10 s | warns once in each run |
| An emulator, or an app from outside the stores | stops, closes after 10 s | nothing |

A weak network alone does not stop it.

## Add it to an app

Copy this folder to the app's `packages/`, then:

### 1. The dependency

```yaml
dependencies:
  device_safety:
    path: packages/device_safety
```

It needs Android `minSdk` 23 and iOS 15 or later, and the app's Material
widgets come from `material_ui`.

### 2. Register it and start the checks

As early in `main()` as it can be, and **not waited for**:

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerDeviceSafety();

  GetIt.instance<DeviceSafetyWatch>().start(
    DeviceSafetySettings.ofBuild(
      androidId: 'com.example.app',
      iosId: 'com.example.app',
      isProd: isProd, // the build customers get
    ),
  );
  runApp(const MyApp());
}
```

An app that uses `injectable` names the module instead of calling
`registerDeviceSafety()`:

```dart
@InjectableInit(
  externalPackageModulesBefore: [ExternalModule(DeviceSafetyPackageModule)],
)
```

The checks run in the `isProd` build by themselves (`isOnByDefault` says
otherwise). `--dart-define=DEVICE_SECURITY=true` turns them on in any other.

### 3. Show the page

**With `go_router`.** The guard goes around the app's own redirect. The app's
splash is the only path it is told:

```dart
final router = GoRouter(
  initialLocation: '/splash',
  refreshListenable: GetIt.instance<DeviceSafetyGate>(),
  redirect: withDeviceSafety(
    splash: '/splash',
    guard: withDeviceChecks(splash: '/splash', guard: mySignInGuard),
  ),
  routes: [
    deviceBlockedRoute(appName: 'My app'),
    // the app's own routes
  ],
);
```

`withDeviceChecks` keeps a launch by a link on the splash until the checks
have had their say. The splash waits for them too, before it sends the launch
on:

```dart
await GetIt.instance<DeviceSafetyGate>().settled;
```

An app that also merges other listenables uses
`Listenable.merge([gate, session])`.

**Without a router**, or to leave it alone:

```dart
MaterialApp(
  builder: (context, child) => DeviceSafetyCover(
    appName: 'My app',
    logo: const MyLogo(),
    child: child,
  ),
)
```

It shows the logo (or a `splash` of the app's) until the checks have had their
say.

> One of the two must be there. The page is what closes the app: without it,
> a stopped app stays open.

### 4. Warn of a rooted phone

Only builds that do not stop for one need it. Wrap the screens it may open
over, such as Home and sign-in:

```dart
DeviceWarning(appName: 'My app', child: const HomePage())
```

It opens once in each run. `showDeviceWarning(context, appName: ...)` opens it
at any other time.

### 5. What the build gives

Each is a `--dart-define`. None of them is kept in the source.

| Value | What it is |
|---|---|
| `DEVICE_SECURITY` | `true` turns the checks on in a build that is not `isProd` |
| `DEVICE_SECURITY_MAIL` | The address Talsec sends its reports to. Required |
| `DEVICE_SECURITY_IOS_TEAM` | The Apple team the app is signed with. Required on iOS |
| `DEVICE_SECURITY_ANDROID_CERTS` | The SHA-256 of each certificate the Android app may be signed with, in Base64, with commas between. Without it a repackaged app is not told |
| `DEVICE_SECURITY_AUDIT` | `true` for a security audit alone, never in a build anybody else gets |

A build with the checks on that lacks a required one **does not open**, and
its error names what is missing.

A certificate's hash:

```bash
keytool -exportcert -keystore <keystore> -alias <alias> | openssl dgst -sha256 -binary | openssl base64
```

An app on Google Play needs two: the upload key's, and Google's own (Play
Console → **App signing**), which is what customers' phones see. Google shows
it in hex; `echo "<hex, without the colons>" | xxd -r -p | base64` turns it.

### 6. Android's manifest

freeRASP asks for more than these checks use. Take the rest out in
`android/app/src/main/AndroidManifest.xml`, with
`xmlns:tools="http://schemas.android.com/tools"` on `<manifest>`:

```xml
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" tools:node="remove"/>
<uses-permission android:name="com.google.android.providers.gsf.permission.READ_GSERVICES" tools:node="remove"/>
<queries>
    <intent tools:node="remove"><action android:name="android.provider.Telephony.SMS_RECEIVED"/></intent>
    <intent tools:node="remove"><action android:name="android.provider.Telephony.SMS_DELIVER"/></intent>
    <intent tools:node="remove"><action android:name="android.intent.action.NEW_OUTGOING_CALL"/></intent>
    <intent tools:node="remove"><action android:name="android.intent.action.SENDTO"/><data android:scheme="sms"/></intent>
</queries>
```

Turn Android's backup off too. With it on, the app's data can be restored on
another phone, where it can read as copied and stop the app. On
`<application>`, `allowBackup` is for before Android 12 and the rules for since:

```xml
<application
    android:allowBackup="false"
    android:dataExtractionRules="@xml/data_extraction_rules">
```

`android/app/src/main/res/xml/data_extraction_rules.xml`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="root" path="."/>
        <exclude domain="file" path="."/>
        <exclude domain="database" path="."/>
        <exclude domain="sharedpref" path="."/>
        <exclude domain="external" path="."/>
        <exclude domain="device_root" path="."/>
        <exclude domain="device_file" path="."/>
        <exclude domain="device_database" path="."/>
        <exclude domain="device_sharedpref" path="."/>
    </cloud-backup>
    <device-transfer>
        <exclude domain="root" path="."/>
        <exclude domain="file" path="."/>
        <exclude domain="database" path="."/>
        <exclude domain="sharedpref" path="."/>
        <exclude domain="external" path="."/>
        <exclude domain="device_root" path="."/>
        <exclude domain="device_file" path="."/>
        <exclude domain="device_database" path="."/>
        <exclude domain="device_sharedpref" path="."/>
    </device-transfer>
</data-extraction-rules>
```

The release build must be obfuscated by R8 (`isMinifyEnabled = true`), or the
app stops as not protected.

## Change how it looks

Left alone, the pages take the app's theme: its colours, its font and its dark
mode. The words come in Arabic and in English. Everything below goes to
`deviceBlockedRoute`, `DeviceSafetyCover` or `DeviceBlockedPage`, and `style`
and `texts` to `DeviceWarning` too.

| Option | What it changes |
|---|---|
| `appName` | The name in the ready-made words |
| `logo` | A widget above the mark |
| `texts` | Any line, for each threat |
| `style` | The mark, the colours, the backdrop, each line (below) |
| `footer` | A widget under the last line, such as how to reach support |
| `showReason`, `showClosing` | Whether it names the check, and says that it closes |
| `blockedBuilder` | The whole page |

```dart
deviceBlockedRoute(
  appName: 'My app',
  logo: const MyLogo(),
  texts: (threat, defaults) => switch (threat) {
    DeviceThreat.rooted => defaults.copyWith(title: 'This phone is not safe'),
    _ => defaults,
  },
  style: const DeviceSafetyStyle(
    icon: Icons.lock_outline,
    iconColor: Colors.white,
    iconBackground: Colors.indigo,
    titleStyle: TextStyle(color: Colors.indigo),
  ),
)
```

`DeviceSafetyStyle`:

| | |
|---|---|
| `background`, `backdrop` | The page's colour, and a picture, a gradient or a widget over it |
| `maxWidth`, `padding` | The column's width and the space around it |
| `icon`, `iconColor`, `iconBackground` | The mark and its disc |
| `titleStyle`, `bodyStyle`, `closingStyle`, `reasonStyle` | Each line. Only what is given changes: a colour alone leaves the size |
| `warningBackground`, `warningPadding` | The warning's sheet |
| `warningIcon`, `warningIconColor`, `warningIconBackground` | The warning's mark |
| `warningTitleStyle`, `warningBodyStyle` | The warning's lines |
| `warningSheet`, `warningButton` | The app's own sheet and button |

A backdrop:

```dart
DeviceSafetyStyle(
  backdrop: ({required child}) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Colors.indigo, Colors.black]),
    ),
    child: child,
  ),
)
```

To say it once for every page, for light and for dark, put the style in the
app's theme:

```dart
ThemeData(extensions: const [DeviceSafetyStyle(iconColor: Colors.red)])
```

A page of the app's own:

```dart
deviceBlockedRoute(
  appName: 'My app',
  blockedBuilder: (context, details) => MyBlockedPage(
    title: details.texts.title,
    reason: details.texts.reason,
  ),
)
```

It cannot be left and the app closes all the same: both are done around it.
The warning has `warningBuilder`, which is given `details.close`.

An app in a language other than Arabic and English gives its own `texts`;
otherwise they are in English.

## Test an app that uses it

`package:device_safety/testing.dart` has stand-ins for what reaches the phone:
`DeviceSafetySourceFake` (finds what the test says), `FridaWatchFake` and
`AppExitFake`. A test that reaches the blocked page **must** replace `AppExit`,
or the page ends the test run:

```dart
GetIt.instance.registerSingleton<AppExit>(AppExitFake());
```

## Try it and measure it

Use a **release** build: a debug one is stopped, as one under a debugger. On an
emulator `adb root` with `setenforce 0` reads as a rooted phone, a running
`frida-server` as a hooking tool, and a hash in `DEVICE_SECURITY_ANDROID_CERTS`
that is not the signing certificate's as a modified app.

[aegis](https://pub.dev/packages/aegis) scores the built app and tries root,
Frida and a repackaged copy on it. Build it with `DEVICE_SECURITY=true` and
`DEVICE_SECURITY_AUDIT=true`: such a build stops on a rooted phone, stays on
that page for a minute, and writes what it stopped for in the log
(`AegisProbe: root blocked`), which is where aegis reads it. An app that
silences its log in a release build lets the lines that begin with
`auditLogTag` through, in that build alone. With both `isProd` and the audit on,
the app does not open.

## What is where

| Folder | What it holds |
|---|---|
| `lib/src/checks/` | The checks, what the app stops for, and its exit |
| `lib/src/ui/` | The blocked page, the warning, their words and style, the cover |
| `lib/src/router/` | The guards and the page's route |
| `lib/src/di/` | What it registers |
| `lib/testing.dart` | The stand-ins for tests |
