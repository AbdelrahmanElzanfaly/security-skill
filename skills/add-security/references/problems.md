# When something does not work

| What is seen | Why, and what to do |
|---|---|
| The app stays on its launch screen | A required value is missing. `adb logcat -s flutter` names it, such as `DEVICE_SECURITY_MAIL is not set`. On iOS the Apple team is required too |
| "The app has been modified", and it was not | `androidId` or `iosId` is not the one the build is signed as, or `DEVICE_SECURITY_ANDROID_CERTS` lacks the hash of the key that signed it. Only from Google Play: Google's own certificate is missing |
| A customers' build stops when put on from a computer | As it should: it opens from a store alone. Try a testers' build. An app that customers get as a file cannot use these checks as they are |
| It stops when run from the IDE | The checks are on in a debug build, which reads as one under a debugger. Leave `DEVICE_SECURITY` out of day-to-day runs |
| "This version is not protected" | R8 is off in the Android release build (`isMinifyEnabled = false`) |
| "The checks did not finish" | The critical ones did not end within 15 seconds. Try again on a good network, and look in the log for an error at the start |
| A threat is found and nothing is shown | Neither the cover nor the guards are in the tree, or the router does not listen to `DeviceSafetyGate` |
| `redirect loop` from `go_router` | The splash path is a redirect, not a page. Use `DeviceSafetyCover`, or give the splash a page |
| Nothing registered of type `DeviceSafetyGate` | The router or the cover is built before the registration. Register first in `main()` |
| The page has the wrong colours, or a Material widget says it has no ancestor | The app and the package take Material from different libraries: `check` says so. Install again with `--material flutter` or `--material material_ui`, and `--replace` |
| The tests end in the middle | The page closed the test run: register `AppExitFake` as `AppExit` |
| Customers who moved to a new phone are stopped as copied | Android's backup is on, or the app's own backup rules carry its data over |
