SHELL := /bin/bash
ARM_APP := dist/灵动岛.app
INTEL_APP := dist/灵动岛-Intel.app

.PHONY: build run stop clean icon dmg dmg-arm64 dmg-intel

build:
	./build.sh

run: build
	open "$(ARM_APP)"

stop:
	-@pkill -f 'Contents/MacOS/DynamicIsland' >/dev/null 2>&1 || true

clean:
	rm -rf build dist

icon:
	python3 scripts/make_icon.py

# Apple Silicon (arm64) DMG + ZIP
dmg-arm64:
	ARCH=arm64 APP_NAME=灵动岛 ./build.sh
	APP_PATH="$(ARM_APP)" ARCH_LABEL=arm64 ARCH_DISPLAY="Apple Silicon" ./scripts/make_dmg.sh
	@VERSION=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(ARM_APP)/Contents/Info.plist"); \
	ditto -c -k --norsrc --keepParent "$(ARM_APP)" "dist/NotchIsland-$$VERSION-arm64.zip"; \
	echo "✓ ZIP (Apple Silicon): dist/NotchIsland-$$VERSION-arm64.zip"

# Intel (x86_64) DMG + ZIP, cross-compiled on Apple Silicon
dmg-intel:
	ARCH=x86_64 APP_NAME=灵动岛-Intel ./build.sh
	APP_PATH="$(INTEL_APP)" ARCH_LABEL=x86_64 ARCH_DISPLAY="Intel" ./scripts/make_dmg.sh
	@VERSION=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(INTEL_APP)/Contents/Info.plist"); \
	ditto -c -k --norsrc --keepParent "$(INTEL_APP)" "dist/NotchIsland-$$VERSION-x86_64.zip"; \
	echo "✓ ZIP (Intel): dist/NotchIsland-$$VERSION-x86_64.zip"

# Both architectures
dmg: dmg-arm64 dmg-intel
	@echo "✓ 双架构产物已生成："
	@ls -lh dist/NotchIsland-*.dmg dist/NotchIsland-*.zip
