APP := build/Zone.app
INSTALLED := /Applications/Zone.app
# "-" signs for this Mac only. Set it to a certificate name to sign with a developer identity.
SIGN ?= -

.PHONY: app run install test clean

app:
	swift build -c release --product Zone
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$(swift build -c release --show-bin-path)/Zone" $(APP)/Contents/MacOS/Zone
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/AppIcon.icns
	codesign --force --options runtime --sign "$(SIGN)" $(APP)

run: app
	-pkill -x Zone
	open $(APP)

install: app
	-pkill -x Zone
	rm -rf $(INSTALLED)
	cp -R $(APP) $(INSTALLED)
	open $(INSTALLED)

test:
	swift test

clean:
	rm -rf .build build
