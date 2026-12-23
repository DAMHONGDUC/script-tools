#!/usr/bin/env bash
# setup-env, check-env and env-<flavor> on throwaway projects of every platform. Every value here is made up.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

# Usage: fill <properties file> <value for every blank key>
fill() { sed -i.bak -E "s/^([A-Za-z_]+)=$/\1=$2/" "$1" && rm -f "$1.bak"; }

fill_fastlane() {
  cat >env_assets/fastlane/fastlane.env <<'EOF'
ASC_KEY_ID=ABCDE12345
ASC_ISSUER_ID=00000000-0000-0000-0000-000000000000
ASC_KEY_FILEPATH=../env_assets/fastlane/AuthKey_ABCDE12345.p8
MATCH_GIT_URL=https://example.com/certificates.git
MATCH_PASSWORD=made-up-secret
MATCH_GIT_BASIC_AUTHORIZATION=dXNlcjp0b2tlbg==
EOF
  echo "-----BEGIN PRIVATE KEY-----" >env_assets/fastlane/AuthKey_ABCDE12345.p8
}

sign() { # <flavor> <storeFile>
  printf 'storeFile=%s\nstorePassword=made-up-secret\nkeyAlias=%s\nkeyPassword=made-up-secret\n' "$2" "$1" >"env_assets/$1/key.properties"
  echo jks >"env_assets/$1/upload.jks"
}

test_flutter() {
  new_project flutter
  mkdir -p ios/Runner ios/fastlane android/app lib
  printf 'name: app\n' >pubspec.yaml
  cat >ios/Runner/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleName</key><string>App</string></dict></plist>
EOF
  echo "const other = String.fromEnvironment('ONLY_IN_CODE');" >lib/a.dart
  expect_same "a project that adds no key has the base ones" '{"ENV":"dev"}' "$(python3 -I packages/script-tools/flutter/lib/dart_defines.py dev | tr -d '\n ')"
  echo 'ENV_KEYS := API_URL   # its own' >>Makefile

  expect_ok "setup-env creates the tree" make setup-env
  for file in dev/env.json prod/env.json dev/Info.plist dev/key.properties fastlane/fastlane.env; do
    expect_file "env_assets/$file"
  done
  expect_ok "env.json holds the project's own keys" grep -q '"API_URL": ""' env_assets/dev/env.json
  expect_ok "the sample names them too" grep -q '"API_URL": ""' env_assets/dev/env.sample.json
  expect_ok "but none only the code names" sh -c '! grep -q ONLY_IN_CODE env_assets/dev/env.json'
  expect_ok "git ignores the sources" git check-ignore -q env_assets/dev/env.json
  expect_ok "git ignores the installed copies" sh -c 'git check-ignore -q ios/fastlane/.env && git check-ignore -q android/key.properties'

  echo '{"ENV": "dev", "API_URL": "https://dev.example.com"}' >env_assets/dev/env.json
  local before
  before="$(find env_assets -type f -exec shasum {} + | sort)"
  expect_ok "setup-env runs a second time" make setup-env
  expect_same "a second run changes nothing" "$before" "$(find env_assets -type f -exec shasum {} + | sort)"

  expect_fail "check-env refuses blanks" "ASC_KEY_ID is not set" make check-env
  fill_fastlane
  echo '{"ENV": "prod", "API_URL": "https://example.com"}' >env_assets/prod/env.json
  sign dev ../../env_assets/dev/upload.jks
  sign prod ../../env_assets/prod/upload.jks
  expect_ok "check-env passes when complete" make check-env
  expect_silent "check-env prints no value" "made-up-secret|dXNlcjp0b2tlbg|dev.example.com" make check-env

  cp Makefile settings.bak
  sed -i.old 's/^ENV_KEYS :=.*/ENV_KEYS := API_URL NEW_KEY/' Makefile
  expect_ok "check-env names a key env.json lacks" sh -c 'make check-env 2>&1 | grep -q "env.json: lacks NEW_KEY"'
  expect_ok "env-dev names it too" sh -c 'make env-dev 2>&1 | grep -q "env.json lacks NEW_KEY"'
  expect_ok "a sample already there is kept" sh -c '! grep -q NEW_KEY env_assets/dev/env.sample.json'
  rm env_assets/dev/env.sample.json
  expect_ok "env-dev runs without one" make env-dev
  expect_ok "and makes it, with the new key" grep -q '"NEW_KEY": ""' env_assets/dev/env.sample.json
  expect_silent "without a value from env.json" "dev.example.com" cat env_assets/dev/env.sample.json
  sed '/^ENV_KEYS/d' settings.bak >Makefile
  echo 'ENV_KEYS=OLD_KEY' >script-tools.properties
  expect_ok "a project that still has script-tools.properties is read" sh -c 'make check-env 2>&1 | grep -q "env.json: lacks OLD_KEY"'
  rm script-tools.properties
  mv settings.bak Makefile
  expect_ok "env-dev installs" make env-dev
  expect_ok "the dev key is installed" grep -q keyAlias=dev android/key.properties
  expect_ok "the credentials are installed" cmp env_assets/fastlane/fastlane.env ios/fastlane/.env
  expect_ok "env-prod installs over it" make env-prod
  expect_ok "the prod key is installed" grep -q keyAlias=prod android/key.properties
  rm env_assets/dev/key.properties
  expect_ok "env-dev without a key" make env-dev
  expect_no_file android/key.properties

  rm env_assets/prod/env.json env_assets/prod/Info.plist
  expect_fail "every missing file is named at once" "2 things missing" make env-prod

  mv env_assets/fastlane/fastlane.env env_assets/fastlane.env
  mv env_assets/dev/env.json env_assets/dev.json
  mv env_assets/dev/Info.plist env_assets/dev-Info.plist
  expect_fail "the old layout is refused" "mv -n env_assets/fastlane.env env_assets/fastlane/fastlane.env" make env-dev
  expect_fail "with a command per file" "mv -n env_assets/dev-Info.plist env_assets/dev/Info.plist" make check-env
  expect_fail "setup-env refuses it too" "old layout" make setup-env
  # The commands printed are the ones to run: they must leave a layout that passes.
  NO_COLOR=1 make check-env 2>&1 | grep '^mkdir' >moves.sh
  bash moves.sh
  expect_ok "the printed commands fix it" make env-dev
}

