# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/), [SemVer](https://semver.org/)

## [Unreleased]

### Changed
- The menu's icons are sent to Finder in the size it shows, which takes far less memory.
### Fixed
- Icons are set to stay in the menu on macOS 27, which hides them for many apps.

## [1.1.0] - 2026-12-21

### Added
- Right Shortcuts comes in 50 languages and follows the language of your Mac, with right-to-left layout for Arabic, Hebrew and Urdu.
- A Rate Right Shortcuts link in About, and now and then Apple's rating window once the app has done its work for you a while (Mac App Store edition only).
- The App Store page and its screenshots are in all 50 languages (Mac App Store edition).
- The name prompt says when a name starting with a dot will be hidden in Finder.
### Changed
- File access asks for your home folder at most. The app no longer offers the whole startup disk and doesn't accept it if picked; allow an external drive by itself.
- When the selected items sit in different places, the app asks once for the folder that holds them all inside your home folder, or once for each place outside it.
- Custom commands are now only in the download from GitHub. The Mac App Store edition leaves them out and keeps a copy of settings that held commands next to the settings file.
- A permission for the whole startup disk saved by version 1.0.0 is removed when the app starts, and the app says so once. Allow your home folder instead.
- New File also shows when you right-click a file and creates the new file in the same folder. If you changed where New File appears, your choice is kept.
- Opening more than five items at once in an app, such as Terminal, asks first.
- The App Store name no longer uses Apple's “Finder” trademark: it is “Right Shortcuts: Context Menu” in English, with a matching name in every language (Mac App Store edition).
### Fixed
- Settings and the menu bar no longer say the Finder extension is off while its menu works, which macOS sometimes reported after a reinstall.
- Icons in Finder's right-click menu stay readable in Dark Mode instead of showing dark on a dark menu.
- A menu action always works on the items you right-clicked, even if Finder's selection changes or lags behind before you click.
- Longer messages, such as notices at startup, stay on screen long enough to read.
- Deleting the extension when naming a new file no longer leaves a file that opens nowhere: “Report” for a Word document becomes “Report.docx”.
- VoiceOver no longer reads the icons in the menu preview as unrelated words like “Junk” or “Radio”.
- A new file shows up in Finder right away: New File selects it in its folder's window, even when Finder hadn't noticed the change.
- Adding a quick folder refuses the startup disk as a whole, as the access window already did, also when it is picked as “Macintosh HD” under Volumes.
- The app has a menu bar while one of its windows is open, so ⌘Q, ⌘W and copy and paste work in Settings.
