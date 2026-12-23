# Maintaining the add-security skill

This repository distributes one skill, `add-security`, for Claude Code and Codex.
It is not an application. Write instructions, docs and reports in English. Work
on main unless the user asks otherwise, and push only when asked.

The skill serves any Flutter app. Nothing in it may name a project, a company or
a person, or hold a key, a password or a real address. No step may ask for, read
or print a secret.

`skills/add-security/assets/device_safety/` is the package, whole, with its
tests; a project gets it without them. It is developed in the app it comes from.
To take a newer version, copy it over this one and keep these differences:

- `pubspec.yaml`: `get_it: ">=8.2.0 <10.0.0"` and `go_router: ">=16.0.0 <19.0.0"`.
- `README.md`: the part that turns Android's backup off.
- `test/checks/device_safety_settings_test.dart`: the address names no project.

After any change:

```sh
python3 -m unittest discover -s tests -v
```

After a change to the package, also run `flutter analyze` and `flutter test` on a
**copy** of it (a build leaves files that the installer would copy), once as it
is, and once with `package:flutter/material.dart` in place of `material_ui`,
`go_router` 16.3.0 and `get_it` 8.2.0. After a change to the script or the steps,
follow the skill in a new `flutter create` app and run its release build on an
emulator. Test installation only in temporary locations, never in the user's own
Claude or Codex folders. Do not claim a real phone, a store or a live Codex run
from these checks.
