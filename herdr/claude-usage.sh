#!/bin/sh
# Herdr 탭 바 오른쪽에 Claude 사용량을 한 줄로 출력한다. (config.toml 의 ui.tab_bar_right)
# 탭 바는 글자색을 지원하지 않아 단색으로 표시한다.
# Claude Usage 앱이 저장하는 위젯용 파일만 읽는다. 로그인 정보나 네트워크는 쓰지 않는다.
# 파일이 없거나 형식이 바뀌면 실패로 끝나고, Herdr 가 항목을 비운다.
# 세션이 끝나는 시각은 앱 파일의 값이 부정확해(갱신 시각 + 5시간) 쓰지 않고,
# ~/.claude/hooks/save-session-reset.sh 가 Claude Code 에서 받아 저장한 값을 쓴다.
# 인자로 다른 사용량 파일을 주면 그 파일을 읽는다(시험용).
file="${1:-$HOME/Library/Application Support/Claude Usage/widget/snapshot.json}"

end=$(cat "$HOME/.cache/claude-usage/session-reset" 2>/dev/null)
case "$end" in ''|*[!0-9]*) end=0 ;; esac

exec /usr/bin/jq -er --argjson end "$end" '
  # 10칸 막대. 채운 부분은 글자 높이의 1/3 두께(🬋), 나머지는 가는 선이다.
  # 반 칸(5%) 단위로 채우고, 0%보다 크면 최소 반 칸은 채운다.
  def bar: (if . <= 0 then 0 else [[. / 5 | round, 1] | max, 20] | min end) as $n
    | [range(10) | (. * 2) as $i
        | if $i + 2 <= $n then "🬋" elif $i < $n then "🬃" else "─" end] | join("");
  def ago: (. / 60 | floor) as $m
    | if $m >= 60 then "\($m / 60 | floor)h\($m % 60)m" else "\($m)m" end;
  def item($name; $pct): "\($name) \($pct | bar) \($pct | round)%";

  (.profiles | map(select(.isActive)) | first) // error("활성 프로필 없음")
  | (.lastUpdated | fromdate) as $updated
  | [ (if .hasSessionLimit | not then empty
       # 마지막 갱신 뒤에 세션이 끝났으면 저장된 사용률은 지난 세션의 값이라 숨긴다.
       elif $end > $updated and $end <= now then "세션 --"
       else item("세션"; .sessionPercentage)
         # 저장된 시각이 지났으면 새 세션의 종료 시각을 아직 모르는 상태다.
         + (if $end > now then " \($end | localtime | strftime("%H:%M")) 종료" else " --:-- 종료" end)
       end),
      item("모든 모델"; .weeklyPercentage),
      (if now - $updated > 600 then "(\(now - $updated | ago) 전 값)" else empty end) ]
  | join("   ")
' "$file"
