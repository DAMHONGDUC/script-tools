#!/usr/bin/env bash
# Deploys one flavor's Firebase side: firestore rules, indexes, storage rules, functions. Does not ask — typing the flavor is the decision.
# Usage: <script-tools>/flutter/deploy_firebase.sh <flavor> [rules|functions]   (CHECK_ONLY=1 names what is missing, then stops)
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

ENV_NAME="${1:-}"
require_flavor "$ENV_NAME" "deploy_firebase.sh <flavor> [rules|functions]"

TARGET="${2:-all}"
case "$TARGET" in
  all | rules | functions) ;;
  *) fail "unknown target '$TARGET' — expected: rules, functions, or nothing" ;;
esac

need_flavor_config
CONFIG=$(firebase_config)
[ -n "$CONFIG" ] || missing "firebase.json" "at the root or in firebase/, it says what to deploy: firebase init"
# Paths in firebase.json are relative to it, and functions/ sits next to it.
CONFIG_DIR="$(dirname "${CONFIG:-firebase.json}")"
FUNCTIONS_DIR="$CONFIG_DIR/functions"

# True when firebase.json has section $1 and this run deploys it.
deploys() {
  case "$1:$TARGET" in
    functions:rules | firestore:functions | storage:functions) return 1 ;;
  esac
  [ -n "$CONFIG" ] && grep -qE "\"$1\"[[:space:]]*:" "$CONFIG"
}

# The CLI only warns about a rules file that is not there, then deploys without it.
if [ -n "$CONFIG" ] && [ "$TARGET" != functions ]; then
  RULES_FILES=$(sed -nE 's/.*"(rules|indexes)"[[:space:]]*:[[:space:]]*"([^"]+)".*/\2/p' "$CONFIG")
  for rules_file in $RULES_FILES; do
    need_file "$CONFIG_DIR/$rules_file" "$CONFIG names it: restore it from git, or correct the path there"
  done
fi

if deploys functions; then
  need_command npm "install Node.js: brew install node"
  if [ ! -f "$FUNCTIONS_DIR/package.json" ]; then
    missing "$FUNCTIONS_DIR/package.json" "$CONFIG deploys functions: restore the folder from git"
  else
    need_dir "$FUNCTIONS_DIR/node_modules" "npm --prefix $FUNCTIONS_DIR install"
  fi
elif [ "$TARGET" = functions ] && [ -n "$CONFIG" ]; then
  missing "a \"functions\" section in $CONFIG" "add it: firebase init functions"
fi

# The repo's own CLI wins: the standalone binary runs predeploy hooks through its bundled npm 8, which dies on
# `npm run lint` with "Cannot read properties of undefined (reading 'stdin')".
FIREBASE="$PWD/$FUNCTIONS_DIR/node_modules/.bin/firebase"
if [ ! -x "$FIREBASE" ]; then
  need_command firebase "npm install -g firebase-tools" "firebase login"
  FIREBASE=firebase
fi

ENV_ID=$(firebase_project_id "$ENV_NAME")
if [ -z "$ENV_ID" ] && has_firebase; then
  missing "the $ENV_NAME alias in .firebaserc" "no project for $ENV_NAME yet? create it: https://console.firebase.google.com" \
    "then in \"projects\" add \"$ENV_NAME\": \"<project id>\", or run: firebase use --add"
elif [ -z "$ENV_ID" ]; then
  missing ".firebaserc" "it names each flavor's project: {\"projects\": {\"$ENV_NAME\": \"<project id>\"}}" \
    "the id: Firebase console => Project settings => General => Project ID"
fi

