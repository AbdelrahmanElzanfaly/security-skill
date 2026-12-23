#!/usr/bin/env bash
# Audits the Android app with aegis, its device checks included: builds it as
# an audit build, starts aegis's two emulators, one of them rooted, and runs
# `aegis run` on them. Three to five minutes; the report opens at the end
# (build/aegis-report.html).
#
#   ./scripts/security_audit.sh [options of `aegis run`]
#
# Once on a machine, before the first run:
#   dart pub global activate aegis
#   aegis setup --android
#
# The app is built as for testers (build_args below), never as for customers,
# and signed with the key of android/key.properties, or with the debug key where
# there is none (aegis then reports the debug key). DEVICE_SECURITY_AUDIT is what
# makes it an audit build: it stops on a rooted phone, stays on that page for a
# minute and writes what it stopped for. It is kept away from where Flutter puts
# a release, so nobody hands it to a tester: build/security-audit/.
#
# The emulators are fresh copies of aegis's, shown nowhere and gone at the end.
# They live on an adb server of their own, so Android Studio does not take them,
# and that server leaves the phones on USB alone.

set -euo pipefail

# What a build for testers is given, such as --dart-define=FLAVOR=dev.
build_args=(@BUILD_ARGS@)

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

die() { echo "$*" >&2; exit 1; }

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
adb="$sdk/platform-tools/adb"
emulator="$sdk/emulator/emulator"
rooted='emulator-5600'   # the AVD aegis-probe
control='emulator-5602'  # the AVD aegis-probe-control
folder=build/security-audit

for tool in flutter keytool openssl; do
  command -v "$tool" >/dev/null || die "$tool is missing."
done
command -v aegis >/dev/null || die "aegis is missing: dart pub global activate aegis"
[[ -x "$adb" && -x "$emulator" ]] || die "No adb and emulator in $sdk: set ANDROID_HOME."
avds="$("$emulator" -list-avds)"
for avd in aegis-probe aegis-probe-control; do
  grep -qx "$avd" <<<"$avds" || die "The emulator $avd is not there yet: aegis setup --android"
done

