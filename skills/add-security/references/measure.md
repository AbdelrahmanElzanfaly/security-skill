# Score it with aegis

[aegis](https://pub.dev/packages/aegis) reads the source and the built app
against OWASP's mobile standard, then tries the app on two emulators of its own:
rooted, with Frida, and repackaged under another key. It is Android here; its
iPhone checks are described in its own help.

## Once on a machine

The user agrees first: it downloads tools and emulator images.

```sh
dart pub global activate aegis
aegis setup --android
```

## Once in a project

```sh
python3 <skill>/scripts/security.py install <project> --audit --audit-args "--dart-define=FLAVOR=dev"
aegis init
```

`--audit-args` is what a **testers'** build is given, native flavor included
(`--flavor dev`). A build that is for customers and for the audit at once does
not open. `aegis init` asks for the kind of app; `banking` is the strictest.

An app that silences its log in a release build must let the lines that begin
with `auditLogTag` through when `DEVICE_SECURITY_AUDIT` is on: they are how aegis
knows that the app stopped by itself. Without them its three tries count as not
stopped.

## Each time

```sh
./scripts/security_audit.sh
```

Three to five minutes. It builds the app, starts both emulators on an adb server
of their own, and opens `build/aegis-report.html`. It signs with
`android/key.properties` when there is one; its password goes to `keytool` alone.
Without it, the debug key is used and aegis reports that as a finding.

Tell the user the score, whether root, Frida and the repackaged copy were each
**blocked**, and what is open, the highest first. Fix a finding when the user asks
for it, not to raise a number. The audit build in `build/security-audit/` is never
given to anybody.
