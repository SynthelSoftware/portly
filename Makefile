VERSION := $(shell cat VERSION)
DMG := build/Portly-$(VERSION).dmg

.PHONY: build test app check dmg release install uninstall clean

build:
	swift build

test:
	swift test

app:
	scripts/build-app.sh

check:
	scripts/check-no-network.sh

dmg: app
	scripts/check-no-network.sh
	scripts/make-dmg.sh
	cd build && shasum -a 256 Portly-$(VERSION).dmg > Portly-$(VERSION).dmg.sha256
	cat $(DMG).sha256

release: export PORTLY_REQUIRE_NOTARIZATION = 1
release: app
	scripts/check-no-network.sh
	scripts/sign-notarize.sh build/Portly.app
	scripts/make-dmg.sh
	scripts/sign-notarize.sh $(DMG)
	cd build && shasum -a 256 Portly-$(VERSION).dmg > Portly-$(VERSION).dmg.sha256
	cat $(DMG).sha256

# Guarded with "is running" so the quit does not launch Portly when it is not already open.
install: app
	-osascript -e 'if application id "com.synthel.portly" is running then tell application id "com.synthel.portly" to quit'
	rm -rf /Applications/Portly.app
	ditto build/Portly.app /Applications/Portly.app

uninstall:
	rm -rf /Applications/Portly.app

clean:
	swift package clean
	rm -rf build
