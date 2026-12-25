# Connect your sessions

Warden discovers local Claude Code and Codex sessions. Connect Claude Code for exact context readings and approval buttons, and connect Antigravity to follow its sessions and plan limits; add the VS Code companion for precise terminal selection.

For agents running on a Linux server, use **Settings → SSH**. See [Remote agents over SSH](remote-ssh.md) for key authentication, tmux navigation and clusters.

<figure class="warden-settings-shot" markdown="span">
[![Warden's General settings with Claude Code connection, prompt answering, account usage reads, and Long Jobs.](../assets/screenshots/settings-general.png)](../assets/screenshots/settings-general.png)
<figcaption>General contains connections, prompt answering, and account usage reads. The preview has not connected Claude Code.</figcaption>
</figure>

## Claude Code

1. Start a Claude Code session in your usual terminal or editor.
2. Choose **Connect Claude Code** in Warden's menu, Settings, or interactive guide.
3. Review the proposed changes, then connect.
4. Send a prompt in Claude Code and check that Warden shows the session.

Warden adds a status line and lifecycle hooks to the account's `settings.json`. It preserves unrelated settings and an existing custom status line: the bridge runs your command with the same input and prints its output. The file is written again with its keys in alphabetical order.

Before changing the file, Warden saves the original as `settings.warden-backup.json` and the state before each change as `settings.warden-previous.json`. For the default account, these live in `~/.claude/`.

**Disconnect** removes Warden's hooks and restores the custom status line. If the app moves or Claude Code gains new hook events, the menu can offer to repair the connection. Warden adds only events supported by the installed Claude Code version. If Warden.app is deleted without disconnecting, its hooks do nothing and your own status line runs again.

The bridge records context, limit readings, event types, session titles, and process/terminal identifiers. It does not store prompts or replies. Approval records keep only the tool name; failure records keep only the error type.

While Claude Code runs, Warden also reads its documented `claude agents --json` status once a minute and when you open the menu. This adds live process information and waits that hooks or transcripts may not show, such as a sandbox request or open dialog.

## Codex

Start Codex as usual. Warden reads recent session logs under `$CODEX_HOME/sessions` or `~/.codex/sessions`, and thread names from `session_index.jsonl`. It preserves an existing `notify` command.

Context is estimated from the last input token count and logged capacity. Spawned threads and reviews are grouped with the session that started them.

Monitoring and answering have different coverage: [Approvals and questions](prompts.md#codex) explains the shared terminal server and sessions whose prompts stay in their own window.

## Antigravity

1. Install Google's Antigravity CLI (`agy`) and sign in once in a terminal.
2. Choose **Connect** next to **Antigravity** in **Settings → General**.
3. Review the proposed changes, then connect.
4. Start `agy` in a terminal and send a prompt. The session appears on its next state change.

Warden adds a status line command to `~/.gemini/antigravity-cli/settings.json`, and a `warden` hook set for `SessionStart`, `PreInvocation` and `Stop` to `~/.gemini/config/hooks.json`, which the CLI and the Antigravity app share. Antigravity's own status line stays, with Warden's line below it. A custom status line keeps running: the bridge runs your command with the same input and prints its output. Other settings and hook sets stay as they are.

Before changing a file, Warden saves the original as `settings.warden-backup.json` or `hooks.warden-backup.json` beside it, and the state before each change as `.warden-previous.json`. **Disconnect** removes Warden's hooks and restores your status line.

The CLI runs its status line each time a session's state changes. That gives Warden the conversation, its title, model, context use, plan limits, and whether a tool waits for your approval. Hooks report when a turn starts and stops, also in the Antigravity app, which runs no status line: the app's conversations show their state but no context or limits. A stop counts as a question when the final reply, read from the end of the session's transcript, asks one.

The bridge records context, limit readings, event types, conversation titles, and process identifiers. It does not store prompts, replies, or the account email and plan that the status line also carries. Answer approvals in Antigravity itself: Warden alerts you but cannot answer them.

Warden never contacts Google, and runs `agy` only when you reopen an ended conversation, in Terminal. Antigravity's terms do not allow other software to use its sign-in, so every reading comes from the status line and hooks Antigravity runs itself. Headless `agy -p` runs start no status line.

## VS Code companion

The optional companion selects the exact integrated terminal and window, including terminals in editor tabs and windows for other projects.

1. Download **`warden-terminal.vsix`** from [the latest release](https://github.com/fus3r/warden/releases/latest).
2. In VS Code, choose **Extensions → … → Install from VSIX…**.
3. If VS Code requests a reload, wait until your sessions can be interrupted.
4. Click a local session under **Working**, then click **Open Conversation** and check that its terminal comes forward.

Without the companion, Warden activates the live host app. From a source checkout, `./Scripts/install-editor-extension.sh` installs it.

## Several accounts

Warden discovers account folders beside the defaults, such as `~/.claude-work` and `~/.codex-personal`, when they hold sessions of their own. A copy of an account folder, such as a backup, is read for history but its account is not asked for limits. Use **Settings → General → Add Account Folder…** for folders elsewhere, including those selected with `CLAUDE_CONFIG_DIR` or `CODEX_HOME`.

Each account keeps its own sessions, limits, history, and Claude Code connection. Named accounts prefix their limits, such as **work 5h**. Connecting one Claude account changes only that account's settings file.

## Scripts and status bars

The helper at `Warden.app/Contents/Helpers/WardenBridge` provides a compact summary:

```sh
/Applications/Warden.app/Contents/Helpers/WardenBridge status
/Applications/Warden.app/Contents/Helpers/WardenBridge status --json
```

It reads counts and limits only; session titles and folders stay in the app. For scripts that react to events, see [Automations](automations.md).

**Next:** [Sessions and the menu →](sessions.md)
