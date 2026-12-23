# add-security

A skill for Claude Code and Codex that adds device security to any Flutter app.
Open a session in the project and run `/add-security` (`$add-security` in Codex).
It looks at the project, tells you what it needs, and once you answer adds the
protection, wires it and checks it.

## What the app gets

| Found | The build customers get | Testers' builds |
|---|---|---|
| A hooking tool such as Frida, a modified app, a debugger | stops, closes after 2 s | the same |
| The app's data copied from another phone | stops, closes after 10 s | the same |
| An Android build that is not obfuscated | stops, closes after 10 s | the same |
| Checks that did not start, or did not finish in time | stops, closes after 10 s | the same |
| A rooted or jailbroken phone | stops, closes after 10 s | warns once in each run |
| An emulator, or an app from outside the stores | stops, closes after 10 s | nothing |

With it come:

- The page that says why the app stopped, and the warning of a rooted phone, in
  Arabic and English, in the app's own colours. The name, logo, words, colours
  or the whole page can be changed.
- A cover for an app with any navigation, and guards for one with `go_router`.
- Android's manifest without the permissions the checks do not use, and with the
  backup off.
- Stand-ins to test it without a phone.
- An optional audit with [aegis](https://pub.dev/packages/aegis), which scores
  the app and tries root, Frida and a repackaged copy on it.

The checks are [freeRASP](https://pub.dev/packages/freerasp)'s, which **reports
what it finds to Talsec, its maker**. The skill asks before it adds them, and the
stores' privacy forms must say so. They make an attack harder; they do not make
an app safe by themselves.

## How it works

The skill is instructions for the agent plus a script that does the exact work:

1. **Look.** `security.py detect` reads the project: its identifiers, native
   flavors, Android and iOS versions, router, dependency injection, and what
   stands in the way.
2. **Ask.** One message with what it found and what only you know.
3. **Add.** `security.py install` copies the package to `packages/device_safety`
   and edits `pubspec.yaml`, Android's manifest and `.gitignore`. A file you
   changed is never replaced without your agreement.
4. **Wire.** The agent starts the checks in `main()`, shows the page and adds a
   test, in the app's own style.
5. **Check.** `security.py check` says what is in place and what is missing.
6. **Hand over.** The values each build needs, and what to do before customers
   get it.

It never commits, pushes or publishes unless you say so, and never asks for a key
or a password.

## Install

Requirements: Python 3.9+, Git, and Claude Code or Codex.

```sh
gh repo clone AbdelrahmanElzanfaly/security-skill
cd security-skill
python3 install.py --user                # Claude Code: ~/.claude/skills/
python3 install.py --user --tool codex   # Codex: ~/.agents/skills/
```

Into one project only, shared through its own repository:

```sh
python3 install.py --project /path/to/project                # .claude/skills/
python3 install.py --project /path/to/project --tool codex   # .agents/skills/
```

## Use it

In a new session, in the project's folder, not in this repository:

```text
/add-security
/add-security customers get the prod flavor, reports go to our security address
/add-security and score it with aegis
/add-security check what is missing
```

## What a project needs

- Flutter with Android `minSdk` 23 and iOS 15 or later. Apps that take Material
  from `material_ui` and older ones that take it from `package:flutter/material.dart`
  both work, with `go_router` 16 to 18 and `get_it` 8 to 9.
- An address for Talsec's reports, the Apple team, and the hash of each
  certificate that signs the Android app: the upload key's and Google Play's own.
- Customers who install from the App Store or Google Play. A customers' build
  given as a file stops.

## Update

```sh
git pull --ff-only
python3 install.py --user --replace
python3 install.py --user --tool codex --replace
```

An identical installation is left untouched. A different one is refused unless
`--replace` is given, and is then backed up under `skills-backups/` beside the
skills folder. To bring a project up to date, run the skill in it again.

`python3 package_skills.py` writes `dist/add-security.zip` for a manual
installation.

## Maintenance

`python3 -m unittest discover -s tests -v`. The rest is in
[AGENTS.md](AGENTS.md).
