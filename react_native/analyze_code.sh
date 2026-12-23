#!/usr/bin/env bash
# Lints the code, and checks its types when the project has a tsconfig.json.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

cd "$(rn_project_root)"
need_command npx "install Node.js: brew install node"
need_dir node_modules "make setup"
stop_if_missing "cannot analyze"

if [ -f tsconfig.json ]; then
  step "types"
  npx --no-install tsc --noEmit
fi
case "$(npm pkg get scripts.lint 2>/dev/null)" in
  '{}' | undefined | '') info "package.json has no lint script" ;;
  *)
    step "lint"
    npm run lint
    ;;
esac
done_msg "analyzed"
