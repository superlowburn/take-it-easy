APP = .build/Easy.app
BIN = $(APP)/Contents/MacOS/Easy
RES = $(APP)/Contents/Resources
ICON = assets/AppIcon.icns
INSTALL_APP = /Applications/Take It Easy.app

CORE_SOURCES = \
	Sources/Models/EnvironmentModels.swift \
	Sources/System/HardwareEngine.swift \
	Sources/System/ColorGradeEngine.swift \
	Sources/System/OverlayEngine.swift \
	Sources/System/TypographyEngine.swift \
	Sources/System/SessionEngine.swift \
	Sources/System/AutomationEngine.swift \
	Sources/System/UpdateEngine.swift \
	Sources/Core/AppController.swift \
	Sources/UI/DesignSystem.swift \
	Sources/UI/MenuBarPopover.swift \
	Sources/UI/QuickSwitcherHUD.swift \
	Sources/UI/StudioWindow.swift

APP_SOURCES = $(CORE_SOURCES) Sources/App/TakeItEasyApp.swift

TARGET = arm64-apple-macosx15.0

$(ICON): Scripts/generate_icon.swift
	mkdir -p assets .build
	swift Scripts/generate_icon.swift .build/AppIcon.iconset
	iconutil -c icns .build/AppIcon.iconset -o $(ICON)

$(BIN): $(APP_SOURCES) $(ICON) Info.plist Makefile
	mkdir -p $(dir $@) $(RES)/Wallpapers
	cp Info.plist $(APP)/Contents/
	/usr/libexec/PlistBuddy -c "Add :EasySourceDirectory string $(CURDIR)" $(APP)/Contents/Info.plist 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :EasySourceDirectory $(CURDIR)" $(APP)/Contents/Info.plist
	cp $(ICON) $(RES)/AppIcon.icns
	cp assets/Wallpapers/*.jpg $(RES)/Wallpapers/
	xcrun swiftc -target $(TARGET) -parse-as-library -O $(APP_SOURCES) -o $@
	codesign --force --sign - $(APP)

.PHONY: build install test clean run
build: $(BIN)

install: $(BIN)
	rm -rf "$(INSTALL_APP)"
	cp -R "$(APP)" "$(INSTALL_APP)"
	codesign --force --sign - "$(INSTALL_APP)"

test: $(CORE_SOURCES) Tests/HeadlessSuite.swift
	mkdir -p .build
	xcrun swiftc -target $(TARGET) -parse-as-library -warnings-as-errors $(CORE_SOURCES) Tests/HeadlessSuite.swift -o .build/HeadlessSuite
	.build/HeadlessSuite

clean:
	rm -rf .build

run: install
	open "$(INSTALL_APP)"
