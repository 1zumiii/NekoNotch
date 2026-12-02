<h1 align="center">NekoNotch</h1>

<p align="center"><img src="docs/images/icon.png" alt="NekoNotch icon" width="128"></p>

<p align="center"><a href="README.md">简体中文</a> · English</p>

<p align="center">
  <b>Bring your Mac's notch to life.</b><br>
  A little piano cat that runs with your CPU and sings along to your music.<br>
  System monitoring, notifications, AI usage tracking, and a per-app audio mixer, all built into your notch.
</p>

<p align="center"><img src="docs/images/notch-hero.gif" alt="The closed notch: the piano cat speeds up from idle, goes into warp past the exclamation mark and the ring, stops hard, then sings while media plays" width="612"></p>

---

NekoNotch started from [Boring Notch](https://github.com/TheBoredTeam/boring.notch) v2.8-rc.2 and is now an independent project. For inherited features such as media controls, the calendar, and the file shelf, see [README.upstream.md](README.upstream.md).

## Download and Installation

**Requires macOS 14 or later.**

### First-time Installation

1. Download the latest version from [Releases](https://github.com/1zumiii/NekoNotch/releases), extract it, and move `NekoNotch.app` to your Applications folder.
2. NekoNotch is not notarized by Apple. If macOS prevents you from opening it, try right-clicking the app in Finder and choosing Open, or run this command in Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/NekoNotch.app
   ```

3. Grant the permissions required for the features you want to use. See [Permissions](#permissions) for details.

### Updates

When a new version is available, a download link appears in the menu bar menu and the About page. NekoNotch does not automatically download or install updates.

To update, simply replace the existing app in your Applications folder. Since version 1.1.1, releases have used a consistent signing certificate, allowing system permissions to carry over between updates.

Updating from 1.1.0 or switching between a locally built version and an official release may require granting permissions again. If a previously authorized feature stops working, remove NekoNotch from the relevant permission list in System Settings and add it back.

## Features

### Piano Cat

A little pixel-art cat that lives in your notch and keeps pace with your Mac.

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/cat-speedup.gif" alt="Piano cat: speeding up from idle to its top speed short of warp" width="306"><br>Speeding up</td>
    <td align="center"><img src="docs/images/cat-warp-in.gif" alt="Piano cat: from medium load into warp, the exclamation mark flashing and the cat flying through the blue ring" width="306"><br>Into warp</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/cat-brake.gif" alt="Piano cat: the load drops to medium and the cat stops hard out of warp, sitting back, the stars sliding to a stop in three steps" width="306"><br>Out of warp (hard stop)</td>
    <td align="center"><img src="docs/images/cat-singing.gif" alt="Piano cat singing while media plays" width="306"><br>Playing media</td>
  </tr>
</table>
</div>

- **CPU-driven animation:** The harder your Mac works, the faster the cat runs. At a configurable CPU threshold, it enters warp speed, then brakes and returns to normal as the load drops.
- **Dynamic starfield:** A layered starfield with twinkling stars and occasional shooting stars.
- **Music companion:** Replace the traditional audio waveform with a singing cat and colorful floating notes. Notes can also respond to audio volume.
- **Notification companion:** The cat keeps running alongside incoming notification icons.
- **Menu avoidance:** Move your pointer over an obstructed application menu to reveal it. The notch restores itself when you are done.
- **Customization:** Adjust the cat and starfield speeds independently, customize warp behavior and note effects, and preview different animation states in Settings.

<p align="center"><img src="docs/images/menu-avoidance.gif" alt="The starry wing folds away as the pointer comes over it, uncovering the Help menu" width="420"><br>Menu avoidance</p>

Lightweight animations bring character to your notch while keeping resource usage low.

### System Monitor

Hover over or click the piano cat to see how your Mac is doing.

<p align="center"><img src="docs/images/screenshot-system-monitor.png" alt="System monitor panel" width="602"></p>

- Monitor CPU, memory, and network usage in real time, with detailed breakdowns just a click away.
- View the last 60 seconds of activity as soon as the panel opens.
- Check available storage, battery health, cycle count, and temperature.
- See which applications are using the most energy.

Network monitoring counts only Wi-Fi and Ethernet traffic to avoid double-counting VPN traffic. The system monitor shortcut can be disabled in Settings.

### Notifications

Bring notifications into the notch for a less cluttered desktop.

<p align="center"><img src="docs/images/notification.gif" alt="A notification opens the notch, stays a moment, and the notch closes again" width="425"></p>

- **Notification takeover:** Incoming notifications automatically expand the notch and remain visible for a configurable duration.
- **Independent notification display:** With notification database access enabled, notifications can appear in the notch even when system banners are disabled for the source application.
- **Priority alerts:** Time-sensitive and critical notifications receive an animated rainbow outline and stay visible longer.
- **Per-app rules:** Choose which applications can display notifications, exclude others, or show only their notification icons.
- **Full-screen support:** When the notch is hidden, notification text scrolls beneath it.
- **Click-through:** Open the corresponding conversation or content directly from notifications captured from system banners.
- **Notification history:** View and manage your last 50 notifications in a dedicated tab.
- **Focus support:** Respect your current Focus settings by default, with options to customize notification visibility.

Scheduled Focus activation is not currently detected. Notification settings also provide service status, test notifications, and restart controls.

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/notification-time-sensitive.gif" alt="The rotating rainbow outline of a time-sensitive notification" width="424"><br>Time-sensitive notification</td>
    <td align="center"><img src="docs/images/notification-full-screen.gif" alt="In full screen, a notification's text scrolls under the notch" width="315"><br>Scrolling line in full screen</td>
  </tr>
</table>
</div>

<p align="center"><img src="docs/images/screenshot-notifications.png" alt="Notifications tab" width="602"><br>Notifications tab</p>

### Dashboard and AI Usage

Keep the information you care about in one customizable dashboard.

<p align="center"><img src="docs/images/screenshot-dashboard.png" alt="Dashboard: Claude quota and the AI usage heat map" width="602"></p>

- **Flexible layout:** Arrange and resize cards on a grid to create your own dashboard.
- **Quota tracking:** Monitor Claude and Codex usage limits, with support for switching between Claude App and CLI accounts.
- **AGY context tracking:** The AGY tab of the quota card shows the context use, model and compaction count of the newest Antigravity conversation.
- **AI usage tracking:** Track combined token usage across Claude, Codex, and Antigravity (AGY), with a daily activity heatmap.
- **Usage filtering:** Select a service from the legend to view its individual usage, or hover over a day for detailed usage and percentage breakdowns.

Each heatmap cell takes the color of the most-used service that day, while color intensity represents total usage.

Token statistics include cached tokens, exclude duplicate records, and preserve previously recorded usage after session transcripts are deleted. Statistics cover only locally accessible sessions, with daily totals grouped by UTC.

See the [collector setup guide](scripts/AI_USAGE.md) for quota collection and configuration.

### Per-app Audio Mixer

Give every application its own volume controls without constantly adjusting your Mac's system volume.

<p align="center"><img src="docs/images/screenshot-mixer.png" alt="Mixer" width="602"></p>

- **Individual audio controls:** Adjust per-app volume, mute, solo, stereo balance, and mono playback.
- **Per-app audio routing:** Assign different output devices to individual applications. Audio falls back to the system default when a device disconnects and switches back when it reconnects.
- **Input and output controls:** Manage system audio output and microphone input in one place.
- **Audio scenes:** Automatically remember per-app settings and save named scenes for quick restoration.
- **Live level meters:** View individual application audio levels, with metering active only while the mixer is visible.

The audio mixer requires macOS 14.2 or later.

### More Features

**Clipboard History**

Access, copy, or remove your last 20 text clipboard entries directly from the Shelf. Entries are kept in memory only, and content marked as concealed by password managers or other applications is automatically excluded.

**Battery Alerts**

Customize multiple low-battery thresholds and display a dynamic battery indicator beneath the notch, with a flowing light effect while charging and a red glow when the battery runs low.

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/battery-charging.gif" alt="A sweep of light along the charge line while charging" width="306"><br>The charge line while charging</td>
    <td align="center"><img src="docs/images/battery-low.png" alt="A red glow under the charge line when the battery is low" width="306"><br>The red glow on a low battery</td>
  </tr>
</table>
</div>

**Multicolor Waveform**

Add a colorful, animated waveform to media playback, with adjustable color transition speed.

<p align="center"><img src="docs/images/waveform.gif" alt="The multicolor waveform beside the album art while music plays" width="272"><br>Multicolor waveform</p>

**Simplified Chinese**

Full Simplified Chinese localization, including all newly introduced features.

## Permissions

Depending on the features you enable, NekoNotch may require the following system permissions.

| Permission | Purpose |
| --- | --- |
| Accessibility | System notification banner takeover |
| Full Disk Access | Reading the notification database and Focus status |
| System audio recording | Per-app audio controls and live audio metering |
| Calendar, Reminders, Camera, and others | Features inherited from Boring Notch |

## Privacy

- Notification history and clipboard entries are stored in memory only and cleared when the app quits.
- AI quota and usage data is collected locally. NekoNotch does not upload this data.
- The app uses the GitHub API to check for updates at most once a day by default. Update checks can be disabled in the About page.

## Building from Source

**Build requirements: macOS 15.6 or later and Xcode 26 or later.**

Clone the repository and open the project in Xcode to build and run NekoNotch.

Local builds use ad-hoc signing by default. Accessibility, Full Disk Access, and other system permissions may need to be granted again after rebuilding.

### Persistent Code Signing

To retain system permissions across builds, use a consistent code signing certificate. A self-signed certificate is sufficient.

Create a certificate in Keychain Access and configure it through `Configuration/LocalSigning.xcconfig`. This file is intended for local builds and is excluded from version control.

```
CODE_SIGN_IDENTITY = <certificate name or SHA-1>
CODE_SIGN_IDENTITY[sdk=macosx*] = <certificate name or SHA-1>
CODE_SIGN_STYLE = Manual
DEVELOPMENT_TEAM =
```

The application and its XPC helper use the same signing certificate, allowing macOS to retain existing permissions across rebuilds.

## Contributing

Issues and pull requests are welcome.

For changes in each release, see [CHANGELOG.md](CHANGELOG.md).

## Acknowledgements

Thanks to [Boring Notch](https://github.com/TheBoredTeam/boring.notch) and its contributors for laying the foundation for this project.

Special thanks to the authors of [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter), [NotchDrop](https://github.com/Lakr233/NotchDrop), and other dependencies, as well as [@maxtron95](https://github.com/maxtron95) for the app icon.

## License

NekoNotch is licensed under GPL-3.0, continuing the license of the original project.

See [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES) for details.
