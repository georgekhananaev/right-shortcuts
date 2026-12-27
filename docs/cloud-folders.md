# Your menu in cloud folders: what works where

Finder asks extensions for menu items only in folders that aren't synced by a cloud service. This page says what was tested, on which macOS, and how to test it on another Mac. "Not tested" means exactly that.

## Results

Mac mini, macOS 26.6.2, Right Shortcuts 1.1.2. Desktop and Documents are in iCloud, Downloads isn't.

| Where you click | Folder that isn't synced | Desktop in iCloud |
|---|---|---|
| Right-click a file, a folder or the empty space | Works | Finder doesn't ask |
| Services ▸ Right Shortcuts… on a file or folder | Works, but you don't need it there | Works |
| Services on the empty space | Finder has no Services there | Finder has no Services there |
| Button in the Finder toolbar | Not tested | Not tested |
| New File in the menu bar icon | Works | Works |

Registering the extension for the whole disk, for the Desktop by itself, for both, or for the folder's address in iCloud Drive makes no difference: Finder never asks.

Not tested yet: a Finder window that shows a folder in iCloud Drive, macOS 14, 15 and 27, other cloud services, Services in the path bar, and Copy To or Move To with files that are only in the cloud.

## How to test it

You need a Mac with iCloud Drive and, for the Desktop rows, Desktop & Documents Folders switched on (System Settings ▸ Apple Account ▸ iCloud ▸ Drive). Use only files you made for the test.

1. Install Right Shortcuts and switch on its Finder extension. Log out and in again, because macOS builds the Services menu at login.
2. Note the version of macOS and whether Desktop and Documents are synced.
3. Make a folder with a text file in iCloud Drive, on the Desktop, and in Downloads to compare.
4. In each place, try every row of the table: on a file, on a folder and on the empty space.
5. If the Services entry is missing, look in System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services, and note whether you had to switch it on.
6. Through Services, try Copy Path, Copy Contents, Hide, Copy To and Move To, on a file that is on the Mac and on one that is only in the cloud (right-click ▸ Remove Download).
7. Add a table with your results to this page.