# One key for every flavor, in env_assets/keystore/.
test_keystore() {
  new_project flutter "APP_NAME=Made, up"
  mkdir -p android/app lib
  printf 'name: app\n' >pubspec.yaml
  expect_fail "wants env_assets/ first" "missing: env_assets/" make setup-android-keystore
  expect_ok "setup-env creates the tree" make setup-env
  if ! keytool -help >/dev/null 2>&1; then
    pass "no keytool on this machine: the keys are not made"
    return 0
  fi

  expect_fail "a short password is refused" "too short: 3 typed" sh -c 'printf "abc\n" | make setup-android-keystore'
  expect_fail "a password key.properties cannot hold is refused" "a space, a backslash" sh -c 'printf "%s\n" "abc def" | make setup-android-keystore'
  expect_no_file env_assets/keystore
  expect_fail "show-android-sha wants the keys" "missing: env_assets/keystore/release.keystore" make show-android-sha
  local output
  output="$(printf 'made-up-secret\nmade-up-secret\n' | make setup-android-keystore 2>&1)"
  for file in release.keystore debug.keystore key.properties; do
    expect_file "env_assets/keystore/$file"
  done
  expect_silent "the password is not printed" "made-up-secret" printf '%s' "$output"
  expect_ok "a Gradle file that does not read the folder is named" grep -q "does not read env_assets/keystore/" <<<"$output"
  expect_ok "the password opens the release key" keytool -list -keystore env_assets/keystore/release.keystore -storepass made-up-secret
  local sha
  sha="$(keytool -list -v -keystore env_assets/keystore/release.keystore -storepass made-up-secret 2>/dev/null | sed -n 's/.*SHA256: //p')"
  expect_ok "show-android-sha prints the release key" sh -c "make show-android-sha 2>&1 | grep -q 'SHA256 $sha'"
  expect_silent "and not the password" "made-up-secret" make show-android-sha
  cp env_assets/keystore/key.properties key.bak
  sed -i.old 's/^storePassword=.*/storePassword=wrong-one/' env_assets/keystore/key.properties
  expect_fail "a wrong password is named" "cannot open env_assets/keystore/release.keystore" make show-android-sha
  mv key.bak env_assets/keystore/key.properties
  rm env_assets/keystore/key.properties.old
  expect_ok "storeFile leads there from android/" sh -c 'cd android && test -f "$(sed -n "s/^storeFile=//p" ../env_assets/keystore/key.properties)"'
  expect_silent "check-env finds nothing wrong with it" "keystore/key.properties: |keystore/key.properties .*(not set|missing)" make check-env
  expect_ok "and checks no key per flavor" sh -c '! make check-env 2>&1 | grep -q "dev/key.properties"'

  local before
  before="$(cat env_assets/keystore/* | shasum)"
  expect_fail "a no keeps the keys" "nothing was changed" sh -c 'echo n | make setup-android-keystore'
  expect_same "and changes nothing" "$before" "$(cat env_assets/keystore/* | shasum)"
  sign dev ../env_assets/dev/upload.jks
  cp env_assets/dev/key.properties android/key.properties
  expect_ok "a yes makes new ones, with a random password" sh -c 'printf "y\n\n" | make setup-android-keystore'
  expect_ok "the old ones are kept" sh -c 'test -f env_assets/keystore/old/*/env_assets/keystore/release.keystore && test -f env_assets/keystore/old/*/env_assets/dev/upload.jks'
  expect_no_file android/key.properties
  rm -f env_assets/prod/key.properties
  expect_ok "setup-env runs again" make setup-env
  expect_no_file env_assets/prod/key.properties
  rm env_assets/keystore/release.keystore
  expect_fail "a key that is not there is named" "storeFile points to a file that does not exist" make check-env
}

