<p align="center">
  <img src="docs/assets/icon-256.png" width="128" height="128" alt="Portly app icon">
</p>

<h1 align="center">Portly</h1>

<p align="center"><b>Every port on your Mac. One click to free it.</b></p>

<p align="center">
  <a href="https://github.com/SynthelSoftware/portly/releases/latest"><img src="https://img.shields.io/github/v/release/SynthelSoftware/portly?label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13 or later">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/SynthelSoftware/portly" alt="License: Apache 2.0"></a>
  <img src="https://img.shields.io/badge/open%20source-yes-brightgreen" alt="Open source">
</p>

<p align="center">
  <a href="https://github.com/SynthelSoftware/portly/releases/latest/download/Portly.dmg"><b>Download Portly.dmg</b></a> · <a href="https://synthelsoftware.github.io/portly/">synthelsoftware.github.io/portly</a>
</p>

Portly is a free, **open-source** menu bar app for macOS that shows which process is using each port, and
stops it with one click. Start a dev server, get `EADDRINUSE: address already in use :::3000`, click Portly and
see exactly what's holding the port, down to the project folder it was started from.

No more `lsof -i :3000 | grep LISTEN`, no more hunting through terminal tabs for a server you forgot to stop.

**Everything you need when a port is taken:**

- **Every port, every process.** Listening TCP ports and bound UDP ports, with the app icon, process name, PID
  and the bind address when the port is reachable from other machines.
- **Knows which project.** Shows the folder each process runs in, so you stop `storefront`, not `api`, when
  three `node` servers look the same.
- **Stops only the right process.** Before every signal, Portly checks that the PID still belongs to the
  process it found (same start time, same executable), so a reused PID is never killed by mistake. Apps are
  asked to quit normally first; Force Quit is offered if one is still running after 3 seconds. `launchd`,
  `WindowServer`, `loginwindow` and Portly itself are off limits, and other parts of macOS ask first.
- **Never connects.** No analytics, no crash reporter, no update checks, no network code at all.
- **Small and quiet.** About 1 MB. A full scan takes around 3 ms, and nothing runs while the panel is closed.
- **Keyboard first.** Type to search, arrow keys to move, Return for details, ⌘⌫ to kill, Esc to go back.

<p align="center">
  <img src=".github/panel.png" width="340" alt="The Portly panel listing open ports with their processes, project folders and Kill buttons">
</p>

## Why not `lsof`, Activity Monitor or a script?

- **`lsof -i :3000`** tells you a PID, if you remember the flags. It doesn't tell you which project it is, and
  `kill` won't check that the PID still belongs to the same process by the time you type it.
- **Activity Monitor** lists processes, not ports, and every dev server shows up as `node` or `python`.
- **A shell alias** gets you a PID, but still not the project behind it.

Portly puts the answer one click away in the menu bar, and kills with the safety checks a script skips.

## Get started

1. **Install.** Download [`Portly.dmg`](https://github.com/SynthelSoftware/portly/releases/latest/download/Portly.dmg),
   open it and drag Portly into Applications. A universal app for macOS 13 or later, on Apple silicon and
   Intel. Or [build it yourself](CONTRIBUTING.md#building-and-testing).
2. **Approve it once.** Portly is open source and not notarized by Apple, so macOS blocks the first launch:
   - **macOS 15 Sequoia and later:** double-click Portly and click **Done** on the warning. Open
     **System Settings > Privacy & Security**, scroll to **Security**, click **Open Anyway** next to "Portly was
     blocked to protect your Mac", authenticate, and click **Open Anyway** again.
   - **macOS 13 Ventura and 14 Sonoma:** Control-click Portly in Applications, choose **Open**, then **Open**
     again.
3. **Click the icon** in the menu bar. That's it. Open Portly from Applications again for its window: hide it
   from the menu bar, turn on Launch at login, and read About and the license.

**Check the download**, if you like. Each release has a build attestation that ties the DMG to this
repository's release workflow and the tagged commit it was built from:

```sh
gh attestation verify Portly.dmg --repo SynthelSoftware/portly \
  --signer-workflow SynthelSoftware/portly/.github/workflows/release.yml
```

Each release also lists a SHA-256 checksum (`Portly-<version>.dmg.sha256`). `Portly.dmg` is the same file under
a fixed name, so `shasum -a 256 Portly.dmg` prints the same hash.

## Open source

Portly is open source under the [Apache License 2.0](LICENSE), and it's built in the open:

- **Every release is built by public CI** from a tagged commit (`.github/workflows/release.yml`), with a build
  attestation you can verify. Nothing is built on a private machine.
- **No dependencies.** Only Apple's frameworks. No package to audit but this one.
- **Checked on every build.** `make check` fails the build if any networking API, subprocess call or
  entitlement shows up in the source or the app.
- **Contributions welcome.** Bug reports, fixes, ideas and testing on other Macs and macOS versions all help.
  Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md). Issues labelled
  `good first issue` are a good place to start.

To report a security issue privately, see [SECURITY.md](SECURITY.md).

## How it works

Portly reads socket information straight from the kernel through `libproc` (`proc_listpids`,
`proc_pidinfo`, `proc_pidfdinfo`). It never runs `lsof`, `netstat` or any other subprocess. It scans only while
the panel is open, refreshing every 2 seconds.

**Limitations.** Sockets owned by root or other users aren't visible, because macOS doesn't let an
unprivileged process list another user's file descriptors, and Portly has no privileged helper. Portly can only
quit processes that run as your user. It isn't sandboxed, since the App Sandbox blocks the very thing it does;
it runs with the Hardened Runtime and no entitlements.

## Uninstall

1. **Turn off Launch at login** in the Portly window, if you turned it on.
2. **Quit Portly** (⌘Q in the panel) and move it from Applications to the Trash.
3. **Delete its settings**, if you like: `defaults delete com.synthel.portly`.

## License

Apache License 2.0. See [LICENSE](LICENSE). Copyright 2026 Synthel.

The Portly name and logo belong to Synthel and aren't covered by the Apache-2.0 license.

<p align="center"><i>Less made. Better made.</i></p>
