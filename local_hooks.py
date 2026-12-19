"""Developer-only function replacements. The public launcher fetches source
by release digest, so an unpublished checkout supplies its own checked source
to the same Horizon generator and pinned horizon-mixins binary."""
import hashlib
import json
from pathlib import Path
import tempfile
import subprocess

import dev


def mixins_tool(rev):
    """Build the unpatched compiler selected by Horizon from its pinned archive."""
    import io
    import re
    import tarfile
    pin = (dev.ENGINE / "crates/horizon-mod-package/src/mixins_tool.rs").read_text()
    dev.require(re.fullmatch("[0-9a-f]{40}", rev) and
                f'pub const REV: &str = "{rev}";' in pin and
                'pub const PATCH: &str = "";' in pin, "Unexpected mixin revision or patch")
    cache = dev.generated(dev.DEV / "hooks" / rev)
    tool = cache / "release/horizon-mixins"
    stamp = cache / "compiler.json"
    if tool.is_file() and stamp.exists() and dev.read(stamp) == [rev, dev.RUST, dev.sha(tool)]:
        return tool
    archive = subprocess.check_output(["gh", "api", f"repos/horizon-rust/horizon-mixins/tarball/{rev}"])
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as tar:
        root = tar.getmembers()[0].name
        dev.require(root == f"horizon-rust-horizon-mixins-{rev[:7]}", "Unexpected mixin archive")
        tar.extractall(cache, filter="data")
    dev.command("cargo", "build", "--locked", "--release", "--bin", "horizon-mixins",
                cwd=cache / root, env=dev.env(CARGO_TARGET_DIR=str(cache), CARGO_BUILD_JOBS="1"))
    stamp.write_text(json.dumps([rev, dev.RUST, dev.sha(tool)]))
    return tool


def generator(cache, pin):
    source = Path(__file__).with_suffix(".rs")
    binary, stamp = cache/"local-hooks", cache/"generator.json"
    key = [pin, dev.sha(source), dev.RUST]
    if binary.is_file() and stamp.exists() and dev.read(stamp) == [key,dev.sha(binary)]:
        return binary
    deps = dev.TARGET / "debug/deps"
    # The existing packaging build supplies the package reader and generator.
    report = dev.output("cargo","build","--offline","--locked","-p","xtask",
                        "--message-format=json",env=dev.env())
    externs = {}
    for line in report.splitlines():
        artifact = json.loads(line)
        if artifact["reason"] != "compiler-artifact":
            continue
        name = artifact["target"]["name"]
        if name in ("horizon_mod_package","horizon_mod_api_gen","toml"):
            for file in artifact["filenames"]:
                if file.endswith(".rlib"):
                    externs[name]=file
    args = [arg for name,file in externs.items() for arg in ("--extern",f"{name}={file}")]
    dev.command("rustc","--edition=2024","-L",f"dependency={deps}",*args,source,"-o",binary,env=dev.env())
    dev.put(stamp,json.dumps([key,dev.sha(binary)]))
    return binary


def dependency(kit, name):
    deps = kit / "deps"
    dylib = deps / f"lib{name}.dylib"
    if dylib.is_file():
        return dylib
    metadata, = [*deps.glob(f"lib{name}-*.rmeta"), *deps.glob(f"lib{name}.rmeta")]
    return metadata


def compile_rust(args, cwd):
    result = subprocess.run(args, cwd=cwd, env=dev.env(), text=True, stderr=subprocess.PIPE)
    if result.returncode:
        print(result.stderr.replace(str(cwd)+"/","")[:4000])
        raise RuntimeError("Hook compilation failed")


