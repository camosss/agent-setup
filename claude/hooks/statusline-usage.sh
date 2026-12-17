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
  def bar($p): ([[$p / 5 | round, 1] | max, 20] | min | if $p <= 0 then 0 else . end) as $n
    | [range(10) | (. * 2) as $i
        | if $i + 2 <= $n then "🬋" elif $i < $n then "🬃" else "─" end] | join("");
  # 색 기준은 Claude Usage 앱의 알림 임계값과 같다.
  def color: if . >= 95 then "255;69;58" elif . >= 90 then "255;159;10" elif . >= 75 then "255;214;10" else "50;215;75" end;
  def item($name; $w): select($w.used_percentage != null)
    | $w.used_percentage as $p
    | "\u001b[38;2;\($p | color)m\($name) \($p | bar($p)) \($p | round)%"
      + (if $name == "세션" and $w.resets_at then " \($w.resets_at | floor | localtime | strftime("%H:%M")) 종료" else "" end)
      + "\u001b[0m";
  .rate_limits as $r | select($r != null)
  | [ ($r.five_hour // empty | item("세션"; .)), ($r.seven_day // empty | item("모든 모델"; .)) ]
  | join("   ")
  | (gsub("\u001b\\[[0-9;]*m"; "") | explode | map(if (. >= 4352 and . <= 4447) or (. >= 12592 and . <= 12687) or (. >= 44032 and . <= 55203) then 2 else 1 end) | add) as $w
  | "\u001b[0m" + ((if $cols > 0 then [$cols - $w - 4, 0] | max else 0 end) | " " * .) + .' 2>/dev/null
exit 0
