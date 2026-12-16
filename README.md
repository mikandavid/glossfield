<p align="center"><img src="docs/header.jpg" width="100%" alt="Glossfield — A glass desktop for macOS"></p>

**A little bit of 2007 for your Mac.** Glossfield puts a glass taskbar over your Dock, adds a Start menu and desktop gadgets, and gives your apps miniature illustrated icons. The actual apps stay untouched.

[Set up with an agent](#set-up-with-an-agent) · [Install yourself](#install-yourself) · [Icons](#make-an-icon) · [Undo](#undo)

![Glossfield showing the Meadow wallpaper, clock, weather, calendar, resource gauges and a working taskbar](docs/desktop.jpg)

*Rendered from the native views with sample apps and weather. [Small-screen preview](docs/compact.jpg).*

## Set up with an agent

Paste this into Claude Code, Codex or another coding agent **running locally on your Mac**:

```text
Set up my dock with https://github.com/mikandavid/glossfield
Follow AGENTS.md. Install the wallpaper and widgets too. Make matching
icons for my missing apps, review them at Dock size, and ask before
sharing anything. Open PRs for the icons I approve, up to 25 per PR.
```

The agent can draw original icons offline. It gets an illustrated [art brief](docs/ICON-STUDIO.md), a layer renderer, a local app scanner and a command that assembles a PR with its own image. **No GitHub account or paid image service is needed to use Glossfield.** Only sharing needs GitHub. App names shown to your agent are subject to that agent's data settings.

## Install yourself

Use **macOS 14.2+**, a local desktop session and Apple's Command Line Tools with Swift 6. If needed, run `xcode-select --install` and finish the system installer first. No Homebrew, package manager or `sudo`.

```sh
git clone https://github.com/mikandavid/glossfield.git
cd glossfield
./glossfield install --dry-run
./glossfield install
```

On first install, Glossfield saves four Dock settings, moves the Dock to the bottom, sets its tile size to 35, disables auto-hide and magnification, and restarts the Dock. It installs `~/Applications/Glossfield.app`, sets up a per-user login job, and applies **Meadow** to the primary desktop. Use `./glossfield install --wallpaper keep` to keep your picture. Installation doesn't upload anything, modify other apps, change system trust or ask for Full Disk Access.

**One primary display, one visible bottom Dock.** Leave full screen and pause other Dock replacements before installing. The native Dock still handles pinning, minimized windows and app-specific menus. Click the chevron next to the battery to reveal it. After five seconds, move away to bring Glossfield back.

## Find your way around

| Try this | What happens |
| --- | --- |
| Click the landscape orb | Open favorite apps, folders, settings or **Personalize**. |
| Right-click the bar | Switch wallpapers, desktop shortcuts, gadgets or resource indicators. |
| Hover over an app | See CPU and memory. Gold marks the front app; orange and red indicate sustained CPU use; violet marks a large memory footprint. |
| Click Downloads | Scroll recent files, drag one out, ⌘-click to reveal, or **Force Click** / press **Space** to preview. Esc closes the preview, then the fan. |
| Drag a file over a running app | Bring it forward after a short pause. Drop on Downloads to copy, or on the Bin to confirm trashing. |
| Click the speaker | Pick audio devices, adjust levels or mute. No audio driver or recording. |

![Meadow, Afterglow and Moonrise](docs/landscapes.jpg)

**Meadow · Afterglow · Moonrise** — three original 3200 × 2000 landscapes. Put your own JPG, PNG or HEIC in `~/Library/Application Support/Glossfield/Wallpapers/` and run `./glossfield restart` to add it to the menu.

Clock, calendar, CPU/RAM meters and the Weather shortcut live on the desktop. For an optional live forecast, give a city label and coordinates, e.g. `./glossfield weather Lisbon 38.72 -9.14`. This sends rounded coordinates (not the label) to [Open-Meteo](https://open-meteo.com/) for Celsius forecasts; no location permission. Use `./glossfield weather off` to stop. [Data terms and privacy](NOTICE.md).

### Optional Microsoft icons · not open source

Prefer the classic Windows look? The [separate theme](themes/microsoft/README.md) maps **561 Windows 7 icons and 139 Windows XP icons** to familiar apps and folders. Only use it if you have the necessary rights. The Microsoft images are not bundled, licensed by this project, or fetched by setup. It also supports local collections and optional Bliss and Harmony wallpapers.

## Make an icon

The included library starts with **124 apps and 193 designs**. Unknown apps display their native icon immediately. Browse [the catalog](docs/CATALOG.md), pick a variant or draw something new:

```sh
./glossfield icons scan                         # local JSON: missing apps, pins first
./glossfield icons choose claude art            # choose 'primary' to switch back
./glossfield restart
```

To add a new app, substitute its actual name and bundle ID and supply an original transparent PNG or a [JSON drawing](docs/bolt.json):

```sh
./glossfield icons add spark 'Spark' org.example.Spark docs/bolt.json
./glossfield icons sheet spark
open .local/review.png
./glossfield icons apply
./glossfield restart
```

Drafts stay in `.local/` and the installed copy stays in your home directory. [How to draw, iterate and share](CONTRIBUTING.md). Contributions are limited to **25 apps per PR**, with an automatically generated contact sheet, not a capture of your desktop.

<details>
<summary>See an example 25-app review sheet</summary>

![25 example app miniatures on light and taskbar backgrounds](docs/icons.png)

</details>

## Update and troubleshoot

```sh
git pull --ff-only
./glossfield install     # preserves your wallpaper on updates
./glossfield doctor
```

- **No bar?** Exit full screen. Check for a visible bottom Dock, login-item approval in System Settings, and a bottom inset of 36–144 pt in `doctor`. Then `./glossfield restart`. Gadgets need at least 585 pt of usable height. Existing macOS widgets aren't removed.
- **Downloads?** macOS may ask on first use. Check Privacy & Security → Files & Folders if denied. Unchanged builds are reused; `./glossfield icons sync && ./glossfield restart` never re-signs the app. A new ad-hoc binary may prompt again. If you have a code-signing certificate, `./glossfield install --identity 'CERTIFICATE_FINGERPRINT'` remembers that signer for updates. No signing key is shared or created.
- **Only want to build?** `./glossfield build` compiles locally and prints the bundle path. This is a source release, not a notarized download. [Tests and development](CONTRIBUTING.md).

## Undo

Click the orb → **Restore Mac…** to stop the bar, remove login startup and restore the settings Glossfield changed. Or run:

```sh
./glossfield uninstall
```

The command also removes the app. It preserves any Dock settings you changed afterward, local artwork and preferences. Restore the wallpaper from the same Space and display; dynamic wallpaper behavior may need to be reselected in System Settings. [Recovery notes](docs/RECOVERY.md).

---

[MIT](LICENSE) for the software. [Artwork, trademarks and third-party credits](NOTICE.md). Independent community project, not affiliated with Apple, Microsoft or the apps pictured.
