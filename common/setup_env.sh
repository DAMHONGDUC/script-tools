#!/usr/bin/env bash
# Creates env_assets/ for a project: one folder per flavor in FLAVORS and fastlane/, with blank templates.
# Never overwrites, so it is safe to run again: it adds only what is missing.
# Usage: setup_env.sh <platform>   (from the project root, or with PROJECT_ROOT)
set -eu
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for lib in log need project env_assets; do
  # shellcheck disable=SC1090
  source "$COMMON_DIR/lib/$lib.sh"
done

PLATFORM="$1"
TEMPLATES="$COMMON_DIR/../$PLATFORM/templates/env_assets"
cd "$(find_project_root script-tools.properties pubspec.yaml package.json settings.gradle.kts settings.gradle project.yml)"
FLAVORS="$(project_flavors "$PWD")"

need_command git "xcode-select --install"
need_command python3 "xcode-select --install"
git rev-parse --git-dir >/dev/null 2>&1 || missing "a git repository" "git init — env_assets/ must be ignored before it holds a secret"
stop_if_missing "cannot create env_assets/"
refuse_old_layout "$PLATFORM"

# What must never reach git: the sources, and every copy make env-<flavor> installs from them.
ignored="env_assets/"
case "$PLATFORM" in
  flutter) ignored="$ignored ios/fastlane/.env ios/Runner/GoogleService-Info.plist android/app/google-services.json android/key.properties functions/.env" ;;
  react_native) ignored="$ignored .env ios/fastlane/.env android/key.properties" ;;
  android) ignored="$ignored $(project_setting "$PWD" ANDROID_KEY_PROPERTIES key.properties) $(project_setting "$PWD" ANDROID_APP_MODULE app)/google-services.json" ;;
  ios) ignored="$ignored $(project_setting "$PWD" IOS_XCCONFIG) $(project_setting "$PWD" IOS_GOOGLE_PLIST)" ;;
esac

# Before a file is written, not after: ignoring a file git already tracks changes nothing.
for path in $ignored; do
  [ -z "$(git ls-files -- "$path")" ] || missing "$path out of git" "it is tracked: git rm --cached -r $path, then commit; a secret in it is in the history, so replace it"
done
stop_if_missing "cannot create env_assets/"

step "git ignores"
for path in $ignored; do
  if git check-ignore -q "$path"; then
    item "$path"
  else
    # A last line without its newline would swallow the first entry.
    [ ! -s .gitignore ] || [ -z "$(tail -c 1 .gitignore)" ] || echo >>.gitignore
    printf '%s\n' "$path" >>.gitignore
    ok "$path added to .gitignore"
  fi
done

# Usage: create <path under env_assets/> <template, or - to read the content from stdin>
create() {
  if [ -e "env_assets/$1" ]; then
    item "kept     env_assets/$1"
    return 0
  fi
  mkdir -p "$(dirname "env_assets/$1")"
  if [ "$2" = - ]; then
    cat >"env_assets/$1"
  else
    cp "$2" "env_assets/$1"
  fi
  chmod 600 "env_assets/$1"
  ok "created  env_assets/$1"
}

# The keys lib/ reads with String.fromEnvironment and its siblings, each blank; ENV and FLAVOR hold the flavor.
dart_define_keys() {
  python3 -I - "$1" <<'PYTHON'
import json, os, re, sys
keys = set()
for folder, _, files in os.walk("lib"):
    for name in files:
        if name.endswith(".dart"):
            with open(os.path.join(folder, name), encoding="utf-8", errors="replace") as file:
                keys.update(re.findall(r"""fromEnvironment\(\s*['"](\w+)['"]""", file.read()))
print(json.dumps({key: sys.argv[1] if key in ("ENV", "FLAVOR") else "" for key in sorted(keys | {"ENV"})}, indent=2))
PYTHON
}

for flavor in $FLAVORS; do
  step "$flavor"
  case "$PLATFORM" in
    flutter)
      dart_define_keys "$flavor" | create "$flavor/env.json" -
      [ ! -f ios/Runner/Info.plist ] || create "$flavor/Info.plist" ios/Runner/Info.plist
      [ ! -d functions ] || create "$flavor/function.env" "$TEMPLATES/flavor/function.env"
      [ ! -d android ] || [ -d env_assets/keystore ] || create "$flavor/key.properties" "$TEMPLATES/flavor/key.properties"
      ;;
    react_native)
      create "$flavor/app.env" "$TEMPLATES/flavor/app.env"
      [ ! -d android ] || create "$flavor/key.properties" "$TEMPLATES/flavor/key.properties"
      ;;
    android) create "$flavor/key.properties" "$TEMPLATES/flavor/key.properties" ;;
    ios) create "$flavor/Config.xcconfig" "$TEMPLATES/flavor/Config.xcconfig" ;;
  esac
done
if [ "$PLATFORM" = ios ] || { [ "$PLATFORM" != android ] && [ -d ios ]; }; then
  step "fastlane"
  create fastlane/fastlane.env "$TEMPLATES/fastlane/fastlane.env"
fi

step "to add yourself"
if [ -d env_assets/fastlane ] && ! ls env_assets/fastlane/*.p8 >/dev/null 2>&1; then
  item "env_assets/fastlane/AuthKey_<KEY_ID>.p8: App Store Connect => Users and Access => Integrations"
fi
if [ "$PLATFORM" = flutter ] && [ -d android ]; then
  [ -d env_assets/keystore ] || item "the Android keys: from your backup, or new ones: make setup-android-keystore"
elif [ "$PLATFORM" = android ] || { [ "$PLATFORM" != ios ] && [ -d android ]; }; then
  item "env_assets/<flavor>/upload.jks: from your backup, or a new key:"
  item "  keytool -genkeypair -v -keystore env_assets/<flavor>/upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000"
fi
if [ -f .firebaserc ] || [ -f firebase.json ] || grep -qs firebase pubspec.yaml package.json app/build.gradle*; then
  item "env_assets/<flavor>/google-services.json and GoogleService-Info.plist: Firebase console => Project settings => Your apps"
fi

done_msg "env_assets/ is ready — fill in the blanks, then: make check-env"
