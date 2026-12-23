# agent-setup

One-command setup for running multiple Claude Code agents on a Mac: launching, coordinating, and getting notified when they need you. Tuned to keep token usage low.

<br>

## Install

Requires macOS, [Homebrew](https://brew.sh), and a logged-in GitHub CLI.

```bash
gh auth login
gh repo clone camosss/agent-setup ~/agent-setup
# Create ~/.config/agent-setup/private.json first (see private.example.json)
~/agent-setup/install.sh
```

`install.sh` installs the `Brewfile`, backs up existing settings (files as `<file>.bak.<timestamp>`, folders under `~/.claude/backups/`), copies settings into place, installs the Herdr Claude hook, and registers the daily sync. Then finish by hand:

- Run `claude` and log in
- Install work-specific plugins and skills (not in this public repo)
- If you skipped `~/.config/agent-setup/private.json` ([format](./private.example.json)), create it and run `install.sh` again. `sync.sh` requires it
- Allow Hammerspoon in Accessibility settings (image paste in Ghostty)

<br>

## What's included

| Path | Installed to | Purpose |
|------|--------------|---------|
| [`claude/settings.json`](./claude/settings.json) | `~/.claude/` | Model, compaction, blocked connectors, hooks, auto mode rules, blocked secret paths |
| [`claude/CLAUDE.md`](./claude/CLAUDE.md) | `~/.claude/` | Rules for every session |
| [`claude/hooks/`](./claude/hooks) | `~/.claude/hooks/` | Context cleanup reminders, notifications, Herdr tab markers and names |
| [`claude/skills/dispatch-work-sessions/`](./claude/skills/dispatch-work-sessions) | `~/.claude/skills/` | Coordinator opens, instructs, and closes work sessions |
| [`claude/skills/rules-distill/`](./claude/skills/rules-distill), [`skill-stocktake/`](./claude/skills/skill-stocktake) | `~/.claude/skills/` | Periodic cleanup of rules, memory, and skills |
| [`hammerspoon/`](./hammerspoon), [`herdr/`](./herdr), [`ghostty/`](./ghostty) | `~/.hammerspoon/`, `~/.config/` | Notification banners, pane layout and jumps, terminal |
| [`launchd/`](./launchd) | `~/Library/LaunchAgents/` | Daily sync at 21:00 |

<br>

## How it works

**Work sessions.** A coordinator session opens one work session per task in a new tab, sends instructions, and closes it after verifying the completion report (PR link, remaining work). Sessions with uncommitted or unpushed changes are never closed.

**Model per task.** Every work session opens with `--model`, picked from the table in [`dispatch-work-sessions`](./claude/skills/dispatch-work-sessions/SKILL.md). The script refuses to open a session without it.

| Model | Used for |
|-------|----------|
| haiku | Simple lookups, CI and error-recurrence checks |
| sonnet | Clear fixes, QA runs, PRs, status updates |
| opus | Feature work, specs, review fixes, anything touching shared or production data |
| fable | Unknown-cause bugs, wide impact analysis, production data fix reviews. Closes right after reporting |

A session that fails twice reopens one tier up. Sessions you open yourself start on the default model, and Claude suggests another in one line when the task calls for it.

**Token savings.** `autoCompactWindow` 400K, transcripts deleted after 14 days, unused connectors blocked, and [`context-hygiene.py`](./claude/hooks/context-hygiene.py) suggests `/clear` above 200K and a handoff above 300K.

**Notifications.** When an agent finishes or waits and you're not looking, Hammerspoon shows a banner and Herdr marks the tab.

**Guardrails.** Claude can't read SSH keys, AWS credentials, the GitHub CLI token, `.netrc`, or `.env` files. Auto mode asks before skipping git hooks or loosening lint and type checks.

<br>

## Sync

Edit the live files under `~` and run `./sync.sh` (or wait for the daily job). It copies them into the repo, commits, and pushes. `--dry-run` updates the working copy but does not commit. Files are copied, not symlinked, because Claude Code rewrites its settings file.

Managed files are listed in [`paths.txt`](./paths.txt). Add a line to track a new one.

**Public repo safeguards.** Using `private.json` (kept outside the repo), `sync.sh` strips private rules and `CLAUDE.md` blocks, renames listed names, and stops before committing if it finds private words, tokens or keys, email addresses, `/Users/<name>` paths, or invisible control characters. `install.sh` reverses the renames.

**Not included:** memory, transcripts, work-specific skills and plugins, credentials, Herdr guides and its integration hook.
