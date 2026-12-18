# Changelog

## 0.1.0 - 2026-12-18

- Menu bar list of listening TCP ports and bound UDP ports, with port, process name and icon, project
  folder, PID, and the bind address when the port is reachable from outside the Mac.
- Search by port, process name, folder or PID.
- Kill from the list. Apps are asked to quit normally; other processes get `SIGTERM`. Force Quit (`SIGKILL`)
  is offered if the process is still running after 3 seconds.
- Kill checks that the PID still belongs to the scanned process (start time and executable path) before
  signalling. Core system processes and Portly itself can't be killed; other parts of macOS ask for
  confirmation first. Kill is disabled, with an explanation, for processes owned by other users.
- Detail view with executable path, project folder, PID and parent PID, start time, and every socket the
  process holds with its local and remote address and TCP state. Refreshes while open.
- Detail actions: Kill, Force Quit, Open in Browser, Reveal in Finder, and Copy path, folder or PID.
- Keyboard navigation: arrow keys, Return, ⌘⌫, Esc and ⌘Q.
- VoiceOver labels for rows, connections and actions.
- App window with a menu bar on/off switch, Launch at login, About and License.
- Scans only while the panel is open. No network connections and no subprocesses.
- Universal app for Apple silicon and Intel, macOS 13 and later.
- Ad-hoc signed DMG on GitHub Releases, built in CI from a tagged commit, with a SHA-256 checksum.
