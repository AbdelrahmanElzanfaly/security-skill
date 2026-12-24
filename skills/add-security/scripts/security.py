#!/usr/bin/env python3
"""Looks at a Flutter project, adds the device_safety package to it, and says
what is still missing.

    security.py detect <project>               what the project is, what stands
                                               in the way and what to ask
    security.py install <project> [--dry-run]  copies the package, and edits
            [--replace]                        pubspec.yaml, Android's manifest
            [--material auto|material_ui|flutter]           and .gitignore;
            [--keep-backup]                    leaves Android's backup as it is
            [--audit] [--audit-args "..."]     adds scripts/security_audit.sh
    security.py check <project>                what is in place and what is not

It changes files in the project's folder only: it commits and pushes nothing,
writes no Dart code of the app, and reads no key.
"""

import argparse
import json
import re
import shlex
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True  # nothing is left in the skill's own folder
ASSETS = Path(__file__).resolve().parents[1] / "assets"
PACKAGE = "packages/device_safety"
MANIFEST = "android/app/src/main/AndroidManifest.xml"
RULES = "android/app/src/main/res/xml/data_extraction_rules.xml"
VALUES = "device_safety.json"
EXAMPLE = "device_safety.example.json"
AUDIT = "scripts/security_audit.sh"
NEW_MATERIAL = "package:material_ui/material_ui.dart"
OLD_MATERIAL = "package:flutter/material.dart"
# Everything of the app's that Android could carry to another phone. The device_
# ones are what it opens before the phone is unlocked.
DOMAINS = ("root", "file", "database", "sharedpref", "external", "device_root", "device_file", "device_database", "device_sharedpref")
MIN_SDK, MIN_IOS = 23, 15
TOOLS = 'xmlns:tools="http://schemas.android.com/tools"'
# What freeRASP asks for and these checks do not use.
PERMISSIONS = (
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "com.google.android.providers.gsf.permission.READ_GSERVICES",
)
QUERIES = (
    ("android.provider.Telephony.SMS_RECEIVED", ""),
    ("android.provider.Telephony.SMS_DELIVER", ""),
    ("android.intent.action.NEW_OUTGOING_CALL", ""),
    ("android.intent.action.SENDTO", '<data android:scheme="sms"/>'),
)


class Refusal(Exception):
    """Why nothing was done."""


