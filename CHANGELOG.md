# Changelog

## 0.4.0 beta (build 17)

- Stop holding permission requests from scripts. With Warden open, a `claude -p` run that asked for a permission it lacked could wait ten minutes for an answer in Warden. Claude Code now refuses the call right away, as it does without Warden. Programs that answer requests themselves, such as VS Code and Claude Desktop, still share theirs with Warden.
- Open Settings in the middle of the screen.

## 0.4.0 beta (build 16)

- Show several limits next to the lantern, each with its name, such as Claude 71% and Codex 10%. A subscription shows its fullest limit, and pointing at the lantern says which one that is. Turn this on in the guide or in Settings, where you can also choose single limits. A limit you chose before stays; the single number for the fullest limit is now **The fullest of all** in that list.
- Put them in two rows beside a MacBook's notch, where macOS hides an item that is too wide.
- Open Settings when you open Warden again while it runs, so that a hidden lantern can still be reached.
- Keep the icons in the menu on macOS 27, which hides them unless an app asks. They tell an approval from a failure.
- Fix a phone's request that could hang when it arrived just as another connection closed.

## 0.4.0 beta (build 15)

- Follow Antigravity sessions after connecting it in Settings: the CLI's status line reports context, plan limits per model group and approvals waiting, and hooks report turns in the CLI and the Antigravity app. An ended CLI conversation reopens in a new Terminal tab.
- Read Claude limits again every ten minutes, including the Fable limit. Since Claude Code keeps a separate sign-in for a folder named in `CLAUDE_CONFIG_DIR`, the default account now runs without it, which also fixes resuming its sessions.
- Stop idle sessions' status lines from starting a limit window again: a reading is dated by its session's last answered request, a reset inside a window keeps one period, and repeats of past weeks are removed once.
- Price current Claude and OpenAI models, count Codex and Claude Fast mode apart at twice the price, leave Codex auto-review out of plan limits, and weigh Claude Fable 5.2 as the plan meters it.
- Read compressed Codex logs with the `zstd` tool when it is installed.
- Show the whole command, or a tool's arguments, before you approve it. Longer ones say how much is left out.
- Keep quiet when Warden.app is deleted without disconnecting: its hooks no longer report errors in Claude Code and Antigravity, and your own status line runs again. If you connected an earlier version, disconnect and connect once more to get these hooks.
- Keep a settings file that is a link, as in a dotfiles folder, linked and private.
- Find `claude` and `codex` installed through nvm, fnm, Volta, mise, asdf or pnpm, and stop waiting for a command that does not answer.
- Leave backup copies of an account folder alone, and refuse to connect while Warden runs from its disk image.
- Fix the phone example script, which could send a file from your Mac when an alert started with `@`. If you added it before, delete `notify-phone.sh` and add it again.
- Open a link in Live Output only when the file behind it is a document, refuse to type a folder name with control characters into Terminal, and ignore impossible numbers from a remote host.
- Fix the Docker image of the self-hosted relay, which did not start.
- Offer the download under one name, `Warden.dmg`, signed without a certificate. Working with the lid closed needs one, so downloads no longer include it, and macOS may ask again before Warden can control Terminal.

## 0.4.0 beta (build 14)

- Add Live Output, a window of read-only terminals for active local Claude Code and Codex agents, including Codex runs started by Claude Code. Each pane shows the agent's replies as its command-line interface formats them, with a status line for the turn's running time and latest command.
- Show commands and tool output on request, in one pane or in all of them with ⌃O, and zoom one agent with ⌘1 to ⌘9.
- Force quit a running local Codex session from its pane, or stop its turn on a shared Codex server.

## 0.4.0 beta (build 13)

- Stop saved Claude background jobs without recent conversation activity from reappearing as live sessions.
- Keep cached Claude waits from replacing newer prompts and triggering incorrect alerts; resume closed conversations without attaching to expired background jobs.
- Open Codex conversations from the ChatGPT desktop app through their exact chat links.
- Trace alert and preview sound choices locally without recording conversation content or custom filenames. A specific wrong-voice report remains unconfirmed.

## 0.4.0 beta (build 12)

- Open setup guides on the official documentation site from the README, downloads and release notes.
- Add relay hosting instructions to the documentation, including Cloudflare and phone deployment.

## 0.4.0 beta (build 11)

- Follow Linux agents after SSH authentication expires with a temporary collector in memory, without installing remote files, packages or services.
- Send redacted observations over end-to-end encrypted HTTPS, with a fresh connection challenge, bounded packets and explicit unavailable states.
- Include a hosted agent relay on Cloudflare Workers Free, with an optional self-hosted Worker or Node relay.

## 0.4.0 beta (build 10)

- Sign in interactively in Terminal for passwords, security keys and phone approval, then reuse the approved SSH connection without changing SSH configuration.
- Show authentication-required states after access expires, stop automatic authentication attempts, and resume monitoring after manual sign-in.
- Return to identified existing GNU screen sessions and retain older logs belonging to still-running remote agents after reconnecting.

## 0.4.0 beta (build 9)

- Follow Claude Code and Codex on Linux hosts through independent SSH connections, with filtered remote states, counters and provider quota readings in the Mac menu.
- Add SSH host settings, automatic reconnection, explicit disconnected states and navigation to identified existing tmux panes or a unique Terminal/iTerm SSH tab.
- Keep remote process IDs separate from Mac navigation and train-guard controls, and remote quota readings separate from local token history.

## 0.4.0 beta (build 8)

- Return Codex questions to the correct VS Code terminal by excluding tool app servers from terminal matching. Report a missing editor terminal instead of activating an unrelated window.
- Add an option to sleep after all agent work, unanswered prompts and supervised jobs finish when using closed-lid mode.
- Add timed, custom-date and indefinite train-guard exceptions for all jobs, while preserving per-session controls.
- Remind users before Codex reset credits expire, with provider-backed expiry dates and manually entered Claude reset reminders.
- Bundle train-guard 0.5.1.dev0 with standalone enforcement of all-jobs exception expiry, including when Warden is closed.

## 0.4.0 beta (build 7)

- Alert for Codex questions while the agent keeps working, without repeating the alert when the turn ends with the same question open.
- Open Settings and report windows reliably from the menu.
- Correct session liveness and preserve saved usage when source logs are no longer available during migration.
- Keep usage reads and approvals on the selected account, and stop monitoring accounts that have been removed.
- Escape special characters in Claude Code hook paths.
- Revoke pending phone state requests when a device is unpaired, so it cannot receive later updates.
- Expand the documentation with illustrated guides for setup, sessions, notifications, history, power and phone access.

## 0.4.0 beta (build 6)

- Native menu bar monitoring for Claude Code and Codex, with session navigation, supported approvals, notifications and widgets.
- Context and quota readings, local usage history and work-planning estimates.
- A replayable interactive guide with live state, saved progress and safe approval practice.
- An offline universal train-guard runtime for Apple silicon and Intel Macs.
- Keep Awake for active sessions, supervised jobs and answerable prompts on a paired phone, with battery and thermal safeguards.
- Local phone pairing, including correct local-mode selection when no relay is configured and all Home Screen icons.
- Optional encrypted phone relay source and Docker deployment instructions for self-hosting.
- Universal DMG and ZIP downloads, an optional VS Code terminal companion, source and artifact identification, and bundled license notices.

Requires macOS 14 or later. This beta is not notarized. A hosted relay is not included; physical phone, Intel Mac and closed-lid checks remain part of external beta testing.
