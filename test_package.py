"""Offline checks for the boundary between mod products, app and player data."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import dev
import package


class Release(unittest.TestCase):
    def test_require_complete_workspace(self):
        package.check_release_mods(dev.NATIVE)
        for mod in dev.NATIVE:
            with self.assertRaisesRegex(RuntimeError, mod):
                package.check_release_mods(set(dev.NATIVE) - {mod})
        with patch.object(dev, "WASM", ()), self.assertRaisesRegex(RuntimeError, "ipn"):
            package.check_release_mods(dev.NATIVE)
        with self.assertRaisesRegex(RuntimeError, "unreviewed"):
            package.check_release_mods((*dev.NATIVE, "unreviewed"))


class AppIcon(unittest.TestCase):
    def test_artwork_is_separate_for_each_appearance(self):
        icon = package.HERE / "grass.icon"
        groups = dev.read(icon / "icon.json")["groups"]
        # Icon Composer can preview more groups than actool accepts.
        self.assertLessEqual(len(groups), 4)
        visible = {"light": set(), "dark": set(), "tinted": set()}
        for group in groups:
            for layer in group["layers"]:
                asset = icon / "Assets" / layer["image-name"]
                self.assertTrue(asset.is_file(), asset)
                hidden = {s.get("appearance"): s["value"] for s in layer.get("hidden-specializations", [])}
                default = hidden.get(None, layer.get("hidden", False))
                for appearance, artwork in visible.items():
                    if not hidden.get(appearance, default):
                        artwork.add(asset.name)
        self.assertEqual(visible["light"], {"Grass.png", "Dirt.png", "Stone.png"})
        self.assertEqual(visible["dark"], {"Cobblestone.svg", "Flecks.svg", "Recesses.svg"})
        self.assertEqual(visible["tinted"], {"Glass.svg"})


class Package(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir=dev.DEV)
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_settings_exclude_private_data_and_preserve_map_choices(self):
        player, defaults = self.root/"profile", self.root/"defaults"
        (player/"resourcepacks").mkdir(parents=True)
        for key in ["options.txt", "horizon-graphics.txt", "horizon-extras.txt", "horizon-mods.txt"]:
            dev.put(player/key, "")
        dev.put(player/"options.txt", "fullscreen:false\nlastServer:private\ntutorialStep:none\nskipMultiplayerWarning:true\njoinedFirstServer:true\nonboardAccessibility:false\nguiScale:6\n")
        dev.put(player/"horizon-graphics.txt", "resolutionScale:80\noverlay:fps\nhdr:on\n")
        dev.put(player/"horizon-mods.txt", "mod.mcui:false\nmod.personal:true\nmod.chunkmap:true\nmod.world_atlas:false\nmod.xaero_minimap:false\n")
        dev.put(player/"horizon-mods/personal.hmod", b"not managed")
        dev.put(player/"resourcepacks/Painted Pixels v6/pack.png", b"private")
        package.settings(player, defaults, {"dhmaps", "diorama", "mcui"})
        self.assertEqual((defaults/"options.txt").read_text(), "guiScale:0\n")
        self.assertEqual((defaults/"horizon-graphics.txt").read_text(), "resolutionScale:50\noverlay:off\nhdr:auto\n")
        self.assertEqual(set((defaults/"horizon-mods.txt").read_text().splitlines()),
                         {"mod.mcui:false","mod.diorama:true","mod.dhmaps:true"})
        self.assertFalse((defaults/"horizon-mods/personal.hmod").exists())
        self.assertFalse((defaults/"resourcepacks").exists())

    def test_default_and_mod_edits_invalidate_the_receipt(self):
        for name in ["native-mods.json", "profile-legacy.json", "defaults/options.txt", "defaults/native/a.dylib"]:
            dev.put(self.root/name,b"original")
        last=package.profile_revision(self.root,"pin")
        for name in ["defaults/options.txt", "defaults/native/a.dylib", "native-mods.json",
                     "import/research-lock.json", "import/horizon-prepare.json"]:
            dev.put(self.root/name,b"edited")
            current=package.profile_revision(self.root,"pin")
            self.assertNotEqual(last,current)
            last=current

    def test_wasm_bytes_must_match_the_reviewed_build(self):
        pin="a"*40
        output=self.root/".local/wasm/ipn/target/horizon-mod"
        artifact=output/"ipn.hmod"
        dev.put(artifact,b"original")
        record={"mod":{"id":"ipn"}, "horizon":pin, "rust":dev.RUST, "sha256":dev.sha(artifact)}
        dev.put(output/"ipn.json",json.dumps(record))
        with patch.object(dev,"ENGINE",self.root), patch.object(dev,"WASM",("ipn",)), \
                patch.object(dev,"snapshot",return_value={"id":"ipn"}):
            self.assertEqual(package.wasm_packages(pin,self.root/"defaults",False),["ipn"])
            self.assertIsNone(dev.wasm_artifact("ipn","b"*40))
            dev.put(artifact,b"other")
            with self.assertRaisesRegex(RuntimeError,"Stale"):
                package.wasm_packages(pin,self.root/"defaults",False)


if __name__ == "__main__":
    unittest.main()
