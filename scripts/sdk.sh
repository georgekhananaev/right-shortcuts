# For the scripts that call `swift build`: source this file, then pass "${SDK_FLAGS[@]}" to the build.

# The Command Line Tools' newest SDK needs SwiftUI macro plugins that only ship with Xcode,
# so without Xcode we build against the macOS 26 SDK.
if [[ -z "${SDKROOT:-}" && "$(xcode-select -p)" == *CommandLineTools* ]]; then
    for candidate in /Library/Developer/CommandLineTools/SDKs/MacOSX26*.sdk(N); do
        export SDKROOT="$candidate"
    done
fi

# macOS chooses the look of windows and controls by the SDK version written into a program. Xcode
# writes the SDK it used, `swift build` the oldest macOS we support, which gives the older look.
SDK_VERSION="$(xcrun --show-sdk-version)"
MINIMUM_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "${${(%):-%x}:A:h:h}/Resources/App/Info.plist")"
SDK_FLAGS=(-Xlinker -platform_version -Xlinker macos -Xlinker "$MINIMUM_MACOS" -Xlinker "$SDK_VERSION")

# Warns when a program doesn't carry the SDK version, so nobody judges the look by a wrong copy.
check_sdk() {
    local program written
    for program in "$@"; do
        for written in $(xcrun vtool -show-build "$program" | awk '$1 == "sdk" { print $2 }'); do
            [[ "$written" == "$SDK_VERSION" ]] || \
                print -P "%F{yellow}warning:%f ${program:t} says SDK $written, not $SDK_VERSION, so macOS may show it in an older look."
        done
    done
}
