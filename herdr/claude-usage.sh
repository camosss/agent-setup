#!/bin/sh
# Claude 사용량을 Herdr 사이드바의 현재 워크스페이스에 색이 있는 배터리로 표시한다.
# Herdr 가 config.toml 의 ui.tab_bar_right 명령으로 주기적으로 실행한다. 탭 바는 색을 지원하지 않아
# 실행 주기만 빌려 쓰고, 출력은 비워 둔다. 색은 ui.sidebar.spaces 의 토큰별 fg 로 정한다.
# Claude Usage 앱이 저장하는 위젯용 파일만 읽는다. 로그인 정보나 네트워크는 쓰지 않는다.
# 인자로 다른 파일을 주면 그 파일을 읽는다(시험용).
file="${1:-$HOME/Library/Application Support/Claude Usage/widget/snapshot.json}"
herdr="${HERDR_BIN_PATH:-herdr}"
ws="$HERDR_ACTIVE_WORKSPACE_ID"
[ -n "$ws" ] || exit 0

all="cu5 cu5_ok cu5_warn cu5_high cu5_crit cu7 cu7_ok cu7_warn cu7_high cu7_crit"

# 워크스페이스를 옮겼으면 이전 줄을 지운다.
state="${TMPDIR:-/tmp}/herdr-claude-usage.last"
last=$(cat "$state" 2>/dev/null)
if [ -n "$last" ] && [ "$last" != "$ws" ]; then
  set --
  for t in $all; do set -- "$@" --clear-token "$t"; done
  "$herdr" workspace report-metadata "$last" --source claude-usage "$@" >/dev/null 2>&1
fi
printf '%s' "$ws" > "$state"

# 이름=값 을 한 줄에 하나씩 만든다. 실패하면 새로 보내지 않고, 이전 값은 TTL 로 사라진다.
tokens=$(/usr/bin/jq -er '
  # 5칸 배터리. 사용한 만큼 1/8 칸 단위로 채운다.
  def battery: ([[. , 0] | max, 100] | min * 40 / 100 | round) as $n
    | ($n / 8 | floor) as $full | ($n % 8) as $part
    | ([range($full) | "█"] | join("")) as $a
    | (if $part > 0 then ["▏","▎","▍","▌","▋","▊","▉"][$part - 1] else "" end) as $b
    | ([range(5 - $full - (if $part > 0 then 1 else 0 end)) | "░"] | join("")) as $c
    | "▕\($a)\($b)\($c)▏";
  # 기준은 Claude Usage 앱의 알림 임계값과 같다.
  def level: if . >= 95 then "crit" elif . >= 90 then "high" elif . >= 75 then "warn" else "ok" end;
  def left: (. / 60 | floor) as $m
    | if $m >= 1440 then "\($m / 1440 | floor)d\($m % 1440 / 60 | floor)h"
      elif $m >= 60 then "\($m / 60 | floor)h\($m % 60)m"
      else "\($m)m" end;
  # 리셋 시각이 지났으면 지난 구간의 값이라 숫자를 숨긴다. 10분 넘게 갱신이 없으면 색 없이 경과 시간을 붙인다.
  def item($key; $name; $pct; $reset; $age):
    if $reset != null and ($reset | fromdate) <= now then "\($key)=\($name) --"
    elif $age > 600 then "\($key)=\($name) \($pct | round)% (\($age | left) 전)"
    else "\($key)_\($pct | level)=\($name) \($pct | battery) \($pct | round)%"
    end;

  (.profiles | map(select(.isActive)) | first) // error("활성 프로필 없음")
  | (now - (.lastUpdated | fromdate)) as $age
  | (if .hasSessionLimit then item("cu5"; "5h"; .sessionPercentage; .sessionResetTime; $age) else empty end),
    item("cu7"; "7d"; .weeklyPercentage; .weeklyResetTime; $age)
' "$file") || exit 1

set --
for t in $all; do
  line=$(printf '%s\n' "$tokens" | grep "^$t=")
  if [ -n "$line" ]; then set -- "$@" --token "$line"; else set -- "$@" --clear-token "$t"; fi
done
"$herdr" workspace report-metadata "$ws" --source claude-usage --ttl-ms 60000 "$@" >/dev/null
