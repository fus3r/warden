<div align="center">
  <img src="docs/assets/warden_logo.png" width="96" height="96" alt="Warden's lantern">
  <h1>Warden</h1>
  <p><strong>See where your Claude Code and Codex limits go, and which session needs you.</strong><br>
  A free, open-source app for the macOS menu bar. It follows Antigravity too.</p>
  <p>
    <a href="https://github.com/fus3r/warden/releases/latest/download/Warden.dmg"><strong>Download for macOS</strong></a> ·
    <a href="https://warden.readthedocs.io/en/latest/">Documentation</a> ·
    <a href="CHANGELOG.md">Changelog</a>
  </p>
  <p><sub>macOS 14 or later, Apple silicon and Intel. Not notarized yet, so macOS stops the first launch: click <b>Done</b>,<br>
  then <b>System Settings › Privacy &amp; Security › Open Anyway</b>. Only once per download.</sub></p>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/limits-dark.png">
    <img src="docs/assets/screenshots/limits.png" width="720" alt="Warden's Limits report: 62% of the weekly Claude limit used, split among the projects storefront, research and website, with their share for each of the last 30 days">
  </picture>
  <br><sub>The Limits report, with sample data.</sub>
</p>

## What Warden does

**Shows where a limit went.** Anthropic and OpenAI report one percentage for your whole account. Each time it rises, Warden splits the rise among the projects and sessions that were using tokens, so you can see what took your 5-hour window or your week. Use from the web or another computer stays visible as such.

**Counts your tokens.** Tokens and requests per day, project, model and account for up to 90 days, with cache reads and writes apart. Export them to CSV, or add what the same tokens would cost at API prices. Enter the price of your plan, and Warden shows what each project took of it.

**Warns you before you run out.** The menu marks where an even pace would put you and estimates when a window will be used up. The Work Planner checks whether there is room for a session of 30 minutes to two hours. The menu bar itself can show your limits, such as Claude 71% and Codex 10%.

**Tells you who is waiting.** Sessions that need an approval or an answer come first, with an alert if you want one. Click a session to return to its terminal, or allow, deny and answer from the menu.

**Keeps you in reach.** Watch what every agent is doing in read-only panes, follow agents on Linux servers over SSH, answer from a phone on the same Wi-Fi, keep the Mac awake while agents work, and pause long jobs on battery with [train-guard](https://github.com/fus3r/train-guard). All of these are optional.

<p align="center">
  <img src="docs/assets/screenshots/menu.png" width="330" alt="Warden's menu: a Claude session waiting for approval with Allow and Deny below it, two working sessions with their context, and the Claude and Codex limits with their resets">
  <br><sub>The menu, with sample sessions.</sub>
</p>

| | Claude Code | Codex | Antigravity |
| --- | --- | --- | --- |
| Sessions and alerts | ✓ | ✓ | Once connected |
| Context use | Exact once connected | Estimated | Exact, in the CLI |
| Plan limits | ✓ | ✓ | While its CLI is open |
| Token history and limits by project | ✓ | ✓ | – |
| Answer approvals from Warden | Once connected | [Terminal sessions](https://warden.readthedocs.io/en/latest/guide/prompts/#codex) | – |

The split by project and the API prices are estimates, and Warden labels them as such. [How limits are divided →](https://warden.readthedocs.io/en/latest/guide/history/#limits)

## Install

1. Open [Warden.dmg](https://github.com/fus3r/warden/releases/latest/download/Warden.dmg) and drag Warden into Applications. If no window opens, click **Warden** in the Finder sidebar.
2. Open it. macOS says **“Warden” Not Opened**, because this beta is not notarized by Apple. Click **Done**, not the highlighted **Move to Trash**, then open **System Settings › Privacy & Security** and click **Open Anyway**.
3. Look for the lantern in the menu bar. Your recent Claude Code and Codex sessions are already there, and a short guide shows the rest.

Exact context and answers for Claude Code, and everything for Antigravity, need **Connect** in Settings. Warden shows what it will add to their settings files, keeps a backup, and **Disconnect** takes it out again.

## Privacy

Warden has no account, no analytics and no update check, and your history stays on your Mac. It reads the session logs that Claude Code and Codex already keep there. It never reads your sign-ins or API keys: for your limits, it asks your own `claude` and `codex` commands, which contact Anthropic and OpenAI as they always do. Remote hosts, phone access, status pages and scripts connect only once you set them up. [What Warden reads, stores and sends →](https://warden.readthedocs.io/en/latest/reference/privacy/)

## Build and contribute

The [development guide](https://warden.readthedocs.io/en/latest/development/) covers building from source and the tests. Bug reports and small pull requests are welcome: start with [CONTRIBUTING.md](CONTRIBUTING.md), or [report a problem](https://github.com/fus3r/warden/issues/new?template=bug.yml).

Warden is a beta made by one person, and it is not affiliated with Anthropic, OpenAI or Google. [MIT license](LICENSE); bundled sounds and dependencies keep [their own](NOTICE.md).
