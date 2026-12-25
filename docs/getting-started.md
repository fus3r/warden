# Install Warden

Install the app, open the lantern menu, and follow the built-in guide. Warden requires **macOS 14 or later**, on Apple silicon or Intel. Changes are tested on macOS 26 Tahoe and macOS 27 Golden Gate.

## Install on your Mac

1. Download [**Warden.dmg**](https://github.com/fus3r/warden/releases/latest/download/Warden.dmg).
2. Open it and drag **Warden** into **Applications**. If no window opens, click **Warden** in the Finder sidebar.
3. Open Warden. Look for the lantern in your menu bar.

Drag it there before connecting anything: Warden cannot add its hooks while it runs from the disk image. The [release](https://github.com/fus3r/warden/releases/latest) also has a ZIP. Both contain the app and its train-guard runtime. No Python, Xcode, or personal server is needed.

### First launch of this beta

This beta is not notarized by Apple, so the first time macOS says **“Warden” Not Opened** and that it could not verify the app. Click **Done**, not the highlighted **Move to Trash**. Then go to **System Settings → Privacy & Security**, scroll down to the message about Warden, choose **Open Anyway**, and confirm with your password. [Apple describes the same steps](https://support.apple.com/102445). You do this once for each version you download.

Do not disable Gatekeeper or remove quarantine in Terminal. If macOS says the app is damaged or will damage your computer, stop installing and [report the message](https://github.com/fus3r/warden/issues).

## Follow the interactive guide

The guide opens on a fresh installation. Reopen it with **Interactive Guide…** in the menu or **Settings → Setup**. Progress is saved, and you can explore chapters in any order. The practice approval never executes a command.

<figure markdown="span">
[![Warden's interactive guide, with eight chapters and sample sessions in the Find your agents chapter.](assets/screenshots/interactive-guide.png)](assets/screenshots/interactive-guide.png)
<figcaption>The built-in guide walks through the app. Sessions shown here are sample data.</figcaption>
</figure>

## Connect your first session

1. Start Claude Code or Codex in your usual terminal.
2. For Claude Code, choose **Connect…** in the guide. Warden previews the changes and backs up existing settings. Codex monitoring needs no configuration.
3. Check that the session appears in the lantern menu. Click it to return to its terminal.
4. Choose notifications in **Settings → Setup** and try the test. macOS Focus and alert settings still determine whether a banner appears.

See [Connect your sessions](guide/connections.md) for multiple accounts and the optional VS Code companion.

<figure class="warden-settings-shot" markdown="span">
[![Warden Settings on the Setup tab, showing session connections, notification permission, and Open at login.](assets/screenshots/settings-setup.png)](assets/screenshots/settings-setup.png)
<figcaption>Setup brings connections, notification permission, and startup choices together. Preview state shown here.</figcaption>
</figure>

## Choose the extras you need

| If you want to… | Set up… |
| --- | --- |
| Supervise long local jobs | [train-guard](guide/train-guard.md) |
| Prevent sleep during work | [Keep Awake](guide/power.md) |
| Answer from a phone on the same network | [Phone access](guide/phone.md) |
| Change sounds, quiet hours, or shortcuts | [Notifications and sounds](guide/notifications.md) |

Each is optional. Start with a coding session and add the extras when you need them.

## Update or uninstall

Warden does not check for updates. To update, quit it, replace the app in Applications, then open it as you did the first time. Settings and history are kept. macOS may ask again before Warden can control Terminal.

Before uninstalling:

1. In **Settings → General**, disconnect Claude Code, Antigravity and any other connected account.
2. In **Settings → SSH**, remove your hosts. This also stops a collector you started for HTTPS monitoring.
3. Turn off **Open at Login**, and the closed-lid service if you enabled it.
4. To remove Warden's train-guard installation, wait for supervised jobs to finish and choose **Remove…** in Settings. It can also remain installed separately.
5. Remove Warden.app and the optional VS Code companion.

See [Data locations](reference/privacy.md#data-locations) to remove collected data.

**Next:** [Connect your sessions →](guide/connections.md)
