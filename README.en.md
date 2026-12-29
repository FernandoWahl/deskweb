<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="DeskWeb icon">
</p>

<h1 align="center">DeskWeb</h1>

<p align="center">A living desktop for macOS and Windows 11: wallpapers that follow your local sky in real time, widgets for weather, calendar, system, GitHub and GitLab, your AI agents in view and profiles that switch on their own. Or any web page as the background, one per display.</p>

<p align="center">
  <a href="https://github.com/FernandoWahl/deskweb/releases">Download</a> ·
  <a href="docs/API.md">API for pages</a> ·
  <a href="docs/DESENVOLVIMENTO.md">Development</a> ·
  <a href="locales/README.md">Translate</a> ·
  <a href="https://github.com/sponsors/FernandoWahl">Sponsor ❤️</a> ·
  <a href="README.md">Português</a>
</p>

![Live Sky: sunset over the mountains, with clock, sunrise and sunset, moon and weather](docs/images/ceu.png)

## What it is

DeskWeb lives in the Mac menu bar (or the Windows tray, near the clock) and puts a web page behind the desktop icons, in place of the wallpaper. It can be a website, a dashboard, a project of yours on `localhost` or an HTML file. Each display has its own URL, and the page knows which screen and which desktop (Space) it is on.

With no URL set, it shows one of the pages that come with the app:

| Page | What it shows |
|---|---|
| **Live Sky** | The sky where you are, at the right time: color by the sun's height, sun and moon on their arc, moon phase, sunrise and sunset, current weather and landscapes (mountains, dunes, sea, city…) |
| **Mac Panel** (**System panel** on Windows) | CPU, memory, network, disk, power, system and Docker in cards that update on their own |
| **Classic Clock** | Clock, date and the number of the screen and desktop |

The Sky has 10 landscapes, and each one changes with the time, weather, season and moon:

![Four Sky scenes: city at night, dunes at sunset, glacier at dawn and station in the rain at noon](docs/images/cenas.png)

A full day on each wallpaper, from before dawn to the next night:

<table>
  <tr><td align="center"><img src="docs/images/gifs/ceu-montanhas.gif" width="400" alt="Sky · Mountains"><br><sub>Sky · Mountains</sub></td><td align="center"><img src="docs/images/gifs/ceu-colinas.gif" width="400" alt="Sky · Hills"><br><sub>Sky · Hills</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-dunas.gif" width="400" alt="Sky · Dunes"><br><sub>Sky · Dunes</sub></td><td align="center"><img src="docs/images/gifs/ceu-mar.gif" width="400" alt="Sky · Sea"><br><sub>Sky · Sea</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-cidade.gif" width="400" alt="Sky · City"><br><sub>Sky · City</sub></td><td align="center"><img src="docs/images/gifs/ceu-floresta.gif" width="400" alt="Sky · Forest"><br><sub>Sky · Forest</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-lago.gif" width="400" alt="Sky · Lake"><br><sub>Sky · Lake</sub></td><td align="center"><img src="docs/images/gifs/ceu-campo.gif" width="400" alt="Sky · Countryside"><br><sub>Sky · Countryside</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-estacao.gif" width="400" alt="Sky · Central Station"><br><sub>Sky · Central Station</sub></td><td align="center"><img src="docs/images/gifs/ceu-glaciar.gif" width="400" alt="Sky · Glacier"><br><sub>Sky · Glacier</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/relogio-classico.gif" width="400" alt="Classic Clock"><br><sub>Classic Clock</sub></td><td align="center"><img src="docs/images/gifs/painel-mac.gif" width="400" alt="Mac Dashboard"><br><sub>Mac Dashboard</sub></td></tr>
</table>

![Mac Panel: CPU, memory, network, disk, power and system cards](docs/images/painel.png)

## Widgets

The gallery has 65 ready-made widgets (Settings › Widget Gallery), 62 of them also on Windows, installed with one click and placed on a grid over the page. Each has its own options, and you can write your own in a `.widget.vue` file.

