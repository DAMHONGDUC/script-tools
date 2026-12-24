# script-tools

One set of `make` commands and one place for secrets, the same in every Flutter, React Native, Android and iOS project.

```sh
git submodule add -b main https://github.com/DAMHONGDUC/script-tools.git packages/script-tools
```

The project's whole `Makefile`; its own targets go below, with `## what it does` to be listed:

```make
# flutter, react_native, android or ios. No comment on the line below: make keeps the spaces before it.
PLATFORM := flutter
SCRIPT_TOOLS := packages/script-tools
include $(SCRIPT_TOOLS)/common/commands.mk
```

`make help` prints the guide. First time: `make setup-env`, fill in `env_assets/`, `make check-env`, `make setup`, `make run-dev`.

| Rule of `env_assets/` | |
|---|---|
| `dev/`, `prod/` | Everything that differs between environments |
| `fastlane/` | The App Store Connect key and signing settings, shared by every flavor |
| Gitignored, whole | `make setup-env` sees to it before it writes a file |
| The only place to edit | `make env-<flavor>` writes the installed copies, marked `<=` below |
| AI agents never open a file in it | `make check-env` answers instead, with key names and never a value |

`(opt)`: only when the app uses it.

## Flutter

### Layout

```text
<project>/
├── env_assets/
│   ├── dev/                              prod/ holds the same files
│   │   ├── env.json                      dart-defines, read in place; env.sample.json: its keys, blank
│   │   ├── Info.plist
│   │   ├── GoogleService-Info.plist      (opt)
│   │   ├── google-services.json          (opt)
│   │   ├── function.env                  (opt)
│   │   └── key.properties, upload.jks    (opt) the key of one flavor
│   ├── keystore/                         (opt) or one key for all: release.keystore, debug.keystore, key.properties
│   └── fastlane/
│       ├── fastlane.env
│       └── AuthKey_<KEY_ID>.p8
├── ios/
│   ├── Runner/Info.plist                 <= dev/Info.plist
│   ├── Runner/GoogleService-Info.plist   <= dev/GoogleService-Info.plist
│   ├── Gemfile                           in git, names fastlane
│   ├── fastlane/Fastfile                 in git, imports the shared lanes
│   └── fastlane/.env                     <= fastlane/fastlane.env
├── android/
│   ├── key.properties                    <= dev/key.properties, not with keystore/
│   └── app/google-services.json          <= dev/google-services.json
├── functions/.env                        <= dev/function.env
├── packages/script-tools/                submodule
└── Makefile                              PLATFORM := flutter, and the settings
```

### Commands

| Command | Does | Options |
|---|---|---|
| `make help` | Show this guide | |
| `make setup` | Install everything a fresh clone needs | |
| `make setup-deep` | Clear this project's caches, then setup | |
| `make setup-env` | Create env_assets/ with blank templates | |
| `make check-env` | Name what is missing or blank, never a value | |
| `make env-<flavor>` | Install one flavor's files | |
| `make devices` | List every simulator, emulator and real device with its id | `ON=ios\|android` |
| `make run-<flavor>` | Run the app in debug | `DEVICE=<id> ON=ios\|android` |
| `make test` | Run the tests | `TEST=<path or class>` |
| `make analyze` | Lint the code | |
| `make setup-fastlane` | Create the fastlane files release-ios needs, and install its gems | |
| `make setup-android-keystore` | Make new Android debug and release keys in env_assets/keystore/ | |
| `make show-android-sha` | Print the SHA-1 and SHA-256 of the Android keys, for the Firebase console | |
| `make release-ios-<flavor>` | Build the IPA, and send it to TestFlight when asked | `testflight NOTE="<what to test>" ONLY=upload` |
| `make release-android-<flavor>` | Build the signed APK and AAB, and send the APK to Firebase when asked | `firebase NOTE="<what to test>" ONLY=apk\|aab` |
| `make release-both-<flavor>` | iOS and Android at the same time, with one build number | `testflight firebase NOTE="<what to test>"` |
| `make deploy-be-<flavor>` | Deploy the backend | `ONLY=rules\|functions` |
| `make pull` | Bring the submodules and the project to their latest | |
| `make push` | Push the submodules, then the project | `DRY_RUN=1` |
| `make icon` | Make every launcher icon from one artwork | `STRIP=1` |

## React Native

### Layout

```text
<project>/
├── env_assets/
│   ├── dev/                              prod/ holds the same files
│   │   ├── app.env                       (opt)
│   │   ├── key.properties                (opt)
│   │   └── upload.jks                    (opt)
│   └── fastlane/
│       ├── fastlane.env
│       └── AuthKey_<KEY_ID>.p8
├── .env                                  <= dev/app.env
├── ios/fastlane/Fastfile                 in git, imports the shared lane
├── ios/fastlane/.env                     <= fastlane/fastlane.env
├── android/key.properties                <= dev/key.properties
├── packages/script-tools/                submodule
└── Makefile                              PLATFORM := react_native, and the settings
```

### Commands

