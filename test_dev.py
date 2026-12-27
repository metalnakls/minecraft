"""Fast checks for the local workspace. No game, GitHub or launcher calls."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import dev
import dev_job
import sdk_build


class Portability(unittest.TestCase):
    def test_move(self):
        new = Path("/example/mount ?/workspace")
        with patch.object(dev, "ROOT", new):
            for prefix in ("", "/old/place/"):
                for suffix in ("target/sdk/pin", "target/launcher/versions/native-123"):
                    self.assertEqual(dev.receipt_path(prefix + suffix), new / suffix)
            for outside in ("../target/file", "target/../private", "/tmp/file"):
                with self.assertRaises(RuntimeError):
                    dev.receipt_path(outside)

    def test_finder_metadata(self):
        status = "?? .DS_Store\n?? src/.DS_Store\n M .DS_Store\n?? src/code.rs"
        with patch.object(dev, "git", return_value=status):
            self.assertEqual(dev.mod_changes(dev.ROOT), [" M .DS_Store", "?? src/code.rs"])


class Workspace(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=dev.DEV)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def test_background_build_lifetime(self):
        # The initiating interpreter exits. Both the build and a grandchild must pause.
        child = "import time\nfor i in range(600):\n with open('ticks','ab') as f: f.write(b'.')\n time.sleep(.02)"
        worker = "import subprocess,sys; subprocess.run([sys.executable,'-B','-c',sys.argv[1]],check=True)"
        start = "import dev_job,sys,pathlib; dev_job.start(pathlib.Path(sys.argv[1]),sys.argv[2:])"
        python = [sys.executable, "-B", "-c"]
        ticks = self.root / "ticks"

        def ask(action):
            return dev_job.control(self.root, action)

        def until(condition):
            limit = time.monotonic() + 5
            while not condition():
                self.assertLess(time.monotonic(), limit)
                time.sleep(.02)

        subprocess.run([*python, start, self.root, *python, worker, child],
                       cwd=Path(dev.__file__).parent, check=True, timeout=8)
        try:
            until(lambda: ticks.exists() and ticks.stat().st_size > 1)
            with self.assertRaisesRegex(RuntimeError, "already active"):
                dev_job.start(self.root, [*python, "pass"])
            self.assertEqual(ask("pause"), "paused")
            time.sleep(.1)
            before = ticks.stat().st_size
            time.sleep(.16)
            self.assertEqual(ask("status"), "paused")
            self.assertEqual(ticks.stat().st_size, before)
            self.assertEqual(ask("resume"), "running")
            until(lambda: ticks.stat().st_size > before)
            self.assertEqual(ask("pause"), "paused")
        finally:
            ask("cancel")
            until(lambda: not (self.root / "build.sock").exists())
        self.assertEqual(ask("status"), "cancelled")
        with self.assertRaisesRegex(RuntimeError, "no active"):
            ask("resume")

    def test_isolation_and_incremental_staging(self):
        source, stage = self.root / "source", self.root / "stage"
        for name in ("Cargo.toml", "horizon-mod.toml", "src/lib.rs", "src/old.rs",
                     "target/secret", ".horizon/sdk/file", ".git/config", "build.hnmod", "assets/.DS_Store"):
            p = source / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(name)
        dev.stage_project(source, stage)
        stamp = (stage / "src/lib.rs").stat().st_mtime_ns
        digest = dev.source_digest(stage)
        (source / "src/old.rs").unlink()
        dev.stage_project(source, stage)
        self.assertNotEqual(dev.source_digest(stage), digest)
        self.assertEqual(stamp, (stage / "src/lib.rs").stat().st_mtime_ns)
        self.assertFalse((stage / "src/old.rs").exists())
        self.assertEqual(sorted(str(p.relative_to(stage)) for p in stage.rglob("*") if p.is_file()),
                         ["Cargo.toml", "horizon-mod.toml", "src/lib.rs"])
        (source / "src/link").symlink_to(source / ".git/config")
        with self.assertRaises(RuntimeError):
            dev.stage_project(source, stage)

    def test_incomplete_or_wrong_sdk_is_never_selected(self):
        pin = "f"*40
        exe = self.root / "bin/horizon-client"
        exe.parent.mkdir()
        exe.write_bytes(b"client")
        data = {"commit":pin, "target":dev.HOST, "side":"client", "profile":"release",
                "rustc":"release: "+dev.RUST, "game_features":["system-allocator"],
                "files":{"bin/horizon-client":hashlib.sha256(b"client").hexdigest()}}
        (self.root/"horizon-prebuilt.json").write_text(json.dumps(data))
        self.assertEqual(dev.sdk_identity(self.root, pin, deep=True), data)
        with self.assertRaises(RuntimeError):
            dev.sdk_identity(self.root, "e"*40)
        exe.write_bytes(b"changed")
        with self.assertRaises(RuntimeError):
            dev.sdk_identity(self.root, pin, deep=True)

    def test_metal_inputs_include_all_three_layers(self):
        mod = self.root / "metal_shaders"
        paths = ["upstream/shade/water.metal", "build.rs", "native/bridge.m",
                 "native/horizon_water.metal", "src/settings.rs", "shaders/metal_weather.wgsl"]
        for name in paths:
            (mod / name).parent.mkdir(parents=True, exist_ok=True)
            (mod / name).write_text(name)
        for name in paths:
            previous = dev.source_digest(mod)
            (mod / name).write_text("changed")
            self.assertNotEqual(dev.source_digest(mod), previous, name)
        (mod / "native/link").symlink_to(mod / "build.rs")
        with self.assertRaises(RuntimeError):
            dev.source_digest(mod)

    def test_shader_only_update_retains_full_set_and_hook(self):
        pin = "f"*40
        record = self.root / "products.json"
        other = {"id":"mcui", "source":"same"}
        old = {"id":"metal_shaders", "source":"before"}
        new = dict(old, source="after")
        hook = {"mod":"horizon_patch", "sha256":"hook"}
        rows = [hook, {"mod":"mcui", "sha256":"ui"}, {"mod":"metal_shaders", "sha256":"old"}]
        record.write_text(json.dumps(dict(horizon=pin, profile="optimized", sdk=str(self.root),
                                          rust=dev.RUST, mods=[other,old], libraries=rows, metal_mesh="glue")))
        updated = dict(rows[2], sha256="new")
        with patch.object(dev, "METAL_PROVIDER", True), patch.object(dev, "metal_mesh_digest", return_value="changed"):
            self.assertFalse(dev.refresh_metal(record, [other,new], pin, self.root, "optimized"))
        with patch.object(dev, "metal_mesh_digest", return_value="glue"), \
                patch.object(dev, "METAL_PROVIDER", True), patch.object(dev, "revision", return_value=pin), \
                patch.object(dev, "snapshot", side_effect=[other,new]), \
                patch.object(dev, "custom_entry", return_value=updated) as compile_mod:
            self.assertFalse(dev.refresh_metal(record, [dict(other, source="changed"),new],
                                               pin, self.root, "optimized"))
            self.assertTrue(dev.refresh_metal(record, [other,new], pin, self.root, "optimized"))
            compile_mod.assert_called_once_with("metal_shaders", pin, self.root, self.root)
        saved = dev.read(record)
        self.assertEqual(saved["libraries"], [hook,rows[1],updated])
        self.assertEqual(saved["mods"], [other,new])

    def test_partial_native_results_rejected(self):
        record = self.root/"versions/native-one/native-mods.json"
        record.parent.mkdir(parents=True)
        record.with_name(".installed").touch()
        data = {"base":"dev", "horizon":"revision", "profile":"optimized", "target":"client",
                "mods":[{"id":"one"}], "left_out":[{"id":"two"}]}
        record.write_text(json.dumps(data))
        with patch.object(dev,"LAUNCH",self.root):
            with self.assertRaises(RuntimeError):
                dev.native_product("dev","revision",["one"],"optimized","native-one")
            data["left_out"] = []
            record.write_text(json.dumps(data))
            with self.assertRaises(RuntimeError):
                dev.native_product("dev","revision",["one","two"],"optimized","native-one")
            self.assertEqual(dev.native_product("dev","revision",["one"],"optimized","native-one")[0], record.parent)

    def test_aliases_and_independent_repositories(self):
        self.assertEqual(dev.resolve(["chatheads", "chat_heads", "ipn"]), ["chat_heads", "ipn"])
        with self.assertRaises(RuntimeError):
            dev.resolve(["../../x"])
        self.assertEqual(len(dev.PROJECTS), len({project.split("/")[0] for project in dev.PROJECTS.values()}))

    def test_mod_command_never_compiles_an_sdk(self):
        # Exercise the actual build entry before any signing or Cargo calls.
        with patch.object(dev,"snapshot",return_value={}), patch.object(dev,"stage_native"), \
                patch.object(dev,"sdk_path",return_value=self.root/"missing"), \
                patch.object(dev,"command",side_effect=AssertionError("unexpected build")):
            with self.assertRaisesRegex(RuntimeError, "dev sdk"):
                dev.build_native(["mcui"],"a"*40,"optimized")

    def test_staging_tracks_the_checkout_across_fresh_source_copies(self):
        source = dev.ENGINE / "tools/prebuilt_game.py"
        import runpy
        command = runpy.run_path(str(source))["STAGE_TOOL"]
        fixed = sdk_build.staging_command(command, dev.ENGINE)
        i = fixed.index("--manifest-path")
        self.assertEqual(fixed[i+1],str(dev.ENGINE / "Cargo.toml"))
        self.assertLess(i, fixed.index("--"))
        self.assertEqual(fixed[:i] + fixed[i+2:],command)
        self.assertIn("--locked",fixed)

    def test_a_single_mod_cannot_replace_the_full_inventory(self):
        with patch.object(dev,"DEV",self.root):
            full = dev.product_folder("a"*40,"optimized",dev.NATIVE)
            subset = dev.product_folder("a"*40,"optimized",["mcui"])
            self.assertNotEqual(full, subset)
            self.assertEqual(full,dev.product_folder("a"*40,"optimized",list(reversed(dev.NATIVE))))

    def test_native_build_uses_reported_selection_even_if_another_is_newer(self):
        for key in ["native-exact", "native-other"]:
            folder=self.root/"versions"/key
            folder.mkdir(parents=True)
            (folder/".installed").touch()
            (folder/"native-mods.json").write_text(json.dumps({
                "base":"dev","horizon":"revision","profile":"optimized","target":"client",
                "mods":[{"id":"mcui"}],"left_out":[]}))
        with patch.object(dev,"LAUNCH",self.root):
            selected = dev.selected_version("native-exact built and selected for its instance.\n")
            directory,_=dev.native_product("dev","revision",["mcui"],"optimized",selected)
            self.assertEqual(directory.name,"native-exact")
            with self.assertRaises(RuntimeError):
                dev.selected_version("No matching build")


if __name__ == "__main__":
    unittest.main()
