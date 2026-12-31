# Architecture of Appmeister

[Deutsch](arc42.de.md)

Short version based on the [arc42 template](https://docs.arc42.org/home/). The numbers match the sections of the template. Sections without content of their own are left out. Features, sources and known limits are described in the [README](../README.md).

## 1 Goals

Appmeister shows in one list which apps on the Mac have updates, no matter where an app came from.

| Rank | Quality goal | Meaning |
|---|---|---|
| 1 | Reliability | For every reported update, the new version exists. Uncertain information is marked as such. |
| 2 | Data economy | No server of its own, no transfer of the app list, as few requests as possible. |
| 3 | Energy efficiency | Between scans, the app only works when something has changed. |
| 4 | No unwanted changes | No app and no package is changed without a click. |

## 2 Constraints

- macOS 15 or later, Swift 6, SwiftUI, Sparkle as the only third-party library
- Distribution through GitHub and Homebrew with a Developer ID and notarization by Apple. The App Store is not an option because the app runs without a sandbox: it reads other apps and launches `brew`.
- Apple provides no interface to start updates from the App Store.
- Appmeister and Homebrew may only replace apps if Appmeister is enabled under “App Management” in System Settings.

## 3 Context

```mermaid
flowchart LR
    user([User])
    am[["Appmeister"]]
    apps[Applications folder]
    brew[Homebrew on the Mac]
    store[App Store]
    vendors[Update addresses and websites<br/>of the vendors]
    github[GitHub]
    catalog[Homebrew catalog<br/>formulae.brew.sh]

    user -- "scans, upgrades" --> am
    apps -- "name, identifier, version" --> am
    am <-- "query, upgrade, adopt packages" --> brew
    store -- "version, release notes" --> am
    vendors -- "version, release notes" --> am
    github -- "versions, source list" --> am
    catalog -- "all casks" --> am
```

All requests to the internet use `https`. The App Store learns the identifier of the app in question, a vendor sees the request to its address.

## 4 Solution strategy

- **Several sources per app, one fixed order.** Each source returns information with a reliability level. The highest-ranking source that answered counts.
- **Detection separate from the user interface.** The `UpdateCore` package does not use SwiftUI. It runs in the tests and in the command line tool `appscan`.
- **Events instead of frequent polling.** macOS reports changes in the Applications folder and in Homebrew.
- **Sources as data.** New entries in `sources.json` take effect without a new app version.

## 5 Building blocks

```mermaid
flowchart TB
    subgraph app["Appmeister (App/)"]
        views["Views<br/>MainView, MenuAndSettings,<br/>StatisticsView, HelpView"]
        model["AppModel<br/>state, schedule, actions"]
    end
    subgraph core["UpdateCore (Core/)"]
        scanner["Scanner"]
        inventory["AppInventory"]
        sources["Sources<br/>AppStore, Sparkle, Electron, GitHub,<br/>Vendor, CaskCatalog"]
        homebrew["Homebrew"]
        web["Web<br/>requests and cache"]
        notes["ReleaseNotes"]
    end
    cli["appscan"]

    views --> model
    model --> scanner
    model --> notes
    cli --> scanner
    scanner --> inventory
    scanner --> sources
    scanner --> homebrew
    sources --> web
    notes --> web
```

| Building block | Task |
|---|---|
| `AppModel` | Holds the result and the settings, starts scans and upgrades, sends notifications |
| `Scanner` | Builds one `AppReport` per app from the information of the sources, at most eight apps at a time |
| `AppInventory` | Reads name, identifier, version and origin of the installed apps |
| `CaskCatalog` | Matches apps with entries in the Homebrew catalog and determines which can be handed over |
| `SourceList` | Loads `sources.json` with the sources for apps without an update address of their own |
| `Homebrew` | Runs `brew` and evaluates its output |
| `SelfUpdate` | Downloads a new version of Appmeister, verifies it and replaces the app |
| `SparkleUpdate` | Updates apps that use Sparkle |
| `InstallRun` | Defines the order when all updates are installed |
| `FolderWatcher` | Reports changes in folders (FSEvents) |
| `ReleaseNotes` | Loads the details shown under “What’s new?” |
| `UpdateHistory` | Compares two results and counts the updates for the statistics |

## 6 Runtime

### Scan

```mermaid
sequenceDiagram
    participant M as AppModel
    participant S as Scanner
    participant I as AppInventory
    participant Q as Sources
    participant B as brew

    M->>S: scan()
    S->>I: read installed apps
    par
        S->>Q: load catalog and source list
    and
        S->>B: outdated, list
    end
    loop per app, eight at a time
        S->>Q: query matching sources
        Q-->>S: information with reliability
    end
    S-->>M: ScanResult
    M->>M: save, statistics, notification
```

If the catalog or most of the sources cannot be reached, the scan counts as failed and the previous result is kept.

### After an update

1. macOS reports a change in the Applications folder. The reports are collected for 15 seconds.
2. Appmeister reads the versions of the apps with an open update from disk.
3. The sources are queried again only for apps whose version has changed.

Some apps store updates in other folders. The same comparison therefore also runs when switching to Appmeister and about every ten minutes.

### Install all updates

1. `brew` upgrades the outdated packages first.
2. The apps with Sparkle follow, one after another. Running apps are skipped.
3. Appmeister itself comes last because it restarts afterwards. If something failed before, this step is left out so that the messages stay visible.

### Handover to Homebrew

Offered are apps that do not update themselves and that match exactly one cask with the same version and without further dependencies. `brew install --cask --adopt` downloads the cask, compares the versions and keeps the existing app.

## 7 Deployment

The app is located in `/Applications`. It also uses three places in the user folder:

| Place | Content |
|---|---|
| `~/Library/Application Support/Appmeister` | Last result and statistics |
| `~/Library/Caches/Appmeister` | Homebrew catalog and source list |
| Preferences of `de.wanner-it.osxappupdater` | Time of day, skipped versions, excluded apps |

`tools/release.sh` builds, signs and notarizes a version. It is published as a ZIP file on GitHub and as a cask in the [homebrew-tap](https://github.com/Diavolezza/homebrew-tap) repository.

## 8 Crosscutting concepts

- **Two languages:** texts are written as pairs of German and English directly in the code (`t("…", "…")` in the app, `LocalText` in the core). The language can be switched without a restart.
- **Cache:** `Web.cached` uses a copy up to a maximum age. After that, an ETag request checks whether anything has changed.
- **Errors:** a source never aborts the scan. Its error is shown in the details of the app.
- **External data:** entries in the source list are only addresses and search patterns. Appmeister does not run any code from them and accepts only `https` there. A new version of Appmeister is installed only with a matching signature and notarization.

## 9 Decisions

| Decision | Reason | Consequence |
|---|---|---|
| Replace other apps only through Homebrew or Sparkle | Both verify the downloaded file. With other methods, only the app itself knows license, staged rollout and signature. | Other apps are opened and updated there. |
| Include Sparkle instead of downloading the files ourselves | Signature check and replacement are proven and behave as in the app itself. | One third-party library, the app grows by about 3 MB. |
| If only the catalog reports a new version, it counts as an update after seven days. | Vendors roll out updates in stages, so the app may not offer it yet. | Separate section “Possibly newer” |
| Own update function without Sparkle | Downloading, verifying and replacing only need what macOS provides. Only a newer version signed by the same developer and notarized by Apple is installed. | No separate feed, but own code for a critical step |
| Source list in the repository | New apps can be added without publishing a version. | One request to GitHub per day and per manual scan |
| Run `brew` as a program | Homebrew has no stable programming interface, its JSON output is documented. | Password prompts are not possible, such packages need Terminal. |
| Show pre-releases only if one is installed | Users of the stable version do not want a beta. | The channel is derived from the installed version. |
| Reports through GitHub or email instead of automatic ones | Data economy | Users see the draft and send it themselves. |
| Keep the old identifier `osxappupdater` | Settings and permissions stay valid after the renaming. | Name and identifier differ. |

## 11 Risks and technical debt

| Risk or debt | How it is handled |
|---|---|
| A vendor rebuilds its website and the search pattern no longer matches. | The app appears under “Can’t Check” and can be reported. The correction in `sources.json` takes effect the next day at the latest. |
| Apple changes the store page, which is read in addition to the lookup. | The official lookup remains as the basis. |
| A catalog match can be wrong if only the name fits. | The information counts as uncertain and is marked. |
| The output of `brew` changes, above all its error messages. | JSON is preferred, unknown errors are shown verbatim. |
| The user interface has no automated tests. | The core has tests, the user interface is checked by hand. |
| One person maintains the app. | This description and open source code |

## 12 Glossary

| Term | Meaning |
|---|---|
| Cask | Homebrew package for an app with a user interface |
| Formula | Homebrew package for a command line tool or a library |
| Tap | Additional package source for Homebrew |
| Sparkle | Widely used library that Mac apps use to update themselves |
| Handover | Homebrew takes over the management of an app that is already installed |
