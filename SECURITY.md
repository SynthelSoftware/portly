# Security policy

## Supported versions

Only the latest release gets security fixes.

## Reporting a vulnerability

Please don't open a public issue. Report it privately through GitHub's private vulnerability reporting: go to
the [Security tab](https://github.com/SynthelSoftware/portly/security) of this repository and choose
**Report a vulnerability**.

Include the Portly version, macOS version, Mac chip, and steps to reproduce.

We aim to acknowledge a report within 3 business days and to share an assessment within 10. We fix confirmed
issues in a new release and publish a GitHub Security Advisory with it, normally within 90 days of the report.
Please keep the issue private until then. We credit reporters in the advisory and release notes unless you'd
rather we didn't.

## Verifying a release

Each DMG has a `.sha256` checksum and a build attestation. `gh attestation verify Portly-<version>.dmg --repo
SynthelSoftware/portly --signer-workflow SynthelSoftware/portly/.github/workflows/release.yml` confirms it was built by this repository's release workflow.

## Scope

Portly can send signals to other processes, so we treat the following as security issues:

- **Kill safety.** Portly signalling a process it should refuse, such as `launchd`, `kernel_task`,
  `WindowServer`, `loginwindow` or itself, or skipping the confirmation for system processes.
- **PID reuse.** Any way to make Portly signal a process other than the one the user picked, for example
  after the original exits and its PID is reused.
- **Privilege.** Portly reading or acting on processes beyond what the current user is already allowed to, or
  any path to privilege escalation through the app.
- **Network activity.** Any network connection made by Portly itself. Portly should make none.
  Open in Browser handing a `localhost` URL to the default browser is expected.

Out of scope: sockets owned by root or other users not appearing in the list. That is a known limitation of
running without privileges.
