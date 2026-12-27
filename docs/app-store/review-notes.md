Right Shortcuts adds items to Finder's right-click menu. It does this with a Finder Sync extension, Apple's public API for adding items to Finder's contextual menus and a button to its toolbar. The extension syncs nothing and draws no badges.

HOW TO SEE IT

1. Open the app and follow the welcome steps. "Turn On…" opens System Settings. Switch on Right Shortcuts there.
2. In Finder, open a folder that isn't in iCloud Drive, for example Downloads. Finder shows no extension menus in iCloud Drive or other cloud-synced folders, and Desktop and Documents are often kept there. The Services entry described below works there.
3. Right-click a file, or the empty space of the window, and open Right Shortcuts. The attached picture, review-demo.png, shows this.
4. Choose Copy Path, or New File and then Text Document. The first action that changes files asks for a folder in the standard open panel.

WHICH FOLDERS IT CAN USE

Only folders the user picks in the open panel. The most the app asks for is the user's home folder or one external drive. It refuses the startup disk, system folders, /Applications, /Library, /opt, /private and the home folders of other users, also when they are picked by hand.

ENTITLEMENTS OF THE APP

- com.apple.security.app-sandbox: the app is sandboxed.
- com.apple.security.application-groups: the app and its Finder extension share the menu's settings, and the extension tells the app what was clicked.
- com.apple.security.files.user-selected.read-write: New File, Copy To, Move To, Hide and Delete Immediately change files in the folders the user picked.
- com.apple.security.files.bookmarks.app-scope: remembers those folders, so the app doesn't ask again after a restart.
- com.apple.security.files.user-selected.executable: New File can create a shell script, which has to be runnable. Copied apps and scripts have to stay runnable, and Make Executable marks a script the user made as runnable.

ENTITLEMENTS OF THE FINDER EXTENSION

- com.apple.security.app-sandbox and com.apple.security.application-groups, for the same reasons. The extension draws the menu and never opens a file.

WHAT IT DOESN'T DO

It makes no network connections and collects no data. There is no account, no ads and nothing to buy. It installs nothing outside itself, has no helper tool and runs no scripts. It opens another app only when the user chooses that app in the menu. Open at login is off until the user switches it on.

NEW IN 1.1.2

No new entitlement.

- An entry under Services in Finder's menu opens the same menu for the selected files and folders. It is a standard macOS service (NSServices), needs no extra permission and also works in cloud-synced folders. To see it: right-click a file in Finder, then Services, then Right Shortcuts…
- New File is also in the menu of the menu bar icon and uses the standard save window.
- Copied and moved items keep the quarantine mark of a download, so Gatekeeper still checks them.
- The app gives a reason when macOS asks about Desktop, Documents, Downloads, network or external drives.
- Since 1.1.1, "Delete Permanently" is called "Delete Immediately", as in Finder, and "Quick folders" are "Favorite folders".
