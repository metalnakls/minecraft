"""Stage a local MCR app or export signed release files from verified mod products."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tomllib

import dev
from dev import clone, read, require, sha

HERE = Path(__file__).resolve().parent
# Require an explicit release decision when the workspace gains a mod.
RELEASE_MODS = frozenset("""
    show_my_world dhmaps diorama spatial_gui living_horizon distant_horizons mcui
    appleskin_hzn chat_heads continuity dynamiccrosshair footstep_layers orthocamera
    shulkerboxtooltip_sparticle skins_3d not_enough_animations mousetweaks
    ambientsounds sound_physics_remastered roadweaver ipn
    unbound_third_person country_roads veinminer viper_tree_feller elytra_slot
    free_name_tags strong_leads pet_respawn
""".split())


if dev.METAL_PROVIDER:
    RELEASE_MODS = RELEASE_MODS | {"metal_shaders"}


def check_release_mods(ids):
    selected = set(ids) | set(dev.WASM)
    require(selected == RELEASE_MODS and selected == set(dev.PROJECTS),
            f"Release mod mismatch: missing {sorted(RELEASE_MODS - selected)}, "
            f"unreviewed {sorted((selected | set(dev.PROJECTS)) - RELEASE_MODS)}")



ADAPTIVE = {"key_key.togglePerspective":"key.keyboard.backslash",
            "batteryMode":"auto", "overlay":"off", "guiScale":"0", "debugGuiScale":"0",
            "overrideHeight":"0", "overrideWidth":"0", "autoMaxFps":"true", "targetFps":"0",
            "dynamicResolution":"false", "upscaling":"native", "resolutionScale":"50", "hdr":"auto"}
PRIVATE = {"fullscreen", "exclusiveFullscreen", "spatialGui", "lastServer", "soundDevice",
           "fullscreenResolution", "maxFps", "joinedFirstServer", "tutorialStep",
           "skipMultiplayerWarning", "onboardAccessibility"}


def run(*args, **kwargs):
    return subprocess.run(args, check=True, cwd=HERE, **kwargs)


def files(source, dest):
    require(source.is_dir() and not source.is_symlink(), f"Unsafe package root {source}")
    for f in sorted(source.rglob("*")):
        require(not f.is_symlink(), f"Linked package member {f}")
        rel = f.relative_to(source)
        if f.is_file() and not any(part.startswith(".") for part in rel.parts):
            clone(f, dest / rel)


def verified_products(record, pin, local):
    products = read(record)
    kit = dev.cached_sdk(pin)
    require((products["horizon"], products["rust"], products["profile"], dev.receipt_path(products["sdk"])) ==
            (pin, dev.RUST, "optimized", kit), "Product and engine identities differ")
    require(not dev.git(dev.ENGINE, "status", "--porcelain"), "Uncommitted engine edits")
    dev.sdk_identity(kit, pin, deep=True)
    ids = [m["id"] for m in products["mods"]]
    require(len(set(ids)) == len(ids) and set(ids) <= set(dev.NATIVE), "Invalid native mod set")
    require(record.resolve() == (dev.product_folder(pin, "optimized", ids) / "products.json").resolve(),
            "Use the workspace product receipt for the selected native set")
    require("mcui" in ids and "spatial_gui" in ids, "MCUI and Spatial GUI are required in this app")
    if not local:
        check_release_mods(ids)
    require(products["mods"] == [dev.snapshot(m, pin, allow_dirty=False) for m in ids],
            "Mod sources changed since compilation")
    compiled = dev.receipt_path(products["compiled"])
    require(compiled.parent == dev.LAUNCH / "versions" and not compiled.is_symlink(), "Unknown launcher products")
    data = read(compiled / "native-mods.json")
    _, checked = dev.native_product(data["base"], pin, [m for m in ids if m not in dev.CUSTOM_ENTRY],
                                    "optimized", compiled.name)
    libraries = products["libraries"]
    def launcher_rows(rows):
        return [row for row in rows if row["mod"] not in dev.CUSTOM_ENTRY and row["mod"] != "horizon_patch"]
    hooks = [r for r in libraries if r["mod"] == "horizon_patch"]
    require(len(hooks) == 1 and read(record.parent / "hook-input.json")[1] == hooks[0]["sha256"],
            "Missing or stale hook library")
    require(launcher_rows(libraries) == launcher_rows(checked["libraries"]),
            "Launcher libraries changed since compilation")
    require(sorted(row["mod"] for row in libraries if row["kind"] == "mod") == sorted(ids),
            "Missing or duplicate native mod")
    require(len({row["file"] for row in libraries}) == len(libraries), "Duplicate library names")
    versions = {entry["id"]: entry["version"] for entry in products["mods"]}
    for row in libraries:
        mod = row["mod"]
        require(row["kind"] == "mod" or (row["kind"] == "patch" and mod in {"horizon_patch", "horizon_registry_deps"}),
                "Invalid native library role")
        require(Path(row["file"]).name == row["file"] and row["file"].endswith(".dylib"),
                "Invalid native library path")
        require(row["identity"] == f"{pin} {mod} {versions.get(mod,'0')} {dev.RUST}",
                f"Invalid native identity for {mod}")
        source = record.parent if mod in dev.CUSTOM_ENTRY or mod == "horizon_patch" else compiled
        lib = source / row["file"]
        require(not lib.is_symlink() and sha(lib) == row["sha256"], f"Changed library {lib}")
    return kit, compiled, ids, libraries


def sign(path):
    run("codesign", "--force", "--sign", "-", path)


def runpaths(path):
    lines = subprocess.check_output(["otool", "-l", path], text=True).splitlines()
    return [lines[i + 2].strip().split(" (offset")[0].removeprefix("path ")
            for i, line in enumerate(lines) if line.strip() == "cmd LC_RPATH"]


def sign_runtime(path, public):
    if public:
        # Rust panic locations and crate metadata carry build directories.
        # Only rewrite those prefixes on the staged copy. Keep all offsets,
        # string lengths and source filenames intact before signing.
        original = data = path.read_bytes()
        for root in (dev.ROOT, Path.home() / ".cargo"):
            prefix = os.fsencode(root) + b"/"
            require(len(prefix) >= 7, "Unexpected build prefix")
            data = data.replace(prefix, b"/build/".ljust(len(prefix), b"/"))
        for root in (Path.home(), dev.ROOT):
            require(os.fsencode(root) + b"/" not in data, f"Local build path in {path.name}")
        if data != original:
            path.write_bytes(data)
    sign(path)


def bind(path, native_names, runtime_names, public):
    # The profile libraries move independently of the app and the SDK checkout.
    edits = []
    for directory in set(runpaths(path)):
        if directory.rstrip("/") not in {"@loader_path", "@executable_path"}:
            edits += ["-delete_rpath", directory]
    targets = subprocess.check_output(["otool", "-L", path], text=True).splitlines()[1:]
    for line in targets:
        target = line.strip().split(" (compatibility")[0]
        if target.startswith(("/System/Library/", "/usr/lib/")):
            continue
        name = Path(target).name
        if name == path.name:
            if public and target.startswith("/"):
                edits += ["-id", "@rpath/" + name]
            continue
        require(name in native_names or name in runtime_names, f"Missing dependency {target} for {path}")
        if name in runtime_names and target == "@rpath/" + name:
            # The fixed client already has @executable_path in LC_RPATH.
            continue
        relative = ("@loader_path/" if name in native_names else "@executable_path/") + name
        if target != relative:
            edits += ["-change", target, relative]
    if edits:
        run("install_name_tool", *edits, path)
    sign_runtime(path, public)


def runtime(kit, bin_dir, resources, public):
    # The SDK supplies the immutable application entry and host. Build no game here.
    clone(kit / "bin/horizon-client", bin_dir / "horizon-client")
    shared = list((kit / "deps").glob("*.dylib"))
    std, = (dev.TOOLCHAIN.parent / "lib/rustlib" / dev.HOST / "lib").glob("libstd-*.dylib")
    runtime_names = {file.name for file in [*shared, std]}
    for file in [*shared, std]:
        clone(file, bin_dir / file.name)
    for name in sorted(runtime_names | {"horizon-client"}):
        bind(bin_dir / name, set(), runtime_names, public)
    for name in ("horizon-ctl", "horizon-prepare"):
        clone(dev.FAST / name, bin_dir / name)
        sign_runtime(bin_dir / name, public)
    clone(dev.FAST / "horizon-wasm-std.wasm", resources / "horizon-wasm-std.wasm")
    for name in ("native-mods.json", "horizon-wasm-std.wasm"):
        (bin_dir / name).symlink_to("../Resources/" + name)
    return runtime_names


def native_packages(record, compiled, ids, libraries, runtime_names, resources, pin, public):
    native = resources / "defaults/native"
    packages = native / "horizon-native-mods"
    for mod in ids:
        destination = packages / mod
        source, _ = dev.project(mod)
        for f in dev.sources(source):
            clone(f, destination / f.relative_to(source))
        manifest = tomllib.loads((destination / "horizon-mod.toml").read_text())
        require(manifest["id"] == mod and manifest["native"]["horizon"] == pin,
                f"{mod} packaged for the wrong SDK")
    names = {row["file"] for row in libraries}
    installed = []
    for row in libraries:
        mod = row["mod"]
        if row["kind"] == "patch":
            affected = [m for m in ids if any(dev.project(m)[1]["native"].get(k) for k in ("module","mixin"))]
            dev.put(packages / mod / ".managed", "".join(m + "\n" for m in sorted(affected)))
        source = record.parent if mod in dev.CUSTOM_ENTRY or mod == "horizon_patch" else compiled
        dest = native / row["file"]
        clone(source / row["file"], dest)
        require(sha(dest) == row["sha256"], f"Unexpected bytes for {mod}")
        bind(dest, names, runtime_names, public)
        installed.append(dict(row, sha256=sha(dest)))
    receipt = {"mods": sorted(ids), "libraries": installed, "upstream": pin}
    dev.put(resources / "native-mods.json", json.dumps(receipt, indent=2) + "\n")


def wasm_packages(pin, defaults, local):
    selected = list(dev.WASM)
    for name in selected:
        dev.snapshot(name, pin, allow_dirty=False)
        artifact = dev.wasm_artifact(name,pin)
        require(artifact is not None, f"Stale WebAssembly package {name}")
        clone(artifact, defaults / "horizon-mods" / artifact.name)
    return selected


def notices(resources, selected):
    # Native package readers omit some licence filenames. Keep them beside
    # the app's own notices, including notices at the parent project root.
    for mod in sorted(selected):
        source = dev.project(mod)[0].resolve()
        root = (dev.REPOS / dev.PROJECTS[mod].split("/")[0]).resolve()
        if mod == "metal_shaders":
            for name in ("upstream/LICENSE", "upstream/NOTICE", "upstream/LICENSES/MIT-Photon.txt", "upstream/LICENSES/MIT-CORTAO.txt"):
                clone(root / name, resources / "notices" / mod / name)
        for folder in dict.fromkeys([root, source]):
            for item in folder.iterdir():
                if item.is_file() and item.name.upper().startswith(("LICENSE","LICENCE","NOTICE","COPYING")):
                    destination = resources / "notices" / mod / item.relative_to(root)
                    clone(item, destination)


def settings(profile, defaults, selected, *, local=True):
    for key in ["options.txt", "horizon-graphics.txt", "horizon-mods.txt", "horizon-extras.txt"]:
        rows = {}
        file = profile / key
        require(not file.is_symlink(), f"Linked defaults source: {key}")
        for line in file.read_text().splitlines():
            field, sep, value = line.partition(":")
            if not sep or field in PRIVATE:
                continue
            require("/Users/" not in value, f"Local path in {key}")
            if field.startswith("mod.") and field[4:] not in selected | {"flesh_to_leather", "mod_menu"}:
                continue
            if not local and field in {"resourcePacks", "incompatibleResourcePacks"}:
                value = json.dumps([pack for pack in json.loads(value)
                                    if pack == "vanilla" or pack.startswith("file/FreshAnimations_")],
                                   separators=(",", ":"))
            rows[field] = ADAPTIVE.get(field, value)
        if key == "horizon-mods.txt":
            for mod in sorted(selected):
                rows.setdefault("mod." + mod, "true")
        dev.put(defaults / key, "".join(f"{k}:{v}\n" for k, v in rows.items()))
    for rel in ["shaderpacks/.horizon-options/metal_scene.txt", "config/mcopt.properties",
                "config/orthocamera.json", "config/shulkerboxtooltip.json5"]:
        if (profile / rel).is_file():
            clone(profile / rel, defaults / rel)
    original = profile / "horizon-mods/flesh_to_leather-1.0.0.hmod"
    if original.is_file():
        require(sha(original) == "2caac39306a051b53ae489137fa2a3a204fc8f156860fcbc4568275392a7e5c6",
                "Local flesh_to_leather differs from the managed package")
        clone(original, defaults / "horizon-mods" / original.name)
    if not local:
        return
    for pack in (profile / "resourcepacks").iterdir():
        if pack.name.startswith((".", "FreshAnimations_")) or pack.name == "Painted Pixels v6":
            continue
        dest = defaults / "resourcepacks" / pack.name
        if pack.is_dir():
            files(pack, dest)
        else:
            clone(pack, dest)


def launchers(bin_dir, cache, public):
    env = dict(os.environ, CLANG_MODULE_CACHE_PATH=str(cache), SWIFT_MODULECACHE_PATH=str(cache),
               TMPDIR=str(cache))
    products = dev.generated(dev.DEV / "package/tools")
    sdk = dev.output("xcrun","--sdk","macosx","--show-sdk-build-version",cwd=HERE)
    for name, command, sources in [
        ("Minecraft", ["swiftc","-O","-target","arm64-apple-macos12.0"], ["Profile.swift","Updates.swift","Resources.swift","main.swift"]),
        ("game-launch", [str(dev.TOOLCHAIN / "rustc"),"-O","--edition=2024"], ["bootstrap.rs"]),
    ]:
        product, stamp = products / name, products / (name + ".json")
        key = {"flags":command, "source":{file:sha(HERE / file) for file in sources},
               "compiler":dev.output(command[0], "--version", cwd=HERE, env=env),
               "sdk":sdk}
        if not (product.is_file() and stamp.is_file() and read(stamp)==dict(key,sha256=sha(product))):
            run(*command, *sources, "-o", product, env=env)
            sign(product)
            dev.put(stamp,json.dumps(dict(key,sha256=sha(product))))
        clone(product, bin_dir / name)
        if public and name == "game-launch":
            sign_runtime(bin_dir / name, True)


def icon(contents, icons, tag):
    source = HERE / "grass.icon"
    try:
        run("xcrun", "actool", "--compile", icons, "--platform", "macosx", "--minimum-deployment-target", "26.0",
            "--app-icon", source.stem, "--output-partial-info-plist", icons / "partial.plist",
            "--enable-icon-stack-fallback-generation=disabled", source, stdout=subprocess.PIPE)
    finally:
        # actool can emit an extra fallback even with the flag above.
        (icons / (source.stem + ".icns")).unlink(missing_ok=True)
    clone(icons / "Assets.car", contents / "Resources/Assets.car")
    info = plistlib.loads((HERE / "Info.plist").read_bytes())
    name = plistlib.loads((icons / "partial.plist").read_bytes())["CFBundleIconName"]
    require(name == source.stem and "CFBundleIconFile" not in info, "Unexpected app icon")
    info.update(CFBundleVersion=tag[5:], CFBundleShortVersionString=tag[5:], CFBundleIconName=name)
    dev.put(contents / "Info.plist", plistlib.dumps(info))


def bundle_resources(resources, tag):
    src = dev.ENGINE
    clone(src / "research-lock.json", resources / "import/research-lock.json")
    clone(dev.resource_path() / "horizon-prepare.json", resources / "import/horizon-prepare.json")
    # Only the classified computed tables travel with the app. Each player
    # downloads the pinned client and its assets directly from Mojang.
    run(dev.FAST / "horizon-prepare", "pack-facts",
        "--resources", dev.resource_path(),
        "--out", resources / "import/facts.zip")
    for name in ("docs/install.sh","LICENSE","THIRD_PARTY_NOTICES.md","profile-legacy.json"):
        clone(HERE / name, resources / Path(name).name)
    dev.put(resources / "tag", tag)


def profile_revision(resources, pin):
    # Defaults-only releases must advance the profile even if the game is unchanged.
    digest = hashlib.sha256(pin.encode())
    for path in [resources / "native-mods.json", resources / "profile-legacy.json",
                 resources / "import/research-lock.json", resources / "import/horizon-prepare.json",
                 *sorted((resources / "defaults").rglob("*"))]:
        if path.is_file():
            digest.update(str(path.relative_to(resources)).encode() + b"\0" + bytes.fromhex(sha(path)))
    return digest.hexdigest()


def stage(tag, record, profile, local):
    pin = dev.revision()
    kit, compiled, ids, libraries = verified_products(record, pin, local)
    scratch = dev.generated(dev.DEV / "package")
    cache = dev.generated(dev.DEV / "updater-tests")
    icons = dev.generated(scratch / "icons")
    scratch = dev.generated(scratch / "stage")
    app = scratch / "Minecraft.app"
    contents, resources = app / "Contents", app / "Contents/Resources"
    bin_dir = contents / "MacOS"
    if app.exists():
        require(not app.is_symlink() and (scratch / ".staged").is_file() and
                (scratch / ".staged").read_text() == app.name, "Unowned application in staging")
        shutil.rmtree(app)
    dev.put(scratch / ".staged", app.name)
    bin_dir.mkdir(parents=True)
    resources.mkdir()
    defaults = resources / "defaults"
    bundle_resources(resources, tag)
    runtime_names = runtime(kit, bin_dir, resources, public=not local)
    native_packages(record, compiled, ids, libraries, runtime_names, resources, pin, public=not local)
    wasm = wasm_packages(pin, defaults, local)
    selected = set(ids) | set(wasm)
    notices(resources, selected)
    if not local:
        for entry in ("THIRD_PARTY_NOTICES.md", "LICENSES/GPL-3.0.txt", "LICENSES/MIT.txt"):
            clone(dev.ENGINE / entry, resources / "notices/horizon" / entry)
    settings(profile, defaults, selected, local=local)
    if not local:
        # Keep exact checkout revisions without recording local paths or remotes.
        mods = read(record)["mods"] + [dev.snapshot(m, pin, allow_dirty=False) for m in wasm]
        dev.put(resources / "mod-revisions.json", json.dumps(mods, indent=2) + "\n")
    dev.put(resources / "profile-revision", profile_revision(resources, pin))
    launchers(bin_dir, cache, public=not local)
    icon(contents, icons, tag)
    require(not list(app.rglob("*.icns")), "Unexpected legacy icon")
    require(dev.revision() == pin, "Engine changed during packaging")
    sign(app)
    run("codesign", "--verify", "--deep", "--strict", app)
    run(bin_dir / "Minecraft", "--verify-payload",
        env=dict(os.environ, MCR_DATA_DIR=str(profile), MCR_OFFLINE="1"))
    print(f"{app}: {len(ids)} native mods plus {len(wasm)} workspace WebAssembly packages")
    return app


def export(app, dest, tag):
    signer = os.environ["MCR_SIGN_UPDATE"]
    dest.mkdir(parents=True, exist_ok=True)
    archive = dest / "Minecraft-arm64.zip"
    require(not any((dest/n).exists() for n in (archive.name, "rust.txt", "rust.sig")),
            "Choose an empty release destination")
    run("ditto", "-c", "-k", "--norsrc", "--keepParent", app, archive)
    dev.put(dest / "rust.txt", tag + " " + sha(archive) + "\n")
    signature = subprocess.check_output([signer, "--account", "metalnakls.minecraft",
                                         "--disable-signing-warning", "-p", dest / "rust.txt"])
    dev.put(dest / "rust.sig", signature)
    run(app / "Contents/MacOS/Minecraft", "--verify-feed", dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("--profile", type=Path, required=True)
    parser.add_argument("--products", type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--stage-only", action="store_true")
    mode.add_argument("--release-dir", type=Path)
    args = parser.parse_args()
    require(re.fullmatch(r"rust-(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", args.tag), "Tag must be rust-major.minor")
    require(not (args.release_dir and os.getenv("MCR_STAGE_ONLY")), "Local staging cannot export an archive")
    with dev.lock("native"), dev.lock("tools"):
        record = args.products or dev.product_folder(dev.revision(), "optimized", dev.NATIVE) / "products.json"
        app = stage(args.tag, record.resolve(), args.profile.resolve(), args.stage_only)
        if args.release_dir:
            export(app, args.release_dir.resolve(), args.tag)


if __name__ == "__main__":
    main()
