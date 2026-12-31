#!/bin/sh
# Runs every test: sh tests/all.sh   (from the project folder)
failed=0
run() { echo "== $*"; out=$("$@" 2>&1) || failed=1; echo "$out" | tail -n 1; }
run lua5.1 tests/run.lua
run lua5.1 tests/tabs.lua
run lua5.1 tests/themes.lua
run lua5.1 tests/themes.lua nobronze
run lua5.1 tests/bulkbuy.lua
run lua5.1 tests/profiteer.lua
run lua5.1 tests/favorites.lua
run lua5.1 tests/dressing.lua
run lua5.1 tests/extras.lua
run lua5.1 tests/profiles.lua
run lua5.1 tests/simple.lua
run lua5.1 tests/sets.lua
run lua5.1 tests/shops.lua
run lua5.1 tests/stick.lua
for screen in "2867 1200" "1600 900" "1365 768"; do
	set -- $screen
	SCREEN_W=$1 SCREEN_H=$2 run lua5.1 tests/beside.lua
	SCREEN_W=$1 SCREEN_H=$2 run lua5.1 tests/beside.lua mirror
	SCREEN_W=$1 SCREEN_H=$2 run lua5.1 tests/beside.lua simple
done
run python3 tests/tooltip.py
[ $failed = 0 ] && echo "All tests passed." || echo "Something failed."
exit $failed
