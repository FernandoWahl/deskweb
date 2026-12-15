<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="DeskWeb icon">
</p>

<h1 align="center">DeskWeb</h1>

<p align="center">Any web page as your macOS wallpaper, with one URL per display.</p>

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

DeskWeb lives in the menu bar and puts a web page behind the Finder icons, in place of the wallpaper. It can be a website, a dashboard, a project of yours on `localhost` or an HTML file. Each display has its own URL, and the page knows which screen and which desktop (Space) it is on.

With no URL set, it shows one of the pages that come with the app:

| Page | What it shows |
|---|---|
| **Live Sky** | The sky where you are, at the right time: color by the sun's height, sun and moon on their arc, moon phase, sunrise and sunset, current weather and landscapes (mountains, dunes, sea, city…) |
| **Mac Panel** | CPU, memory, network, disk, power and system in cards that update on their own |
| **Classic Clock** | Clock, date and the number of the screen and desktop |

![Mac Panel: CPU, memory, network, disk, power and system cards](docs/images/painel.png)

## Features

- **One URL per display**, remembered when the display is reconnected.
- **Widgets** on a grid over the page: the ones from the gallery (clock, CPU, weather, GitLab and more) and any you write in a `.widget.vue` file (with a guide in Settings and in [docs/WIDGETS.md](docs/WIDGETS.md), in Portuguese).
- **Mac data for the page**: screen, desktop, settings, weather and system metrics, through JavaScript (`window.deskweb`) or the URL. See the [API](docs/API.md).
- **Interaction mode** (`⌃⌥⌘I`): the page comes to the front and takes mouse and keyboard; the same shortcut sends it back.
- **Language and formats**: English, Portuguese and Spanish; date, 12/24 h time and °C/°F. Changes apply right away, Settings included.
- **Widget gallery**: 34 ready-made widgets (clock, CPU and other Mac metrics, weather and sky, Mac calendar and reminders, time and dates, productivity, AI agents, GitHub, GitLab and Kanbanize/Businessmap boards) to install in one click, with notice of new versions.
- **Accounts**: add the address and key for GitHub, GitLab and Kanbanize once in Settings › Accounts and pick the account in each widget's options. The app makes the call, so no proxy is needed, and widgets never see the key.
- **AI agents**: shows on the desktop what each Claude Code, Codex, Cursor and Antigravity (`agy`) session is doing, receives cards from scripts, n8n and CI over a local token-protected connection, and lets an agent change the desktop through MCP (cards, widgets and, if allowed, URLs and profiles). See the [API](docs/API.md#agentes-de-ia-cards-e-mcp-0150).
- **Profiles**: page, widgets and URLs that switch together, from the menu bar or Settings (e.g. Work and Personal).
- **Power**: pauses the page when the desktop is covered, on battery, in Low Power Mode or when the Mac is hot, and reduces motion off the charger. Each rule can be turned off.
- **Lock screen**: a still picture of the sky, without the clock or the info bar, becomes the macOS wallpaper and shows on the lock and login screens. It updates every 2, 5, 10 or 15 minutes and when locking; turning it off brings back the previous wallpaper.
- **Light**: turning it off closes every page. Everything runs on your Mac; the network is used only by the pages you open and by the weather, when on.

## Install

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

### Updates

The app checks this repository's releases once a day. When there's a new version, the menu bar icon gets a dot and the menu shows **Update available**, which opens the release page. Download the new DMG and replace the app in Applications. The automatic check can be turned off in **Settings › About**.

## Shortcuts

| Shortcut | What it does |
|---|---|
| `⌃⌥⌘I` | Turns interaction mode on and off |
| `⌃⌥⌘A` | Opens Settings |
| `⌘R` (with the menu open) | Reloads every page |

## For page authors

The page gets screen, desktop, language, formats and Mac metrics in `window.deskweb`, with the `deskweb:change` event on every change:

```js
addEventListener('deskweb:change', (e) => {
  console.log(e.detail.screen.index, e.detail.space.index, e.detail.format.locale)
})
```

Full reference and URL parameters: [docs/API.md](docs/API.md). To write widgets, with examples and a checklist: [docs/WIDGETS.md](docs/WIDGETS.md). The docs are in Portuguese.

## Development

The app is Swift (AppKit and SwiftUI) with Swift Package Manager; the built-in pages are Vue 3 + Vite.

```zsh
swift test                    # app tests
npm --prefix web ci && npm --prefix web test   # page tests
./scripts/build-app.sh        # builds build/DeskWeb.app
open build/DeskWeb.app
```

You need Xcode (or the Command Line Tools) and Node.js. Details, code layout and how to ship a release: [docs/DESENVOLVIMENTO.md](docs/DESENVOLVIMENTO.md).

## Translations

Each language is a file in [`locales/`](locales/README.md), keyed by the Portuguese text. The same file translates the app and the pages. For a new language, copy `en.json`, translate it and build the app: it shows up in the picker by itself.

## Support the project

DeskWeb is free and made in my spare time. If it's useful to you, consider [sponsoring on GitHub Sponsors](https://github.com/sponsors/FernandoWahl): it helps keep the project going and frees up more hours for new features and fixes. Thank you!

## Contributing

Pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md): **every contribution requires accepting the [CLA](CLA.md)**, by commenting the sentence the bot asks for on your first pull request.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). Non-commercial use is free; commercial use is reserved to the author.

Made by [Fernando Wahl](https://github.com/FernandoWahl).