![Gallery widgets: current weather, 5-day forecast, calendar, pomodoro, world clock, sun of the day, network, moon phase, battery and exchange rate](docs/images/widgets.png)

## Features

These work on both systems and are described with the Mac names and shortcuts; see [Differences on Windows](#differences-on-windows) for what changes.

- **Each display your way** (Settings › Screens): a map shows the displays where they really are. Each one follows the active profile or keeps a profile of its own, and shows the wallpaper, photos and videos just for it, a website or nothing. You can give it a nickname, and everything is remembered when the display is reconnected. On the Mac, a desktop (Space) can also have a profile of its own; the others stay the same as the display. To take a widget from one monitor to another, drag it in **Edit widgets** or use **Move to** in the right-click menu.
- **Widgets** on a grid over the page: the ones from the gallery (clock, CPU, weather, GitLab and more) and any you write in a `.widget.vue` file (with a guide in Settings and in [docs/WIDGETS.md](docs/WIDGETS.md), in Portuguese).
- **Photos and videos as background**: drag files or a folder to the desktop in interaction mode, or choose them in Settings › Wallpapers › Photos and videos. They change over time, with the widgets on top; videos always play without sound. Files stay where they are: anything moved away is skipped.
  <!-- Temas escondidos até serem refeitos:
  - **Themes** (Settings › Themes): Dev, Minimalist and Focus set wallpaper, widgets and positions in one click, in a new profile. **Share my desktop** saves yours to a `.deskwebtheme`, without accounts, keys, city, URLs or texts, which opens on Mac and Windows.
  -->
- **Mac data for the page**: screen, desktop, settings, weather and system metrics, through JavaScript (`window.deskweb`) or the URL. See the [API](docs/API.md).
- **Interaction mode** (`⌃⌥⌘I`): the page comes to the front and takes mouse and keyboard; the same shortcut sends it back. It can also stay **always on** (Settings › General and About), with Finder icons removed from the desktop. Right-click opens the **desktop menu**: add a widget in the clicked square, a widget's options, size, duplicate and remove, wallpaper, profile, pause, reload and copy the desktop image; on a link, open it in the browser and copy it.
- **Apps, folders and files on the desktop**: drag them from Finder or the Dock onto the desktop in interaction mode, or use Add app… and Add folder… on right-click. A click opens them; a folder's menu lists its contents and opens it in Terminal. Widgets have links too: PRs, MRs, pipelines, kanban cards and meetings (Join button) open in the browser, and Mac widgets open the matching app or setting.
- **Backup and restore** (Settings › Backup, or at the end of the welcome tour): choose what to save (profiles, wallpapers, widgets and what you log in them, settings and accounts) in a `.deskwebbackup` file. With accounts, a password is required and the file is encrypted. The last restore can be undone. In the **Automatic** tab, the app makes one a day in the folder and at the time you choose, and keeps the latest ones (2 by default).
- **Language and formats**: English, Portuguese and Spanish; date, 12/24 h time and °C/°F. Changes apply right away, Settings included.
- **Widget gallery**: 65 ready-made widgets (clock, CPU and other Mac metrics, weather and sky, Mac calendar and reminders, time and dates, productivity, water, coffee, habits and other daily counters, DeskWeb's own profiles, workouts and nutrition from openGym and openNutrition, AI agents, GitHub, GitLab and Kanbanize/Businessmap boards) to install in one click, with notice of new versions.
- **Accounts**: add the address and key for GitHub, GitLab, Kanbanize, openGym and openNutrition once in Settings › Accounts and pick the account in each widget's options. The app makes the call, so no proxy is needed, and widgets never see the key.
- **AI agents**: shows on the desktop what each Claude Code, Codex, Cursor and Antigravity (`agy`) session is doing, receives cards from scripts, n8n and CI over a local token-protected connection, and lets an agent change the desktop through MCP (cards, widgets and, if allowed, URLs and profiles). See the [API](docs/API.md#agentes-de-ia-cards-e-mcp-0150).
- **Profiles**: page, widgets and URLs that switch together, from the menu bar or Settings (e.g. Work and Personal). They also switch on their own by Wi-Fi network and time of day, and each profile chooses what to do during calendar meetings (less motion, another profile or pause). A display with a profile of its own does not switch along.
- **Power**: pauses the page when the desktop is covered, on battery, in Low Power Mode or when the Mac is hot, and reduces motion off the charger. Each rule can be turned off.
- **Lock screen**: a still picture of the sky, without the clock or the info bar, becomes the macOS wallpaper and shows on the lock and login screens. It updates every 2, 5, 10 or 15 minutes and when locking; turning it off brings back the previous wallpaper.
- **Light**: turning it off closes every page. Everything runs on your computer; the network is used only by the pages you open and by the weather, when on.

### Differences on Windows

- **Calendar**: each calendar is added by its `.ics` address (Google, Outlook, iCloud or other), in Settings › Monitoring › Agenda.
- **Lock screen**: the picture is used only on the lock screen; the Windows wallpaper doesn't change.
- **Mac only**: the reminders, thermal state and swap memory widgets.
- **Profiles by Wi-Fi**: they need Windows Location turned on; without it, Windows doesn't tell apps the network name.
- **Backup**: the `.deskwebbackup` file opens on both systems.

## Install

### On a Mac

With [Homebrew](https://brew.sh):

```zsh
brew install --cask fernandowahl/tap/deskweb
```

The cask already clears the app with Gatekeeper; then just do step 3. Without Homebrew:

1. Download `DeskWeb-<version>.dmg` from [Releases](https://github.com/FernandoWahl/deskweb/releases), open it and drag **DeskWeb** to **Applications**.
2. The first time, macOS warns that it can't verify the app. DeskWeb is signed only locally, with no paid Apple account and no notarization. Close the warning, open **System Settings › Privacy & Security**, scroll to the bottom and click **Open Anyway**. You do this once per version.
   From Terminal, the same thing:
   ```zsh
   xattr -dr com.apple.quarantine /Applications/DeskWeb.app
   ```
3. The icon shows up in the menu bar. Settings are under **Settings…** (`⌃⌥⌘A`), and in **About** you can turn on **Open at login**.

Requires macOS 13 (Ventura) or newer, on Apple Silicon or Intel Macs.

### On Windows

1. Download `DeskWeb-<version>-setup.exe` from [Releases](https://github.com/FernandoWahl/deskweb/releases) and open it. It installs for your user only and doesn't ask for an administrator.
2. The installer has no digital signature, so SmartScreen may warn you: click **More info › Run anyway**.
3. The icon shows up in the tray, near the clock (maybe under the **^** arrow). Settings are under **Settings…** (`Ctrl+Alt+Win+A`), and in **General and About** you can turn on **Open at login**.

Requires 64-bit Windows 11 and the Microsoft Edge WebView2 Runtime, which comes with Windows 11. Windows 10 is not supported.

To remove it, use **Settings › Apps** in Windows: your previous wallpaper comes back, and the uninstaller asks whether to delete your settings too.

### Updates

The app checks this repository's releases once a day. When there's a new version, the icon's menu shows **Update available**. Click it, then **Update now**: the app downloads the version, verifies its signature, installs it and reopens, keeping your settings. If you installed with Homebrew, update with `brew upgrade --cask deskweb`. From 0.33.0 and earlier the update is still manual: download the new file from the release page and install it over the old one. The automatic check can be turned off in **Settings › General and About**.

## Shortcuts

| Mac | Windows | What it does |
|---|---|---|
| `⌃⌥⌘I` | `Ctrl+Alt+Win+I` | Turns interaction mode on and off |
| `⌃⌥⌘A` | `Ctrl+Alt+Win+A` | Opens Settings |
| `⌘R` (with the menu open) | **Reload pages**, in the tray menu | Reloads every page |

## For page authors

The page gets screen, desktop, language, formats and computer metrics in `window.deskweb`, with the `deskweb:change` event on every change:

```js
addEventListener('deskweb:change', (e) => {
  console.log(e.detail.screen.index, e.detail.space.index, e.detail.format.locale)
})
```

Full reference and URL parameters: [docs/API.md](docs/API.md). To write widgets, with examples and a checklist: [docs/WIDGETS.md](docs/WIDGETS.md). The docs are in Portuguese.

## Lab

The Lab is a development page to view and test any wallpaper or widget in the browser, without building the app. It compiles the `.wallpaper.vue` or `.widget.vue` on the fly with the app's own compiler and reloads when the file is saved.

```zsh
npm --prefix web run dev
open http://localhost:5173/lab.html
```

The app can also run the Lab by itself: 4 clicks on the icon in Settings › General and About unlock the **Developer** section, with **Keep the Lab running** and **Open the Lab** (also in the menu bar). The project folder comes from `scripts/build-app.sh`; the release build (`--universal`) carries none of this.

The **Simulação** section has a complete made-up Mac: weather with a 7-day forecast (turn on **Clima ao vivo** in a sky), calendar, reminders and inbox, plus **Tocando música** (the widgets' controls play, pause, skip and seek) and **Agentes de IA**.

For skies, the **Scene Debug** panel controls the time (with shortcuts for dawn, day, sunset, night, Christmas, New Year's Eve and well-known constellations), time speed, weather, season, place, moon, holidays, constellations, eclipses, meteor showers, supermoons, the ISS and rare events. The **Simulation** section turns on Mac under load, reduced motion, meeting mode and lock screen.

![Lab: the mountain Sky at sunset, with the scene debug panel beside it](docs/images/lab-ceu.png)

**Compare side by side** opens the same scene twice: A follows the debug panel, and B swaps the weather or the time. The **Record 10 s** and **30 s** buttons save a video of the scene.

![Lab comparing the sea Sky: clear late afternoon on the left, the same time in a storm on the right](docs/images/lab-comparar.png)

In the **Widgets** tab you pick the size in tiles, change the manifest options and see the widget with fake Mac data, over a wallpaper or a plain background.

![Lab showing the Mac Summary widget at 2×2, with the style options beside it](docs/images/lab-widget.png)

URLs keep the state (for example `lab.html?tab=wallpaper&wallpaper=ceu-mar&cmp=1&cmpWeather=storm`), so you can share a link to an exact scene. Shortcuts: `H` hides the panel, `[` and `]` switch items. The Lab itself is in Portuguese.

## Development

The Mac app is Swift (AppKit and SwiftUI) with Swift Package Manager; the Windows app is Rust with Tauri ([desktop/README.md](desktop/README.md), in Portuguese); the built-in pages are Vue 3 + Vite.

```zsh
swift test                    # Mac app tests
cargo test --workspace        # Windows app tests (they also run on a Mac)
npm --prefix web ci && npm --prefix web test   # page tests
./scripts/build-app.sh        # builds build/DeskWeb.app
open build/DeskWeb.app
./scripts/build-desktop.sh    # builds the Windows installer in build/windows/
```

You need Xcode (or the Command Line Tools) and Node.js; for Windows, also Rust, mingw-w64 and makensis. Details, code layout and how to ship a release: [docs/DESENVOLVIMENTO.md](docs/DESENVOLVIMENTO.md).

## Translations

Each language is a file in [`locales/`](locales/README.md), keyed by the Portuguese text. The same file translates the app and the pages. For a new language, copy `en.json`, translate it and build the app: it shows up in the picker by itself.

## Support the project

DeskWeb is free and made in my spare time. If it's useful to you, consider [sponsoring on GitHub Sponsors](https://github.com/sponsors/FernandoWahl): it helps keep the project going and frees up more hours for new features and fixes. Thank you!

## Contributing

Pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md): **every contribution requires accepting the [CLA](CLA.md)**, by commenting the sentence the bot asks for on your first pull request.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). Non-commercial use is free; commercial use is reserved to the author.

Made by [Fernando Wahl](https://github.com/FernandoWahl).
