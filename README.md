<img src="logo/Portly-logo.png" width="128" alt="Portly logo">

# Portly

See which app is using each port on your Mac, and stop it with one click.

Portly lives in the menu bar. Click it to see every open port, the app behind it, and a Kill button.

## What it shows

Click the menu bar icon to open the list. Each row shows:

- the port number
- the process name and icon, and the project folder it was started from when Portly can read it
- the PID
- "UDP" for UDP sockets (TCP is the default and isn't labelled)
- the bind address, when the port is reachable from outside the Mac (loopback-only ports omit it)
- a Kill button

Type in the search field to filter by port, process name, folder or PID.

Click a row to see the process in detail: full executable path, project folder, PID and parent PID, start time,
and every socket it holds with its protocol, local and remote address, and TCP state. From there you can:

- **Kill** the process (apps are asked to quit normally, command-line processes get `SIGTERM`)
- **Force Quit** it (`SIGKILL`) if it hasn't exited after 3 seconds
- **Open in Browser** at `http://localhost:<port>`, when the process has a TCP listener
- **Reveal in Finder** the project folder, app bundle or executable
- **Copy** the path, folder or PID

Before sending a signal, Portly checks that the PID still belongs to the same process it scanned (same start
time and executable path), so a reused PID is never killed by mistake. It refuses to signal core system
processes such as `launchd`, `kernel_task`, `WindowServer` and `loginwindow`, or itself, and asks for
confirmation before quitting other parts of macOS.

### Keyboard

| Key | Action |
|---|---|
| ↓ / ↑ | Move through the list |
| Return | Open the detail view |
| ⌘⌫ | Kill the highlighted or detailed process |
| Esc | Go back, then clear the search, then close the panel |
| ⌘Q | Quit Portly |

### App window

Opening Portly from Applications shows a small window where you can remove Portly from the menu bar (which
also stops all scanning), turn on Launch at login, and read the license. Closing the window leaves Portly
running in the menu bar. Portly shows in the Dock only while this window is open.

## Privacy

Portly makes no network connections. It has no analytics, crash reporting or update checks, and it doesn't
link any networking framework. `make check` verifies this on every build.

Open in Browser hands a `localhost` URL to your default browser. The browser makes that connection; Portly
does not.

## How it works

Portly reads socket information straight from the kernel through `libproc` (`proc_listpids`,
`proc_pidinfo`, `proc_pidfdinfo`). It never runs `lsof`, `netstat` or any other subprocess. It scans only
while the panel is open, refreshing every 2 seconds, and does nothing while the panel is closed.

## Limitations

- Sockets owned by root or other users aren't visible. macOS doesn't let an unprivileged process list another
  user's file descriptors, so ports held by system daemons won't appear. Portly has no privileged helper.
- Portly can only quit processes that run as your user.
- Portly is not sandboxed. The App Sandbox blocks reading other processes' sockets and sending them signals,
  which is the whole job. It is signed with the Hardened Runtime and has no entitlements.

## Requirements

macOS 13 Ventura or later, on Apple silicon or Intel. The app is a universal binary.

## Install

Download `Portly-<version>.dmg` from the
[Releases](https://github.com/SynthelSoftware/portly/releases) page, open it and drag Portly to Applications.

Release builds are ad-hoc signed, not notarized, so macOS asks you to approve Portly once:

- **macOS 13 and 14:** in Applications, right-click Portly, choose Open, then Open again in the dialog.
- **macOS 15 and later:** open Portly once and dismiss the warning. Then go to System Settings > Privacy &
  Security, scroll to Security, and click Open Anyway next to the Portly message.

After that it opens normally.

To check the download, put the `.sha256` file from the release next to the DMG and run:

```sh
shasum -a 256 -c Portly-<version>.dmg.sha256
```

The checksum only catches a damaged download. To check that a DMG was built by this repository's release
workflow from a tagged commit, verify its build attestation with the [GitHub CLI](https://cli.github.com):

```sh
gh attestation verify Portly-<version>.dmg --repo SynthelSoftware/portly
```

Portly isn't notarized. Every release is built in public CI from a tagged commit
(`.github/workflows/release.yml`), and the attestation ties the DMG to that run. If you'd rather run a copy
signed with your own Developer ID, see [Signing and notarization](#signing-and-notarization).

## Build from source

You need Xcode 15.2 or later installed (for the macOS SDK and `notarytool`). You don't have to use the Xcode
IDE; everything runs from the command line.

```sh
make build   # debug build
make test    # unit and integration tests
make app     # universal build/Portly.app, ad-hoc signed
make check   # no-network, no-subprocess and entitlement checks against the source and the built app
make dmg     # build/Portly-<version>.dmg
```

The version comes from the `VERSION` file.

### Signing and notarization

Official releases don't use this, but it still works for anyone building their own signed copy.
`make release` signs with a Developer ID, notarizes and staples both the app and the DMG, and prints the DMG's
SHA-256. It reads two environment variables:

| Variable | Value |
|---|---|
| `PORTLY_SIGN_IDENTITY` | Your signing identity, for example `Developer ID Application: Name (TEAMID)` |
| `PORTLY_NOTARY_PROFILE` | A keychain profile created with `xcrun notarytool store-credentials` |

If either is missing, `make app` and `make dmg` stay ad-hoc signed and print a warning, and `make release` fails. Notarization uploads the
build to Apple from your machine; the app itself still makes no connections.

## Contributing

Portly is a community project and contributions are welcome: bug reports, fixes, testing on other Macs and
macOS versions, and documentation. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Everyone taking part is
expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md). To report a security issue, see
[SECURITY.md](SECURITY.md).

## License

Apache License 2.0. See [LICENSE](LICENSE). Copyright 2026 Synthel.

The Portly name and logo belong to Synthel and aren't covered by the Apache-2.0 license.

Less made. Better made.