def run(project, *command):
    """The command's output, or None when it fails or is not installed."""
    try:
        result = subprocess.run(command, cwd=project, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return result.stdout.strip() if result.returncode == 0 else None


def read(path):
    return path.read_text(encoding="utf-8", errors="replace") if path.is_file() else ""


def without_comments(code):
    """Gradle or Dart code without its comments. An address keeps its `//`."""
    return re.sub(r"/\*.*?\*/|(?<!:)//[^\n]*", "", code, flags=re.S)


def dart_sources(project):
    """The app's own Dart code by path, without comments and generated files."""
    return {
        path.relative_to(project).as_posix(): without_comments(read(path))
        for path in sorted((project / "lib").rglob("*.dart"))
        if not re.search(r"\.(g|freezed|gr|mocks)\.dart$", path.name)
    }


# What the native projects say.

def gradle_text(project):
    for name in ("build.gradle.kts", "build.gradle"):
        if (project / "android/app" / name).is_file():
            return without_comments(read(project / "android/app" / name))
    return ""


def block(text, name):
    """What is between the braces of the first block of that name."""
    start = re.search(rf"\b{name}\s*\{{", text)
    if not start:
        return ""
    depth = 1
    for index in range(start.end(), len(text)):
        depth += {"{": 1, "}": -1}.get(text[index], 0)
        if depth == 0:
            return text[start.end():index]
    return ""


def android_ids(gradle):
    """Application ids by native flavor; "" is the app without one."""
    identifier = re.search(r"\bapplicationId\s*=?\s*[\"']([^\"']+)", block(gradle, "defaultConfig"))
    base = identifier.group(1) if identifier else None
    flavors = {}
    inner = block(gradle, "productFlavors")
    for match in re.finditer(r"(?:(?:create|register)\(\s*[\"'](\w+)[\"']\s*\)|^\s*(\w+))\s*\{", inner, flags=re.M):
        name = match.group(1) or match.group(2)
        body = block(inner[match.start():], r"(?:create|register)\(\s*[\"']" + name + r"[\"']\s*\)" if match.group(1) else name)
        own = re.search(r"\bapplicationId\s*=?\s*[\"']([^\"']+)", body)
        suffix = re.search(r"\bapplicationIdSuffix\s*=?\s*[\"']([^\"']+)", body)
        flavors[name] = own.group(1) if own else (base + suffix.group(1) if base and suffix else base)
    return {name: value for name, value in (flavors or {"": base}).items() if value}


def ios_ids(pbxproj):
    """Bundle ids by native flavor, from the Release configurations."""
    found = {}
    for settings, name in re.findall(
        r"isa = XCBuildConfiguration;.*?buildSettings = \{(.*?)\n\t\t\t\};\s*name = \"?([^\";]+)\"?;", pbxproj, flags=re.S
    ):
        identifier = re.search(r"PRODUCT_BUNDLE_IDENTIFIER = \"?([^\";]+)\"?;", settings)
        if not identifier or "Tests" in identifier.group(1) or not re.match(r"Release(-|$)", name):
            continue
        flavor = name[len("Release-"):]
        # An extension's identifier starts with the app's: the app's is shorter.
        if flavor not in found or len(identifier.group(1)) < len(found[flavor]):
            found[flavor] = identifier.group(1)
    return {name: value for name, value in found.items() if name} or found


def native_facts(project):
    gradle = gradle_text(project)
    pbxproj = read(project / "ios/Runner.xcodeproj/project.pbxproj")
    release = block(block(gradle, "buildTypes"), r"(?:release|getByName\(\s*[\"']release[\"']\s*\)|named\(\s*[\"']release[\"']\s*\))")
    minify = re.search(r"\b(?:isMinifyEnabled|minifyEnabled)\s*=?\s*(true|false)", release)
    sdk = re.search(r"\bminSdk(?:Version)?\s*=?\s*\(?\s*(\d+)", gradle)
    return {
        "android_ids": android_ids(gradle),
        "ios_ids": ios_ids(pbxproj) if pbxproj else {},
        # Flutter turns R8 on in a release build when the app says nothing.
        "r8": minify.group(1) == "true" if minify else True,
        "min_sdk": int(sdk.group(1)) if sdk else None,
        "ios_target": min((float(value) for value in re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+?)(?:\.\d+)?;", pbxproj)), default=None),
        "apple_teams": sorted(set(re.findall(r"DEVELOPMENT_TEAM = \"?([A-Z0-9]{10})\"?;", pbxproj))),
    }


# What the app's own code says.

def has_dependency(pubspec, name):
    section = re.search(r"^dependencies:[^\n]*\n((?:[ \t#][^\n]*\n|\n)*)", pubspec + "\n", flags=re.M)
    return bool(section and re.search(rf"^  {name}:", section.group(1), flags=re.M))


def material_of(sources):
    """Which Material library the app's own MaterialApp comes from."""
    apps = [code for code in sources.values() if re.search(r"\bMaterialApp(\.router)?\(", code)]
    for group in (apps, list(sources.values())):
        new = sum(NEW_MATERIAL in code for code in group)
        old = sum(OLD_MATERIAL in code for code in group)
        if new or old:
            return "material_ui" if new >= old else "flutter"
    return "material_ui"


def files_with(sources, pattern):
    return [path for path, code in sources.items() if re.search(pattern, code)]


def detect(project):
    pubspec = read(project / "pubspec.yaml")
    is_app = re.search(r"^\s+sdk:\s*flutter\s*$", pubspec, flags=re.M) and any((project / name).is_dir() for name in ("android", "ios"))
    if not is_app:
        report = {"project": str(project), "kind": "other", "stop": ["This is not a Flutter app: the checks have nothing to run in."]}
        inner = [path.parent.relative_to(project).as_posix() for path in sorted(project.glob("*/pubspec.yaml"))]
        if inner:
            report["flutter_projects_inside"] = inner
        return report

    sources = dart_sources(project)
    code = "\n".join(sources.values())
    native = native_facts(project)
    stop, notes, ask = [], [], []
    already = (project / PACKAGE).is_dir() or has_dependency(pubspec, "device_safety")

    if not already and (has_dependency(pubspec, "freerasp") or re.search(r"\bTalsec(Config)?\b", code)):
        stop.append("The app has freeRASP checks of its own already. Two sets would fight over the same listener: agree with the user to replace them, or leave them.")
    identifiers = {**{f"Android {k}".strip(): v for k, v in native["android_ids"].items()}, **{f"iOS {k}".strip(): v for k, v in native["ios_ids"].items()}}
    for name, value in identifiers.items():
        if value.startswith("com.example"):
            notes.append(f"{name}: {value} is a placeholder the stores refuse. Whoever changes it later must change it in the settings too, or the app stops as modified.")
        if "$" in value:
            notes.append(f"{name}: {value} holds a build variable. The settings need the identifier it becomes.")
    if native["min_sdk"] and native["min_sdk"] < MIN_SDK:
        stop.append(f"Android's minSdk is {native['min_sdk']}: the checks need {MIN_SDK}. Raising it drops older phones, so ask first.")
    if native["ios_target"] and native["ios_target"] < MIN_IOS:
        stop.append(f"iOS's deployment target is {native['ios_target']:g}: the checks need {MIN_IOS}. Raising it drops older phones, so ask first.")
    if not native["r8"]:
        stop.append("R8 is off in the Android release build: every build with the checks would stop as not protected. Turn it on and test the release.")
    if not files_with(sources, r"\bMaterialApp(\.router)?\("):
        notes.append("No MaterialApp in lib/: the ready-made pages need Material above them. Find where the app is built.")
    if material_of(sources) == "flutter":
        notes.append(f"The app takes Material from {OLD_MATERIAL}: install gives the package's copy the same import, so that it finds the app's theme.")

    router = files_with(sources, r"\bGoRouter\(")
    if router:
        ask.append("The app has go_router. Use its guards when the launch goes through a splash page of the app's own; otherwise DeviceSafetyCover. Decide it from the code.")
    prod = sorted(set(re.findall(r"fromEnvironment\(\s*['\"]([^'\"]+)", code)))
    ask += [
        "Which build do customers get, and how does the code know it? (isProd)",
        "Where should Talsec, the maker of freeRASP, send its reports, and does the user agree that it receives them?",
        "Is the app given to anybody from outside the stores? Such a customer build stops.",
        "May Android's backup be turned off? Data restored on another phone can read as copied.",
    ]
    if native["ios_ids"]:
        ask.append("Which Apple team signs the iOS app? " + (f"The project says {', '.join(native['apple_teams'])}." if native["apple_teams"] else "The project does not say."))
    package = re.search(r"^name:\s*(\S+)", pubspec, flags=re.M)
    label = re.search(r"android:label=\"([^\"@$]+)\"", read(project / MANIFEST))
    return {
        "project": str(project),
        "kind": "flutter",
        "already_added": already,
        "name": label.group(1) if label else package.group(1) if package else project.name,
        "material": material_of(sources),
        "uses": [name for name in ("get_it", "injectable", "go_router", "freerasp") if has_dependency(pubspec, name)],
        **native,
        "code": {
            "main": files_with(sources, r"\brunApp\("),
            "material_app": files_with(sources, r"\bMaterialApp(\.router)?\("),
            "go_router": router,
            "injectable": files_with(sources, r"@InjectableInit\b"),
            "splash": [path for path in files_with(sources, r"\bextends State(less|ful)Widget\b") if "splash" in path.lower()] or files_with(sources, r"['\"]/splash"),
        },
        "customer_build_clues": {
            "dart_defines": prod,
            "native_flavors": sorted({name for name in (*native["android_ids"], *native["ios_ids"]) if name}),
            "entry_points": sorted(path.name for path in (project / "lib").glob("main_*.dart")),
        },
        "stop": stop,
        "notes": notes,
        "ask": ask,
    }


# What is written.

def package_files(material):
    """The package as a project gets it: without its own tests, and with the
    Material library the app has."""
    source = ASSETS / "device_safety"
    files = {}
    for path in sorted(source.rglob("*")):
        relative = path.relative_to(source)
        if not path.is_file() or relative.parts[0] in ("test", "build", ".dart_tool") or path.name in (".DS_Store", "pubspec.lock", "analysis_options.yaml"):
            continue
        text = path.read_text(encoding="utf-8")
        if material == "flutter":
            if path.suffix == ".dart":
                text = text.replace(NEW_MATERIAL, OLD_MATERIAL)
            elif path.name == "pubspec.yaml":
                text = re.sub(r"^  material_ui:.*\n", "", text, flags=re.M)
        files[f"{PACKAGE}/{relative.as_posix()}"] = text
    # Options of its own, so that the app's rules do not judge it.
    options = "analyzer:\n  exclude:\n    - build/**\n"
    if material == "flutter":
        options += "  errors:\n    # The app takes Material from Flutter, and so does its package.\n    deprecated_member_use: ignore\n"
    files[f"{PACKAGE}/analysis_options.yaml"] = options
    return files


def blank_comments(xml):
    """The same text with every comment blanked, so places in it still match."""
    return re.sub(r"<!--.*?-->", lambda match: re.sub(r"[^\n]", " ", match.group()), xml, flags=re.S)


def patch_manifest(xml, backup_off=True):
    """The manifest as it should be, and what is left for someone to look at."""
    notes = []
    removed = r"tools:node\s*=\s*\"remove(?:All)?\""
    opening = re.search(r"<manifest\b[^>]*>", blank_comments(xml))
    if not opening or not re.search(r"<application\b[^>]*>", blank_comments(xml)):
        raise Refusal(f"{MANIFEST} has no <manifest> or <application>.")

    # From the end of the file to its start, so earlier places stay right.
    blank = blank_comments(xml)
    missing = []
    queries = "\n".join(re.findall(r"<queries\b[^>]*>(.*?)</queries>", blank, flags=re.S))
    intents = re.findall(r"<intent\b[^>]*>.*?</intent>", queries, flags=re.S)
    for action, data in QUERIES:
        same = [intent for intent in intents if f'"{action}"' in intent and (not data or re.search(r'scheme\s*=\s*"sms"', intent))]
        if any(re.search(removed, intent) for intent in same):
            continue
        if same:
            notes.append(f"The app itself asks about {action} in <queries>: left as it is.")
            continue
        missing.append(f'<intent tools:node="remove"><action android:name="{action}"/>{data}</intent>')
    if missing:
        lines = "".join(f"\n        {line}" for line in missing)
        place = re.search(r"<queries\b[^>/]*>", blank)
        if place:
            xml = xml[:place.end()] + lines + xml[place.end():]
        else:
            end = blank.rindex("</manifest>")
            xml = xml[:end].rstrip() + f"\n\n    <queries>{lines}\n    </queries>\n" + xml[end:]

    if backup_off:
        application = re.search(r"<application\b[^>]*>", blank_comments(xml))
        tag = xml[application.start():application.end()]
        backup = re.search(r"android:allowBackup\s*=\s*\"([^\"]*)\"", tag)
        rules = re.search(r"android:dataExtractionRules\s*=\s*\"([^\"]*)\"", tag)
        new = tag
        if rules is None:
            new = new.replace("<application", '<application\n        android:dataExtractionRules="@xml/data_extraction_rules"', 1)
        elif rules.group(1) != "@xml/data_extraction_rules":
            notes.append(f"The app has backup rules of its own ({rules.group(1)}): see that they leave its data out of a move to a new phone.")
        if backup is None:
            new = new.replace("<application", '<application\n        android:allowBackup="false"', 1)
        elif backup.group(1) != "false":
            new = new.replace(backup.group(), 'android:allowBackup="false"', 1)
        xml = xml[:application.start()] + new + xml[application.end():]

    opening = re.search(r"<manifest\b[^>]*>", blank_comments(xml))
    declared = re.findall(r"<uses-permission\b[^>]*>", blank_comments(xml))
    missing = []
    for permission in PERMISSIONS:
        same = [line for line in declared if f'"{permission}"' in line]
        if any(re.search(removed, line) for line in same):
            continue
        if same:
            notes.append(f"The app itself asks for {permission}: left as it is.")
            continue
        missing.append(f'\n    <uses-permission android:name="{permission}" tools:node="remove"/>')
    xml = xml[:opening.end()] + "".join(missing) + xml[opening.end():]
    if "xmlns:tools" not in opening.group():
        end = opening.end() - 1
        xml = xml[:end] + f"\n    {TOOLS}" + xml[end:]
    return xml, notes


def rules_gaps(xml):
    """What the backup rules leave in a backup or in a move to a new phone."""
    gaps = []
    for section in ("cloud-backup", "device-transfer"):
        inside = "".join(re.findall(rf"<{section}\b[^>]*>(.*?)</{section}>", blank_comments(xml), flags=re.S))
        excluded = {
            domain.group(1) for tag in re.findall(r"<exclude\b[^>]*>", inside)
            if (domain := re.search(r'domain\s*=\s*"(\w+)"', tag)) and re.search(r'path\s*=\s*"\."', tag)
        }
        left = [domain for domain in DOMAINS if domain not in excluded]
        if left:
            gaps.append(f"{section}: {', '.join(left)}")
    return gaps


def patch_pubspec(pubspec):
    if has_dependency(pubspec, "device_safety"):
        return pubspec
    changed, count = re.subn(r"^dependencies:[ \t]*(#[^\n]*)?\n", lambda match: match.group() + f"  device_safety:\n    path: {PACKAGE}\n", pubspec, count=1, flags=re.M)
    if not count:
        raise Refusal("pubspec.yaml has no dependencies.")
    return changed


def audit_script(arguments):
    try:
        words = shlex.split(arguments)
    except ValueError as error:
        raise Refusal(f"--audit-args: {error}") from error
    return read(ASSETS / "project/security_audit.sh").replace("@BUILD_ARGS@", " ".join(shlex.quote(word) for word in words))


def plan(project, material="auto", backup_off=True, audit=False, audit_args=""):
    """Every file the project gets, by its path, and what to look at."""
    if detect(project)["kind"] != "flutter":
        raise Refusal("This is not a Flutter app.")
    if material == "auto":
        material = material_of(dart_sources(project))
    own = package_files(material)
    edited = {"pubspec.yaml": patch_pubspec(read(project / "pubspec.yaml"))}
    notes = []
    ignore = read(project / ".gitignore")
    if not re.search(rf"^/?{re.escape(VALUES)}\s*$", ignore, flags=re.M):
        edited[".gitignore"] = ignore + ("" if not ignore or ignore.endswith("\n") else "\n") + f"\n# The device checks' values. {EXAMPLE} says what is in it.\n/{VALUES}\n"
    if (project / MANIFEST).is_file():
        edited[MANIFEST], notes = patch_manifest(read(project / MANIFEST), backup_off)
        if backup_off and '"@xml/data_extraction_rules"' in edited[MANIFEST]:
            if (project / RULES).is_file():
                gaps = rules_gaps(read(project / RULES))
                if gaps:
                    notes.append(f"{RULES} is the project's own and does not exclude everything ({'; '.join(gaps)}). Add what is missing, unless it was left on purpose.")
            else:
                own[RULES] = read(ASSETS / "project/data_extraction_rules.xml")
    own[EXAMPLE] = read(ASSETS / "project" / EXAMPLE)
    if audit:
        own[AUDIT] = audit_script(audit_args)
    return own, edited, notes


def install(project, replace=False, dry_run=False, **options):
    own, edited, notes = plan(project, **options)
    changes, differing = [], []
    for relative, text in {**own, **edited}.items():
        target = project / relative
        # Never through a link to somewhere else.
        if any(path.is_symlink() for path in (target, *target.parents) if path != project and project in path.parents):
            raise Refusal(f"{relative} goes through a symbolic link.")
        if target.exists() and not target.is_file():
            raise Refusal(f"{relative} is there and is not a file.")
        if not target.exists():
            changes.append((relative, "add"))
        elif target.read_bytes() != text.encode():
            changes.append((relative, "edit" if relative in edited else "replace"))
            if relative in own:
                differing.append(relative)
    if differing and not replace:
        raise Refusal("The project has its own version of these files. Nothing was written:\n  " + "\n  ".join(differing) + "\nCompare them, then use --replace.")
    for relative, action in changes:
        print(f"{'would ' if dry_run else ''}{action}: {relative}")
        if not dry_run:
            target = project / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes({**own, **edited}[relative].encode())
            if relative == AUDIT:
                target.chmod(0o755)
    if not changes:
        print("Nothing to change.")
    for note in notes:
        print(f"look: {note}")
    if not dry_run and not has_dependency(read(project / "pubspec.yaml"), "get_it"):
        print("next: flutter pub add get_it")


# What is in place.

def check(project):
    """(state, what) for each part: ok, missing, or look: for someone to judge."""
    report = detect(project)
    if report["kind"] != "flutter":
        raise Refusal("This is not a Flutter app.")
    sources = dart_sources(project)
    code = "\n".join(sources.values())
    pubspec = read(project / "pubspec.yaml")
    results = []

    def say(good, what, otherwise=None, state="missing"):
        results.append(("ok", what) if good else (state, otherwise or what))

    say((project / PACKAGE / "pubspec.yaml").is_file(), f"The package is in {PACKAGE}")
    say(has_dependency(pubspec, "device_safety"), "pubspec.yaml depends on it")
    say(has_dependency(pubspec, "get_it"), "pubspec.yaml depends on get_it")
    copied = [read(path) for path in sorted((project / PACKAGE / "lib").rglob("*.dart"))]
    package_material = "flutter" if any(OLD_MATERIAL in text for text in copied) else "material_ui"
    say(package_material == report["material"], "The package and the app take Material from the same library",
        f"The app takes Material from {report['material']} and the package from {package_material}: install again with --replace")

    say(re.search(r"\bregisterDeviceSafety\(|\bDeviceSafetyPackageModule\b", code), "The checks are registered",
        "Nothing registers the checks: registerDeviceSafety(), or DeviceSafetyPackageModule with injectable")
    say(re.search(r"\bDeviceSafetyWatch\b", code) and re.search(r"\bDeviceSafetySettings\b", code), "The checks are started",
        "Nothing starts the checks: DeviceSafetyWatch.start(DeviceSafetySettings.ofBuild(...))")
    say(not re.search(r"\bawait\b[^;]*\bDeviceSafetyWatch\b[^;]*\.start\(", code), "The start is not waited for",
        "main() waits for the checks to start: take the await away", "look")

    cover = re.search(r"\bDeviceSafetyCover\(", code)
    guard = re.search(r"\bwithDeviceSafety\(", code)
    say(cover or guard, "The blocked page is shown", "Nothing shows the blocked page, and the page is what closes the app: DeviceSafetyCover, or the router's guards")
    if guard and not cover:
        say(re.search(r"\bdeviceBlockedRoute\(", code), "The router has the blocked page's route", "The router's guard has no deviceBlockedRoute(...) to go to")
        say(re.search(r"\brefreshListenable:", code) and re.search(r"\bDeviceSafetyGate\b", code), "The router listens to the gate",
            "The router does not listen to DeviceSafetyGate (refreshListenable): a threat found later would not move it")
        say(re.search(r"\bwithDeviceChecks\(", code), "A launch by a link waits for the checks", "withDeviceChecks is not there: a launch by a link does not wait for the checks", "look")
        say(re.search(r"\.settled\b", code), "The splash waits for the checks", "Nothing waits for DeviceSafetyGate.settled: the splash may leave before the checks have had their say")
    say(re.search(r"\bDeviceWarning\(|\bshowDeviceWarning\(", code), "Rooted phones are warned in testers' builds", "Nothing warns of a rooted phone in testers' builds: DeviceWarning", "look")

    for argument, ids in (("androidId", report["android_ids"]), ("iosId", report["ios_ids"])):
        if not ids:
            continue
        given = set(re.findall(rf"\b{argument}:\s*['\"]([^'\"$]+)['\"]", code))
        if given - set(ids.values()):
            results.append(("missing", f"{argument} is {', '.join(sorted(given))}, and the project builds {', '.join(sorted(set(ids.values())))}: the app would stop as modified"))
        elif not given or len(set(ids.values())) > 1:
            results.append(("look", f"See that {argument} is the one of the build being made: {', '.join(f'{k or chr(45)}={v}' for k, v in ids.items())}"))
        else:
            results.append(("ok", f"{argument} is the project's own"))

    if (project / MANIFEST).is_file():
        manifest = read(project / MANIFEST)
        fixed, notes = patch_manifest(manifest, backup_off=False)
        say(fixed == manifest, "Android asks for no more than the checks use", "The manifest keeps permissions of freeRASP's that the checks do not use: run install")
        fixed, _ = patch_manifest(manifest)
        say(fixed == manifest and (project / RULES).is_file(), "Android's backup is off", "Android's backup is on: data restored on another phone can read as copied", "look")
        gaps = rules_gaps(read(project / RULES)) if (project / RULES).is_file() else []
        if gaps:
            results.append(("look", f"{RULES} does not exclude everything ({'; '.join(gaps)}): that much can still move to another phone"))
        results += [("look", note) for note in notes]
    results += [("missing", problem) for problem in report["stop"] if not problem.startswith("The app has freeRASP")]

    say((project / EXAMPLE).is_file(), f"{EXAMPLE} names the values", f"There is no {EXAMPLE} to say which values a build needs", "look")
    if run(project, "git", "rev-parse", "--is-inside-work-tree"):
        tracked = run(project, "git", "ls-files", VALUES)
        say(not tracked and run(project, "git", "check-ignore", VALUES) is not None, f"git ignores {VALUES}", f"git does not ignore {VALUES}", "missing" if (project / VALUES).exists() else "look")
    try:
        values = json.loads(read(project / VALUES) or "null")
        example = json.loads(read(ASSETS / "project" / EXAMPLE))
    except ValueError:
        values, example = {}, {}
        results.append(("missing", f"{VALUES} is not valid JSON"))
    if values is None:
        results.append(("look", f"There is no {VALUES} here: the build needs its values from somewhere"))
    elif example:
        needed = ["DEVICE_SECURITY_MAIL"] + (["DEVICE_SECURITY_IOS_TEAM"] if report["ios_ids"] else []) + (["DEVICE_SECURITY_ANDROID_CERTS"] if report["android_ids"] else [])
        empty = [name for name in needed if not values.get(name) or values[name] == example[name]]
        say(not empty, f"{VALUES} has its values", f"{VALUES} has no value of its own for {', '.join(empty)}")
        say(not values.get("DEVICE_SECURITY_AUDIT"), "The values are not an audit's", f"{VALUES} turns DEVICE_SECURITY_AUDIT on: never in a build anybody gets")
    tests = "\n".join(read(path) for folder in ("test", "integration_test") for path in (project / folder).rglob("*.dart"))
    say("DeviceSafetySourceFake" in tests, "A test stops the app", "No test shows that the app stops: DeviceSafetySourceFake", "look")
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("detect", "install", "check"):
        commands.add_parser(name).add_argument("project", type=Path)
    adding = commands.choices["install"]
    adding.add_argument("--dry-run", action="store_true")
    adding.add_argument("--replace", action="store_true")
    adding.add_argument("--material", choices=("auto", "material_ui", "flutter"), default="auto")
    adding.add_argument("--keep-backup", action="store_true")
    adding.add_argument("--audit", action="store_true")
    adding.add_argument("--audit-args", default="", help="what a tester's build is given, such as --dart-define=FLAVOR=dev")
    # Its value begins with dashes, which argparse takes for another option.
    words = sys.argv[1:]
    if "--audit-args" in words[:-1]:
        place = words.index("--audit-args")
        words[place:place + 2] = [f"--audit-args={words[place + 1]}"]
    args = parser.parse_args(words)
    project = args.project.expanduser().resolve()
    try:
        if not project.is_dir():
            raise Refusal(f"There is no folder {project}.")
        if args.command == "detect":
            print(json.dumps(detect(project), indent=2, ensure_ascii=False))
        elif args.command == "install":
            install(project, args.replace, args.dry_run, material=args.material, backup_off=not args.keep_backup, audit=args.audit, audit_args=args.audit_args)
        else:
            results = check(project)
            for state in ("missing", "look", "ok"):
                for found, what in results:
                    if found == state:
                        print(f"{state}: {what}")
            return 1 if any(state == "missing" for state, _ in results) else 0
    except (Refusal, OSError) as error:
        print(error, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
