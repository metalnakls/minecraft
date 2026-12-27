# Minecraft for Apple silicon

[Development queue](queue.md) covers upstream sync, mod status and verification.

MCR Rust on the `rust` branch is the active Minecraft project. The Java launcher
is legacy. This branch owns the launcher and Pages installer. Rust 1.2 and 2.0 use
Horizon 8c402229 plus the local changes through b47e79e7e1. Rust 2.1 uses the same base with local changes through a3eeddf530. Rust 3.0 uses Horizon 305ac4f112 with Metal Shaders and support for Java Distant Horizons server terrain. The app identifier is tsmc.mcr. Java data stays in place.

## Launch and updates

On Apple M1 and M2 machines the bootstrap uses the conventional terrain path when the setting is Auto. This avoids missing solid ground in Horizon issue #24141. Explicit pipeline choices and HORIZON_MESH_SHADER take precedence. Metal lighting and the saved graphics file are unchanged. Recheck the workaround after integrating upstream #25071.

On every online launch, Updates.swift checks stable two-component Rust tags
on GitHub Releases. It verifies the Ed25519 signature on rust.txt, downloads
the archive, then checks the digest, code signatures and native payload.
An older release can supply its signed metadata via Pages. Future releases
should attach rust.txt and rust.sig beside Minecraft-arm64.zip and keep Pages
in sync for old installations. The initial installer trusts Pages over HTTPS.

The MCUI mod receives a per-session status file in MCR_UPDATE_DIR. The worker reports checking, available, downloading and verifying before ready. A current version hides the control. A click
on the ready button requests a clean shutdown. The worker checks that the
game exited successfully, locks the profile, rechecks the signed bytes, swaps
the app and starts the installed version. Failed checks can be retried from
the game. Closing the game normally leaves a verified download staged.
No persistent agent is installed. Offline and isolated launches skip checks.

The launcher asks for a missing username and prepares resources once.
Resources.swift checks the prepared files with the signed app’s Horizon
preparer. Older installations can keep using a compatible resources folder.
New imports live in cache/game-assets by game version and preparer layout.
A signed update prepares its own assets before the Update button becomes
available. The installer checks them again before switching apps. Both
steps keep the running game and earlier installations usable. On a clean
Mac it downloads Mojang’s pinned client and asset index and verifies every required object. Matching local files are
reused read-only. An interrupted download resumes from verified objects on
the next launch. The native preparer assembles a staged folder and adds
sounds. Only a successful completeness check promotes it to the player
profile. The player’s Mac runs no Java tools.

At package time `horizon-prepare pack-facts` extracts the computed tables from
`target/dev/exporters/<game version>/resources`. Keep that trusted build input current
with the engine. Review the tables for distribution before publishing
(see Horizon’s `docs/prepare-without-java.md`). Do not bundle the game jars,
asset store, Java exporters or player files.
Command or Option opens Horizon. Cache and staging exclusions use Foundation
on the named folder only. Never enumerate backup volumes inside the game.

Profile.swift merges settings per key and content per file against the last
release receipt. Tutorial progress and dismissed prompts belong to the player and
are excluded from update defaults. Changes to local files are overrides. A first import keeps
existing values. The updater checks the merge before showing the update
button and the installer repeats it before swapping the app. A local native
code conflict stops the update. Exact previously shipped files omitted from
the 3.0 receipt are identified by their hashes in `profile-legacy.json`.
Java saves are linked, never shipped. Never open the same
world concurrently. Selecting the player on Home opens the native macOS PNG picker. MCUI
keeps up to 22 distinct appearances per profile. The sheet opens on the game
window and only the decoded appearance is saved. The launcher no longer
fetches or bundles the old username roster. MCUI can import the existing
local skin for that profile.

## App icon

`package.py` compiles `grass.icon` into `Assets.car` and sets
`CFBundleIconName` from the compiler output. Light keeps the original grass
block. Dark uses three SVG layers for modern Cobblestone on the same 8×8
grid. Clear and Tinted use the five highlight pixels in `Glass.svg`. macOS
supplies the glass edge. The original Creeper artwork remains in `minecraft.icon`.

## Build and test

From the workspace root build native libraries and WebAssembly packages with `./dev mods` and
`./dev wasm` after the initial setup described below. Then run
`python3 -B package.py "$tag" --stage-only --profile "$HOME/Library/Application Support/mcr"`
from the minecraft directory with the approved two-component tag. The local app lands
in `target/dev/package/stage/Minecraft.app` under the workspace root. The current installed profile
is checked read-only. No release, upload or Pages edit occurs.

