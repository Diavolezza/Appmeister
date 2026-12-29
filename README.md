# OSXAppUpdater

[Deutsch](README.de.md)

Native macOS app that shows which of the apps in your Applications folder have updates. It installs nothing. From the list you can launch the app in question or open its App Store page.

## Installation

Download the ZIP file from [Releases](https://github.com/Diavolezza/OSXAppUpdater/releases/latest), unpack it and drag `OSXAppUpdater.app` into the Applications folder. The app is signed with a Developer ID and notarized by Apple. It requires macOS 15 or later.

Or with Homebrew:

```bash
brew tap diavolezza/tap
brew trust --cask diavolezza/tap/osxappupdater
brew install --cask osxappupdater
```

Homebrew loads casks from third-party taps only after you trust them, hence the `brew trust` line.

## Features

- Scan manually or once a day from a time you choose
- Menu bar icon with the number of updates, notification about new updates after the daily scan
- Every result shows its source and reliability (certain, likely, uncertain)
- If sources disagree, a click on the arrow on the left shows all of them
- Apps without an update source appear under “Can’t Check”. The entry is hidden while there are none
- Skip a reported version until the next one appears
- Exclude an app from checking as long as the installed version stays the same
- Outdated Homebrew formulae and casks with a command to copy, plus a list of all installed packages
- German and English interface, selectable in Settings

## Sources

If several sources answer, the topmost one counts.

| Source | Detection | Reliability |
|---|---|---|
| App Store | Store receipt in the app, lookup at Apple and on the store page | certain |
| Homebrew | App is in the Caskroom, `brew outdated --greedy` | certain |
| Sparkle | `SUFeedURL`, without beta versions | certain |
| Electron | `app-update.yml` in the app | certain |
| GitHub | fixed mapping in `FeedSources.swift` | certain |
| Vendor | version on a web page, listed per app in `VendorSource.swift` | certain or likely |
| Homebrew catalog | identifier and name in the public Homebrew catalog, also for apps installed without Homebrew | likely or uncertain |

## Limits

- If only the Homebrew catalog reports a newer version, the app is listed under “Possibly newer” and does not count as an update. Some vendors roll out new versions gradually. If the app is still not up to date after seven days, it counts. Separate successor apps such as SilentKnight 3 are listed there too.
- The Homebrew catalog is sometimes older than the installed version. In that case no update is reported and a note is shown.
- For Keynote, Numbers and Pages up to version 14, the new store apps are shown because the old ones are no longer in the store.
- Safari is updated with macOS and is not checked.
- The daily scan needs the app to be running. Settings has an “Open at login” option for this.
- Without internet, the previous result stays. The daily scan is then repeated every 30 minutes.
- `brew outdated` refreshes the Homebrew package index if needed. Packages are not changed.
- After an update, Webex, Discord and Creative Cloud often still have the old version number in the Applications folder. The app reads the version that is actually running.

## Building

Requirements: macOS 15 or later, Xcode with Swift 6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
tools/install.sh
```

`tools/install.sh` builds the app, copies it to the Applications folder and launches it. `tools/release.sh` builds a notarized version for distribution. This requires Xcode to be signed in with a developer account.

Detection lives in the Swift package `Core` and also runs without the interface:

```bash
cd Core
swift test
swift run appscan
```

## License

[MIT](LICENSE)
