# Common tasks. Everything here except dmg works with only the Xcode Command Line Tools installed.
# For the Mac App Store, archive RightShortcuts.xcodeproj in Xcode instead (see README).
.PHONY: build install run test icon archive-direct dmg uninstall clean

build:
	./scripts/build.sh

install: build
	./scripts/install.sh

run: install

test:
	./scripts/test.sh

# Redraws the app icon after editing scripts/generate-icon.swift.
icon:
	rm -rf build/AppIcon.iconset && mkdir -p build
	swift scripts/generate-icon.swift build/AppIcon.iconset > /dev/null
	iconutil -c icns build/AppIcon.iconset -o Resources/App/Bundle/AppIcon.icns

# An Xcode archive of the edition for GitHub, the one with custom commands (needs Xcode).
# The project builds the Mac App Store edition unless this compilation condition is set.
archive-direct:
	xcodebuild archive -project RightShortcuts.xcodeproj -scheme "Right Shortcuts" \
		-archivePath "build/Right Shortcuts Direct.xcarchive" -allowProvisioningUpdates \
		'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$$(inherited) DIRECT_DOWNLOAD'

# A notarized disk image for a GitHub release, from that archive (needs Xcode, see README):
#   make dmg ARCHIVE="build/Right Shortcuts Direct.xcarchive"
dmg:
	./scripts/make-dmg.sh "$(ARCHIVE)"

uninstall:
	./scripts/uninstall.sh

clean:
	rm -rf build .build
