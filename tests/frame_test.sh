#!/usr/bin/env bash
# The command frame: every platform answers every command, old names name the new one, the README matches.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
source "$REPO/common/lib/project.sh"
source "$REPO/common/lib/frame.sh"
PLATFORMS="flutter react_native android ios"

section "scripts parse"
while read -r file; do
  bash -n "$REPO/$file" 2>/dev/null || flunk "$file does not parse"
done < <(git -C "$REPO" ls-files -co --exclude-standard '*.sh')
pass "bash -n on every script"

for platform in $PLATFORMS; do
  section "frame — $platform"
  expect_same "commands.conf has the frame's commands, in order" "$(frame_commands)" \
    "$(sed -nE 's/^([a-z%-]+) = .*/\1/p' "$REPO/$platform/commands.conf")"
  for command in $(frame_commands); do
    script="$(platform_script "$platform" "$command")"
    case "$script" in
      none:\ ?*) ;;
      *) [ -f "$REPO/$platform/${script%% *}" ] || flunk "$command starts ${script%% *}, which is not there" ;;
    esac
  done
  pass "every script it names is there"

  new_project "$platform"
  # A project has folders of these names; make must not call them up to date.
  mkdir build test env setup
  expect_ok "help" make help
  expect_fail "a flavored command without its flavor" "make env-dev" make env
  expect_fail "an unknown flavor" "unknown flavor: staging" make env-staging
  expect_fail "an unknown command" "no command named nonsense" make nonsense
  expect_fail "an option the command does not take" "takes no ONLY" make test ONLY=apk
  while IFS='|' read -r platforms old now; do
    in_list "$platform" "$platforms" || continue
    expect_fail "old name $old" "is gone" make "${old//%/dev}"
  done < <(grep -v '^#' "$REPO/common/old_names.conf")

  printf 'mine: ## My own target\n\t@echo mine\n' >>Makefile
  expect_ok "a project's own target is listed" sh -c 'make help | grep -q "make mine .*My own target"'
  expect_ok "and runs" make mine

  title="$(platform_title "$platform")"
  listed="$(make help | sed -nE '/^First time/,/^$/d; /^Project/,$d; s/^  make ([^ ]+).*/\1/p')"
  written="$(awk -v part="## $title" '$0 == part { on = 1; next } /^## / { on = 0 } on' "$REPO/README.md" |
    sed -nE 's/^\| `make ([^` ]+)[^`]*`.*/\1/p')"
  expect_same "the README lists what help lists" "$listed" "$written"
done

section "frame — options"
new_project flutter
expect_fail "a value ONLY does not take" "one of: upload" make release-ios-dev ONLY=uplaod
expect_fail "a place an IPA does not go" "does not send to firebase" make release-ios-dev firebase
expect_fail "a place an APK does not go" "does not send to testflight" make release-android-dev testflight
expect_fail "a place without a command" "no command named firebase" make firebase
expect_fail "a place after a command that sends nothing" "does not send to testflight" make test testflight
new_project android
expect_fail "a command the platform lacks says why" "an IPA is an iOS build" make release-ios-dev

section "release — iOS"
new_project flutter
touch pubspec.yaml
expect_fail "uploading without saying where" "make release-ios-dev testflight ONLY=upload" make release-ios-dev ONLY=upload
expect_fail "testflight reaches the upload" "missing: build/ios/ipa" make release-ios-dev testflight ONLY=upload

section "release — Android"
new_project flutter
mkdir -p bin android/app
echo 'version: 1.2.0+7' >pubspec.yaml
echo '    applicationId = "com.example.app"' >android/app/build.gradle.kts
echo '{ "projects": { "prod": "example-prod" } }' >.firebaserc
# Stand in for flutter and the Firebase CLI: nothing is built, nothing leaves the machine.
cat >bin/flutter <<'FLUTTER'
#!/bin/sh
case "$2" in apk) out=build/app/outputs/flutter-apk/app-release.apk ;; *) out=build/app/outputs/bundle/release/app-release.aab ;; esac
mkdir -p "$(dirname "$out")" && echo "$2" >"$out"
FLUTTER
cat >bin/firebase <<'FIREBASE'
#!/bin/sh
case "$1" in
  apps:list) cat apps.json ;;
  appdistribution:groups:list) cat groups.json ;;
  *) printf '%s\n' "$@" >sent.txt ;;
