#!/usr/bin/env python3
"""The local arm64 workspace. Never releases or launches a game."""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib

import dev_job

ROOT = Path(os.getenv("MCR_WORKSPACE", Path(__file__).resolve().parents[1])).resolve()
ENGINE, REPOS, TARGET = ROOT / "horizon", ROOT / "mods", ROOT / "target"
DEV, LAUNCH = TARGET / "dev", TARGET / "launcher"
CLI = TARGET / "tools/Horizon.app/Contents/MacOS/horizon-launcher"
HOST = "aarch64-apple-darwin"
RUST = (ENGINE / "tools/ci/rust-version").read_text().strip()
TOOLCHAIN = LAUNCH / "rust" / f"{RUST}-{HOST}" / "bin"
FAST = TARGET / "fast"
COMPANIONS = ("horizon-ctl", "horizon-prepare", "horizon-server", "horizon-wasm-std.wasm")
PROJECTS = {
    "show_my_world": "show_my_world/rust",
    "dhmaps": "dhmaps",
    "diorama": "diorama/mixins/diorama/engine",
    "spatial_gui": "spatial_gui", "living_horizon": "living_horizon",
    "distant_horizons": "distant_horizons", "mcui": "mcui/rust",
    "appleskin_hzn": "appleskin/native/appleskin", "chat_heads": "chatheads",
    "continuity": "connected_textures", "dynamiccrosshair": "dynamiccrosshair",
    "footstep_layers": "presencefootsteps", "orthocamera": "orthocamera",
    "shulkerboxtooltip_sparticle": "shulkerboxtooltip", "skins_3d": "skins_3d",
    "not_enough_animations": "not_enough_animations", "mousetweaks": "mousetweaks/mousetweaks",
    "ambientsounds": "ambientsounds", "sound_physics_remastered": "sound_physics_remastered",
    "roadweaver": "roadweaver/rust",
    "unbound_third_person": "unbound_third_person",
    "veinminer": "veinminer",
    "viper_tree_feller": "viper_tree_feller",
    "country_roads": "country_roads",
    "elytra_slot": "elytra_slot",
    "free_name_tags": "free_name_tags",
    "strong_leads": "strong_leads",
    "pet_respawn": "pet_respawn",
    "ipn": "ipn",
}
# The older 4.0 engine already contains its own Metal implementation.
METAL_PROVIDER = (ENGINE / "crates/horizon-native-metal-bloom/src/provider.rs").is_file()
if METAL_PROVIDER:
    PROJECTS["metal_shaders"] = "metal_shaders"
WASM = ("ipn",)
CUSTOM_ENTRY = ("spatial_gui", "metal_shaders") if METAL_PROVIDER else ("spatial_gui",)
NATIVE = tuple(k for k in PROJECTS if k not in WASM)
RUNTIME = "native-mods.json"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def command(*args, cwd=ENGINE, env=None, capture=False, **kwargs):
    result = subprocess.run(list(map(str, args)), cwd=cwd, env=env, check=True, text=True,
                            stdout=subprocess.PIPE if capture else None, **kwargs)
    return result.stdout.strip() if capture else None


def output(*args, **kwargs):
    return command(*args, capture=True, **kwargs)


def git(repo, *args):
    return output("git", "-C", repo, *args)


def revision():
    return git(ENGINE, "rev-parse", "HEAD")


def report_upstream(pin):
    """Compare the selected engine with the last fetch even for an offline build."""
    tip = git(ENGINE, "for-each-ref", "--format=%(objectname)", "refs/remotes/origin/main")
    if not tip:
        print("warning: no fetched Horizon origin/main to compare with", file=sys.stderr)
        return
    missing = int(git(ENGINE, "rev-list", "--count", f"{pin}..{tip}"))
    if missing:
        print(f"warning: engine {pin[:10]} lacks {missing} commits from fetched Horizon origin/main {tip}",
              file=sys.stderr)
    else:
        print(f"engine {pin[:10]} includes fetched Horizon origin/main {tip}", flush=True)


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read(path):
    return json.loads(path.read_text())


