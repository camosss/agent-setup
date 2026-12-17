#!/bin/sh
# Herdr 탭 바 오른쪽에 Claude 사용량을 한 줄로 출력한다. (config.toml 의 ui.tab_bar_right)
# 탭 바는 글자색을 지원하지 않아 단색으로 표시한다.
# Claude Usage 앱이 저장하는 위젯용 파일만 읽는다. 로그인 정보나 네트워크는 쓰지 않는다.
# 파일이 없거나 형식이 바뀌면 실패로 끝나고, Herdr 가 항목을 비운다.
# 인자로 다른 파일을 주면 그 파일을 읽는다(시험용).
file="${1:-$HOME/Library/Application Support/Claude Usage/widget/snapshot.json}"

exec /usr/bin/jq -er '
  # 10칸 막대. 채운 부분은 글자 높이의 1/3 두께(🬋), 나머지는 가는 선이다.
  # 반 칸(5%) 단위로 채우고, 0%보다 크면 최소 반 칸은 채운다.
  def bar: (if . <= 0 then 0 else [[. / 5 | round, 1] | max, 20] | min end) as $n
    | [range(10) | (. * 2) as $i
        | if $i + 2 <= $n then "🬋" elif $i < $n then "🬃" else "─" end] | join("");
  def ago: (. / 60 | floor) as $m
    | if $m >= 60 then "\($m / 60 | floor)h\($m % 60)m" else "\($m)m" end;
  # 리셋 시각이 지났으면 저장된 사용률은 지난 구간의 값이라 숫자를 숨긴다.
  def item($name; $pct; $reset; $show_reset):
    if $reset != null and $reset <= now then "\($name) --"
    else "\($name) \($pct | bar) \($pct | round)%"
      + (if $show_reset and $reset != null
         then " \($reset | localtime | strftime("%m/%d %H:%M")) 리셋" else "" end)
    end;

  (.profiles | map(select(.isActive)) | first) // error("활성 프로필 없음")
  | (.lastUpdated | fromdate) as $updated
  | (.sessionResetTime | if . then fromdate else null end) as $s
  | (.weeklyResetTime | if . then fromdate else null end) as $w
  # 앱은 실제 세션 리셋 시각을 모를 때 "갱신 시각 + 5시간"을 넣는다. 그 값은 표시하지 않는다.
  | ($s != null and (($s - $updated - 18000) | fabs) > 5) as $s_known
  | [ (if .hasSessionLimit then item("세션"; .sessionPercentage; $s; $s_known) else empty end),
      item("모든 모델"; .weeklyPercentage; $w; true),
      (if now - $updated > 600 then "(\(now - $updated | ago) 전 값)" else empty end) ]
  | join("   ")
' "$file"
