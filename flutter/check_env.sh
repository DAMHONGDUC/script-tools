#!/usr/bin/env bash
# Checks env_assets/ of a Flutter app; the work is common/check_env.sh.
set -eu
exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../common/check_env.sh" flutter
