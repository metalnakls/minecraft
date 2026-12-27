#!/bin/sh
# Also bundled for update checks. Never execute scripts returned by the feed.
set -eu
[ "$(uname -m)" = arm64 ] || { echo 'Apple silicon required.' >&2; exit 1; }
base=https://metalnakls.github.io/minecraft
fetch() { /usr/bin/curl --proto '=https' --proto-redir '=https' -fsSL "$@"; }
dir=/Applications
[ ! -d /Applications/Games ] || dir=/Applications/Games
target="$dir/Minecraft.app"
mode=${1:-install}
if [ "$mode" = update ]; then target=$2;fi
if [ "$mode" = local ]; then target=$2; manifest=$(cat "$3");else
    manifest=$(fetch --max-time 4 --max-filesize 256 "$base/rust.txt")
fi
echo "$manifest" | grep -Eq '^rust-[0-9]+([.][0-9]+)+ [a-f0-9]{64}$'
[ "$(printf '%s\n' "$manifest"|wc -l |tr -d ' ')" = 1 ]
tag=${manifest%% *}
sha=${manifest#* }
if [ -f "$target/Contents/Resources/tag" ];then
    old=$(cat "$target/Contents/Resources/tag")
    if [ "$mode" != local ] && [ "$(printf '%s\n%s\n' "$tag" "$old" | sort -V | tail -1)" = "$old" ];then
        [ "$mode" = update ] || open "$target"
        exit 0
    fi
fi
stage=$(mktemp -d "$(dirname "$target")/.mcr.XXXXXX")
trap 'rm -rf "$stage"' EXIT
# Set only this directory's Foundation backup attribute. No volume scan.
osascript -l JavaScript - "$stage" <<'JS'
ObjC.import("Foundation")
function run(args) {
  const url = $.NSURL.fileURLWithPath(args[0])
  if (!url.setResourceValueForKeyError($.NSNumber.numberWithBool(true), $.NSURLIsExcludedFromBackupKey, null))
    throw Error("Could not exclude staging from backups")
}
JS
xattr -p com.apple.metadata:com_apple_backup_excludeItem "$stage" >/dev/null
if [ "$mode" = local ];then archive=$4;else
    archive="$stage/app.zip"
    fetch --max-time 300 --retry 1 "https://github.com/metalnakls/minecraft/releases/download/$tag/Minecraft-arm64.zip" -o "$archive"
fi
[ "$(shasum -a 256 "$archive"|cut -d' ' -f1)" = "$sha" ] || { echo 'Package checksum mismatch.' >&2; exit 1; }
ditto -x -k "$archive" "$stage"
app="$stage/Minecraft.app"
codesign --verify --deep --strict "$app"
[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = tsmc.mcr ]
[ "$(cat "$app/Contents/Resources/tag")" = "$tag" ]
# A cache may be cleared while an update waits for a clean game exit.
if [ "$mode" = local ] || [ "$mode" = update ]; then
    "$app/Contents/MacOS/Minecraft" --prepare-assets
fi
"$app/Contents/MacOS/Minecraft" --install-at "$target"
if [ "$mode" = install ];then open "$target";fi
