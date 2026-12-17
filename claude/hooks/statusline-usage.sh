#!/bin/sh
# Claude Code 상태줄(statusLine) 명령. stdin 의 rate_limits 로 사용량을 색이 있는 한 줄로 출력한다.
# 5시간 종료 시각(epoch 초)은 ~/.cache/claude-usage/session-reset 에도 저장한다. Herdr 탭 바의
# ~/.config/herdr/claude-usage.sh 가 이 파일을 읽는다.
# 오래 쉬던 세션이 지난 구간의 값을 다시 보낼 수 있어, 저장된 값보다 늦은 시각일 때만 바꾼다.
file="$HOME/.cache/claude-usage/session-reset"
in=$(cat)
new=$(printf '%s' "$in" | /usr/bin/jq -r '.rate_limits.five_hour.resets_at // empty | floor' 2>/dev/null)
case "$new" in ''|*[!0-9]*) ;; *)
  old=$(cat "$file" 2>/dev/null)
  case "$old" in ''|*[!0-9]*) old=0 ;; esac
  if [ "$new" -gt "$old" ]; then
    mkdir -p "${file%/*}" && printf '%s\n' "$new" > "$file.$$" && mv -f "$file.$$" "$file"
  fi ;;
esac

# 화면 출력: 사용률이 없으면(첫 응답 전, 구독 아님) 아무것도 출력하지 않는다.
# COLUMNS(터미널 폭)가 있으면 오른쪽 끝에 맞춰 공백으로 민다.
printf '%s' "$in" | /usr/bin/jq -rj --argjson cols "${COLUMNS:-0}" '
  # 14칸 막대. 빈 칸은 어두운 바탕색, 채운 칸은 사용률 색 바탕이다. 반 칸(▌)까지 표현한다.
  def esc($c): "\u001b[\($c)m";
  def bar($p; $c):
    ([[$p / 100 * 28 | round, (if $p > 0 then 1 else 0 end)] | max, 28] | min) as $n
    | ($n / 2 | floor) as $full | ($n % 2) as $half
    | esc("48;2;\($c)") + (" " * $full)
      + (if $half == 1 then esc("38;2;\($c);48;2;64;61;82") + "▌" else "" end)
      + esc("48;2;64;61;82") + (" " * (14 - $full - $half)) + esc("0");
  # 색 기준은 Claude Usage 앱의 알림 임계값과 같다.
  def color: if . >= 95 then "255;69;58" elif . >= 90 then "255;159;10" elif . >= 75 then "255;214;10" else "50;215;75" end;
  def item($name; $w): select($w.used_percentage != null)
    | $w.used_percentage as $p | ($p | color) as $c
    | esc("38;2;\($c)") + $name + esc("0") + " " + bar($p; $c) + " "
      + esc("38;2;\($c)") + "\($p | round)%" + esc("0")
      # 종료 시각은 사용률 색과 상관없이 흰색이다.
      + (if $name == "세션" and $w.resets_at then esc("38;2;255;255;255") + " \($w.resets_at | floor | localtime | strftime("%H:%M")) 종료" + esc("0") else "" end);
  .rate_limits as $r | select($r != null)
  | [ ($r.five_hour // empty | item("세션"; .)), ($r.seven_day // empty | item("모든 모델"; .)) ]
  | join("   ")
  | (gsub("\u001b\\[[0-9;]*m"; "") | explode | map(if (. >= 4352 and . <= 4447) or (. >= 12592 and . <= 12687) or (. >= 44032 and . <= 55203) then 2 else 1 end) | add) as $w
  | "\u001b[0m" + ((if $cols > 0 then [$cols - $w - 4, 0] | max else 0 end) | " " * .) + .' 2>/dev/null
exit 0
