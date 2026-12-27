# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/), [SemVer](https://semver.org/)

## [Unreleased]

## [1.1.2] - 2026-12-27

### Added
- Your menu now works on files and folders on the Desktop and in Documents when they are in iCloud, and in other cloud-synced folders: right-click the item and choose Services ▸ Right Shortcuts… in Finder's own menu. In the download from GitHub it opens where you clicked, in the Mac App Store edition at the pointer.
- New File in the menu bar icon's menu. A save window opens on the Desktop, or in the folder you used last, with a name filled in.
- Show Last Problem in the menu bar icon's menu shows an error message once more.
- The app says when the Finder extension is on but not running, and how to restart Finder.
### Changed
- Messages stay on screen long enough to read. A problem is never replaced by the next message; several problems are shown one after another.
- The last welcome step and Overview say where your menu really shows on your Mac: only in the folders you chose, or everywhere except in cloud-synced folders. If the extension is still off, the last step says so and has the button for it.
- New Word documents use A4 or US Letter, whichever is usual in your region.
- When you make a file on the Desktop, it just appears there. No Finder window opens anymore.
- With Reduce Motion on, the welcome steps fade instead of sliding. VoiceOver starts reading each step at its headline and says when the extension has been switched on.
### Fixed
- Copy To and Move To keep the mark macOS puts on downloaded items. Before, a copied or moved app or installer lost it, and macOS no longer checked it when you first opened it.
- “Open in” items keep working when the app was renamed, moved or updated under a new name, and show the app's name in the language your Mac uses now.
- A favorite folder that is gone, or on a drive that isn't connected, is named in the message. Before, the app asked for a permission that couldn't help.
- With “Open the file after creating it” on, the app says when a new file couldn't be opened.
- When macOS asks about the Desktop, Documents, Downloads or an external drive, the reason it shows is right and in your language.
- Favorite folders have Move Up and Move Down in their right-click menu again.
- Cancel in Add Template no longer adds the template.
- Quotes, dashes and words you type into a template or a custom command stay as you typed them.
- File types can be separated by any comma, semicolon or space, including the Japanese, Chinese and Arabic ones.
- In Hebrew, names of folders are joined without a stray hyphen.

## [1.1.1] - 2026-12-27

### Added
- Settings that can only partly be read keep everything that could be, and the old file is saved next to the new one.
### Changed
- “Delete Permanently” is now called “Delete Immediately”, as in Finder, and its question says which folder the items are in.
- “Quick folders” are now called “Favorite folders” everywhere in the app.
- The texts of all 50 languages were reviewed. “Open in Terminal” and the names of folders now read the way Finder writes them in your language.
- The app never asks for `/Library`, system folders or the home folders of other users and doesn't accept them if picked. In the Mac App Store edition this also goes for `/Applications`, `/opt` and `/private`. A permission for one of these saved by an earlier version is removed when the app starts, and the app says so.
- The menu's icons are sent to Finder in the size it shows, which takes far less memory.
- The settings and welcome windows give back their memory when you close them, and the app stops checking the extension then.
- The example for converting pictures to PNG keeps a picture that already has that name (download from GitHub only). A command you added from the old example is updated if you haven't changed it.
- The App Store page says there is nothing to buy, and its keywords no longer repeat words of the name (Mac App Store edition).
### Fixed
- Move To another drive keeps the original when it changed while it was being copied, and says so.
- Move To keeps the original when a full drive cut off part of a file's extra data, such as its Finder tags.
- Move To deletes the original only once the drive has stored the copy, so pulling it out right afterwards does no harm.
- Folders can go to an exFAT or FAT32 drive, such as a USB stick, and back as often as you like. Before, the second trip could stop with “File exists”, and hidden “._” files were left on the Mac.
- Copy To works for Documents, Desktop, Pictures and other folders that macOS protects from being deleted. The copy can be renamed, moved and deleted like any other folder.
- Selecting a folder together with something inside it no longer handles that item twice.
- Delete Immediately deletes only the items it asked about. If one was replaced while the question was open, nothing is deleted. This also works on network, exFAT and FAT32 drives.
- A new file keeps its extension when its name contains a dot: “Notes 27.12” becomes “Notes 27.12.txt”.
- Files made from your own templates have today's date and can be edited, also when the template was locked or downloaded.
- Icons are set to stay in the menu on macOS 27, which hides them for many apps.
- Arrows in Settings point the right way in Arabic, Hebrew and Urdu.
- On macOS 26, the switches in Menu Items are no longer cut off at the edge in Spanish, Portuguese, Russian and other languages with long words. The Settings window opens a little wider.
- The sidebar in Settings always stays in place. A button that hides it showed up now and then.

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
