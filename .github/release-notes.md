## Install

1. Download the DMG below, open it and drag Portly into Applications.
2. Approve Portly once. It isn't notarized by Apple, so macOS blocks the first launch.

**macOS 15 Sequoia and later**

1. Double-click Portly in Applications. macOS says it can't verify Portly. Click **Done**.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to "Portly was blocked to protect your Mac", click **Open Anyway**.
4. Enter your password or use Touch ID, then click **Open Anyway** once more.

**macOS 13 Ventura and 14 Sonoma**

1. In Applications, Control-click (or right-click) Portly and choose **Open**.
2. Click **Open** in the dialog.

From then on Portly opens like any other app.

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
