---
name: add-security
description: Add device security to any Flutter app - it stops on a rooted or jailbroken phone, on an emulator, under Frida or a debugger, and when the app was modified, copied or installed from outside the stores, and shows a page that says why. Brings the device_safety package (freeRASP checks, ready-made pages in Arabic and English, router guards, test stand-ins), the Android manifest and backup settings, and an optional aegis audit that scores the result. Use when the user asks to add, set up, copy, check or update app security, device protection, root or jailbreak detection, tamper protection, RASP or freeRASP in a Flutter project.
---

# Add device security to a Flutter app

Invocation details: $ARGUMENTS

If the line above shows a placeholder instead of details, or nothing, the
details are in the user's latest message.

The steps: look, ask for what is missing, add the files, wire the Dart code,
check, hand over. Work in the user's project, not in this skill's folder. Follow
that project's AGENTS.md or CLAUDE.md where it differs, and speak the user's
language. `<skill>` below is the folder of this file. It is the same in Claude
Code (`/add-security`) and Codex (`$add-security`).

`<skill>/assets/device_safety/README.md` is the package's reference: every
option, and what stops which build. Read it before step 4.

## Rules

- **Never ask for a keystore's password or a key, and never open, print or copy
  one.** The user runs `keytool` in their own terminal and gives you the
  certificate's hash, which is not a secret.
- **Say, before adding anything, that freeRASP reports what it finds to Talsec,
  its maker**, and that the stores' privacy forms must say so. Go on only when
  the user accepts it.
- Do not guess an application id, an Apple team or which build customers get. A
  wrong id stops the app for everybody.
- Change files in the working tree only. Commit, push or publish only when the
  user says so.
- These checks make an attack harder; they do not make an app safe by
  themselves. Do not promise more.

## 1. Look

Check `git status` and keep the user's changes. Then:

```sh
python3 <skill>/scripts/security.py detect <project>
```

- `kind` is `other`: this skill does not cover it. Say so and stop, or go to the
  Flutter app inside it.