test_react_native() {
  new_project react_native
  mkdir -p ios/fastlane android/app
  echo '{}' >package.json
  expect_ok "setup-env creates the tree" make setup-env
  expect_file env_assets/dev/app.env
  expect_file env_assets/fastlane/fastlane.env
  fill_fastlane
  echo 'API_URL=https://dev.example.com' >env_assets/dev/app.env
  sign dev ../../env_assets/dev/upload.jks
  sign prod ../../env_assets/prod/upload.jks
  expect_ok "check-env passes when complete" make check-env
  expect_silent "check-env prints no value" "made-up-secret|dev.example.com" make check-env
  expect_ok "env-dev installs" make env-dev
  expect_ok "the app's file is installed" cmp env_assets/dev/app.env .env
  expect_ok "the credentials are installed" cmp env_assets/fastlane/fastlane.env ios/fastlane/.env

  rm -r env_assets/fastlane
  expect_fail "credentials kept by hand are the old layout" "mv -n ios/fastlane/.env env_assets/fastlane/fastlane.env" make env-dev
}

test_android() {
  new_project android
  mkdir -p app
  touch settings.gradle.kts
  expect_ok "setup-env creates the tree" make setup-env
  expect_file env_assets/prod/key.properties
  expect_no_file env_assets/fastlane
  expect_fail "check-env refuses blanks" "storeFile is not set" make check-env
  sign dev ../env_assets/dev/upload.jks
  sign prod nowhere.jks
  expect_fail "a key that is not there is named" "storeFile points to a file that does not exist" make check-env
  sign prod ../env_assets/prod/upload.jks
  expect_ok "check-env passes when complete" make check-env
  expect_ok "env-prod installs" make env-prod
  expect_ok "the prod key is installed" grep -q keyAlias=prod key.properties
  rm env_assets/dev/key.properties
  expect_fail "a release key is demanded" "missing: env_assets/dev/key.properties" make env-dev
}

test_ios() {
  new_project ios "IOS_XCCONFIG=Config/App.xcconfig"
  touch project.yml
  expect_ok "setup-env creates the tree" make setup-env
  expect_file env_assets/dev/Config.xcconfig
  echo 'API_HOST = dev.example.com' >env_assets/dev/Config.xcconfig
  expect_ok "check-env passes" make check-env
  expect_ok "env-dev installs" make env-dev
  expect_ok "the xcconfig is installed" cmp env_assets/dev/Config.xcconfig Config/App.xcconfig
}

test_tracked() {
  new_project android
  mkdir -p app env_assets/dev
  touch settings.gradle.kts env_assets/dev/key.properties
  git add env_assets && git -c user.name=t -c user.email=t@example.com commit -qm x
  expect_fail "stops when git already holds a source" "out of git" make setup-env
  expect_no_file env_assets/prod
}

for platform in flutter keystore react_native android ios tracked; do
  section "env — $platform"
  "test_$platform"
done
finish
