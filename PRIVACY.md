# DeskWeb Privacy Policy

Effective January 1, 2027. Applies to the DeskWeb app for Windows and macOS, published by Fernando Wahl at
[github.com/FernandoWahl/deskweb](https://github.com/FernandoWahl/deskweb).

## Summary

- DeskWeb has no user accounts, ads, analytics or telemetry. The developer runs no server that receives your data.
- Your settings and data are stored on your computer.
- DeskWeb connects to the internet to load the pages, calendars and services you configure, and to a few public services
  listed below. Those services see your IP address, as with any internet connection.
- Calendars, live weather, computer location, service accounts, "now playing" and the AI agent connection are optional
  and off, or empty, until you set them up.

## What is stored on your computer

| Data | Details |
|---|---|
| Web pages | The address you set for each screen and profile. Pages run in the system web engine (WebView2 on Windows, WebKit on macOS), which may keep their cookies, sign-ins and site data. |
| Calendar feeds (Windows) | The name and `.ics` address of each calendar. Events are downloaded and kept in memory, not saved as a calendar file. A private feed address works like a password: anyone who has it can read the calendar. |
| City and weather | The name and coordinates of the city you choose, and the last weather reading with the coordinates it was requested for. |
| Service accounts | The address and access key of each account you add, such as GitHub, GitLab, Kanbanize or ntfy. |
| Widgets | Their options and what you record in them, such as notes, habits, water or medication, plus recent results from connected services. |
| AI agents and desktop cards | If you turn on the connection: an access token, each session's project folder, state and a short line of activity (which can be the start of your prompt or a command), and the cards received. |
| Other settings | Profiles, screen names, rules for switching profiles (which can include Wi-Fi network names), wallpapers, widgets and themes. |
| Log (Windows) | Technical events, such as errors, screen names and the host name of a page that failed to open. It can include the first 80 characters of text shown on the DeskWeb page. It restarts each time the app opens and is not sent anywhere. |

**Calendar addresses, account keys and the agent token are stored without encryption** in the app's settings, protected
only by your system user account. DeskWeb does not give account keys to pages or widgets.

## Calendars

- **Windows:** while calendars are in use, DeskWeb downloads each feed directly from the address you entered, about every
  15 minutes. The calendar's provider receives the request. Use `https` addresses; `http` ones are not encrypted in transit.
- **macOS:** DeskWeb reads the system's Calendar and Reminders, only with your permission.

Event details, including titles, times, places and meeting links, are used to show your agenda and, if you ask, to switch
profiles during meetings. They are available to the DeskWeb page and the widgets on it.

## Weather and location

- **Live weather** is off by default. When on, DeskWeb sends the coordinates of the chosen place to
  [Open-Meteo](https://open-meteo.com/en/terms) about every 15 minutes. Some widgets you can add also request weather or
  air quality data from Open-Meteo.
- **City search** sends the text you type to Open-Meteo on Windows, or to Apple on macOS.
- **Use the computer's location** is off by default and depends on your system's location permission. When on, the current
  position replaces the chosen city. It is sent to Open-Meteo if live weather is on and, on macOS, to Apple to find the
  place name. It is also available to the DeskWeb page and the widgets on it.
- DeskWeb does not keep a location history. The last weather reading, with its coordinates, stays on disk until a newer
  one replaces it or you delete it. Turning weather or location off does not delete it.
- Reading the **Wi-Fi network name** also requires the system's location permission. DeskWeb does not send the name anywhere.

## Other information read from the system

Depending on the widgets and options you use, DeskWeb reads system metrics (processor, memory, disk, network, battery),
the app in front, idle time, volume, local Docker status and the media that is playing. This is shown on your desktop and
DeskWeb does not send it to the developer.
On macOS you can also grant access to Mail, for an email widget.

## Who DeskWeb connects to

| Service | When | What is sent |
|---|---|---|
| Sites you set as wallpaper | While in use | What any browser sends; the site's own privacy policy applies |
| Calendar providers | Calendars in use (Windows) | A request to the feed address |
| Open-Meteo | Weather and city search, as above | Coordinates, or the searched text |
| Apple | City search and place names (macOS) | The searched text, or coordinates |
| GitHub | Once a day for updates and the gallery (on by default, can be turned off in Settings), and when you browse or install items | A request for public files |
| CelesTrak | While a sky wallpaper is in use, about every 12 hours | A request for the space station's public orbit |
| Your service accounts | When you test an account, use its widgets or subscribe to ntfy topics | Your access key and the request, sent to the address you entered |
| AwesomeAPI | If you add the exchange rate widget | The currency pairs you chose |

Each service handles data under its own privacy policy. WebView2 is a Microsoft component covered by
[Microsoft's privacy statement](https://privacy.microsoft.com/privacystatement).

Widgets and wallpapers are code. Those you create, import or get from others can read what is available to the DeskWeb
page and contact other services. Add only the ones you trust.

## AI agents and local connection

This connection is off by default, accepts only programs on your computer and requires a token. An AI agent you connect
can read your screens, profiles, widgets and cards, and take pictures of the DeskWeb wallpaper, including what the widgets
show. That agent may send what it reads to its own provider, under that provider's policy.

## Backups

Backups are saved where you choose. Account keys and calendar addresses are included only in password-protected backups,
which are encrypted. A backup without a password is not encrypted and can contain page addresses, cities and widget
records. Before restoring a backup, DeskWeb keeps an unencrypted copy of the current state, including account keys, on your
computer so you can undo. It is deleted after 7 days, when you undo, or when you delete it in Settings.

## Deleting your data

You can remove pages, calendars, accounts and widgets in Settings at any time. To delete everything, quit DeskWeb and
delete these folders:

- **Windows:** `%APPDATA%\app.deskweb.desktop` and `%LOCALAPPDATA%\app.deskweb.desktop`. The uninstaller offers to do this.
  A silent uninstall keeps them.
- **macOS:** in `~/Library`, `Application Support/DeskWeb`, `Caches/DeskWeb`, `Caches/me.fwahl.deskweb`,
  `HTTPStorages/me.fwahl.deskweb`, `WebKit/me.fwahl.deskweb` and `Preferences/me.fwahl.deskweb.plist`.

Backups you saved elsewhere must be deleted separately. For data held by a service you connected, contact that service.

## Changes and contact

Changes are published on this page, and its history is public in the repository. For questions, open an
[issue](https://github.com/FernandoWahl/deskweb/issues). Issues are public: do not include personal data, calendar
addresses or access keys.
