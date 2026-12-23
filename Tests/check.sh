#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/dist/Dead Rising Recompiled.app"
GAME="$APP/Contents/Resources/Game.app"
codesign --verify --deep --strict "$APP"
test "$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")" = local.deadrising.launcher
test "$(plutil -extract CFBundleIdentifier raw "$GAME/Contents/Info.plist")" = local.deadrising.game
cmp "$APP/Contents/Resources/DeadRising.icns" "$GAME/Contents/Resources/DeadRising.icns"
test -z "$(find "$APP" -name default.xex -o -type l)"
PLAN="$("$APP/Contents/MacOS/Launcher" --print-launch-plan)"
for argument in --ui.window_width=1920 --ui.video_mode_width=1280 --ui.fullscreen=true --gpu.resolution_scale_x=2 --gpu.xenos.swap_post_effect=fxaa --title.game_writable=false; do
    printf '%s\n' "$PLAN" | grep -Fx -- "$argument"
done
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun swiftc -module-cache-path "$PWD/dist/.swift-module-cache" Sources/ISO.swift Sources/Updater.swift \
    Tests/UpdateVerification.swift -o "$WORK/VerifyUpdate"
"$WORK/VerifyUpdate"
mkdir -p "$WORK/New.app" "$WORK/Installed.app" "$WORK/UserData"
printf 'new' > "$WORK/New.app/version"
printf 'previous' > "$WORK/Installed.app/version"
printf 'save' > "$WORK/UserData/slot"
"$APP/Contents/Resources/ApplyUpdate" "$WORK/New.app" "$WORK/Installed.app" 2147483647 "$WORK/Backups" --test-no-reopen
test "$(cat "$WORK/Installed.app/version")" = new
test "$(cat "$WORK/Backups/Previous.app.backup/version")" = previous
test "$(cat "$WORK/UserData/slot")" = save
unzip -tq dist/Dead-Rising-Recompiled-macOS-arm64.zip
