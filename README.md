<img src="logo/Portly-logo.png" width="128" alt="Portly logo">

# Portly

See which app is using each port on your Mac, and stop it with one click.

Portly lives in the menu bar. Click it to see every open port, the app behind it, and a Kill button.

<img src=".github/panel.png" width="340" alt="The Portly panel listing open ports with their processes and Kill buttons">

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

1. Download `Portly-<version>.dmg` from the [latest release](https://github.com/SynthelSoftware/portly/releases/latest).
2. Open the DMG and drag Portly into Applications.
3. Approve Portly once. It isn't notarized by Apple, so macOS blocks the first launch:

   **macOS 15 Sequoia and later**

   1. Double-click Portly in Applications. macOS says it can't verify Portly. Click **Done**.
   2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
   3. Next to "Portly was blocked to protect your Mac", click **Open Anyway**.
   4. Enter your password or use Touch ID, then click **Open Anyway** once more.

   **macOS 13 Ventura and 14 Sonoma**

   1. In Applications, Control-click (or right-click) Portly and choose **Open**.
   2. Click **Open** in the dialog.

From then on Portly opens like any other app. Its icon appears in the menu bar; open Portly from Applications
again for its settings window.

Approving only applies to the copy you downloaded. If you're unsure about a download, check it first (below)
or build Portly from source.

To check the download, put the `.sha256` file from the release next to the DMG and run:

```sh
shasum -a 256 -c Portly-<version>.dmg.sha256
```

The checksum only catches a damaged download. To check that a DMG was built by this repository's release
workflow from a tagged commit, verify its build attestation with the [GitHub CLI](https://cli.github.com):

```sh
gh attestation verify Portly-<version>.dmg --repo SynthelSoftware/portly
```

To run a copy signed with your own Developer ID, see [Signing and notarization](#signing-and-notarization).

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

`make release` signs with a Developer ID, notarizes and staples both the app and the DMG, and prints the DMG's
SHA-256. It reads two environment variables:

| Variable | Value |
|---|---|
| `PORTLY_SIGN_IDENTITY` | Your signing identity, for example `Developer ID Application: Name (TEAMID)` |
| `PORTLY_NOTARY_PROFILE` | A keychain profile created with `xcrun notarytool store-credentials` |

If either is missing, `make app` and `make dmg` stay ad-hoc signed and print a warning, and `make release` fails. Notarization uploads the
build to Apple from your machine; the app itself still makes no connections.

## Contributing

Bug reports, fixes and testing on other Macs and macOS versions are all welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Everyone taking part is
expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md). To report a security issue, see
[SECURITY.md](SECURITY.md).

## License

Apache License 2.0. See [LICENSE](LICENSE). Copyright 2026 Synthel.

The Portly name and logo belong to Synthel and aren't covered by the Apache-2.0 license.

Less made. Better made.