# The CLI keeps ONE login per machine, so another app's session surfaces as a nameless 403. Checked here, where both
# names are known. A failure to LIST is not a failure to deploy: CI service accounts often cannot list projects.
ACCOUNT=""
VISIBLE_PROJECTS=""
if command -v "$FIREBASE" >/dev/null 2>&1; then
  ACCOUNT=$("$FIREBASE" login:list 2>/dev/null | sed -n 's/^Logged in as //p' | head -1)
  VISIBLE_PROJECTS=$("$FIREBASE" projects:list --json 2>/dev/null) || VISIBLE_PROJECTS=""

  if [ -n "$VISIBLE_PROJECTS" ] && [ -n "$ENV_ID" ]; then
    case "$VISIBLE_PROJECTS" in
      *"\"$ENV_ID\""*) ;;
      *)
        missing "access to $ENV_ID for ${ACCOUNT:-the signed-in account}" "sign in as its owner: firebase login --reauth" \
          "or have the owner add this account: Firebase console => Project settings => Users and permissions"
        ;;
    esac
  elif [ -z "$VISIBLE_PROJECTS" ] && [ -z "$ACCOUNT" ] && [ -z "${GOOGLE_APPLICATION_CREDENTIALS:-}${FIREBASE_TOKEN:-}" ] &&
    [ ! -f "$HOME/.config/gcloud/application_default_credentials.json" ]; then
    missing "a Firebase login" "firebase login"
  fi
fi

stop_if_missing "cannot deploy $ENV_NAME"
[ -z "${CHECK_ONLY:-}" ] || exit 0

step "firebase — $ENV_NAME"
info "project: $ENV_ID"
info "cli: $FIREBASE"
[ -z "$ACCOUNT" ] || info "account: $ACCOUNT"
[ -n "$VISIBLE_PROJECTS" ] || info "projects could not be listed — offline or not a user login, so access was not checked"

# Until prod is its own project both aliases resolve to one id, and a dev deploy is a production deploy.
DEV_ID=$(firebase_project_id dev)
PROD_ID=$(firebase_project_id prod)
if [ -n "$DEV_ID" ] && [ "$DEV_ID" = "$PROD_ID" ]; then
  warn "dev and prod are the SAME project — this reaches real users"
fi

# Sends one part, always with the project id rather than whatever `firebase use` was left on. A failure names the part
# and what is already live; the CLI's own lines above it have the reason. Usage: deploy_part <name> <--only value>
DEPLOYED=""
deploy_part() {
  step "$1"
  "$FIREBASE" deploy --config "$CONFIG" --project "$ENV_ID" --only "$2" ||
    fail "$1 not deployed to $ENV_ID — the reason is in the lines above; already deployed: ${DEPLOYED:-nothing}"
  DEPLOYED="${DEPLOYED:+$DEPLOYED, }$1"
}

if deploys firestore; then
  deploy_part "firestore rules and indexes" firestore:rules,firestore:indexes
fi

if deploys storage; then
  deploy_part "storage rules" storage
fi

if deploys functions; then
  # Deploying a build that fails its own tests costs a second deploy to undo. Both scripts are optional.
  step "functions tests"
  if has_npm_script "$FUNCTIONS_DIR" build; then
    (cd "$FUNCTIONS_DIR" && npm run build) || fail "functions do not compile — not deployed; already deployed: ${DEPLOYED:-nothing}"
  else
    info "no build script in $FUNCTIONS_DIR/package.json, nothing to compile"
  fi

  if has_npm_script "$FUNCTIONS_DIR" test; then
    (cd "$FUNCTIONS_DIR" && npm test) || fail "functions tests failed — not deployed; already deployed: ${DEPLOYED:-nothing}"
  else
    info "no test script in $FUNCTIONS_DIR/package.json, nothing to run"
  fi

  # Without a cleanup policy the CLI asks for one AFTER a successful deploy, and an unattended run exits non-zero
  # with the functions already live. Tolerated on a project's first deploy, which has no registry repo yet.
  step "artifact cleanup policy"
  "$FIREBASE" functions:artifacts:setpolicy --project "$ENV_ID" --days 1 --force ||
    warn "no cleanup policy set — first deploy to this project? re-run once it succeeds"

  deploy_part "functions" functions
fi

[ -n "$DEPLOYED" ] || fail "nothing deployed — $CONFIG has no section for '$TARGET'"
done_msg "deployed to $ENV_NAME: $DEPLOYED"
