#!/usr/bin/env bash
# Runs Android lint on the first flavor's debug build.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

use_studio_jdk
need_gradle "$PROJECT_DIR"
stop_if_missing "cannot analyze"

step "lint"
./gradlew ":$APP_MODULE:lint$(flavor_title "${FLAVORS%% *}")Debug"
