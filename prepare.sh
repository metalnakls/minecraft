#!/bin/bash
set -euo pipefail
bin=$1
data=$2
support="$HOME/Library/Application Support"
java="$support/minecraft"
[[ -f "$data/resources/horizon-resources.json" ]] && exit 0
[[ ! -e "$data/resources" ]] || { echo 'Existing resources need review.' >&2; exit 1; }
stage=$(mktemp -d "$data/.prepare.XXXXXX")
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
ditto "$bin/../Resources/import" "$stage"
for version in '26.3' 'Fabric 26.3'; do
    jar="$java/versions/$version/$version.jar"
    [[ -f "$jar" ]] && break
done
[[ -f "$jar" ]] || { echo 'Install Minecraft Java 26.3 or provide prepared Horizon resources first.' >&2; exit 1; }
download() { curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 "$1" -o "$2"; }
sha=$(plutil -extract minecraft.manifest_sha1 raw "$stage/research-lock.json")
url="https://piston-meta.mojang.com/v1/packages/$sha/26.3.json"
download "$url" "$stage/version.json"
url=$(plutil -extract downloads.server.url raw "$stage/version.json")
[[ "$url" == https://piston-data.mojang.com/* ]]
download "$url" "$stage/server.jar"
jdk="$support/tsmc.minecraft/runtime/java-runtime-epsilon/jre.bundle/Contents/Home"
[[ ! -x "$jdk/bin/java" ]] || export JAVA_HOME="$jdk"
"$bin/horizon-prepare" --prepare --complete --root "$stage" --output "$stage/resources" --minecraft-dir "$java" --client-jar "$jar" --version-json "$stage/version.json" --server-jar "$stage/server.jar"
mv "$stage/resources" "$data/resources"
