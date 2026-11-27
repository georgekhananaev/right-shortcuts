#!/bin/zsh
# Installs the built app into /Applications, registers and enables the Finder extension, and launches it.
set -euo pipefail

ROOT="${0:A:h:h}"
SOURCE="$ROOT/build/Right Shortcuts.app"
DEST="/Applications/Right Shortcuts.app"
EXT_ID="com.georgekhananaev.RightShortcuts.FinderExtension"
EXT_PATH="Contents/PlugIns/RightShortcutsFinderExtension.appex"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

step() { print -P "%F{magenta}==>%f %B$1%b" }

[[ -d "$SOURCE" ]] || "$ROOT/scripts/build.sh"

step "Stopping the running copy"
pkill -x RightShortcuts 2>/dev/null || true
pkill -x RightShortcutsFinderExtension 2>/dev/null || true

step "Copying to /Applications"
rm -rf "$DEST"
ditto "$SOURCE" "$DEST"

step "Registering the Finder extension"
# Forget the copy in build/ so Finder and LaunchServices only ever use the installed app.
pluginkit -r "$SOURCE/$EXT_PATH" 2>/dev/null || true
"$LSREGISTER" -u "$SOURCE" 2>/dev/null || true
"$LSREGISTER" -f -R -trusted "$DEST"
pluginkit -a "$DEST/$EXT_PATH"

# Finder often keeps an old copy of the extension running next to the new one, and every copy
# adds the menu, so it shows two, three or four times. Switching the extension off and on makes
# Finder start the new build afresh. Right after that a few copies can start at once; wait for
# them to settle to one, and switch it off and on once more if they don't.
extension_copies() { pgrep -x RightShortcutsFinderExtension | wc -l | tr -d ' ' }
restart_extension() {
    pkill -x RightShortcutsFinderExtension 2>/dev/null || true
    pluginkit -e ignore -i "$EXT_ID"
    sleep 2
    pluginkit -e use -i "$EXT_ID"
    for _ in {1..12}; do
        sleep 1
        (( $(extension_copies) <= 1 )) && return 0
    done
    return 1
}
# Launching the app makes Finder start a copy too, so restart the extension after it.
step "Launching"
open "$DEST"

step "Restarting the Finder extension"
restart_extension || restart_extension || \
    print -P "%F{yellow}warning:%f $(extension_copies) copies of the Finder extension are running, so the menu may show more than once. Run make install again."
pluginkit -m -i "$EXT_ID"
