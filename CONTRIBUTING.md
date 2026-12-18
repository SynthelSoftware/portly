# Contributing to Portly

For anything larger than a bug fix, open an issue first so we can agree on the approach before you write the
code. Issues labelled `good first issue` are a good place to start.

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md) in issues, pull requests and discussions.

## Building and testing

You need macOS 13 or later and Xcode 15.2 or later installed. The project is a Swift package with a Makefile,
so any editor works.

```sh
make build   # debug build
make test    # unit and integration tests
make app     # universal build/Portly.app, ad-hoc signed
make check   # no-network, no-subprocess and entitlement checks
make dmg     # build/Portly-<version>.dmg, the same ad-hoc signed DMG a release ships
```

Run `make test`, `make app` and `make check` before opening a pull request. CI runs the same steps.

`PortlyCore` holds the scanning, process and termination code and has no UI imports, so most changes there can
be covered by unit tests. The integration tests open real sockets on loopback and spawn `/bin/sleep` children;
they don't need any special permissions.

### Signing and notarization

Official releases are ad-hoc signed. To build a copy signed with your own Developer ID, `make release` signs,
notarizes and staples both the app and the DMG, and prints the DMG's SHA-256. It reads two environment
variables:

| Variable | Value |
|---|---|
| `PORTLY_SIGN_IDENTITY` | Your signing identity, for example `Developer ID Application: Name (TEAMID)` |
| `PORTLY_NOTARY_PROFILE` | A keychain profile created with `xcrun notarytool store-credentials` |

If either is missing, `make app` and `make dmg` stay ad-hoc signed and print a warning, and `make release`
fails. Notarization uploads the build to Apple from your machine; the app itself still makes no connections.

## Hard rules

- **No networking.** No `URLSession`, `Network.framework`, raw sockets, analytics, crash reporting or update
  checks.
- **No third-party dependencies.** Only Apple's frameworks.
- **No shelling out.** No `Process`, `posix_spawn`, `system`, `lsof` or `netstat`. Port and process data comes
  from `libproc`.
- **No entitlements and no sandbox.** The app runs with the Hardened Runtime only.

`make check` enforces these by grepping the sources and inspecting the linked libraries, imported symbols,
entitlements and code signature of the built app. A pull request that fails it won't be merged.

Changes to the kill path (`ProcessTerminator`, `KillPolicyRules`) get extra review. Keep the identity
re-check before every signal.

## Code style

- Swift 5.9, `swift-format` defaults, 4-space indent, 120 columns.
- Comments explain why, not what. Most functions need none. No banner comments or separators.
- Short, precise names. Small files. No abstractions for cases that don't exist yet.
- No commented-out code. A TODO needs an issue number.
- UI should look like macOS: system materials, fonts, colors and SF Symbols. Every control needs a VoiceOver
  label, and the panel must work with the keyboard alone and with Reduce Motion on.
- The app must still build and run on macOS 13. Gate newer APIs with `if #available`.

## Commits

- One focused change per commit.
- Imperative subject under 60 characters, no trailing period: `Fix row flicker on refresh`.
- Add a body when the reason isn't obvious from the diff.
- No emoji.

## License

By contributing you agree that your contributions are licensed under the Apache License 2.0, as described in
section 5 of the [LICENSE](LICENSE).
