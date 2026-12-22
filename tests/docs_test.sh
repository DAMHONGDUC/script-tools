#!/usr/bin/env bash
# The docs stay short, and every link in them leads to a file.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
cd "$REPO" || exit 1

section "docs"
while read -r limit file; do
  lines="$(wc -l <"$file" | tr -d ' ')"
  if [ "$lines" -le "$limit" ]; then pass "$file: $lines lines, limit $limit"; else flunk "$file: $lines lines, limit $limit"; fi
done <<'LIMITS'
220 README.md
60 docs/rules/SCRIPTS.md
80 docs/guides/RELEASE.md
LIMITS
while read -r file; do
  while read -r link; do
    [ -z "$link" ] || [ -e "$(dirname "$file")/$link" ] || flunk "$file links to $link, which is not there"
  done < <(grep -oE '\]\([^)#]+' "$file" | sed 's/^](//' | grep -v '^http')
done < <(git ls-files -co --exclude-standard '*.md')
pass "links checked"
finish