esac
FIREBASE
chmod +x bin/flutter bin/firebase
release() { env PATH="$PWD/bin:$PATH" make "$@"; }
echo '{"status":"error","error":"no login"}' >apps.json
echo '{"status":"success","result":{"groups":[]}}' >groups.json
expect_ok "builds" release release-android-prod
expect_same "the APK and the AAB" "$(ls Release)" "$(ls Release | grep -E '^prod-.*-1\.2\.0-7\.(aab|apk)$')"
expect_same "both of them" "$(ls Release | wc -l | tr -d ' ')" 2
expect_no_file sent.txt
rm -rf Release
expect_fail "names a flavor without a project" "a Firebase project for dev" release release-android-dev firebase
expect_fail "names a missing login" "access to the Firebase project example-prod" release release-android-prod firebase
echo '{"status":"success","result":[{"packageName":"com.example.app.other","appId":"1:1:android:other"}]}' >apps.json
expect_fail "names a missing app" "the Android app com.example.app in example-prod" release release-android-prod firebase
expect_fail "and a missing group" "the tester group testers" release release-android-prod firebase
expect_no_file Release
echo '{"status":"success","result":[{"packageName":"com.example.app.other","appId":"1:1:android:other"},{"packageName":"com.example.app","appId":"1:1:android:mine"}]}' >apps.json
echo '{"status":"success","result":{"groups":[{"name":"projects/1/groups/testers"}]}}' >groups.json
expect_fail "an AAB is not sent" "leave ONLY=aab out" release release-android-prod firebase ONLY=aab
expect_ok "builds and sends" release release-android-prod firebase NOTE='try "the" `date`'
expect_same "the APK, the app, the group and the note" "$(cat sent.txt)" "appdistribution:distribute
$(pwd -P)/Release/$(ls Release | grep 'apk$')
--app
1:1:android:mine
--groups
testers
--release-notes
prod - 1.2.0 (7)
try \"the\" \`date\`"

section "release — both at once"
mkdir -p ios
rm -rf Release sent.txt
# Stands in for build_ipa.sh's callers: the number goes up late, as the lane does, and the Android build must have it.
cat >both.sh <<'BOTH'
set -eu
tools="$(mktemp -d)"
cp -R packages/script-tools/. "$tools"
cat >"$tools/flutter/release_ios.sh" <<'IOS'
sleep 1
[ "${IOS_FAILS:-}" != early ] || { echo "no signing key"; exit 1; }
sed -i.bak 's/+7$/+8/' pubspec.yaml && rm pubspec.yaml.bak
touch "$READY_FILE"
sleep 1
[ "${IOS_FAILS:-}" != late ] || { echo "upload refused"; exit 1; }
echo "✔   released to ${SEND_TO:-nowhere}"
IOS
sed -i.bak 's/+8$/+7/' pubspec.yaml && rm pubspec.yaml.bak
status=0
make SCRIPT_TOOLS="$tools" "$@" || status=$?
rm -rf "$tools"
exit "$status"
BOTH
both() { env PATH="$PWD/bin:$PATH" bash both.sh "$@"; }
expect_ok "builds both" both release-both-prod
expect_same "Android has the number iOS raised" "$(ls Release | grep -c '1\.2\.0-8')" 2
expect_no_file sent.txt
expect_ok "sends both" sh -c "PATH='$PWD/bin:$PATH' bash both.sh release-both-prod testflight firebase 2>&1 | grep -q 'iOS: released to testflight'"
expect_file sent.txt
rm -rf Release
expect_fail "iOS stops early: Android is not started" "Android was not started" env IOS_FAILS=early PATH="$PWD/bin:$PATH" bash both.sh release-both-prod
expect_no_file Release
expect_fail "iOS fails late: says how to repeat it" "iOS again, alone: make release-ios-prod testflight" env IOS_FAILS=late PATH="$PWD/bin:$PATH" bash both.sh release-both-prod testflight
expect_same "and the Android files are there" "$(ls Release | wc -l | tr -d ' ')" 2
expect_fail "what Android lacks stops it first" "a Firebase project for dev" both release-both-dev firebase
expect_fail "it takes no ONLY" "takes no ONLY" both release-both-prod ONLY=apk
sed -i.bak 's/+8$/+7/' pubspec.yaml && rm pubspec.yaml.bak

section "release — the debug key warning"
gradle() { printf '%s\n' '    applicationId = "com.example.app"' "$@" >android/app/build.gradle.kts; }
signing() {
  FLUTTER_TOOLS_DIR="$REPO/flutter" bash -euc 'source "$FLUTTER_TOOLS_DIR/lib/android_build.sh"
    if signs_with_debug_key; then echo debug; else echo release; fi'
}
fallback='signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")'
expect_silent "no debug key, no warning" "debug key" release release-android-prod ONLY=apk
gradle 'signingConfig = signingConfigs.getByName("debug")'
expect_ok "the build warns" sh -c "PATH='$PWD/bin:$PATH' make release-android-prod ONLY=apk 2>&1 | grep -q 'signed with the debug key'"
expect_same "Flutter's template signs with it" "$(signing)" debug
gradle 'rootProject.file("../env_assets/keystore").resolve("key.properties")' "$fallback"
expect_same "so does a missing release key" "$(signing)" debug
mkdir -p env_assets/keystore && touch env_assets/keystore/key.properties
expect_same "a release key that is there is used" "$(signing)" release
gradle 'rootProject.file("key.properties")' "$fallback"
expect_same "one Gradle does not read is not" "$(signing)" debug
touch android/key.properties
expect_same "one in android/ is" "$(signing)" release

