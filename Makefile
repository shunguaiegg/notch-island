SHELL := /bin/bash
APP := dist/灵动岛.app

.PHONY: build run stop clean icon dmg

build:
	./build.sh

run: build
	open "$(APP)"

stop:
	-@osascript -e 'tell application "灵动岛" to quit' >/dev/null 2>&1 || true
	-@pkill -f '灵动岛.app/Contents/MacOS/DynamicIsland' >/dev/null 2>&1 || true

clean:
	rm -rf build dist

icon:
	python3 scripts/make_icon.py

dmg: build
	./scripts/make_dmg.sh