def link(pin, src, compiled, rows, out, *, metal=False):
    kit = dev.cached_sdk(pin)
    sdk = dev.read(kit / "horizon-prebuilt.json")
    dev.require(dev.revision()==pin and not dev.git(dev.ENGINE,"status","--porcelain"),"Dirty engine source")
    ids = sorted(r["mod"] for r in rows if r["kind"]=="mod")
    if metal:
        # This mod has its own SDK entry, so it is absent from launcher rows.
        ids.append("metal_shaders")
    inputs = [src/m for m in ids]
    packages = [dev.tomllib.loads((p/"horizon-mod.toml").read_text()) for p in inputs]
    if not any(p["native"].get("mixin") for p in packages):
        return None
    rev, = {p["native"]["mixins"] for p in packages}
    tool = mixins_tool(rev)
    cache = dev.generated(dev.DEV/"hooks")
    helper = generator(cache,pin)
    digest = hashlib.sha256()
    for f in [helper,tool,Path(__file__)]:
        digest.update(bytes.fromhex(dev.sha(f)))
    for p in inputs:
        key = dev.metal_mesh_digest(p) if p.name == "metal_shaders" else dev.source_digest(p)
        digest.update(bytes.fromhex(key))
    for row in rows:
        dev.require(dev.sha(compiled/row["file"])==row["sha256"],"Stale native library")
        digest.update(bytes.fromhex(row["sha256"]))
    identity=f"{pin} horizon_patch 0 {dev.RUST}"
    target, stamp=out/"libhorizon_patch.dylib",out/"hook-input.json"
    key=digest.hexdigest()
    if target.is_file() and stamp.exists() and dev.read(stamp)==[key,dev.sha(target)]:
        return dict(kind="patch",mod="horizon_patch",identity=identity,file=target.name,sha256=dev.sha(target))
    # Keep generated diagnostic source for a failed compile; reuse after a compiler-only correction.
    work=dev.generated(cache/pin/key[:16])
    workspace=work/"workspace"
    applied=work/"applied"
    if not (work/"generated").is_file():
        dev.command(helper,dev.ENGINE,kit,work,pin,*inputs,env=dev.env())
        for package in packages:
            mod=package["id"]
            for entry in package["native"].get("mixin",[]):
                file=entry["helper"]
                dev.clone(src/mod/file,work/"mods"/mod/file)
        dev.command("cargo","generate-lockfile","--offline",cwd=workspace,env=dev.env())
        with tempfile.TemporaryDirectory(dir=work) as tmp:
            stage=Path(tmp)/"applying"
            dev.command(tool,"apply","--workspace",workspace,"--mods",work/"mods","--out",stage,
                        cwd=work,env=dev.env(CARGO_NET_OFFLINE="true"))
            stage.rename(applied)
        dev.put(work/"generated",key)
    common = ["rustc","--edition=2024","--cap-lints","allow","-O","-C","prefer-dynamic",
              "-C","rpath","--error-format=short"]
    deps = [kit/"deps",kit/"host",compiled]
    # Registry dependencies are compiled once by the launcher's Cargo workspace.
    for root in (dev.LAUNCH/"native/prebuilt-build").glob(pin[:12]+"-*/target"):
        registries = root/dev.HOST/"release/deps"
        if all((registries/row["file"]).exists() and dev.sha(registries/row["file"])==row["sha256"]
               for row in rows if row["kind"]=="mod"):
            deps.extend([registries,root/"release/deps"])
            break
    for folder in deps:
        common+=["-L",f"dependency={folder}"]
    common+=["-L",f"native={kit/'native'}"]
    args=common.copy()
    for mod in ids:
        args+=["--cfg", f'mcr_mod="{mod}"']
    for feature in sdk["game_features"]:
        args+=["--cfg",f'feature="{feature}"']
    for n in sorted(set(sdk["facade_crates"])|{"horizon_client"}):
        args+=["--extern",f"{n}={dependency(kit,n)}"]
    for row in rows:
        if row["kind"]=="mod":
            name=Path(row["file"]).stem[3:]
            args+=["--extern",f'{name}={compiled/row["file"]}']
    libraries=[]
    names=dev.tomllib.loads((workspace/"Cargo.toml").read_text())["workspace"]["members"]
    for name in names:
        f=work/f"lib{name}.rlib"
        if not f.is_file():
            compile_rust([*args,"--crate-type","rlib","--crate-name",name,"-o",f,applied/name/"src/lib.rs"],work)
        libraries+=["--extern",f"{name}={f}"]
    entry=(kit/"native_mod_entry.rs.template").read_text()
    entry=entry.replace("/* NATIVE_BUILD */",identity).replace("/* MOD_REDIRECTS */",(work/"redirects.rs").read_text())
    entry+="\nextern crate horizon_mod_host as _;\n"
    dev.put(work/"entry.rs",entry)
    for name in ("mod_api","mod_vocab","horizon_client","horizon_mod_package","horizon_mod_host"):
        libraries+=["--extern",f"{name}={dependency(kit,name)}"]
    compile_rust([*common,*libraries,"--crate-type","dylib","--crate-name","horizon_patch",
                  "-C","link-arg=-Wl,-rpath,@loader_path","-o",target,work/"entry.rs"],work)
    dev.command("codesign","--force","--sign","-",target)
    dev.put(stamp,json.dumps([key,dev.sha(target)]))
    return dict(kind="patch",mod="horizon_patch",identity=identity,file=target.name,sha256=dev.sha(target))
