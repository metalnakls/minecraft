"""Fast checks for the local workspace. No game, GitHub or launcher calls."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import dev


class Workspace(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=dev.DEV)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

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

    def test_partial_native_results_rejected(self):
        record = self.root/"versions/native-one/native-mods.json"
        record.parent.mkdir(parents=True)
        record.with_name(".installed").touch()
        data = {"base":"dev", "horizon":"revision", "profile":"optimized", "target":"client",
                "mods":[{"id":"one"}], "left_out":[{"id":"two"}]}
        record.write_text(json.dumps(data))
        with patch.object(dev,"LAUNCH",self.root):
            with self.assertRaises(RuntimeError):
                dev.native_product("dev","revision",["one"],"optimized")
            data["left_out"] = []
            record.write_text(json.dumps(data))
            with self.assertRaises(RuntimeError):
                dev.native_product("dev","revision",["one","two"],"optimized")
            self.assertEqual(dev.native_product("dev","revision",["one"],"optimized")[0], record.parent)

    def test_aliases_and_independent_repositories(self):
        self.assertEqual(dev.resolve(["chatheads", "chat_heads", "world_atlas"]), ["chat_heads", "world_atlas"])
        with self.assertRaises(RuntimeError):
            dev.resolve(["../../x"])
        self.assertEqual(len(dev.PROJECTS), len({project.split("/")[0] for project in dev.PROJECTS.values()}))


if __name__ == "__main__":
    unittest.main()
