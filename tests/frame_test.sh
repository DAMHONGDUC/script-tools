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
expect_fail "a value ONLY does not take" "one of: build, upload" make release-ios-dev ONLY=uplaod
new_project android
expect_fail "a command the platform lacks says why" "an IPA is an iOS build" make release-ios-dev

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
