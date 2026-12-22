# Portside

A macOS menu bar app in Swift that lists listening TCP ports and lets the user open or kill them. No Xcode project and no dependencies.

## Install

1. Check for macOS 14 or later: `sw_vers -productVersion`.
2. Check for the command line tools: `xcrun --find swiftc`. If it fails, ask the user to run `xcode-select --install` and finish the dialog, then continue.
3. From the repository root, run `./build.sh --install`. It replaces any existing `/Applications/Portside.app` and opens the new one.
4. Check that it's running: `pgrep -x Portside`.
5. Tell the user to look for the porthole icon in the menu bar, and that macOS may ask to allow notifications. That choice is theirs.

Don't use `sudo`. If `/Applications` isn't writable, run `mkdir -p ~/Applications && ./build.sh --install ~/Applications`.

## Troubleshooting

- **No icon in the menu bar:** the notch may be hiding it. Run `open -a Portside` to show the list.
- **A process is missing:** Portside only lists processes owned by the current user.
- **No container names:** check that `docker ps` works. Portside looks for `docker` in the paths listed in `Sources/PortScanner.swift`.

## Development

- `./build.sh` builds `Portside.app` in the repository root. Run it before opening a pull request; there is no test suite.
- `Sources/PortScanner.swift` reads `lsof`, `ps`, and `docker ps`, and sorts listeners into dev, Docker, and other.
- `Sources/PortStore.swift` holds state, refreshes, and kills processes.
- `Sources/PortListView.swift` is the interface.
- `Sources/ExposureAlerts.swift` sends notifications, and `Sources/FolderApps.swift` lists editors and terminals.
- `Sources/PortsideMark.swift` draws the logo. After changing it, run `./icon/build-icon.sh`.

When testing kills, start a throwaway server and kill only that. Never kill the user's own processes. Killing the process that forwards Docker's ports cuts off every container, so container rows must use `docker stop`.
