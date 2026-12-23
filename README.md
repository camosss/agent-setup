# agent-setup

Personal dotfiles for running multiple Claude Code agents on a Mac, published from live settings by a sync script that stops before private information reaches this public repo.

- **Guarded public sync.** `sync.sh` strips and renames private details, then refuses to commit if anything suspicious is left.
- **Coordinated work sessions.** One coordinator opens a session per task, verifies the result, and closes it.
- **A model per task.** Every session starts on the cheapest model that fits the work.

Read it as a worked example rather than a tool to install as is. The rules, script comments, and script output are in Korean.

<br>

## Public repo safeguards

`sync.sh` copies the live files into the repo and filters them using `~/.config/agent-setup/private.json`, which stays outside the repo ([format](./private.example.json)).

1. **Strip.** Removes private `CLAUDE.md` blocks, the auto mode rules, blocked paths, and plugin marketplaces that mention private words, plus the auto mode environment and listed environment variables.
2. **Rename.** Replaces listed private names with generic ones. `install.sh` reverses this on your own machine.
3. **Stop.** Exits before committing if it still finds any of these:
   - private words, in file contents or file names
   - tokens or private keys
   - email addresses
   - `/Users/<name>` paths
   - invisible or text-direction control characters

It does not recognize internal URLs on their own, so add those domains to `private_pattern`. [`tests/smoke.sh`](./tests/smoke.sh) runs both scripts against a throwaway home folder and checks that planted samples are blocked.

<br>

## Install

> [!WARNING]
> `install.sh` replaces your settings with mine.
> - `~/.claude/CLAUDE.md` is replaced entirely with my Korean work rules, including ones that let Claude act without asking.
> - `~/.claude/settings.json` takes this repo's values, including `model`, `language`, and `hooks`. Only your auto mode rules, blocked paths, plugin marketplaces, and `OTEL_RESOURCE_ATTRIBUTES` are kept.
>
> Your previous files are backed up first. To go back, copy `<file>.bak.<timestamp>` over the original.

Requires macOS, [Homebrew](https://brew.sh), and a logged-in GitHub CLI.

```bash
gh auth login
gh repo clone camosss/agent-setup ~/agent-setup
# Create ~/.config/agent-setup/private.json first (see private.example.json)
~/agent-setup/install.sh
```

`install.sh` installs the `Brewfile`, backs up existing settings (files as `<file>.bak.<timestamp>`, folders under `~/.claude/backups/`), copies settings into place, and installs the Herdr Claude hook. Then finish by hand:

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

Edit the live files under `~` and run `./sync.sh`. Nothing syncs on a schedule. It copies them into the repo, applies the [safeguards](#public-repo-safeguards), commits, and pushes. `--dry-run` updates the working copy but does not commit. Files are copied, not symlinked, because Claude Code rewrites its settings file.

Managed files are listed in [`paths.txt`](./paths.txt). Add a line to track a new one.

**Not included:** memory, transcripts, work-specific skills and plugins, credentials, Herdr guides and its integration hook.

<br>

## License

[MIT](./LICENSE). `rules-distill` and `skill-stocktake` come from ECC and keep their own MIT license files.
