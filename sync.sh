#!/bin/bash
# 지금 쓰는 설정을 레포로 복사하고, 바뀐 게 있으면 커밋하고 push 한다.
#   ./sync.sh            복사 + 커밋 + push
#   ./sync.sh --dry-run  복사 후 바뀐 파일만 보여 주고 커밋하지 않는다
#
# 공개 레포라 개인, 조직 정보는 올리지 않는다. 거를 단어와 바꿀 이름은 레포 밖
# ~/.config/agent-setup/private.json 에 둔다(형식은 private.example.json). 이 파일이 없으면 멈춘다.
set -euo pipefail

# 동시에 돌면 거르기 전 내용이 커밋될 수 있어 한 번에 하나만 돈다
mkdir -p "$HOME/.cache"
[[ -n "${SYNC_LOCKED:-}" ]] || SYNC_LOCKED=1 exec lockf -k -t 120 "$HOME/.cache/agent-setup-sync.lock" /bin/bash "$0" "$@"

REPO="$(cd "$(dirname "$0")" && pwd)"
PRIVATE="$HOME/.config/agent-setup/private.json"
cd "$REPO"
dry=0; [[ "${1:-}" == "--dry-run" ]] && dry=1
[[ -f "$PRIVATE" ]] || { echo "중단: $PRIVATE 가 없습니다. private.example.json 을 참고해 만드세요." >&2; exit 1; }

# 예시 단어를 그대로 두면 실제 비공개 단어를 하나도 막지 못한다
if python3 -I -c 'import json,sys;a,b=(json.load(open(p))["private_pattern"] for p in sys.argv[1:]);sys.exit(a!=b)' "$PRIVATE" private.example.json; then
  echo "중단: $PRIVATE 의 private_pattern 이 예시 그대로입니다. 막을 단어로 바꾸세요." >&2
  exit 1
fi

# 레포에 남기지 않는 실행 중 파일
EXCLUDES=(--exclude __pycache__ --exclude state --exclude herdr-last-notified --exclude 'herdr-tab-names.json*' --exclude .DS_Store --exclude results.json
          --exclude herdr-agent-state.sh)  # herdr integration install claude 가 설치, 갱신한다