section "setup-fastlane"
new_project flutter
touch pubspec.yaml
mkdir -p bin ios/Runner.xcodeproj
# Stands in for bundler: the test installs no gem.
printf '#!/bin/sh\necho "$*" >>"%s/bundle.log"\n' "$PWD" >bin/bundle && chmod +x bin/bundle
expect_fail "names a missing Xcode project" "missing: ios/Runner.xcodeproj" env PATH="$PWD/bin:$PATH" make setup-fastlane
expect_no_file ios/Gemfile
# plutil, which reads the project, is on macOS alone.
if command -v plutil >/dev/null 2>&1; then
  # Usage: xcode_project "<bundle id of the widget>"
  xcode_project() {
    cat >ios/Runner.xcodeproj/project.pbxproj <<PBXPROJ
{ rootObject = P; objects = {
  P = { isa = PBXProject; buildConfigurationList = PL; targets = (T, W, R); };
  PL = { buildConfigurations = (PC); }; PC = { name = Release; buildSettings = { DEVELOPMENT_TEAM = TEAM123456; }; };
  T = { isa = PBXNativeTarget; name = RunnerTests; productType = "com.apple.product-type.bundle.unit-test"; buildConfigurationList = RL; };
  W = { isa = PBXNativeTarget; name = Widget; productType = "com.apple.product-type.app-extension"; buildConfigurationList = WL; };
  WL = { buildConfigurations = (WC); }; WC = { name = Release; buildSettings = { PRODUCT_BUNDLE_IDENTIFIER = "$1"; }; };
  R = { isa = PBXNativeTarget; name = Runner; productType = "com.apple.product-type.application"; buildConfigurationList = RL; };
  RL = { buildConfigurations = (RC); }; RC = { name = Release; buildSettings = {
    PRODUCT_BUNDLE_IDENTIFIER = com.example.app; CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements; }; };
}; }
PBXPROJ
  }
  xcode_project '\$(APP_ID).Widget'
  expect_fail "names a bundle id it cannot read" "the bundle id of target Widget" env PATH="$PWD/bin:$PATH" make setup-fastlane
  expect_no_file ios/Gemfile
  xcode_project com.example.app.Widget
  expect_ok "creates the files" env PATH="$PWD/bin:$PATH" make setup-fastlane
  expect_file ios/Gemfile
  expect_same "installs the gems, and runs no lane" "$(cat bundle.log)" "install"
  expect_same "the Fastfile lists the app first, then its extension" "$(cat ios/fastlane/Fastfile)" \
    'import "../../packages/script-tools/flutter/fastlane/Fastfile"

sd_ios_app(
  team_id: "TEAM123456",
  targets: [
    { name: "Runner", bundle_id: "com.example.app", entitlements: "Runner/Runner.entitlements" },
    { name: "Widget", bundle_id: "com.example.app.Widget" },
  ],
)'
  echo '# mine' >ios/fastlane/Fastfile
  expect_ok "runs again" env PATH="$PWD/bin:$PATH" make setup-fastlane
  expect_same "and overwrites nothing" "$(cat ios/fastlane/Fastfile)" "# mine"
fi

section "old project makefiles"
for platform in $PLATFORMS; do
  new_project "$platform"
  printf 'SCRIPT_TOOLS := packages/script-tools\ninclude $(SCRIPT_TOOLS)/%s/%s.mk\n' "$platform" "$platform" >Makefile
  expect_ok "include $platform/$platform.mk" make help
done

section "paths CI calls"
for path in get_packages generate_code analyze_code run_tests build_ipa prepare_env set_up check_env; do
  expect_file "$REPO/flutter/$path.sh"
done

section "shared workflows"
for workflow in "$REPO"/.github/workflows/*-ci.yml; do
  if grep -q '^  workflow_call:' "$workflow"; then pass "$(basename "$workflow") can be called"; else flunk "$(basename "$workflow") has no workflow_call"; fi
  while read -r script; do
    expect_file "$REPO/$script"
  done < <(grep -oE 'packages/script-tools/[a-z_/]+\.sh' "$workflow" | sed 's#^packages/script-tools/##')
done
finish