# The certificate the build is signed with, which the app compares itself to:
# the key android/app/build.gradle.kts takes. Its password goes to keytool
# alone, and not on its command line.
property() { sed -n "s/^$1=//p" android/key.properties | tail -1; }
if [[ -f android/key.properties ]]; then
  store="$(property storeFile)"
  [[ "$store" == /* ]] || store="android/$store"
  alias_name="$(property keyAlias)"
  password="$(property storePassword)"
else
  store="$HOME/.android/debug.keystore"
  alias_name=androiddebugkey
  password=android
  echo "No android/key.properties: the build is signed with the debug key."
fi
[[ -f "$store" ]] || die "The signing key is not at $store."
certificate="$(AUDIT_KEY_PASSWORD="$password" keytool -exportcert -keystore "$store" \
  -alias "$alias_name" -storepass:env AUDIT_KEY_PASSWORD \
  | openssl dgst -sha256 -binary | openssl base64)" \
  || die "Could not read the certificate in $store."
unset password

# An adb server of its own, ended with the run; one already there is used and
# left as it is.
export ANDROID_ADB_SERVER_PORT="${ANDROID_ADB_SERVER_PORT:-5038}"
own_server=false
if ! (: <"/dev/tcp/127.0.0.1/$ANDROID_ADB_SERVER_PORT") 2>/dev/null; then
  own_server=true
  "$adb" --one-device none start-server >/dev/null 2>&1 || die "adb did not start."
fi
for device in "$rooted" "$control"; do
  [[ "$("$adb" devices)" != *"$device"* ]] || die "$device is already running: close it first."
done

mkdir -p "$folder"
pids=()
# shellcheck disable=SC2329  # Called by the trap below.
stop_emulators() {
  if (( ${#pids[@]} > 0 )); then
    kill "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
  if $own_server; then "$adb" kill-server >/dev/null 2>&1 || true; fi
}
trap stop_emulators EXIT

# Starts the AVD [name] as [device]. Read-only: nothing done to it stays, and
# it may run beside another copy.
start_emulator() {
  local name="$1" device="$2"
  echo "Starting $name (its log: $folder/$name.log)"
  "$emulator" -avd "$name" -read-only -port "${device#emulator-}" -no-window \
    -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect \
    >"$folder/$name.log" 2>&1 &
  pids+=("$!")
}

# Waits up to 5 minutes for [command], run on [device], to print [least] or a
# higher number.
wait_for() {
  local device="$1" least="$2" tries=150 answer pid
  shift 2
  while
    answer="$("$adb" -s "$device" "$@" 2>/dev/null | tr -d '\r' | cut -d. -f1)" || true
    ! [[ "$answer" =~ ^[0-9]+$ ]] || (( answer < least ))
  do
    for pid in "${pids[@]}"; do
      kill -0 "$pid" 2>/dev/null || die "An emulator stopped by itself: see its log in $folder/"
    done
    (( tries-- > 0 )) || die "$device did not get ready in time: see its log in $folder/"
    sleep 2
  done
}

start_emulator aegis-probe "$rooted"

touch "$folder/started"
# For this machine's own emulators only: one architecture, a shorter build.
case "$(uname -m)" in
  arm64 | aarch64) platform=android-arm64 ;;
  *) platform=android-x64 ;;
esac
flutter build apk --release --target-platform "$platform" \
  ${build_args[@]+"${build_args[@]}"} \
  --dart-define=DEVICE_SECURITY=true \
  --dart-define=DEVICE_SECURITY_AUDIT=true \
  --dart-define=DEVICE_SECURITY_MAIL=security@example.com \
  --dart-define=DEVICE_SECURITY_ANDROID_CERTS="$certificate" \
  --obfuscate --split-debug-info="$folder/symbols"
apk="$folder/audit-build.apk"
# A native flavor is in the file's name, so it is the newest one.
built="$(find build/app/outputs/flutter-apk -name 'app*-release.apk' -newer "$folder/started" | head -1)"
[[ -n "$built" ]] || die "Flutter built no release APK in build/app/outputs/flutter-apk/."
mv "$built" "$apk"

# After the build, not beside it: the two and Gradle together are a lot for a
# laptop.
start_emulator aegis-probe-control "$control"
wait_for "$rooted" 1 shell getprop sys.boot_completed
wait_for "$control" 1 shell getprop sys.boot_completed

# As it starts, aegis's rooted emulator hides its `su` from every app, so no app
# can tell it is rooted. With adb itself running as root, one can.
"$adb" -s "$rooted" root >/dev/null
is_rooted() { [[ "$("$adb" -s "$rooted" shell id -u 2>/dev/null | tr -d '\r')" == 0 ]]; }
for _ in {1..30}; do
  if is_rooted; then break; fi
  sleep 1
done
is_rooted || die "aegis-probe did not become rooted."

# aegis gives the app 8 seconds to notice each thing it does, and freeRASP tells
# what it found only once its own calls home are answered: 2 to 5 seconds with
# no network, 5 to more than 20 on a slow one. Offline, the audit does not
# depend on the network of whoever runs it.
for device in "$rooted" "$control"; do
  "$adb" -s "$device" shell svc wifi disable
  "$adb" -s "$device" shell svc data disable
done
echo "Both emulators are up, and offline; letting them settle."
wait_for "$rooted" 60 shell cat /proc/uptime
wait_for "$control" 60 shell cat /proc/uptime

# aegis takes the emulators that are running. Strict: a check that could not
# run fails the audit. Without it aegis leaves such a check out of the score
# and ends well, as if it had passed.
result=0
aegis run --mode apk --apk "$apk" --no-pub-get --strict "$@" || result=$?
echo "The audited build is $apk: for the audit only, not for a tester."
exit "$result"