For 8.0 run the full native and WebAssembly builds. Use `--release-dir`
with an empty destination instead of `--stage-only`. The public package must
match all selected checkouts in `RELEASE_MODS`. Update that set only after
reviewing changes to `dev.PROJECTS`. The signed app records checkout revisions
in `mod-revisions.json` and includes the runtime packages for first launch.
The installer needs no access to individual Git repositories. Local resource
packs stay on the player's Mac. Check the selection with
`python3 -B -m unittest test_package.Release`.
Review pack redistribution rights and provide corresponding engine source
before publishing. Deploy the release before switching Pages to rust/docs.
Retain the Java appcast and historical installer paths.

In excluded scratch, run `swiftc Profile.swift Tests.swift -o "$scratch/check"`
then `"$scratch/check" "$scratch/tests"` with an empty test directory.
Run `swiftc Profile.swift Resources.swift ResourceTests.swift -o "$scratch/resources-check"`
then `"$scratch/resources-check"` for offline input checks. For an explicit
network check pass the preparer binary, the staged app’s Resources/import,
an isolated writable cache root and `-` as four arguments. This downloads
about 500 MB when the cache is empty and checks the next launch offline.
Pass a Minecraft game directory instead of `-` to test local reuse.
Use `sh docs/install.sh local "$scratch/Minecraft.app" docs/rust.txt "$zip"`
and test --check-profile with MCR_DATA_DIR and optional MCR_RESOURCES_DIR.

World rendering defaults to 50% on both axes with dynamic scaling off.
The HUD stays native. On Mac the engine selects automatic GUI scale and
remembers window mode locally. Never import or remove fullscreen preferences.

The fixed client, runtime libraries and build identity come from the same
verified SDK. Packaging checks `products.json`, native library hashes, package
manifests and WebAssembly source receipts before signing. It never rebuilds
the engine. Profile.swift installs new mods on a release change. Keep native libraries
under the profile's native folder with expected hashes in the signed app.
Fresh Animations comes from the Java installation or the pinned Modrinth
download. Painted Pixels is imported only from an existing installation.

Use major.minor release tags only. A new Mac profile starts fullscreen. Battery Mode follows macOS Low Power Mode. HDR Auto requires XDR-class or reference headroom.


## Local development

### Native Metal mod

The 4.1 engine exposes a versioned renderer interface to `mods/metal_shaders`
on the `rust` branch of `minecraftmetalshaders`. Use the same SDK pin as
the other native mods. The mod supplies Metal libraries, WGSL, settings
definitions and pass state. The engine retains the existing property files,
GPU resources and command submission. Keep shader edits in the mod.

Build the SDK and full set once per engine revision. For shader edits use
`./dev mods`. With only Metal shader inputs changed the existing full receipt is
updated without rebuilding the engine, shared hook or other mods. A separate
`./dev mods metal_shaders` builds an isolated subset. Only a full receipt
can stage the complete app. Changes to the Metal mesh helpers or their
manifest rebuild the shared hook. Restage and sign the app to authorize the new
library hash. No shader code is loaded from unchecked profile files.

### Workspace

Use the main checkout for each repository. The engine owns its Git data
in `horizon/.git`. The launcher and packaging live in `minecraft/`.
The shader mod lives in `metal_shaders/` and is linked from `mods/`.
The launcher finds the workspace from its own location. Move the entire folder
as a unit including hidden Git data and symlinks.

Before an upstream update run `git -C horizon fetch --no-tags origin main` from
the workspace root. Review the actual tip and its game version. After merging
run `./dev doctor` and check that the engine includes the reviewed tip.
Doctor reports the last fetched origin/main offline. Before building the
SDK the launcher fetches main and stops if any merged commits are missing.
Review and merge them locally and update the native pins before retrying.
The rest of the build keeps that engine revision.
Review local changes with `git -C horizon diff --stat origin/main...HEAD`.
Use `git -C mods/mcui log` or `git -C mods/metal_shaders log` for mod history.
The historical imports in Horizon do not represent the current mod sources.

An explicit `MCR_WORKSPACE` overrides discovery. Product receipts resolve under the
current target directory. After a move run `./dev doctor --deep` before building.

Work directly from the mounted workspace root with the engine
at `horizon/`, this branch at `minecraft/`, and an independent Git checkout
under `mods/` for each port. The command `./dev` points to this branch's
`dev.py`. Use Python 3.11 or newer. Check backup coverage for the source and Git directories after a move. Keep `target/`, `horizon/.local/` and generated exporters
excluded from Time Machine. Leave build caches in place across sessions.

