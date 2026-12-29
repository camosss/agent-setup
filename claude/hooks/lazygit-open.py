#!/usr/bin/env python3
"""UserPromptSubmit, UserPromptExpansion hook: /lazygit 또는 lg 만 입력하면 Claude 를 부르지 않고 Herdr 새 탭에 lazygit 을 띄운다.

지금 세션 폴더의 저장소로 열고, 같은 저장소로 연 lazygit 탭이 있으면 그 탭으로 이동한다.
"""
import json
import os
import shlex
import shutil
import subprocess
import sys

TRIGGERS = {"lg", "lazygit"}
LABEL = "lazygit"


def finish(message, event):
    print(json.dumps({
        "decision": "block",
        "reason": message,
        "hookSpecificOutput": {"hookEventName": event, "suppressOriginalPrompt": True},
    }, ensure_ascii=False))
    sys.exit(0)


def herdr(*args):
    path = os.path.expanduser("~/.local/bin/herdr")
    binary = os.environ.get("HERDR_BIN_PATH") or shutil.which("herdr") or path
    out = subprocess.run([binary, *args], capture_output=True, text=True, timeout=5)
    if out.returncode != 0:
        raise RuntimeError((out.stderr or out.stdout).strip()[:200])
    return json.loads(out.stdout)["result"] if out.stdout.strip() else {}


def main():
    data = json.load(sys.stdin)
    event = data.get("hook_event_name") or "UserPromptSubmit"
    prompt = (data.get("prompt") or "").strip()
    is_slash_command = event == "UserPromptExpansion" and data.get("command_name") == "lazygit"
    if not is_slash_command and prompt not in TRIGGERS:
        return
    pane = os.environ.get("HERDR_PANE_ID")
    if os.environ.get("HERDR_ENV") != "1" or not pane:
        finish("Herdr 안에서만 열 수 있습니다. 터미널에서 lg 를 입력하세요", event)
    cwd = data.get("cwd") or os.getcwd()
    git = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    if git.returncode != 0:
        finish(f"git 저장소가 아닙니다: {cwd}", event)
    root = git.stdout.strip()

    try:
        info = herdr("pane", "get", pane)
        workspace = (info.get("pane") or info)["workspace_id"]
        tabs = {t["tab_id"] for t in herdr("tab", "list", "--workspace", workspace)["tabs"] if t.get("label") == LABEL}
        for p in herdr("pane", "list", "--workspace", workspace)["panes"]:
            if p["tab_id"] in tabs and p.get("cwd") == root:
                herdr("tab", "focus", p["tab_id"])
                finish("열려 있던 lazygit 탭으로 이동했습니다", event)
        created = herdr("tab", "create", "--workspace", workspace, "--cwd", root, "--label", LABEL, "--focus")
        # exec 로 셸을 바꿔 q 로 끄면 탭도 함께 닫힌다
        herdr("pane", "run", created["root_pane"]["pane_id"], f"exec lazygit -p {shlex.quote(root)}")
    except Exception as error:
        finish(f"lazygit 탭을 열지 못했습니다: {error}", event)
    finish("lazygit 탭을 열었습니다", event)


if __name__ == "__main__":
    main()
