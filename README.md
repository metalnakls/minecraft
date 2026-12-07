# Minecraft for Apple silicon

MCR Rust on the `rust` branch is the active Minecraft project. The Java launcher
is legacy. This branch owns the launcher and Pages installer. Rust 1.2 and 2.0 use
Horizon 8c402229 plus the local changes through b47e79e7e1. Rust 2.1 uses the same base with local changes through a3eeddf530. Rust 3.0 uses Horizon 305ac4f112 with Metal Shaders and support for Java Distant Horizons server terrain. The app identifier is tsmc.mcr. Java data stays in place.

## Launch and updates

main.swift applies a previously verified release before starting the game.
Updates.swift checks Pages once per 24 hours in a utility process that exits
with the game. It validates rust.sig with Minecraft’s existing Ed25519
public key and checks the GitHub archive digest before staging and again
before installing. Offline play does not depend on the feed. The first
installer trusts Pages over HTTPS. Bundle signatures remain ad hoc.
Set MCR_SIGN_UPDATE to Sparkle's sign_update when packaging.
Run Minecraft --verify-feed docs and check that modified manifests fail.

The launcher asks for a missing username and imports Java resources once.
Command or Option opens Horizon. Cache and staging exclusions use Foundation
on the named folder only. Never enumerate backup volumes inside the game.

Profile.swift merges settings per key and content per file against the last
release receipt. Changes to local files are overrides. A first import keeps
existing values. Java saves are linked, never shipped. Never open the same
world concurrently. The public docs/skins/index.txt lists lowercase username,
model and SHA-256. Both peers resolve the roster locally. Existing custom
skins and authenticated textures take precedence.

## App icon

`package.py` compiles `grass.icon` into `Assets.car` and sets
`CFBundleIconName` from the compiler output. The icon has separate light and
dark appearances. The original Creeper artwork remains in `minecraft.icon`.

## Build and test

Run package.py with the approved tag, excluded scratch root containing source
and build/fast, profile path, installed horizon-ctl and release directory.
The export excludes maps, credentials, private skins and third-party shaders.
Review pack redistribution rights and provide corresponding engine source
before publishing. Deploy the release before switching Pages to rust/docs.
Retain the Java appcast and historical installer paths.

In excluded scratch, run `swiftc Profile.swift Tests.swift -o "$scratch/check"`
then `"$scratch/check" "$scratch/tests"` with an empty test directory.
Use `sh docs/install.sh local "$scratch/Minecraft.app" docs/rust.txt "$zip"`
and test --check-profile with MCR_DATA_DIR and optional MCR_RESOURCES_DIR.

World rendering defaults to 50% on both axes with dynamic scaling off.
The HUD stays native. On Mac the engine selects automatic GUI scale and
remembers window mode locally. Never import or remove fullscreen preferences.

Use --features horizon-game/system-allocator --message-format=json for the
Mac client. Save Cargo output as artifacts.jsonl in scratch. package.py uses
that exact artifact set to compile native projects with src/entry.rs.
Profile.swift installs new mods on a release change. Keep native libraries
under the profile's native folder with expected hashes in the signed app.
Fresh Animations comes from the Java installation or the pinned Modrinth
download. Painted Pixels is imported only from an existing installation.

Use major.minor release tags only. A new Mac profile starts fullscreen. Battery Mode follows macOS Low Power Mode. HDR Auto requires XDR-class or reference headroom.
