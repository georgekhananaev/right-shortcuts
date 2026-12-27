# Right Shortcuts

Right Shortcuts puts the actions you use most into Finder's right-click menu and leaves out the rest. You choose every item, where it appears (files, folders, empty window space, or a toolbar button) and whether the menu works everywhere on your Mac or only in folders you pick.

<p align="center">
  <img src="docs/screenshots/demo.gif" width="560" alt="Animation: right-clicking the Design folder in Finder, choosing Right Shortcuts, then New File, then Text Document, naming the file Launch plan.txt, and the file appearing inside the folder">
</p>

## Install

Download `Right-Shortcuts-<version>.dmg` from the [latest release](https://github.com/georgekhananaev/right-shortcuts/releases/latest), open it and drag Right Shortcuts into Applications. The app is signed with a Developer ID and notarized by Apple.

The download doesn't update itself, because the app has no network code. To hear about new versions, choose **Watch ▸ Custom ▸ Releases** at the top of this page.

You can also [build it yourself](#build-and-install).

### Two editions

Right Shortcuts comes in two editions built from the same source:

- The **download from GitHub** has everything, including [custom commands](#custom-commands).
- The **Mac App Store edition** leaves custom commands out. They run through a helper script that sits outside the app, which the App Store doesn't allow.

Everything else is the same in both.

## Features

- **New File** from templates: text, Markdown, rich text, Word, Excel, PowerPoint, JSON, shell script, Python, HTML, CSS, JavaScript, TypeScript, Swift, YAML, XML, CSV, or any file you add. It works when you right-click a file, a folder or empty space, asks for a name first (with the name selected, like Finder's rename, and the extension kept if you delete it) and can open the file afterwards. You can edit what text templates start with.
- **Open in your tools**: Terminal, iTerm, Warp, Ghostty, VS Code, Cursor, Zed, Xcode, JetBrains IDEs or any app. Terminals get the folder; editors get the selected items. You can override this per app.
- **Copy**: full path, name, path with `~`, shell-quoted path, enclosing folder, file URL, or the text inside a file.
- **Copy To, Move To, Go To** your favorite folders, or pick a folder. Existing files are never overwritten; clashing names get a number. Large copies show a progress bar and can be stopped; a stopped or failed copy leaves nothing half-done behind.
- **Hide / Unhide**, **Make Executable**, **AirDrop**, **Delete Immediately** (always asks first; Return and Escape both cancel).
- **Custom commands** (download from GitHub only): your own zsh scripts, run in the background or in a Terminal window, limited to the file types you choose.
- **Per-item control**: turn each item on or off, reorder by dragging, rename it, change its icon, and choose exactly where it shows.
- **Live preview** of the Finder menu for a file, folder, background or toolbar, built with the same logic as the real menu.
- **Shows everywhere** (every folder, external and network drives) or only in folders you choose, with exceptions.
- **Starts at login** if you switch it on, lives in the menu bar (optional), with Pause/Resume and its own New File.
- **Sandboxed**. It works on your files only in folders you allowed, and never asks for more than your home folder.
- **50 languages**, each written for that language rather than translated word for word, with right-to-left layout for Arabic, Hebrew and Urdu.
- Native macOS look with light and dark mode, plus Liquid Glass on macOS 26.

## Screenshots

<p align="center">
  <img src="docs/app-store/1-finder-menu.png" width="49%" alt="Your own actions in Finder's right-click menu: the Right Shortcuts submenu open on a file">
  <img src="docs/app-store/2-menu-items.png" width="49%" alt="Choose every item in your menu: the Menu Items pane with its live preview">
  <img src="docs/app-store/3-new-file.png" width="49%" alt="New files, right where you are: the New File submenu in Finder">
  <img src="docs/app-store/4-folders.png" width="49%" alt="Everywhere on your Mac, or only where you choose: the Folders pane">
  <img src="docs/app-store/5-light-dark.png" width="49%" alt="At home in Light and Dark Mode: the Menu Items pane in both appearances">
</p>

<details>
<summary>The windows up close</summary>

Your actions on any file or folder, one submenu away:

<p align="center">
  <img src="docs/screenshots/finder-menu.png" width="520" alt="Finder's right-click menu on a document, with the Right Shortcuts submenu open: New File, Open in Terminal, Open in Xcode, Copy Path, Copy Name, Copy Path As, Copy To, Move To, Hide, AirDrop and Delete Immediately">
</p>

Choose what is in the menu, and see the result in a live preview:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/menu-items.png">
  <img src="docs/screenshots/menu-items-light.png" alt="The Menu Items pane: a list of actions with switches, and a preview of the Finder menu beside it">
</picture>

Pick the kinds of files you can create:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/new-file.png">
  <img src="docs/screenshots/new-file-light.png" alt="The New File pane: templates for text, Markdown, Word, Excel, PowerPoint, JSON, shell scripts and more, each with a switch">
</picture>

Decide where the menu appears and where the app may work:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/folders.png">
  <img src="docs/screenshots/folders-light.png" alt="The Folders pane: allowed folders, a choice between everywhere on this Mac and chosen folders only, exceptions and favorite folders">
</picture>

</details>

## Requirements

- macOS 14 Sonoma or later.
- To build and run it yourself: Xcode **or** just the Command Line Tools (`xcode-select --install`), and a code signing identity. A free Apple Development certificate is enough; the build script finds it automatically.
- To publish on the Mac App Store or as a notarized download: Xcode and a paid Apple Developer Program membership. See [Publishing on the Mac App Store](#publishing-on-the-mac-app-store) and [Publishing a download on GitHub](#publishing-a-download-on-github).

## Build and install

```sh
make install   # builds, copies to /Applications, enables the Finder extension, launches
```

Other tasks:

```sh
make build      # build/Right Shortcuts.app only
make test       # unit tests (Swift Testing), once for each edition
make icon       # redraw the app icon after editing scripts/generate-icon.swift
make dmg        # a notarized disk image from an Xcode archive, see "Publishing a download on GitHub"
make uninstall  # remove the app; ./scripts/uninstall.sh --purge also deletes settings
make clean
```

Build options: `VERSION=1.2.0 BUILD_NUMBER=42 make build`, `SIGN_IDENTITY="Developer ID Application: …" make build`, `UNIVERSAL=1 make build` (Apple silicon and Intel).

`make build` builds the edition with custom commands. `EDITION=store make build` builds the Mac App Store edition instead, to try it locally. The difference is one compilation condition, `DIRECT_DOWNLOAD`: without it, the code for custom commands is not compiled in and the helper script is not copied into the app.

When only the Command Line Tools are installed, the scripts build against the macOS 26 SDK. The newer SDK needs SwiftUI macro plugins that ship only with Xcode.

## First run

A short welcome flow takes you to the Finder extension switch, asks for access to your files, and asks where the menu should appear. After that, right-click anything in Finder and open **Right Shortcuts ▸**. To add a toolbar button, right-click Finder's toolbar, choose **Customize Toolbar…**, and drag Right Shortcuts in.

### Permissions

Right Shortcuts runs in the macOS App Sandbox, so it asks before it can work on your files:

- **File access.** Allow your home folder once and every action works in Desktop, Documents, Downloads and your other folders. You can allow single folders instead, add an external drive, and change all of this in Settings ▸ Folders. If you skip it, the app asks for the folder the first time an action needs it. Copying a path or a name never needs it. The app never asks for more than that. It doesn't accept the startup disk as a whole, system folders, `/Library` or the home folders of other users, even if you pick them. `/Applications` can be allowed only in the download from GitHub. If an earlier version saved a permission for one of these, it is dropped and the app says so once.
- **Command helper** (download from GitHub only). Custom commands run through a small script that macOS keeps in `~/Library/Application Scripts/com.georgekhananaev.RightShortcuts`. Only you can put a script there, so the app shows that folder and asks before installing it. The script is plain text; open it to see exactly what it does.

### iCloud Drive and other cloud folders

Finder doesn't ask extensions for menu items inside iCloud Drive or other cloud-synced folders, and your Desktop and Documents may be among them. No app of this kind can change that, but there is another way to your menu:

- **On a file or folder**, right-click it and choose **Services ▸ Right Shortcuts…** in Finder's own menu. Your menu opens with everything that fits what you selected.
- **For a new file on the Desktop**, use **New File** in the menu of the Right Shortcuts icon in the menu bar.

If the entry isn't there, switch it on in System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services. [What works where](docs/cloud-folders.md) lists what has been tested. Right Shortcuts tells you when this applies to your Mac.

In the download from GitHub, the menu opens where you right-clicked. For that the app remembers the position and time of your last right-click, in memory only. It uses them for 30 seconds, and the next right-click replaces them. The Mac App Store edition doesn't do this; its menu opens at the pointer.

## Custom commands

Custom commands are part of the download from GitHub, not of the Mac App Store edition.

Scripts run with `zsh -l` in the current folder, so tools from Homebrew work. They run as you, outside the sandbox, once the command helper is installed.

| Variable    | Contains                                          |
|-------------|---------------------------------------------------|
| `"$@"`      | The selected items (or the current folder)        |
| `$RS_DIR`   | The folder you're working in                      |
| `$RS_TARGET`| The folder shown in the Finder window             |
| `$RS_PATHS` | Every selected path, one per line                 |

Use `"$@"` when you need the paths exactly: a file name can itself contain a line break, which `$RS_PATHS` can't tell apart.

Examples:

```sh
shasum -a 256 "$@" | awk '{print $1}' | pbcopy          # copy checksums
# convert images; a picture that is already there stays
for f in "$@"; do out="${f%.*}.png"; n=2; while [ -e "$out" ]; do out="${f%.*} $n.png"; n=$((n+1)); done; sips -s format png "$f" --out "$out"; done
git -C "$RS_DIR" status                                  # run in Terminal mode
```

## How it works

```
Finder ──right-click──▶ Finder extension (sandboxed)
                         │ reads settings from the shared App Group container
                         │ builds the menu with MenuResolver
                         └─click──▶ writes the request to Inbox/<id>.json
                                    opens rightshortcuts://perform/<id>
                                                 │
Right Shortcuts app (sandboxed, menu bar) ◀──────┘
  reads the request from the inbox, then does the work:
  files (in folders you allowed), clipboard, apps, prompts
        └─custom commands──▶ helper script, run by macOS outside the sandbox
                             (download from GitHub only)
```

- The **extension** only draws the menu. It never touches your files.
- The **app** does the work. It keeps the folders you allowed as security-scoped bookmarks, so it asks once, not after every restart.
- The app tells the extension what it may do (`access.json`). When a click will need a permission first, the extension brings the app forward so the question appears in front.
- Requests travel as files in the shared container. The URL only wakes the app, so a web page or another app can't trigger actions by opening a link.
- Settings changes reach Finder instantly through a Darwin notification.
- Copies use `copyfile`, which clones instantly on the same disk, reports progress and can be stopped. An item is copied under a hidden temporary name and only then given its real one, with a rename that refuses to replace anything. Quitting stops running copies and removes what was unfinished.
- Nothing is sent anywhere. The app has no network code, and you can [check that yourself](PRIVACY.md#check-it-yourself). Crash reports from macOS stay on your Mac until you choose General ▸ Export Diagnostics.

## Project layout

```
Sources/Core             models, menu logic, shared files, extension-to-app bridge
Sources/Actions          file operations, copy engine, templates, commands, folder permissions
Sources/FinderExtension  the Finder Sync extension
Sources/App              menu bar app: settings window, onboarding, permissions, prompts
Sources/App/Commands     custom commands, compiled only into the download from GitHub
Resources                Info.plists, entitlements, bundled files, Office template sources
Resources/Localizations  the app's texts in every language, shared by the app and the extension
Resources/App/Direct     what only the download from GitHub ships: the command helper and its texts
Tests                    unit tests for Core and Actions
scripts                  build, install, uninstall, test, template packer, icon generator, disk image
scripts/store-screenshots  takes and composes the Mac App Store pictures in any language
docs/app-store           the store pictures in English, the store page's texts in every language, the review notes
RightShortcuts.xcodeproj the same sources as an Xcode project, for archiving and the App Store
```

The Xcode project and the build script read the same Info.plists and entitlements and build the same folders, so there is one set of sources to keep.

## Languages

Each language has a folder in `Resources/Localizations` with two files: `Localizable.strings` for plain texts and `Localizable.stringsdict` for texts with a number, which need the plural forms of that language. The English text is the key. The texts for custom commands are in `Resources/App/Direct/Localizations`.

To change a wording, edit the file of that language. To add a text, write it in the code as usual (`Text("…")` or `String(localized: "…")`), add it to `en.lproj` and to every other language. `make test` fails while a language lacks a text or has different placeholders.

Texts with a name in them are written so the name needs no ending: the app can't inflect a file name.

## Publishing on the Mac App Store

You need the paid Apple Developer Program and Xcode.

1. Open `RightShortcuts.xcodeproj`. In each target's **Signing & Capabilities**, check that your team is selected. Automatic signing creates the certificates and profiles. The project builds the Mac App Store edition unless told otherwise, so an archive made in Xcode never contains custom commands.
2. In [App Store Connect](https://appstoreconnect.apple.com), create the app with the bundle ID `com.georgekhananaev.RightShortcuts`. The Finder extension's ID, `com.georgekhananaev.RightShortcuts.FinderExtension`, is registered automatically.
3. Set the version in the project's build settings (`MARKETING_VERSION`) and raise `CURRENT_PROJECT_VERSION` for every upload.
4. Choose **Product ▸ Archive**, then **Distribute App ▸ App Store Connect**. Xcode validates and uploads the build.
5. In App Store Connect, fill in the listing. For App Privacy, the answer is **Data Not Collected**: the app has no network code. The two addresses the listing asks for:
   - Privacy Policy URL: `https://github.com/georgekhananaev/right-shortcuts/blob/main/PRIVACY.md`
   - Support URL: `https://github.com/georgekhananaev/right-shortcuts/blob/main/SUPPORT.md`

The notes for App Review are in [docs/app-store/review-notes.md](docs/app-store/review-notes.md). Paste that text into the review notes field. It says how to see the menu, which folders the app can use and what each entitlement is for.

Version 1.0.0 was rejected under Guideline 2.4.5 for two things that 1.1.0 removed from this edition: an "Allow Every Folder" button that asked for the whole disk, and the helper script for custom commands. `Tests/CoreTests/BundleRequirementsTests.swift` and `LocalizationTests.swift` keep both from coming back, and `AccessPolicy` decides which folders the app never asks for. `FolderGrants` drops a permission for one of those that an earlier version saved.

The store page's texts for every language are in `docs/app-store/listing`, one file per App Store language. The pictures are made by two scripts:

```sh
scripts/store-screenshots/capture.sh build/store-screenshots/captures de     # windows, in German
swift scripts/store-screenshots/compose.swift docs/app-store/listing/de-DE.json \
    build/store-screenshots/captures/de build/store-screenshots/de-DE       # the five pictures
```

The pictures of Finder itself (1 and 3) reuse the English ones in `docs/app-store` and only get new words. `compose.swift` stops when a caption doesn't fit, and `swift scripts/store-screenshots/compose.swift check build/store-screenshots` names every language that misses a picture or whose words have changed since.

## Publishing a download on GitHub

The download is built from the same source as the App Store build, with custom commands switched on, and signed with a Developer ID. You need the paid Apple Developer Program and Xcode, signed in to your account.

```sh
make archive-direct      # build/Right Shortcuts Direct.xcarchive, the edition with custom commands
make dmg ARCHIVE="build/Right Shortcuts Direct.xcarchive"
```

Xcode signs the app with your account's cloud-managed Developer ID certificate and sends it to Apple's notary service, so no certificate or password has to be on your Mac. When Apple has finished, the script writes `build/Right-Shortcuts-<version>.dmg` and prints its SHA-256. Attach the file to a GitHub release tagged `v<version>`.

If `xcode-select` points at the Command Line Tools, set `DEVELOPER_DIR` to Xcode's `Contents/Developer` folder first.

## Continuous integration

`.github/workflows/tests.yml` runs the unit tests for both editions on every push and pull request, and checks that the Xcode project builds.

## Troubleshooting

- **The menu doesn't appear**: open Right Shortcuts ▸ Overview and check that the Finder extension is on. From Terminal: `pluginkit -m -i com.georgekhananaev.RightShortcuts.FinderExtension` should start with `+`. Running `make install` again re-registers it.
- **The menu is missing only on the Desktop or in Documents**: those folders are in iCloud Drive. Use Services ▸ Right Shortcuts… there. See [iCloud Drive and other cloud folders](#icloud-drive-and-other-cloud-folders).
- **An action says it has no permission**: allow the folder, or your home folder, in Settings ▸ Folders.
- **Something went wrong and you want to report it**: General ▸ Export Diagnostics writes a text file with your settings, recent activity and any crash reports.
- **Logs**: `/usr/bin/log show --last 10m --info --predicate 'subsystem == "com.georgekhananaev.RightShortcuts"'`
- **Settings file**: General ▸ Show Settings File in Finder.

## Privacy and support

- [Privacy policy](PRIVACY.md): Right Shortcuts collects nothing.
- [Support](SUPPORT.md): setup, common questions and how to report a problem.

The app's About pane and the App Store listing link to these two pages, so the files must keep their names and stay on the `main` branch.

## Contributing

Bug reports and pull requests are welcome. By sending a pull request you agree that your contribution is under the same license as the project, and that the author may also distribute it in the Mac App Store edition of Right Shortcuts.

## License

Copyright © 2026 George Khananaev.

Right Shortcuts is free software: you can redistribute it and modify it under the terms of the [GNU General Public License, version 3](LICENSE). It comes with no warranty.

## Author

Made by George Khananaev.
