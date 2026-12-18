## Install

Download the DMG, open it and drag Portly to Applications.

## First launch

Portly is open source and ad-hoc signed. It is not notarized by Apple, so macOS asks you to approve it once.

- macOS 13 and 14: right-click Portly in Applications, choose Open, then Open again.
- macOS 15 and later: open Portly once and dismiss the warning. Then go to System Settings → Privacy & Security,
  click Open Anyway next to Portly, and confirm with Open.

## Verify the download

Put the DMG and its `.sha256` file in the same folder, then run:

```
shasum -a 256 -c Portly-<version>.dmg.sha256
```

## Check the build

To confirm this DMG was built by the release workflow from the tagged commit:

```
gh attestation verify Portly-<version>.dmg --repo SynthelSoftware/portly
```

## Requirements

macOS 13 Ventura or later, on Apple silicon or Intel.