- `stop` holds what must be settled first. Show it to the user.
- `already_added` is true: go to [Updating](#updating).
- Open the files under `code`: where `main()` is, where the app's `MaterialApp`
  is, how the launch leaves the splash, and how a build for customers differs
  from one for testers.

## 2. Ask for what is missing

One message: what you found, for the user to correct, then only the questions of
`ask` that the project and the request do not answer, each with your proposal.
Say what the user sets later by themselves: the certificates' hashes.

Tell them about the two surprises before they meet them: a customers' build
opens **only when it comes from a store**, so on a phone from a computer it
stops, and testers' builds are the ones to try; and a debug build with the checks
on stops as one under a debugger, so day-to-day `flutter run` leaves them off.

## 3. Add the files

```sh
python3 <skill>/scripts/security.py install <project> --dry-run
python3 <skill>/scripts/security.py install <project>
```

It copies the package to `packages/device_safety`, adds the dependency, takes
freeRASP's spare permissions out of Android's manifest, turns Android's backup
off (`--keep-backup` leaves it) and keeps `device_safety.json` out of git. It
refuses to replace a file the project has changed: compare the two first, and use
`--replace` only when the user agrees. Settle each `look:` line it prints.

Then, in the project:

```sh
flutter pub add get_it   # only when it says so
flutter pub get
```

If the versions do not fit, read which package holds which. Prefer raising the
app's own with the user's agreement. The package itself is tried with `go_router`
16 to 18 and `get_it` 8 to 9.

## 4. Wire the Dart code

Four places, in the app's own style. The package's README has the code of each.

**Start the checks**, as early in `main()` as `WidgetsFlutterBinding` and the
registration allow, and without `await`:

```dart
registerDeviceSafety();
GetIt.instance<DeviceSafetyWatch>().start(
  DeviceSafetySettings.ofBuild(
    androidId: 'the.android.id',
    iosId: 'the.ios.id',
    isProd: isProd,
  ),
);
```

- With `injectable`, name `ExternalModule(DeviceSafetyPackageModule)` in
  `externalPackageModulesBefore` instead of calling `registerDeviceSafety()`,
  run the generator, and start the checks once the container is ready.
- `androidId` and `iosId` are what the build is signed as, letter for letter, and
  often differ from each other. With native flavors, choose them by `appFlavor`
  (`package:flutter/services.dart`).
- `isProd` is the app's own way of knowing a customers' build. Where it has
  none, add one that fails safe, so that a release somebody built without saying
  what it is has the checks on:

  ```dart
  const flavor = String.fromEnvironment('FLAVOR', defaultValue: 'prod');
  // isProd: kReleaseMode && flavor == 'prod'
  ```

  Testers' builds then get `--dart-define=FLAVOR=dev`.

**Show the page.** One of the two must be there: the page is what closes the
app, so without it a stopped app stays open.

- `DeviceSafetyCover` in `MaterialApp`'s `builder` (`MaterialApp.router` too)
  works with any navigation and touches no route. If there is a `builder`
  already, put the cover around what it returns. Choose it unless the next one
  fits.
- The `go_router` guards, when the launch goes through a splash **page** that
  decides where to go: `withDeviceSafety` around `withDeviceChecks` around the
  app's own redirect, `deviceBlockedRoute`, the gate in `refreshListenable`
  (merged with what is there), and the splash waiting for
  `GetIt.instance<DeviceSafetyGate>().settled` before it leaves. A splash path
  that only redirects would loop: use the cover.

**Warn of a rooted phone** in testers' builds: `DeviceWarning` around the first
screens (home and sign-in).

**Give it the app's look** when the user wants it: name, logo, words, colours or a
whole page of their own. Left alone it takes the app's theme and speaks Arabic
and English; an app in another language gives `texts`.

Then add a test to the app that says a hooking tool was found and expects the
page (README, "Test an app that uses it"). `AppExit` **must** be replaced by
`AppExitFake` in every test that reaches the page, or the page ends the test run.
Existing tests that start the app through `main()` need the stand-ins too.

## 5. Check

```sh
python3 <skill>/scripts/security.py check <project>
flutter analyze
flutter test
```

`missing` must be empty. Judge each `look` line yourself and say what you decided.
Then prove it on a device when the machine has one, with release builds:

1. A testers' build opens as usual.
2. A customers' build put on from the computer shows the page and closes after 10
   seconds.

For trying it out, `device_safety.json` may hold the debug certificate's hash
(password `android`, known to everybody) and an address of the user's:

```sh
keytool -exportcert -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | openssl dgst -sha256 -binary | openssl base64
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=FLAVOR=dev --dart-define-from-file=device_safety.json
```

Use an emulator only if you started it or the user offers it. When something
does not work, see [references/problems.md](references/problems.md).

To score it with aegis, which tries root, Frida and a repackaged copy on the real
build, follow [references/measure.md](references/measure.md). Offer it; it takes
some minutes and tools of its own.

## 6. Hand over

Tell the user, in order:

1. **What was added**, what you tried and what you did not. Checks on a real
   phone and from the stores are theirs.
2. **The values**: copy `device_safety.example.json` to `device_safety.json` and
   fill it in. Each release certificate's hash comes from the command in the
   package's README, in their own terminal. An app on Google Play needs **two**:
   the upload key's and Google's own (Play Console → App signing). With Google's
   missing, every customer's app stops as modified.
3. **How each build is made**: the build command with
   `--dart-define-from-file=device_safety.json`. If the project publishes from
   CI, its builds need the values too; with the `add-cicd` skill, add
   `device_safety.json` to `secret_files` and that argument to `build_args` in
   `.github/cicd.json`.
4. **Before customers get it**: say in both stores' privacy forms that security
   reports go to Talsec, and install the first version from the store itself, on
   a real phone, before opening it to everybody.

## Updating

With the package there already, run `check` first and tell the user what it finds.
To bring the package up to this skill's version, look at what the project changed
in `packages/device_safety` (`install --dry-run --replace` lists the files that
differ), keep what was changed on purpose, then `install --replace` and step 5.