- `./dev build --background` runs sdk, tools, prepare, wasm and mods with a
  log at `target/dev/build.log`. Add `--background` to any one of these
  steps to run it alone. The job survives closing the terminal. No install
  or publish step runs. Use `./dev status`, `./dev pause`, `./dev resume`
  or `./dev cancel`. A paused build still holds its locks and memory. Keep
  the checkout and drive in place. After a reboot rerun the command to
  reuse completed work. An interrupted crate starts over.
- `./dev doctor` checks the compiler, repository roots, mod IDs, manifests,
  helper sources and SDK pins. Add `--deep` for a full SDK content check.
- `./dev tools` builds the companion tools and WebAssembly runtime with the
  project compiler at `target/launcher/rust/<version>-aarch64-apple-darwin`.
  It needs matching rust-src. The isolated Horizon launcher is under
  `target/tools/Horizon.app`. No system Rust or launcher settings are changed.
- `./dev prepare` refreshes the export bundle from the verified Java import
  in `horizon/.local/` and regenerates the computed tables when the preparer
  changes the output version. The initial import uses horizon-prepare with the
  player's 26.4.1 client, manifest and matching server JAR. Store computed resources in `target/dev/exporters/<game version>/resources` so each SDK uses matching tables.
- `./dev sdk` uses Horizon's prebuilt builder once per engine commit, Rust
  version and host. It checks every artifact before promoting the new SDK.
  A changed or incomplete build never replaces a working cache. Commit the
  engine before rebuilding and keep HEAD stable while it runs. The staging
  tool is built by Cargo from the clean checkout. It processes Horizon's
  fresh source copy, so repeated staging keeps the tool's compiled inputs.
- `./dev stage mcui` checks the mod's files and stages the minimal inputs.
  For a local engine, the launcher builds independent libraries from staged
  inputs. The local hook generator checks the original mixins against the
  pinned SDK and links their dispatch library in target/dev. Packaging verifies
  the receipt and ships the full manifests. Keep the SDK and hook caches.
  `./dev mods mcui` requires the matching cached SDK. It never starts an
  engine build or waits for an SDK build. Run `./dev sdk` explicitly after
  an engine change. Omit mod names to build the full native set. A subset
  has its own output receipt under `products/<commit>/optimized/sets`.
  The selected launcher version identifies the result even on a cache hit.
  The launcher emits one dynamic library per
  mod. Mods touching the same game function also need coordinated dispatch
  in libhorizon_patch.dylib. The client executable stays fixed. Spatial GUI
  supplies its own panel entry point.
- `./dev wasm ipn` rebuilds individual WebAssembly
  packages in isolated workspaces with a shared compilation cache. Only
  generated staging manifests change. Each checkout keeps its original
  pin until it has been explicitly updated.
- `python3 -B -m unittest test_dev test_package` checks staging, cache integrity,
  default changes, omitted packages and repository separation without a game window.

BetterF3, Mod Menu and the experimental Streams sampler stay outside the
native selection. Diorama and DHMaps are the only local map mods. Saved maps and waypoints stay outside the package.
Review permissions and distribution rights before selecting release inputs.
Living Horizon is included in 4.0.

Diorama lives in its own checkout under `mods/diorama`. Run `./dev mods diorama` for the native package. Both map packages ship in 4.0. Keep existing player overrides.

The hook compiler exposes installed mod IDs through `cfg(mcr_mod = "…")` for optional integrations. Show My World previews stay in the excluded local cache/panoramas folder. DHMaps uses M for the orbit view and Diorama uses K.

## Shader style reset

With Minecraft closed run `/Applications/Games/Minecraft.app/Contents/MacOS/Minecraft --reset-shader-style`
using the installed app path. To undo use `--restore-shader-style`. Both commands
apply only to the current profile. The launcher records the previous and new
values in the profile's private `.mcr-shader-style.json` before changing either
Metal properties file. Frame targets, resolution, quality presets, shadow
distance and resolution, reflection budgets and unknown keys stay local.
The profile test binary accepts `--style-only` for in-memory checks.

### Release 6 local integration

Run `./dev mods unbound_third_person mcui show_my_world` to check the camera and Home adapters.
M opens DHMaps and K opens Diorama by default. Click a pin in DHMaps to edit it in Diorama.
Country Roads takes priority at level load. With it disabled RoadWeaver supplies village roads.
Use a non-player world for old-chunk verification. Check the server registry before any Fabric rollout.
Veinminer uses authoritative Survival breaks and requires the appropriate tool. Test with ore on both sides of a protected boundary.
