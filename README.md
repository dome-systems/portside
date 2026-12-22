# Portside

A small macOS menu bar app that shows which processes are listening on which ports, and lets you open or kill them.

<img src="docs/screenshot.png" width="400" alt="Portside listing dev processes, Docker containers, and apps by port">

## Features

- **See what's running:** each port is listed by project folder and process. Processes that have been up for days or are using a lot of CPU or memory stand out. Filter by port, process, or folder.
- **Open or kill:** hover over a row to open a port in your browser, or kill its process. If a process ignores the first kill, the next one is forced.
- **Kill all dev processes:** clears every dev process at once, or only the ones matching your filter. Docker, apps, tunnels, and Claude sessions are left alone.
- **Docker containers:** shows container names, and **Stop** stops just that container.
- **Network exposure:** a Wi-Fi icon marks ports listening beyond localhost, and you can get an alert when a new one appears.
- **Shortcuts:** use the **…** menu to copy the URL, open the project folder in your editor or terminal, or see uptime, CPU, and memory.

## Install

You need macOS 14 or later and the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/dome-systems/portside.git
cd portside
./build.sh
mv Portside.app /Applications/
open /Applications/Portside.app
```

Look for the plug icon in the menu bar. If the notch hides it, open Portside again from Spotlight to show the list.

## Good to know

- Portside only sees processes owned by your user. It doesn't ask for admin rights, so services running as root aren't listed.
- Only TCP ports are shown.
- A process run by a supervisor, such as `nodemon` or `launchd`, may restart after you kill it.
- Everything stays on your Mac. Portside reads `lsof`, `ps`, and `docker ps`, and makes no network requests of its own.

## Contributing

Issues and pull requests are welcome. Run `./build.sh` to build; there are no dependencies or Xcode project to set up.

## License

[MIT](LICENSE)

Built by [Dome Systems](https://domesystems.ai).
