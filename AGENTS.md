Develop MCR Rust on this branch. The Java launcher is legacy.
Read README.md before changing launch, packaging, defaults or Pages.
Read the icon section of README.md before changing the app icon.
Exclude scratch and caches from Time Machine before populating them.
Keep player identities, saves and machine-specific data out of releases.
Only explicitly approved public skin entries belong in docs/skins.
Keep native mods separate from the game. Never publish without approval.
Local macOS releases always use exactly two numeric components (`major.minor`), such as `1.2` and tag `rust-1.2`.

## Local workspace

Read the [system guide](README.md#local-development) before updating the engine, native packages or launcher. Maintain the independent mod repositories and the SDK cache. Keep developer builds and test profiles isolated from players. Use the launcher for release checks and MCUI for their in-game controls.

## Legacy Java integration

Limit `minecraftmetalshaders` (`minecraft-metal-shaders`) to rendering. Keep menus and controls in `MCUI`. The launcher repository `metalnakls/minecraft` (`lan-installer/launcher-repo`) owns the runtime, launcher, general input, app identity, icons and Command or Command–Shift shortcuts.

Keep mixins, builds, branches and PRs with the same owner. Verify behavior across integrations before moving any responsibility.

## Mod configuration

When porting or updating a mod, inventory its upstream settings. Register every
supported user-facing option with the current Horizon SDK, including localized
labels, defaults, ranges and choices. Wire changes into the running mod and the
same persisted values used by shortcuts. Verify the installed Config page,
change a value, check its effect and confirm it survives a restart. Document
file-only or server-owned controls and queue missing settings before calling
the port complete.
