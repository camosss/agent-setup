#!/bin/bash
# Runs install.sh and sync.sh --dry-run against a throwaway HOME and a copy of the repo (macOS only)
# Nothing under the real HOME is read or written, and brew, herdr and open are stubs
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" PATH="$T/bin:$PATH"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test
unset SYNC_LOCKED
mkdir -p "$HOME/.config/agent-setup" "$HOME/.claude" "$T/bin" "$T/repo"
for c in brew herdr open; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"; chmod +x "$T/bin/$c"; done
rsync -a --exclude .git "$SRC/" "$T/repo/"
cd "$T/repo"
git init -q -b main && git add -A && git commit -q -m base

fail=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fail=1; }
check() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi; }
sync() { ./sync.sh --dry-run > "$T/out" 2>&1; }
restore() { git checkout -q . && git clean -fdq; }

LIVE="$HOME/.claude/CLAUDE.md"
PRIVATE="$HOME/.config/agent-setup/private.json"
W="zz-secret""-word"  # split so that sync.sh does not find it in this file

# install.sh keeps a backup of what it overwrites
echo 'my own rules' > "$LIVE"
echo '{"model": "mine"}' > "$HOME/.claude/settings.json"
sed "s/my-company|my-internal-domain|my-username/$W/" private.example.json > "$PRIVATE"
check "install.sh succeeds" ./install.sh
check "CLAUDE.md is backed up" grep -q 'my own rules' "$LIVE".bak.*
check "settings.json is backed up" grep -q '"mine"' "$HOME/.claude/settings.json".bak.*

# Restoring private names must not touch unrelated words
check "example renames leave the installed script unchanged" \
  cmp claude/skills/dispatch-work-sessions/scripts/work-sessions "$HOME/.claude/skills/dispatch-work-sessions/scripts/work-sessions"
python3 -I - "$PRIVATE" "$W" <<'PY'
import json, sys
w = sys.argv[2]
c = json.load(open(sys.argv[1]))
c["renames"] = [[w + "-api", "server"], [w + "-tool", "sample-tool"]]
c["claude_md_blocks"] = ["MY_ORG_TOOLS"]
json.dump(c, open(sys.argv[1], "w"))
PY
printf 'api-server sample-tool sample-tools\n' > claude/CLAUDE.md
check "install.sh succeeds with common-word renames" ./install.sh
check "names are restored only as whole words" grep -qx "api-server $W-tool sample-tools" "$LIVE"
restore

# sync.sh cleans up what it strips
printf '\n\n\n- first\n\n\n\n<!-- MY_ORG_TOOLS:BEGIN -->\nhidden\n<!-- MY_ORG_TOOLS:END -->\n\n\n\n- %s-tool\n' "$W" > "$LIVE"
check "sync.sh --dry-run succeeds" sync
check "private block and extra blank lines are removed" diff claude/CLAUDE.md <(printf -- '- first\n\n- sample-tool\n')
check "README and LICENSE are untouched by sync" git diff --quiet HEAD -- README.md LICENSE
restore

# sync.sh stops before committing; the samples are split so this file passes the same checks
blocks() {
  printf '%s\n' "$2" > "$LIVE"
  if sync; then bad "blocks $1"; elif grep -q '중단:' "$T/out"; then ok "blocks $1"; else bad "blocks $1 (other error)"; fi
  restore
}
blocks "private words" "ZZ-${W#zz-}"
blocks "GitHub tokens" "gh""p_abcdefghijklmnopqrstuvwxyz0123456789"
blocks "email addresses" "jane.doe@""example.com"
blocks "other home paths" "/Users""/someone/x"
blocks "invisible characters" "$(printf 'a\xe2\x80\x8bb')"

echo '- plain' > "$LIVE"
cp private.example.json "$PRIVATE"
if sync; then bad "stops on the unedited example pattern"; else
  check "explains the unedited example pattern" grep -q '예시 그대로' "$T/out"
fi

exit "$fail"