def put(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(data, str):
        data = data.encode()
    if path.is_file() and not path.is_symlink() and path.read_bytes() == data:
        return
    require(not path.is_symlink(), f"refusing linked output {path}")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    os.replace(tmp.name, path)


def generated(path):
    """Exclude a cache at its root before any program writes through it."""
    require(not path.is_symlink(), f"refusing linked cache {path}")
    path = path.resolve()
    require(path == TARGET or path.is_relative_to(TARGET) or
            path == ENGINE / ".local" or path.is_relative_to(ENGINE / ".local") or
            path == ENGINE / "exporters", f"unexpected build directory {path}")
    if not path.is_dir():
        path.mkdir(parents=True)
        command("tmutil", "addexclusion", path)
    if not output("tmutil", "isexcluded", path).startswith("[Excluded]"):
        command("tmutil", "addexclusion", path)
        require(output("tmutil", "isexcluded", path).startswith("[Excluded]"),
                f"could not exclude {path} from Time Machine")
    return path


@contextmanager
def lock(group="workspace"):
    generated(TARGET)
    generated(DEV)
    with (DEV / f"{group}.lock").open("a") as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        yield


def env(**kwargs):
    settings = os.environ.copy()
    for name in ("RUSTFLAGS", "CARGO_ENCODED_RUSTFLAGS", "RUSTC", "RUSTC_WRAPPER",
                 "RUSTUP_TOOLCHAIN", "MCR_DATA_DIR", "MCR_NATIVE_DIR", "MCR_UPDATE_DIR"):
        settings.pop(name, None)
    settings.update(
        PATH=f"{TOOLCHAIN}:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        CARGO_TARGET_DIR=str(TARGET), CARGO_BUILD_JOBS=os.getenv("MCR_JOBS", "2"),
        CARGO_PROFILE_RELEASE_LTO="false", CARGO_PROFILE_RELEASE_CODEGEN_UNITS="16",
        CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_INCREMENTAL="false",
        HORIZON_LAUNCHER_HOME=str(LAUNCH), HORIZON_LAUNCHER_NO_SELF_UPDATE="1",
        HORIZON_HOME=str(DEV / "home"), HORIZON_NO_AUDIO="1",
        XDG_CONFIG_HOME=str(DEV / "xdg-config"), XDG_DATA_HOME=str(DEV / "xdg-data"),
        HORIZON_LAUNCHER_LOCATION_FILE=str(DEV / "location.json"),
        HORIZON_LAUNCHER_TRASH=str(DEV / "trash"),
        HORIZON_LAUNCHER_CLIPBOARD=str(DEV / "clipboard"),
        HORIZON_LAUNCHER_DESKTOP=str(DEV / "desktop"),
    )
    settings.update({k: str(v) for k,v in kwargs.items()})
    return settings


def check_toolchain():
    require((TOOLCHAIN / "rustc").is_file(), f"Missing project compiler at {TOOLCHAIN}")
    lines = output(TOOLCHAIN / "rustc", "-vV", env=env()).splitlines()
    require(f"host: {HOST}" in lines and f"release: {RUST}" in lines,
            "The cached toolchain differs from the engine's Rust pin")
    return lines


def sdk_path(pin):
    return TARGET / "sdk" / f"{pin}-{RUST}-{HOST}"


def receipt_path(value):
    """Resolve a generated product only within this workspace, including pre-move receipts."""
    path = Path(value)
    if path.is_absolute():
        # Existing receipts contain a full path. Only retain a known target suffix.
        if path.is_relative_to(ROOT):
            path = path.relative_to(ROOT)
        else:
            require("target" in path.parts, "Unknown product path")
            path = Path(*path.parts[path.parts.index("target"):])
    require(path.parts[:1] == ("target",) and ".." not in path.parts, "Invalid product path")
    return ROOT / path


def sdk_identity(path, pin, deep=False):
    data = read(path / "horizon-prebuilt.json")
    require((data["commit"], data["target"], data["side"], data["profile"]) ==
            (pin, HOST, "client", "release"), f"Wrong SDK identity in {path}")
    require(f"release: {RUST}" in data["rustc"].splitlines() and
            "system-allocator" in data["game_features"], f"Wrong compiler or allocator in {path}")
    require("bin/horizon-client" in data["files"] and (path / "bin/horizon-client").is_file(),
            f"The SDK at {path} lacks the fixed client")
    if deep:
        for name, digest in data["files"].items():
            file = path / name
            require(file.resolve().is_relative_to(path.resolve()) and file.is_file()
                    and sha(file) == digest, f"Bad SDK member {name}")
    return data


def complete_sdk(pin, stage):
    final = sdk_path(pin)
    require(not final.exists(), f"SDK already exists at {final}")
    sdk_identity(stage, pin, deep=True)
    require(revision() == pin, "Engine HEAD changed during the build. Do not select this SDK.")
    stage.rename(final)
    print("Verified", final)
    return final


def sdk(pin):
    check_toolchain()
    final = sdk_path(pin)
    if final.exists():
        sdk_identity(final, pin)
        print("Reusing", final)
        return final
    require(not git(ENGINE, "status", "--porcelain", "--untracked-files=normal"),
            "The SDK is built from committed engine sources. Commit or resolve engine edits first.")
    generated(final.parent)
    stage = final.with_name(final.name + ".building")
    if not stage.exists():
        generated(TARGET / "prebuilt")
        command(sys.executable, "-B", Path(__file__).resolve().with_name("sdk_build.py"), pin, stage, env=env())
    require(not git(ENGINE, "status", "--porcelain"), "Engine sources changed during SDK assembly")
    return complete_sdk(pin, stage)


def project(mod):
    folder = REPOS / PROJECTS[mod]
    data = tomllib.loads((folder / "horizon-mod.toml").read_text())
    require(data["id"] == mod, f"{folder} has unexpected mod id {data['id']}")
    return folder, data


def resolve(names):
    by_repo = {path.split("/")[0]: name for name, path in PROJECTS.items()}
    keys = [by_repo.get(name, name) for name in names]
    unknown = set(keys) - PROJECTS.keys()
    require(not unknown, f"Unknown mod(s): {', '.join(sorted(unknown))}")
    return list(dict.fromkeys(keys))


def mod_changes(repo):
    # Finder creates these in opened folders. Never suppress tracked changes.
    status = git(repo, "status", "--porcelain", "--untracked-files=all")
    return [line for line in status.splitlines()
            if not (line.startswith("?? ") and Path(line[3:]).name == ".DS_Store")]


def snapshot(mod, pin, allow_dirty=True):
    path, info = project(mod)
    repo = Path(git(path, "rev-parse", "--show-toplevel"))
    require(repo == (REPOS / PROJECTS[mod].split("/")[0]).resolve(),
            f"{mod} must have its own checkout")
    if not allow_dirty:
        require(not mod_changes(repo), f"Uncommitted {mod} changes")
    if mod in NATIVE:
        library = (ENGINE / "crates/horizon-mod-package/src/mixins_tool.rs").read_text()
        mixins = re.search(r'pub const REV: &str = "([a-f0-9]+)";', library)
        require(mixins and info["native"]["mixins"] == mixins[1], f"{mod} targets a different mixin compiler")
        for group, field in [("module", "source"), ("mixin", "helper")]:
            for entry in info["native"].get(group, ()):
                helper = path / entry[field]
                require(helper.is_file() and helper.resolve().is_relative_to(path.resolve()),
                        f"{mod}: invalid {group} file {entry[field]}")
        require(info["native"]["horizon"] == pin, f"{mod} targets {info['native']['horizon']}, engine is {pin}")
    return {"id": mod, "version": info["version"], "revision": git(repo, "rev-parse", "HEAD"),
            "source": source_digest(path)}


def doctor(pin, deep=False):
    print("engine", pin, git(ENGINE, "status", "--short", "--branch").splitlines()[0])
    check_toolchain()
    print(f"Rust {RUST} on {HOST}")
    path = sdk_path(pin)
    if path.is_dir():
        sdk_identity(path, pin, deep)
        print("SDK", path, "verified" if deep else "cached")
    else:
        print("SDK pending", path)
    failures = []
    for name in PROJECTS:
        try:
            item = snapshot(name, pin)
            folder, info = project(name)
            state = mod_changes(REPOS / PROJECTS[name].split("/")[0])
            kind = "wasm" if name in WASM else f"native {len(info['native'].get('mixin', []))} mixins"
            print(f"{name:28} {item['version']:18} {item['revision'][:10]}  {kind}"
                  + ("  local edits" if state else ""))
        except (OSError, KeyError, RuntimeError, subprocess.CalledProcessError) as e:
            failures.append(f"{name}: {e}")
    require(not failures, "\n".join(failures))


def clone(source, dest):
    require(source.is_file() and not source.is_symlink(), f"Missing regular file {source}")
    require(not dest.is_symlink(), f"Linked output {dest}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and sha(source) == sha(dest):
        return
    with source.open("rb") as stream, tempfile.NamedTemporaryFile(dir=dest.parent, delete=False) as out:
        shutil.copyfileobj(stream, out)
    shutil.copymode(source, out.name)
    os.replace(out.name, dest)


# Never stage VCS metadata, binary releases, generated guest modules or private config.
def sources(src):
    for p in sorted(src.iterdir()):
        if p.name in {"horizon-mod.toml", "Cargo.toml", "Cargo.lock", "icon.png", "NOTICE", "NOTICE.md",
                      "README.md", "LICENSE", "COPYING.GPL", "LICENSE.GPL-3.0.txt", "LICENSE.LGPL-3.0.txt"}:
            require(p.is_file() and not p.is_symlink(), f"Expected plain file: {p}")
            yield p
        elif p.name in {"src", "assets", "data", "shaders"}:
            require(not p.is_symlink(), f"Refusing linked source: {p}")
            for item in sorted(p.rglob("*")):
                require(not item.is_symlink(), f"Refusing linked source: {item}")
                if item.is_file() and not any(part.startswith(".") for part in item.relative_to(p).parts):
                    yield item


def build_inputs(folder):
    yield from sources(folder)
    if folder.name != "metal_shaders":
        return
    # Native shaders and assembly are build inputs, not player configuration.
    for name in ("build.rs", "native", "upstream"):
        root = folder / name
        require(not root.is_symlink() and root.exists(), f"Missing or linked shader input: {root}")
        for path in ([root] if root.is_file() else sorted(root.rglob("*"))):
            require(not path.is_symlink(), f"Linked shader input: {path}")
            if path.is_file() and not any(part.startswith(".") for part in path.relative_to(folder).parts):
                yield path


def source_digest(folder):
    digest = hashlib.sha256()
    for path in build_inputs(folder):
        digest.update(path.relative_to(folder).as_posix().encode() + b"\0")
        digest.update(bytes.fromhex(sha(path)))
    return digest.hexdigest()


def stage_project(src, dest, *, wasm=False, pin=None):
    """Synchronize this generated copy, preserving mtimes of unchanged build inputs."""
    require(not dest.is_symlink() and (dest.resolve().is_relative_to(DEV) or
            dest.resolve().is_relative_to(ENGINE / ".local/wasm")), "unexpected staging path")
    dest.mkdir(parents=True, exist_ok=True)
    wanted = set()
    for p in sources(src):
        rel = p.relative_to(src)
        wanted.add(rel)
        if wasm and rel.name == "Cargo.toml":
            text = re.sub(r'^horizon-mod-api = .*$', 'horizon-mod-api = { path = "../../../crates/horizon-mod-api" }',
                          p.read_text(), flags=re.M)
            text = re.sub(r'^sdk = "[a-f0-9]{40}"$', f'sdk = "{pin}"', text, flags=re.M)
            if "[workspace]" not in text:
                text += "\n[workspace]\n"
            put(dest / rel, text)
        else:
            clone(p, dest / rel)
    for p in sources(dest):
        if p.relative_to(dest) not in wanted and not (wasm and p.name == "Cargo.lock"):
            p.unlink()
    return dest


def wasm_tool():
    check_toolchain()
    tool = FAST / "cargo-horizon-mod"
    binary = FAST / "horizon-wasm-std.wasm"
    cache = generated(DEV / "wasm")
    command("cargo", "build", "--locked", "--profile", "fast", "-p", "cargo-horizon-mod", env=env())
    key = hashlib.sha256((sha(tool) + output(TOOLCHAIN / "rustc", "-vV")).encode()).hexdigest()
    marker = cache / ".std"
    if not binary.is_file() or not marker.is_file() or marker.read_text() != key + " " + sha(binary):
        command(tool, "horizon-mod", "wasm-std", binary, cwd=cache, env=env())
        put(marker, key + " " + sha(binary))
    return tool


def wasm_artifact(name, pin):
    """Validate a previous build before either skipping it or shipping it."""
    require(name in WASM, f"{name} is a native mod")
    folder = ENGINE / ".local/wasm" / name / "target/horizon-mod"
    artifact, record = folder / f"{name}.hmod", folder / f"{name}.json"
    if not artifact.is_file() or not record.is_file() or artifact.is_symlink() or record.is_symlink():
        return None
    expected = {"mod":snapshot(name,pin), "sha256":sha(artifact), "horizon":pin, "rust":RUST}
    return artifact if read(record) == expected else None


def wasm(names, pin, tool=None):
    generated(ENGINE / ".local")
    stages = generated(ENGINE / ".local/wasm")
    cache = DEV / "wasm/target/horizon-mod"
    for name in names:
        cached = wasm_artifact(name,pin)
        if cached:
            print("Reusing",cached)
            continue
        if tool is None:
            tool = wasm_tool()
        before = snapshot(name, pin)
        path, _ = project(name)
        stage = stage_project(path, stages / name, wasm=True, pin=pin)
        if not (stage / "Cargo.lock").exists():
            clone(ENGINE / "Cargo.lock", stage / "Cargo.lock")
        target = stage / "target/horizon-mod"
        target.mkdir(parents=True, exist_ok=True)
        # Keep each Cargo group's workspace at its physical path. Share only compiled outputs.
        for key in ["horizon-wasm", "wasm32-unknown-unknown", "std-artifacts"]:
            item = target / key
            (cache / key).mkdir(parents=True, exist_ok=True)
            if not item.is_symlink() and not item.exists():
                item.symlink_to(os.path.relpath(cache / key, item.parent), target_is_directory=True)
            require(item.resolve() == (cache / key).resolve(), f"Unexpected cache at {item}")
        command(tool, "horizon-mod", "build", "--wasm", cwd=stage, env=env())
        artifact = target / f"{name}.hmod"
        report = json.loads(output(tool, "horizon-mod", "check", artifact, "--json", cwd=stage, env=env()))
        require(report["ok"] and report["report"]["id"] == name and report["report"]["wasm"],
                f"Invalid WebAssembly package for {name}")
        require(before == snapshot(name, pin) and revision() == pin, "WebAssembly inputs changed during compilation")
        record = {"mod": before, "sha256": sha(artifact), "horizon": pin, "rust": RUST}
        put(target / f"{name}.json", json.dumps(record, indent=2) + "\n")
        print(artifact, record["sha256"])



def companions():
    check_toolchain()
    command("cargo", "build", "--locked", "--profile", "fast",
            "-p", "horizon-ctl", "-p", "horizon-prepare", "-p", "horizon-server",
            "--bin", "horizon-ctl", "--bin", "horizon-prepare", "--bin", "horizon-server", env=env())
    wasm_tool()
    for name in COMPANIONS:
        require((FAST / name).is_file(), f"Missing {name}")


def resource_path():
    game = read(ENGINE / "research-lock.json")["minecraft"]["version"]
    require(re.fullmatch(r"[0-9.]+", game), "Invalid game version")
    return DEV / "exporters" / game / "resources"


def prepared_base(tag):
    # The CLI checks the base version's own prepared directory, even for
    # mod-only compilation. Reference the verified local Java import once.
    folder = LAUNCH / "versions" / tag
    require(folder.parent == LAUNCH / "versions" and tag.startswith("developer-")
            and not folder.is_symlink(), "Unexpected developer installation")
    game = read(folder / "research-lock.json")["minecraft"]["version"]
    require(re.fullmatch(r"[0-9.]+",game) and
            sha(folder / "research-lock.json") == sha(ENGINE / "research-lock.json"),
            "Developer installation and Java import target different versions")
    destination = folder / ".local/horizon-client" / game
    if not destination.exists() and not destination.is_symlink():
        resources = resource_path()
        manifest = resources / "horizon-resources.json"
        require(manifest.is_file() and read(manifest)["minecraft"] == game
                and all(p.stat().st_size > 0 for p in resources.glob("*.json")),
                "Missing prepared developer resources. Run ./dev prepare first.")
        destination.parent.mkdir(parents=True,exist_ok=True)
        destination.symlink_to(os.path.relpath(resources, destination.parent), target_is_directory=True)
    require((destination / "horizon-resources.json").is_file() and
            read(destination / "horizon-resources.json")["minecraft"] == game,
            f"Invalid prepared resources at {destination}")
    return tag


def base_version(pin, kit):
    base = generated(DEV / "base")
    program = base / "horizon-client"
    clone(kit / "bin/horizon-client", program)
    for name in COMPANIONS:
        clone(FAST / name, base / name)
    require((ENGINE / "exporters/manifest.json").is_file(), "Missing game exporters. Run dev prepare.")
    signature = {name: sha(base / name) for name in ["horizon-client", *COMPANIONS]}
    signature["manifest"] = sha(ENGINE / "exporters/manifest.json")
    signature["revision"] = pin
    stamp = base / "base.json"
    if stamp.exists():
        saved = read(stamp)
        if saved["inputs"] == signature and (LAUNCH / "versions" / saved["version"] / ".installed").exists():
            return prepared_base(saved["version"])
    require(not git(ENGINE, "status", "--porcelain"), "Commit engine changes before installing the developer base.")
    result = output(CLI, "--json", "developer-install", ENGINE, "--program", program, "--trust-unsigned",
                    env=env(), cwd=DEV)
    tag = json.loads(result)["version"]
    require(tag.startswith("developer-") and (LAUNCH / "versions" / tag / ".installed").exists(),
            f"Incomplete developer installation {tag}")
    put(stamp, json.dumps({"inputs": signature, "version": tag}))
    return prepared_base(tag)


def stage_native(names, pin, *, libraries=False):
    # The native compiler accepts a group to resolve shared hooks. It produces
    # a library per mod. Hand-written entry points use the same SDK directly.
    selected = sorted(k for k in names if k not in CUSTOM_ENTRY or
                      (k == "metal_shaders" and not libraries))
    stamp = hashlib.sha256("\n".join(selected).encode()).hexdigest()[:16]
    folder = generated(DEV / ("libraries" if libraries else "native") / stamp)
    require({p.name for p in folder.iterdir()} <= set(selected),
            f"Foreign files in {folder}, refusing to compile them")
    for mod in selected:
        snapshot(mod, pin)
        stage_project(project(mod)[0], folder / mod)
        if libraries:
            # For an unpublished developer build the launcher can build the
            # libraries, but its hook pass only resolves published sources.
            # Compile the complete hook set separately from the local source.
            manifest = folder / mod / "horizon-mod.toml"
            original = manifest.read_text()
            data = tomllib.loads(original)
            hooks = data["native"]
            require(set(hooks) <= {"game","horizon","mixins","mixin","module"},
                    f"Unsupported local hook group in {mod}")
            hooks.pop("mixin", None)
            hooks.pop("module", None)
            plain = re.split(r"(?m)^\s*\[\[native\.(?:module|mixin)\]\]",original,maxsplit=1)[0].rstrip()+"\n"
            require(tomllib.loads(plain)==data, f"Cannot separate the hook declarations for {mod}")
            put(manifest,plain)
    return folder


def metal_entry(folder, out, lib, settings):
    # Reuse the exact Cargo assembly logic, compiling only the two native adapters.
    compiler = out / "assemble"
    command("rustc", "--edition=2024", "--cfg", "mcr_native", "build.rs", "-o", compiler,
            cwd=folder, env=settings)
    command(compiler, cwd=folder, env=settings)
    args = ["--cfg", "mcr_native", "-l", "framework=Foundation", "-l", "framework=Metal"]
    for name in ("bridge", "clouds"):
        obj = out / (name + ".o")
        command("xcrun", "clang", "-O2", "-fobjc-arc", "-fblocks", "-c",
                folder / "native" / (name + ".m"), "-o", obj, env=settings)
        args.extend(["-C", "link-arg=" + str(obj)])
    for name in ("wgpu", "glam", "bytemuck", "log", "horizon_native_metal_bloom",
                 "horizon_java_properties", "horizon_shader_api"):
        args.extend(["--extern", lib(name)])
    return [*args, folder / "src/lib.rs"]


def custom_entry(mod, pin, kit, destination):
    info = snapshot(mod, pin)
    folder, _ = project(mod)
    identity = f"{pin} {mod} {info['version']} {RUST}"
    target = destination / (mod + ".dylib")
    deps = kit / "deps"
    def lib(name):
        candidates = sorted(deps.glob(f"lib{name}-*.rmeta"))
        dylib = deps / f"lib{name}.dylib"
        if dylib.is_file():
            return f"{name}={dylib}"
        require(len(candidates) == 1, f"SDK lacks an unambiguous {name} dependency")
        return f"{name}={candidates[0]}"
    inputs = info["source"] if mod == "metal_shaders" else "".join(sha(p) for p in sources(folder))
    fingerprint = hashlib.sha256((identity + inputs).encode()).hexdigest()
    marker = destination / (mod + ".input")
    if not (target.exists() and marker.is_file() and marker.read_text() == fingerprint + " " + sha(target)):
        settings = env(NATIVE_ID=identity, CARGO_PKG_VERSION=info["version"])
        if mod == "metal_shaders":
            out = generated(destination / "metal-build")
            settings["OUT_DIR"] = str(out)
            entry = metal_entry(folder, out, lib, settings)
        else:
            entry = ["--extern", lib("horizon_client_render"), folder / "src/entry.rs"]
        with tempfile.TemporaryDirectory(dir=destination) as tmp:
            built = Path(tmp) / target.name
            command("rustc", "--edition=2024", "-O", "-C", "prefer-dynamic", "-C", "rpath",
                    "--crate-name", mod, "--crate-type", "dylib", "-L", f"dependency={deps}",
                    "-L", f"dependency={kit/'host'}", "-L", f"native={kit/'native'}",
                    "--extern", lib("mod_api"), "--extern", lib("horizon_mod_host"),
                    *entry, "-o", built, env=settings)
            command("codesign", "--force", "--sign", "-", built)
            command("codesign", "--verify", "--strict", built)
            require(snapshot(mod, pin) == info, "Native inputs changed while compiling")
            os.replace(built, target)
        put(marker, fingerprint + " " + sha(target))
    return dict(file=target.name, sha256=sha(target), kind="mod", mod=mod, identity=identity)


def selected_version(report):
    # native-build prints the selected version on its final line, even with --json.
    lines = report.strip().splitlines()
    versions = re.findall(r"(?<![\w/.-])native-[A-Za-z0-9_-]+(?![\w/-])", lines[-1] if lines else "")
    require(len(versions) == 1, "The launcher didn't report an unambiguous native version")
    return versions[0]


def native_product(base, pin, selected, profile, version):
    require(re.fullmatch(r"native-[A-Za-z0-9_-]+", version), "Invalid native version")
    folder = LAUNCH / "versions" / version
    require(not folder.is_symlink() and (folder / ".installed").is_file(), "Incomplete native build")
    data = read(folder / "native-mods.json")
    require((data.get("base"), data.get("horizon"), data.get("profile"), data.get("target")) ==
            (base, pin, profile, "client"), "Native build belongs to a different engine or compiler profile")
    require(not data.get("left_out") and sorted(m["id"] for m in data["mods"]) == sorted(selected),
            f"Native build {version} omitted mods: {data.get('left_out')}")
    return folder, data


def product_folder(pin, profile, names):
    root = DEV / "products" / pin / profile
    if set(names) == set(NATIVE):
        return root
    digest = hashlib.sha256("\n".join(sorted(names)).encode()).hexdigest()[:16]
    return root / "sets" / digest


def cached_sdk(pin):
    # Only the explicit SDK command may invoke the engine compiler.
    kit = sdk_path(pin)
    require((kit / "horizon-prebuilt.json").is_file(),
            f"No completed SDK for {pin}. Run ./dev sdk separately.")
    sdk_identity(kit, pin)
    return kit


def metal_mesh_digest(root=None):
    # The two upload adapters are the only Metal inputs compiled into the shared
    # hook. Neither WGSL nor MSL edits should invalidate unrelated dispatch.
    if root is None:
        root = project("metal_shaders")[0]
    native = tomllib.loads((root / "horizon-mod.toml").read_text())["native"]
    digest = hashlib.sha256((root / "horizon-mod.toml").read_bytes())
    for key, path in (("module", "source"), ("mixin", "helper")):
        for declaration in native.get(key, ()):
            digest.update(bytes.fromhex(sha(root / declaration[path])))
    return digest.hexdigest()


def refresh_metal(record, info, pin, kit, profile):
    """Update an existing full receipt only when all other inputs match."""
    if not record.is_file() or not METAL_PROVIDER:
        return False
    saved = read(record)
    if (saved["horizon"], saved["profile"], receipt_path(saved["sdk"]), saved["rust"]) != (pin, profile, kit, RUST):
        return False
    def other(mods):
        return [row for row in mods if row["id"] != "metal_shaders"]
    if saved.get("metal_mesh") != metal_mesh_digest():
        return False
    if other(info) != other(saved["mods"]) or info == saved["mods"]:
        return False
    rows = saved["libraries"]
    slots = [i for i, row in enumerate(rows) if row["mod"] == "metal_shaders"]
    if len(slots) != 1:
        return False
    # Packaging still validates all library digests and the untouched hook receipt.
    rows[slots[0]] = custom_entry("metal_shaders", pin, kit, record.parent)
    require(revision() == pin and info == [snapshot(m["id"], pin) for m in info],
            "Workspace changed during the Metal build")
    saved["mods"] = info
    put(record, json.dumps(saved, indent=2) + "\n")
    return True


def build_native(names, pin, profile):
    kit = cached_sdk(pin)
    require(CLI.is_file(), f"Project launcher missing at {CLI}")
    info = [snapshot(name, pin) for name in names]
    if set(names) == set(NATIVE) and "metal_shaders" in names:
        record = product_folder(pin, profile, names) / "products.json"
        if refresh_metal(record, info, pin, kit, profile):
            print(record)
            return
    src = stage_native(names, pin)
    folder = stage_native(names, pin, libraries=True)
    selected = [k for k in names if k not in CUSTOM_ENTRY]
    out = generated(product_folder(pin, profile, names))
    if selected:
        tag = base_version(pin, kit)
        report = output(CLI, "native-build", folder, "--version", tag, "--profile", profile, "--trust-native-code",
                        cwd=DEV, env=env(HORIZON_LAUNCHER_DEVELOPER_SDK=kit))
        print(report)
        compiled, data = native_product(tag, pin, selected, profile, selected_version(report))
        libraries = data["libraries"]
        for row in libraries:
            require(sha(compiled / row["file"]) == row["sha256"], f"Changed native output: {row['mod']}")
        import local_hooks
        patch = local_hooks.link(pin, src, compiled, libraries, out,
                                 metal="metal_shaders" in names)
        if patch is not None:
            libraries = [r for r in libraries if r["mod"] != "horizon_patch"] + [patch]
    else:
        compiled, libraries = None, []
    for key in names:
        if key in CUSTOM_ENTRY:
            libraries.append(custom_entry(key, pin, kit, out))
    require({r["mod"] for r in libraries if r["kind"] == "mod"} == set(names),
            "Native library selection differs from requested mods")
    require(info == [snapshot(name, pin) for name in names], "Mod inputs changed during compilation")
    require(revision() == pin, "Engine changed during compilation")
    result = {"sdk": str(kit.relative_to(ROOT)),
              "compiled": str(compiled.relative_to(ROOT)) if compiled else None,
              "profile": profile, "horizon": pin, "rust": RUST, "mods": info, "libraries": libraries}
    if "metal_shaders" in names and selected:
        result["metal_mesh"] = metal_mesh_digest(src / "metal_shaders")
    record = out / "products.json"
    put(record, json.dumps(result, indent=2) + "\n")
    print(record)


def prepare():
    """Refresh the exporter bundle and computed tables from the verified import."""
    generated(ENGINE / ".local")
    generated(ENGINE / "exporters")
    java = Path.home() / "Library/Application Support/tsmc.minecraft/runtime/java-runtime-epsilon/jre.bundle/Contents/Home"
    require((FAST / "horizon-prepare").is_file(), "Run dev tools first")
    settings = env(JAVA_TOOL_OPTIONS="-Djava.awt.headless=true -XX:ActiveProcessorCount=2")
    if (java / "bin/javac").is_file():
        settings["JAVA_HOME"] = str(java)
    answer = output(FAST / "horizon-prepare", "compile-exporters", "--root", ENGINE, env=settings)
    prepared = Path(answer.splitlines()[-1])
    target = ENGINE / "exporters"
    require(prepared == target or prepared.is_relative_to(ENGINE / ".local/exporters"),
            f"Unexpected preparer output {prepared}")
    if prepared != target:
        for directory in ["server", "client"]:
            for f in (prepared / directory).rglob("*"):
                if f.is_file(): clone(f, target / f.relative_to(prepared))
        # The launcher compares the entire class set with the new manifest.
        # Retire only files that still match a previous generated bundle.
        wanted = read(prepared / "manifest.json")["classes"]
        history = ENGINE / ".local/exporters"
        for folder in ("client", "server"):
            for old in (target / folder).rglob("*.class"):
                key = old.relative_to(target).as_posix()
                if key not in wanted:
                    require(not old.is_symlink() and old.resolve().is_relative_to(target)
                            and any(read(m)["classes"].get(key) == sha(old)
                                    for m in history.glob("*/manifest.json")),
                            f"Unexpected exporter file: {key}")
                    old.unlink()
        clone(prepared / "manifest.json", target / "manifest.json")
    require((target / "manifest.json").exists(), "Missing exporter receipt")
    print(target)

    # A merged change can bump the facts layout without changing the game version.
    # Reuse the preparer's verified import. The player supplies optional assets at launch.
    resources = generated(resource_path())
    tool = FAST / "horizon-prepare"
    api = json.loads(output(tool, "--launch-api", "--root", ENGINE, env=settings))
    require(api["minecraft"] == resources.parent.name, "Preparer and game versions differ")
    stamp = resources / "horizon-prepare.json"
    if (not stamp.exists() or read(stamp).get("output_version") != api["output_version"]
            or not (resources / "horizon-resources.json").is_file()):
        command(tool, "--root", ENGINE, "--minecraft-dir", resources.parent,
                "--output", resources, env=settings)
        require(read(stamp)["output_version"] == api["output_version"],
                "Computed tables differ from the preparer's output version")


def main():
    steps = ("sdk", "tools", "prepare", "wasm", "mods")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task", choices=("doctor", "build", *steps, "stage", *dev_job.CONTROLS))
    parser.add_argument("names", nargs="*")
    parser.add_argument("--deep", action="store_true", help="rehash the SDK")
    parser.add_argument("--background", action="store_true", help="run a build outside the terminal")
    args = parser.parse_args()
    if args.names and args.task not in ("stage", "wasm", "mods"):
        parser.error("only stage, wasm and mods take mod names")
    if args.background:
        if args.task not in (*steps, "build"):
            parser.error("use --background with build, sdk, tools, prepare, wasm or mods")
        generated(TARGET)
        return dev_job.start(generated(DEV), [
            sys.executable, "-B", "-u", str(Path(__file__).resolve()), args.task, *args.names,
        ])
    if args.task in dev_job.CONTROLS:
        return print(dev_job.control(DEV, args.task))
    pin = revision()
    if args.task == "doctor":
        report_upstream(pin)
        return doctor(pin, args.deep)
    for step in steps if args.task == "build" else (args.task,):
        if args.task == "build":
            print(f"{step} {pin[:10]}", flush=True)
        run_step(step, args.names, pin)


def run_step(task, names, pin):
    # An SDK build holds its own lease. It must not block source checks or
    # a cached mod build, and the mod path never waits for a new SDK.
    group = {"mods":"native", "stage":"native", "wasm":"tools", "tools":"tools"}.get(task,task)
    with lock(group):
        require(revision() == pin, "Engine changed while waiting for the build lock")
        if task == "sdk":
            # Fetch once after taking the lease. The rest of the build keeps this exact pin.
            git(ENGINE, "fetch", "--no-tags", "origin", "refs/heads/main:refs/remotes/origin/main")
            report_upstream(pin)
            require(git(ENGINE, "rev-list", "--count", f"{pin}..origin/main") == "0",
                    "merge the latest Horizon main and update native mod pins before building")
            return sdk(pin)
        if task == "prepare":
            return prepare()
        if task == "tools":
            return companions()
        if task == "wasm":
            return wasm(resolve(names) or WASM, pin)
        names = resolve(names) or list(NATIVE)
        require(all(name in NATIVE for name in names), "Use dev wasm for WebAssembly packages")
        if task == "stage":
            return print(stage_native(names, pin))
        return build_native(names, pin, "optimized")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, RuntimeError, subprocess.CalledProcessError) as e:
        sys.exit(f"mcr: {e}")
