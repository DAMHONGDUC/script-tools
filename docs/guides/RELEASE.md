# Releases

## iOS on Flutter

`make setup-fastlane` writes `ios/Gemfile` and `ios/fastlane/Fastfile` from the Xcode project, never overwriting one.
On a Mac, Xcode signs with the Apple ID in its Settings => Accounts; only CI signs with match.
The Fastfile holds only what the app is:

```ruby
import "../../packages/script-tools/flutter/fastlane/Fastfile"

sd_ios_app(
  team_id: "ABCDE12345",
  targets: [
    { name: "Runner", bundle_id: "com.example.app", entitlements: "Runner/Runner.entitlements" },
    { name: "AppWidgetExtension", bundle_id: "com.example.app.AppWidgetExtension" },
  ],
)
```

| Argument | Default | Meaning |
|---|---|---|
| `team_id` | - | Apple Developer team |
| `targets` | - | In order: the app first, whose bundle id every upload uses, then the extensions |
| `flavors` | `%w[dev prod]` | Same names as `FLAVORS` and the `.firebaserc` aliases |
| `script_tools` | `packages/script-tools` | Where `build_ipa.sh` is |
| `design_system` | The kit found in `packages/` | Whose commit the CI bump records |

| Lane | Does |
|---|---|
| `beta` | Build, then upload |
| `upload` | Upload only |
| `preflight` | Checks, no build |
| `certificates` | Makes the signing files CI uses, with match |

A lane of the same name below the import replaces the shared one in that app only.

## iOS on React Native

| Part | Needs |
|---|---|
| `ios/fastlane/Fastfile` | `import "../../packages/script-tools/react_native/fastlane/Fastfile"` |
| `Gemfile` | `gem 'fastlane'` |
| Build number | TestFlight's latest plus one, passed to the build; the Xcode project keeps its own |

## Android on Flutter

`make setup-android-keystore` makes the debug and release keys in `env_assets/keystore/`, one release key for every flavor. Back the folder up: without it nobody can update the app they have. `make show-android-sha` prints the SHA-1 and SHA-256 the Firebase console asks for.
`android/app/build.gradle.kts` must read it from `rootProject.file("../env_assets/keystore")`; `storeFile` in its `key.properties` is relative to `android/`. Without the folder, each flavor's `key.properties` is installed as `android/key.properties`.
`make release-android-prod firebase` finds the app by its `applicationId` in the flavor's `.firebaserc` project, and sends the APK to the group `testers`.

## CI on Flutter

An app's `.github/workflows/ci.yml` only calls the shared one:

```yaml
jobs:
  app:
    uses: DAMHONGDUC/script-tools/.github/workflows/flutter-ci.yml@main
    with: { apt_packages: libsqlite3-dev, parallel: true }    # both optional; parallel: four machines at once
  functions:
    uses: DAMHONGDUC/script-tools/.github/workflows/functions-ci.yml@main
    with: { directory: functions }            # this is the default
```

| A release job | Detail |
|---|---|
| Writes `env_assets/<flavor>/env.json` | From the secret `ENV_<FLAVOR>_JSON` |
| Sets | `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_CONTENT` (base64), `MATCH_GIT_URL`, `MATCH_PASSWORD`, `MATCH_GIT_BEARER_AUTHORIZATION` |
| Runs | `cd ios && LANG=en_US.UTF-8 bundle exec fastlane beta flavor:prod bump:true` |
| Commits back | `pubspec.yaml` and both submodule commits |

## What breaks a release

| Mistake | What happens |
|---|---|
| Archiving from Xcode or `gym` | The IPA ships with empty config and crashes on the first Firebase call; `beta` builds through `build_ipa.sh` |
| Pushing the app before its submodules | Checkout fails with `not our ref` |
| `storeFile` or `ASC_KEY_FILEPATH` left on an old path | `make check-env` names it |
| A build number App Store Connect has seen | Refused; `beta` takes the next one and writes it to `pubspec.yaml`: commit it |
