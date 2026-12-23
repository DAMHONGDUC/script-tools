#!/usr/bin/env bash
# Shared by the android/ commands: finds the project, moves into it, reads its settings. Source this file.
set -euo pipefail

android_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../common/lib/project.sh
source "$android_lib_dir/../../common/lib/project.sh"
# shellcheck source=need_android.sh
source "$android_lib_dir/need_android.sh"
# shellcheck source=../../common/lib/env_assets.sh
source "$android_lib_dir/../../common/lib/env_assets.sh"

PROJECT_DIR="$(find_project_root settings.gradle.kts settings.gradle)"
cd "$PROJECT_DIR"
FLAVORS="$(project_flavors "$PROJECT_DIR")"
APP_MODULE="$(project_setting "$PROJECT_DIR" ANDROID_APP_MODULE app)"

# The part of a Gradle task name flavor $1 takes: Dev, or nothing when the project declares no FLAVORS.
flavor_title() {
  [ -z "$(project_setting "$PROJECT_DIR" FLAVORS)" ] || capitalize "$1"
}
