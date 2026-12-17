#!/bin/sh
# Claude Code 상태줄(statusLine) 명령. stdin 의 rate_limits 로 사용량을 색이 있는 두 줄로 출력한다.
#   종료 00:20  세션  ▬▬▬▬▬▬▬▬▬▬  26%     (흰 세로선: 5시간 중 지금 위치)
#               전체  ▬▬▬▬▬▬▬▬▬▬  34%     (청록 세로선: 7일 중 지금 위치)
# 이름, 막대, 퍼센트의 칸을 맞춰 세로로 정렬하고, COLUMNS(터미널 폭)가 있으면 오른쪽 끝에 맞춘다.
# 사용률이 없으면(첫 응답 전, 구독 아님) 아무것도 출력하지 않는다.
in=$(cat)
printf '%s' "$in" | /usr/bin/jq -rj --argjson cols "${COLUMNS:-0}" '
  def esc($c): "\u001b[\($c)m";
  # 앱처럼 어두운 바탕 막대에 사용률 색이 채워지고, 지금 시각의 위치에 세로선이 놓인다.
  # 막대는 글자 세로 가운데에 놓이는 1/3 두께(🬋)이고, 10칸이며 10% 단위다. 0%보다 크면 최소 한 칸은 채운다.
  # 선 칸(┴)은 가는 세로선이 칸 가운데에서 위쪽 절반만 서고, 가는 가로선이 양옆 막대를 이어 준다. 한 칸은 기간의 1/10이다.
  def gauge($p; $c; $reset; $span; $mc):
    ([[$p / 10 | round, (if $p > 0 then 1 else 0 end)] | max, 10] | min) as $n
    | (if $reset != null and $reset > now
       then [[((now - ($reset - $span)) / ($span / 10) | floor), 0] | max, 9] | min else -1 end) as $m
    | [range(10) | . as $i
        | if $i == $m then esc("38;2;\($mc)") + "┴"
          elif $i < $n then esc("38;2;\($c)") + "🬋"
          else esc("38;2;64;61;82") + "🬋" end]
    | join("") + esc("0");
  # 색 기준은 Claude Usage 앱의 알림 임계값과 같다.
  def color: if . >= 95 then "255;69;58" elif . >= 90 then "255;159;10" elif . >= 75 then "255;214;10" else "50;215;75" end;
  # 이름 칸 4, 막대 10, 퍼센트 칸 4(오른쪽 정렬). 한글은 2칸을 차지한다.
  # 앞 칸 12(세션 종료 시각, 전체 줄은 비움), 이름 칸 4, 막대 10, 퍼센트 칸 4(오른쪽 정렬).
  def row($name; $namew; $w; $end; $pre; $span; $mc):
    $w.used_percentage as $p | ($p | color) as $c | ("\($p | round)%") as $s
    | { w: ($pre + 4 + 1 + 10 + 1 + 4),
        t: (# 종료 시각은 사용률 색과 상관없이 흰색이다.
            (if $end != null then esc("38;2;255;255;255") + "종료 \($end | floor | localtime | strftime("%H:%M"))" + esc("0") + "  "
             else " " * $pre end)
            + esc("38;2;\($c)") + $name + esc("0") + (" " * (5 - $namew)) + gauge($p; $c; $w.resets_at; $span; $mc) + " "
            + esc("38;2;\($c)") + (" " * (4 - ($s | length))) + $s + esc("0")) };
  .rate_limits as $r | select($r != null)
  | [ ($r.five_hour | select(.used_percentage != null) | row("세션"; 4; .; .resets_at; 12; 18000; "255;255;255")),
      ($r.seven_day | select(.used_percentage != null) | row("전체"; 4; .; null; (if $r.five_hour.used_percentage != null then 12 else 0 end); 604800; "64;200;220")) ]
  | select(length > 0)
  | (map(.w) | max) as $mw
  | ((if $cols > 0 then [$cols - $mw - 4, 0] | max else 0 end) | " " * .) as $pad
  # 앞쪽 공백이 잘리지 않도록 색 초기화 코드를 앞에 둔다.
  | map(esc("0") + $pad + .t) | join("\n")' 2>/dev/null
exit 0
