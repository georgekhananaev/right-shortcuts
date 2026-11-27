#!/bin/zsh
# Adds what only the edition downloaded from GitHub has: the helper script for custom commands,
# the texts about them, and the reasons macOS shows when a command reaches for a protected folder.
# The Mac App Store edition is built without any of it.
# Usage: add-direct-extras.sh <the app's Resources folder> <the app's Info.plist>
set -euo pipefail

ROOT="${0:A:h:h}"
RESOURCES="${1:?usage: add-direct-extras.sh <Resources folder> <Info.plist>}"
PLIST="${2:?usage: add-direct-extras.sh <Resources folder> <Info.plist>}"
SOURCE="$ROOT/Resources/App/Direct"

cp "$SOURCE/CommandHelper.txt" "$RESOURCES/"
for folder in "$SOURCE"/Localizations/*.lproj(N); do
    mkdir -p "$RESOURCES/${folder:t}"
    cp "$folder"/*.strings "$RESOURCES/${folder:t}/"
done
# Entries that are already there, after an incremental build, are left as they are.
/usr/libexec/PlistBuddy -c "Merge $SOURCE/Info-additions.plist" "$PLIST" > /dev/null
plutil -lint -s "$PLIST"
