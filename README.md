# Appmeister

[Deutsch](README.de.md)

Native macOS app that shows which of the apps in your Applications folder have updates. From the list you can launch the app in question or open the updates page in the App Store. Appmeister updates Homebrew packages and many apps downloaded from websites itself at the click of a button.

![Appmeister window with made-up sample apps, grouped into updates, Homebrew packages and possibly newer versions](docs/appmeister.png)

## Installation

Download the ZIP file from [Releases](https://github.com/Diavolezza/Appmeister/releases/latest), unpack it and drag `Appmeister.app` into the Applications folder. The app is signed with a Developer ID and notarized by Apple. It requires macOS 15 or later.

Or with Homebrew:

```bash
brew tap diavolezza/tap
brew trust --cask diavolezza/tap/appmeister
brew install --cask appmeister
```

Homebrew loads casks from third-party taps only after you trust them, hence the `brew trust` line.

For Homebrew to replace apps, Appmeister must be enabled in System Settings under “Privacy & Security”, “App Management”.

## Features

- Scan manually or once a day from a time you choose
- Menu bar icon with the number of updates, notification about new updates after the daily scan
- Dock icon only while a window is open, if you prefer
- Updates show their source and reliability (certain, likely, uncertain)
- If sources disagree, a click on the arrow on the left shows all of them
- Apps without an update source appear under “Can’t Check”. The entry is hidden while there are none. “Report” opens a pre-filled GitHub form or an email there
- Skip a reported version until the next one appears
- Exclude an app from checking as long as the installed version stays the same
- Upgrade outdated Homebrew formulae and casks, plus a list of all installed packages
- Update apps that use [Sparkle](https://sparkle-project.org) directly from the list. Only a version with a valid signature of the vendor is installed
- A button such as “Install 5 Updates” installs everything Appmeister can update itself, one after another: Homebrew packages, apps with Sparkle and finally Appmeister. Running apps are skipped
- Hand apps downloaded from websites over to Homebrew, if Homebrew has the same version and the app does not update itself
- A button opens the updates page in the App Store, where you can update all store apps at once
- Updated apps and Homebrew packages disappear from the list without a new scan
- An orange dot in the sidebar marks lists with open updates
- “What’s new?” when expanding an update, if the App Store, Sparkle or GitHub provides details
- New versions of Appmeister appear in the same list. One click downloads the version, verifies signature and notarization, replaces the app and restarts it. If Appmeister was installed with Homebrew, the button copies the Terminal command
- Report bugs and ideas from the “Help” menu, on GitHub or by email
- Statistics of updated apps and Homebrew packages by week, month, year and in total
- German and English interface, selectable in Settings

## Sources

If several sources answer, the topmost one counts.

| Source | Detection | Reliability |
|---|---|---|
| App Store | Store receipt in the app, lookup at Apple and on the store page | certain |
| Homebrew | App is in the Caskroom, `brew outdated --greedy` | certain |
| Sparkle | `SUFeedURL`, pre-releases only if one is installed | certain |
| Electron | `app-update.yml` in the app | certain |
| GitHub | entry in the source list | certain |
| Vendor | version on a web page, one entry per app in the source list | certain or likely |
| Homebrew catalog | identifier and name in the public Homebrew catalog, also for apps installed without Homebrew | likely or uncertain |

### Source list

Apps without an update address of their own are listed in [`sources.json`](Core/Sources/UpdateCore/Resources/sources.json). Appmeister asks for a new list in this repository with every manual scan and otherwise at most once a day, so new entries work without a new app version. If GitHub cannot be reached, the bundled list is used.

The key is the identifier of the app (`CFBundleIdentifier`). There are three kinds of entries:

```json
"com.example.page": { "name": "Example", "url": "https://example.com/download", "pattern": "Version ([0-9.]+)", "link": "https://example.com" },
"com.example.feed": { "name": "Example", "feed": "https://example.com/appcast.xml" },
"com.example.repo": { "name": "Example", "github": "owner/repo" }
```

The first group in `pattern` contains the version. `confidence` (`high`, `medium`, `low`) and `note` (texts for `de` and `en`) are optional. All addresses must use `https`. Suggestions are welcome as a [report](https://github.com/Diavolezza/Appmeister/issues/new?template=app.yml) or pull request.

### Network traffic

- The source list (just over 1 KB) is requested with every manual scan and otherwise at most once a day, the Homebrew catalog (just over 2 MB) at most once an hour during a scan. Both are downloaded only if they have changed. The details under “What’s new?” are loaded only when you expand a row.
- Between scans, the app only checks apps whose version has changed. macOS reports changes in the Applications folder.
- Appmeister has no server of its own and does not transmit a list of installed apps. Apple and the vendors receive requests for individual apps.

## Limits

- If only the Homebrew catalog reports a newer version, the app is listed under “Possibly newer” and does not count as an update. Some vendors roll out new versions gradually. If the app is still not up to date after seven days, it counts. Separate successor apps such as SilentKnight 3 are listed there too.
- The Homebrew catalog is sometimes older than the installed version. In that case no update is reported. The list then says “Please check in the app from time to time”.
- For Keynote, Numbers and Pages up to version 14, the new store apps are shown because the old ones are no longer in the store.
- Safari is updated with macOS and is not checked.
- The daily scan needs the app to be running. Settings has an “Open at login” option for this.
- Without internet, the previous result stays. The daily scan is then repeated every 30 minutes.
- `brew outdated` refreshes the Homebrew package index if needed. The app changes packages only when you click a button.
- Apple offers no interface for starting App Store updates, so the app only opens the page.
- Casks that need an administrator password can only be upgraded in Terminal. The app copies the command for you.
- Appmeister does not update a running app, you have to quit it first. Paid major upgrades, installer packages and apps that would need the Mac password can only be updated in the app itself.
- After an update, Webex, Discord and Creative Cloud often still have the old version number in the Applications folder. The app reads the version that is actually running.

## Architecture

The [architecture description based on arc42](docs/arc42.md) covers goals, building blocks, runtime behavior, decisions and risks in a short version with diagrams.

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

## Also by the same developer

- **Wortuhr**: the time in words, for Mac, iPhone and iPad
  ([App Store](https://apps.apple.com/app/id6826591590), [GitHub](https://github.com/Diavolezza/wortuhr))
- **CreepSmash**: tower defense for 1 to 4 players, for iPhone, iPad and Mac
  ([App Store](https://apps.apple.com/app/id6825708987), [GitHub](https://github.com/Diavolezza/CreepSmashIOS))
- **Puzzleknecht**: shows where a jigsaw piece belongs, for iPhone
  ([App Store](https://apps.apple.com/app/id6840569304), [GitHub](https://github.com/Diavolezza/Puzzleknecht))

## License

[MIT](LICENSE). The app includes [Sparkle](https://github.com/sparkle-project/Sparkle) under [its own license](App/Sparkle-LICENSE.txt).
