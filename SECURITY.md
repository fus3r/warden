# Security policy

Only the [latest release](https://github.com/fus3r/warden/releases/latest) receives security fixes. Check that you have it before reporting a problem that may already be fixed.

## Report a vulnerability privately

Use [GitHub's private vulnerability reporting](https://github.com/fus3r/warden/security/advisories/new). Do not open a public issue for a vulnerability.

A useful report names the Warden build and the macOS version, the feature involved, what an attacker gains, and the smallest safe way to reproduce it. Leave out credentials, conversations, pairing links and full logs.

Problems that matter most here:

- an approval answered without you, or shown differently from what runs;
- a session, a log or a remote host that makes Warden run a command, open a program or send a file;
- a device on your network, or the relay, that reads sessions or answers prompts without being paired;
- a change to Claude Code's or Antigravity's settings beyond what Warden announced;
- the closed-lid service doing anything other than allowing or preventing sleep.

[Sources and privacy](https://warden.readthedocs.io/en/latest/reference/privacy/) lists what Warden reads, stores and sends.