| Command | Does | Options |
|---|---|---|
| `make help` | Show this guide | |
| `make setup` | Install everything a fresh clone needs | |
| `make setup-deep` | Clear this project's caches, then setup | |
| `make setup-env` | Create env_assets/ with blank templates | |
| `make check-env` | Name what is missing or blank, never a value | |
| `make env-<flavor>` | Install one flavor's files | |
| `make devices` | List every simulator, emulator and real device with its id | `ON=ios\|android` |
| `make run-<flavor>` | Run the app in debug | `DEVICE=<id> ON=ios\|android` |
| `make test` | Run the tests | `TEST=<path or class>` |
| `make analyze` | Lint the code | |
| `make release-ios-<flavor>` | Build the IPA, and send it to TestFlight when asked | `testflight NOTE="<what to test>" ONLY=upload` |
| `make pull` | Bring the submodules and the project to their latest | |
| `make push` | Push the submodules, then the project | `DRY_RUN=1` |

## Android

### Layout

```text
<project>/
├── env_assets/
│   └── dev/                              prod/ holds the same files
│       ├── key.properties
│       ├── upload.jks
│       └── google-services.json          (opt)
├── key.properties                        <= dev/key.properties
├── app/google-services.json              <= dev/google-services.json
├── packages/script-tools/                submodule
└── Makefile                              PLATFORM := android, and the settings
```

### Commands

| Command | Does | Options |
|---|---|---|
| `make help` | Show this guide | |
| `make setup` | Install everything a fresh clone needs | |
| `make setup-deep` | Clear this project's caches, then setup | |
| `make setup-env` | Create env_assets/ with blank templates | |
| `make check-env` | Name what is missing or blank, never a value | |
| `make env-<flavor>` | Install one flavor's files | |
| `make devices` | List every simulator, emulator and real device with its id | `ON=ios\|android` |
| `make run-<flavor>` | Run the app in debug | `DEVICE=<id> ON=ios\|android` |
| `make test` | Run the tests | `TEST=<path or class>` |
| `make analyze` | Lint the code | |
| `make release-android-<flavor>` | Build the signed APK and AAB into Release/ | `ONLY=apk\|aab` |
| `make pull` | Bring the submodules and the project to their latest | |
| `make push` | Push the submodules, then the project | `DRY_RUN=1` |

## iOS

### Layout

```text
<project>/
├── env_assets/
│   ├── dev/                              prod/ holds the same files
│   │   ├── Config.xcconfig               (opt) => the path IOS_XCCONFIG names
│   │   └── GoogleService-Info.plist      (opt) => the path IOS_GOOGLE_PLIST names
│   └── fastlane/                         for release-ios, not written yet
├── packages/script-tools/                submodule
└── Makefile                              PLATFORM := ios, and the settings
```

### Commands

| Command | Does | Options |
|---|---|---|
| `make help` | Show this guide | |
| `make setup` | Install everything a fresh clone needs | |
| `make setup-deep` | Clear this project's caches, then setup | |
| `make setup-env` | Create env_assets/ with blank templates | |
| `make check-env` | Name what is missing or blank, never a value | |
| `make env-<flavor>` | Install one flavor's files | |
| `make devices` | List every simulator, emulator and real device with its id | `ON=ios\|android` |
| `make run-<flavor>` | Run the app in debug | `DEVICE=<id> ON=ios\|android` |
| `make test` | Run the tests | `TEST=<path or class>` |
| `make analyze` | Lint the code | |
| `make pull` | Bring the submodules and the project to their latest | |
| `make push` | Push the submodules, then the project | `DRY_RUN=1` |

## Settings

Lines `KEY := value` in the `Makefile`, above `include`; every one may be left out. Read as text, so `$(...)` is not expanded.

| Key | Default | On |
|---|---|---|
| `FLAVORS` | `dev prod` | All |
| `APP_NAME` | The project folder's name; starts each file in `Release/` | All |
| `ENV_KEYS` | None; the keys of `env.json` besides `ENV`, separated by spaces | Flutter |
| `FIREBASE_TESTER_GROUPS` | `testers`; aliases separated by commas | Flutter |
| `ANDROID_APP_MODULE`, `ANDROID_KEY_PROPERTIES` | `app`, `key.properties` | Android |
| `ANDROID_TEST_TASKS` | The flavor's debug unit tests; `{Flavor}` stands for `Dev` | Android |
| `VERSION_FILE` | `env/version.properties`, with `versionName` and `versionCode` | Android |
| `IOS_PROJECT`, `IOS_WORKSPACE` | The only one there | iOS, React Native |
| `IOS_SCHEME`, `IOS_CONFIGURATION` | The project's name, `Debug`; `{flavor}` and `{Flavor}` are replaced | iOS; `IOS_SCHEME` on React Native too |
| `IOS_APP_IDENTIFIER`, `IOS_TEAM_ID` | Read from the project, the keychain | React Native |
| `IOS_XCCONFIG`, `IOS_GOOGLE_PLIST` | None | iOS |

## More

| Doc | For |
|---|---|
| [docs/guides/RELEASE.md](docs/guides/RELEASE.md) | Fastfiles, CI, what breaks a release |
| [docs/rules/SCRIPTS.md](docs/rules/SCRIPTS.md) | Adding a command or a script |
