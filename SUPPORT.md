# Right Shortcuts Support

Right Shortcuts adds the actions you choose to Finder's right-click menu. This page covers setup, the questions that come up most, and how to report a problem.

## Set it up

1. Open Right Shortcuts and follow the welcome steps.
2. Turn on the Finder extension. In **Overview**, choose **Turn On…** next to Finder extension. System Settings opens; switch Right Shortcuts on there.
3. Allow file access. Choose **Allow Home Folder…** to cover Desktop, Documents, Downloads and your other folders in one step, or allow single folders. If you skip this, the app asks for a folder the first time an action needs it.
4. Right-click a file or folder in Finder. Your actions are under **Right Shortcuts**.

## Common questions

### The menu doesn't appear

Open Right Shortcuts and look at **Overview**. If the Finder extension is off, choose **Turn On…**. If it is on and the menu is still missing, switch it off and on again in System Settings, then check **Folders** ▸ **Where the menu appears**.

### The menu is missing only on the Desktop or in Documents

Those folders are probably stored in iCloud Drive. Finder doesn't ask any extension for menu items inside iCloud Drive or other cloud-synced folders, and no app of this kind can change that. The menu works in every other folder.

The only way to get it on the Desktop and in Documents is to turn off **Desktop & Documents Folders** in your iCloud Drive settings. That changes where those files are kept, so read what macOS tells you before you confirm.

### An action says it has no permission

The app can work only in folders you allowed. Open **Folders** ▸ **Where Right Shortcuts can work** and choose **Allow Home Folder…** or **Allow a Folder…**. For an external drive, allow the drive itself. A folder on a drive that is unplugged is marked “not connected” and works again once you plug the drive in.

Right Shortcuts doesn't take access to the startup disk as a whole. If you choose “Macintosh HD” in the window, it asks you to pick your home folder or another folder instead. If you allowed the whole startup disk in version 1.0.0, that permission no longer applies: choose **Allow Home Folder…** once.

### Where are custom commands?

Custom commands, your own shell scripts in the menu, are part of the copy you download from [GitHub](https://github.com/georgekhananaev/right-shortcuts/releases/latest). The Mac App Store edition doesn't have them, because they need a helper script outside the app, which the App Store doesn't allow. If you move from the download to the App Store edition, your commands leave the menu; a copy of your settings with the commands is kept next to the settings file.

### A custom command doesn't run

Custom commands need a small helper script that only you can install. Open **General** and choose **Install Helper…**, then confirm in the window that opens. **Show Helper in Finder** shows the script; it is plain text, so you can read exactly what it does.

### A copy is taking a long time

Large copies show a progress bar with a **Stop** button. Stopping leaves nothing half-copied behind, and an existing file is never replaced.

### How do I change what is in the menu?

Open **Menu Items**. Turn items on or off, drag to reorder, and choose **Edit…** to rename an item, change its icon or pick where it shows. **New File** holds the file templates.

### Can I use it in my language?

Right Shortcuts follows the language of your Mac and comes in 50 languages. To use another one, open System Settings ▸ General ▸ Language & Region ▸ Applications and add Right Shortcuts with the language you want. If a wording is wrong or sounds odd in your language, please [report it](#report-a-problem).

### How do I stop it opening at login?

Open **General** and turn off **Open at login**.

### How do I update the app?

A copy from the Mac App Store is updated by the App Store. A copy downloaded from GitHub doesn't update itself: download the newer disk image from the [releases page](https://github.com/georgekhananaev/right-shortcuts/releases/latest) and replace the app in Applications. Your settings are kept.

## Remove the app and its data

Quit Right Shortcuts and move it from Applications to the Trash. Your settings stay behind. To remove them too, open Finder, choose **Go ▸ Go to Folder…**, type `~/Library` and delete these:

- in **Containers**: the two folders that Finder shows as “Right Shortcuts”;
- in **Group Containers**: the folder whose name ends in `com.georgekhananaev.RightShortcuts`;
- in **Application Scripts**: the two folders whose names start with `com.georgekhananaev.RightShortcuts`.

## Report a problem

Open an issue at [github.com/georgekhananaev/right-shortcuts/issues](https://github.com/georgekhananaev/right-shortcuts/issues) and include:

- your macOS version and the app version shown in **About**;
- what you did, what you expected and what happened instead.

**General ▸ Export Diagnostics…** saves a text file that helps a lot. Read it before attaching it: issues are public, and the file can contain file and folder names.

## Privacy

Right Shortcuts collects nothing. See the [privacy policy](PRIVACY.md).
