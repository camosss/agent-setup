#!/bin/sh
# Claude Code 상태줄(statusLine) 명령. 5시간 구간이 끝나는 시각(epoch 초)만 파일에 저장하고 화면에는 출력하지 않는다.
# ~/.config/herdr/claude-usage.sh 가 이 파일을 읽어 Herdr 탭 바에 표시한다.
# 오래 쉬던 세션이 지난 구간의 값을 다시 보낼 수 있어, 저장된 값보다 늦은 시각일 때만 바꾼다.
file="$HOME/.cache/claude-usage/session-reset"
new=$(/usr/bin/jq -r '.rate_limits.five_hour.resets_at // empty | floor' 2>/dev/null)
case "$new" in ''|*[!0-9]*) exit 0 ;; esac
old=$(cat "$file" 2>/dev/null)
case "$old" in ''|*[!0-9]*) old=0 ;; esac
if [ "$new" -gt "$old" ]; then
  mkdir -p "${file%/*}" && printf '%s\n' "$new" > "$file.$$" && mv -f "$file.$$" "$file"
fi
exit 0