while IFS='|' read -r rel live; do
  [[ -z "$rel" || "$rel" == \#* ]] && continue
  live="${live/#\~/$HOME}"
  [[ -e "$live" ]] || { echo "건너뜀(없음): $live"; continue; }
  mkdir -p "$(dirname "$rel")"
  if [[ -d "$live" ]]; then
    rsync -a --delete "${EXCLUDES[@]}" "$live/" "$rel/"
  else
    cp "$live" "$rel"
  fi
done < paths.txt

# 비공개 정보 거르기
python3 -I - "$PRIVATE" <<'PY'
import glob, json, re, sys
cfg = json.load(open(sys.argv[1]))
pat = re.compile(cfg["private_pattern"], re.I)

s = "claude/settings.json"
d = json.load(open(s))
if cfg.get("strip_automode_environment"):
    d.get("autoMode", {}).pop("environment", None)
for k in cfg.get("strip_settings_env", []):
    d.get("env", {}).pop(k, None)
# 비공개 단어가 들어간 auto mode 규칙, 차단 경로, 플러그인 마켓은 뺀다(install.sh 가 기존 파일 것을 유지)
for k in ("allow", "soft_deny"):
    if d.get("autoMode", {}).get(k):
        d["autoMode"][k] = [r for r in d["autoMode"][k] if not pat.search(r)]
deny = d.get("permissions", {}).get("deny")
if deny:
    d["permissions"]["deny"] = [r for r in deny if not pat.search(r)]
for m in [m for m, v in d.get("extraKnownMarketplaces", {}).items() if pat.search(m + json.dumps(v))]:
    del d["extraKnownMarketplaces"][m]
json.dump(d, open(s, "w"), ensure_ascii=False, indent=2); open(s, "a").write("\n")

for f in [f for f in glob.glob("*/**", recursive=True) if not f.startswith(".git")]:
    try:
        t = open(f).read()
    except (IsADirectoryError, UnicodeDecodeError):
        continue
    o = t
    for b in cfg.get("claude_md_blocks", []):
        t = re.sub(r"\n*<!-- %s:BEGIN -->.*?<!-- %s:END -->\n?" % (re.escape(b), re.escape(b)), "\n", t, flags=re.S)
    for a, b in cfg.get("renames", []):
        t = t.replace(a, b)
    if f == "claude/CLAUDE.md":
        # 블록을 지운 자리와 파일 앞에 남는 빈 줄을 정리한다
        t = re.sub(r"\n{3,}", "\n\n", t).strip("\n") + "\n"
    if t != o:
        open(f, "w").write(t)
PY

# 홈 경로는 __HOME__ 으로 바꿔 둔다 (install.sh 가 되돌린다)
{ grep -rlI --exclude-dir=.git "$HOME" claude hammerspoon herdr ghostty 2>/dev/null || true; } | while read -r f; do
  sed -i '' "s#$HOME#__HOME__#g" "$f"
done

# 비공개 단어나 토큰처럼 보이는 문자열이 남아 있으면 멈춘다
pattern="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["private_pattern"])' "$PRIVATE")"
if grep -rniIE --exclude-dir=.git "$pattern" . ; then
  echo "중단: 비공개 단어가 남아 있습니다. 위 줄을 확인하세요." >&2
  exit 1
fi
if grep -rnIE --exclude-dir=.git '(gh[pousr]_|github_pat_)[A-Za-z0-9_]{20,}|sk-(ant|proj)-[A-Za-z0-9_-]{20,}|(xox[abpre]|xapp)-[A-Za-z0-9-]{10,}|(AKIA|ASIA)[0-9A-Z]{16}|glpat-[A-Za-z0-9_-]{20,}|npm_[A-Za-z0-9]{36}|figd_[A-Za-z0-9_-]{20,}|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY|(ntn_|secret_)[A-Za-z0-9]{30,}|hooks\.slack\.com/(services|workflows|triggers)/|AIza[0-9A-Za-z_-]{35}' . ; then
  echo "중단: 비밀값으로 보이는 문자열이 있습니다. 위 줄을 확인하세요." >&2
  exit 1
fi
# 이메일 주소(커밋 서명용 noreply 는 제외)
if grep -rnoIE --exclude-dir=.git '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' . | grep -vE ':noreply@anthropic\.com$|@users\.noreply\.github\.com$'; then
  echo "중단: 이메일 주소가 있습니다. 위 줄을 확인하세요." >&2
  exit 1
fi
# 파일 이름에 든 비공개 단어
if { git ls-files; git ls-files --others --exclude-standard; } | grep -iE "$pattern"; then
  echo "중단: 파일 이름에 비공개 단어가 있습니다." >&2
  exit 1
fi
# 홈 경로 치환 뒤에도 남은 사용자 경로(다른 계정이나 다른 맥에서 붙여 넣은 경로)
if grep -rnIE --exclude-dir=.git '/Users/[A-Za-z0-9._-]+' . ; then
  echo "중단: 사용자 홈 경로가 남아 있습니다. 위 줄을 확인하세요." >&2
  exit 1
fi
# 보이지 않는 문자, 방향 제어 문자(붙여 넣은 텍스트에 숨은 지시 대비)
if ! python3 -I -c '
import pathlib, re, sys
bad = re.compile("[\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff]")
hit = 0
for f in pathlib.Path(".").rglob("*"):
    if ".git" in f.parts or not f.is_file():
        continue
    try:
        lines = f.read_text().splitlines()
    except (UnicodeDecodeError, OSError):
        continue
    for i, l in enumerate(lines, 1):
        if bad.search(l):
            print(f"{f}:{i}:", [hex(ord(c)) for c in bad.findall(l)])
            hit = 1
sys.exit(hit)
'; then
  echo "중단: 보이지 않는 문자가 있습니다. 위 줄을 확인하세요." >&2
  exit 1
fi

git add -A
if git diff --cached --quiet; then
  echo "바뀐 설정 없음"
  # 지난번에 push 가 실패해 남은 커밋이 있으면 다시 올린다
  if [[ $dry == 0 && -n "$(git log --oneline origin/main..main)" ]]; then
    git push -q origin main
    echo "남은 커밋 push 완료"
  fi
  exit 0
fi
git diff --cached --stat
if [[ $dry == 1 ]]; then
  git reset -q
  exit 0
fi
# 제목에 바뀐 파일을 최대 3개까지 적는다
git commit -q -m "Sync $(git diff --cached --name-only | awk '
  NR <= 3 { n = split($0, p, "/"); s = s (NR > 1 ? ", " : "") (p[n] == "SKILL.md" ? p[n-1] : p[n]) }
  END { print s (NR > 3 ? " and " NR - 3 " more" : "") }')"
git push -q origin main
echo "push 완료"
