#!/bin/zsh
# Takes the pictures of the settings window that the Mac App Store page shows, in any language.
#
#   scripts/store-screenshots/capture.sh <output folder> <language> [<language> ...]
#   e.g. scripts/store-screenshots/capture.sh build/store-screenshots/captures en de ja
#
# It builds a debug copy of the app under another name, so the installed app and its settings are
# never touched, opens it at each screen with a fresh default menu (see ScreenshotArguments.swift)
# and saves <language>/menu-light.png, menu-dark.png, folders-light.png and folders-dark.png. The
# windows come to the front while it runs. compose.swift then turns the pictures into the store's screenshots.
#
# The store needs pictures at double resolution. On a Mac with a standard-resolution display,
# sharp-display.m adds a temporary high-resolution display for as long as this script runs.
set -euo pipefail

ROOT="${0:A:h:h:h}"
OUT="${1:?usage: capture.sh <output folder> <language> [<language> ...]}"
shift
(( $# > 0 )) || { print "usage: capture.sh <output folder> <language> [<language> ...]"; exit 1 }
mkdir -p "$OUT"
OUT="${OUT:A}"
WORK="$ROOT/build/store-screenshots/work"
APP="$WORK/Right Shortcuts Pictures.app"
# Without an App Group the app keeps its settings here. Refuse to run over somebody's real ones.
SETTINGS="$HOME/Library/Application Support/Right Shortcuts"
BUNDLE_ID="com.georgekhananaev.RightShortcuts.pictures"

step() { print -P "%F{magenta}==>%f %B$1%b" }

cd "$ROOT"
source scripts/sdk.sh
[[ ! -e "$SETTINGS" ]] || { print "\"$SETTINGS\" exists. Move it away first; this script would replace it."; exit 1 }

step "Building the app for pictures"
swift build "${SDK_FLAGS[@]}"
BIN="$(swift build "${SDK_FLAGS[@]}" --show-bin-path)"
check_sdk "$BIN/RightShortcuts"
rm -rf "$WORK"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/RightShortcuts" "$APP/Contents/MacOS/RightShortcuts"
sed -e 's/$(MARKETING_VERSION)/1.0/' -e 's/$(CURRENT_PROJECT_VERSION)/1/' Resources/App/Info.plist > "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" -c "Delete :CFBundleURLTypes" "$APP/Contents/Info.plist"
cp -R Resources/App/Bundle/. Resources/Localizations/. "$APP/Contents/Resources/"
scripts/pack-templates.sh "$APP/Contents/Resources/Templates"
codesign --force --sign - "$APP" 2> /dev/null
swiftc -O "$ROOT/scripts/store-screenshots/front-window.swift" -o "$WORK/front-window" 2> /dev/null
clang -fobjc-arc -framework Cocoa -framework CoreGraphics "$ROOT/scripts/store-screenshots/sharp-display.m" \
    -o "$WORK/sharp-display"

# Runs until its input closes, which happens when this script ends, however it ends.
coproc "$WORK/sharp-display"
read -p ready || { print "Pictures can't be taken at double resolution on this Mac."; exit 1 }

# Opens the app at one screen, saves a picture of its window and quits it again.
# shoot <language> <pane> <light|dark> <file>
shoot() {
    local style=(-AppleInterfaceStyle Dark)
    [[ "$3" == light ]] && style=(-NSRequiresAquaSystemAppearance YES)
    # A language given on the command line doesn't turn the layout around by itself.
    [[ "$1" == (ar|he|ur)* ]] && style+=(-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES)
    # No scroll bars, whatever mouse this Mac has.
    # Opened the way a person opens an app, so it comes to the front and its controls show as active.
    open -n -a "$APP" --args -AppleLanguages "($1)" -ScreenshotPane "$2" "${style[@]}" \
        -AppleShowScrollBars WhenScrolling \
        -showMenuBarIcon NO -"NSWindow Frame RightShortcutsSettings" "300 160 1020 738 0 0 1920 1080"
    local pid="" window=""
    for attempt in {1..40}; do
        sleep 0.25
        pid="$(pgrep -n -f "$APP/Contents/MacOS/RightShortcuts" || true)"
        [[ -n "$pid" ]] && window="$("$WORK/front-window" $pid)" && break
    done
    if [[ -z "$window" ]]; then
        [[ -n "$pid" ]] && kill $pid
        print "No window for $1 $2"
        return 1
    fi
    # The app has to finish starting before it can be brought forward for good, and then its
    # lists and icons need a moment to settle.
    sleep 1.2
    "$WORK/front-window" $pid > /dev/null
    sleep 1.4
    screencapture -x -o -l "$window" "$4"
    kill $pid
    while kill -0 $pid 2> /dev/null; do sleep 0.1; done
}

for language in "$@"; do
    step "Taking pictures in $language"
    mkdir -p "$OUT/$language"
    # The default menu is made at the first start and names apps in the language of that moment.
    rm -rf "$SETTINGS"
    shoot "$language" menu light "$OUT/$language/menu-light.png"
    shoot "$language" menu dark "$OUT/$language/menu-dark.png"
    shoot "$language" locations light "$OUT/$language/folders-light.png"
    shoot "$language" locations dark "$OUT/$language/folders-dark.png"
done

rm -rf "$SETTINGS"
defaults delete "$BUNDLE_ID" 2> /dev/null || true
step "Saved to $OUT"
