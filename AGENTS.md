Develop MCR Rust on this branch. The Java launcher is legacy.

Read [queue.md](queue.md) before resuming MCR work. Keep it as the single development tracker. Update affected entries after changes, checks and installs.
Read README.md before changing launch, packaging, defaults or Pages.
Read the icon section of README.md before changing the app icon.
Exclude scratch and caches from Time Machine before populating them.
Keep player identities, saves and machine-specific data out of releases.
Only explicitly approved public skin entries belong in docs/skins.
Keep native mods separate from the game. Follow the MCR pushes rule below.
Local macOS releases always use exactly two numeric components (`major.minor`), such as `1.2` and tag `rust-1.2`.

## Local workspace

For every offscreen Minecraft run set `HORIZON_NO_AUDIO=1` in the game process environment before launch. This includes test clients and harnesses in every mod repository. Preserve system volume and player audio settings.

Use the existing main checkouts. Do not create another checkout unless explicitly requested. Once work is complete and verified merged, remove its temporary worktree and stale registration in the same task. Check for active users and unrelated changes first. Keep the primary checkout and its Git data intact.

Read the [system guide](README.md#local-development) before updating the engine, native packages or launcher. Maintain the independent mod repositories and the SDK cache. Keep developer builds and test profiles isolated from players. Use the launcher for release checks and MCUI for their in-game controls.

## Play Hosting

Prefer the CLI with API or SFTP. W authorizes the Codex side browser on Play Hosting to inspect the panel, wake the server and apply requested configuration changes. Existing approval requirements for restarts and migration still apply.

## Legacy Java integration

Limit `minecraftmetalshaders` (`minecraft-metal-shaders`) to rendering. Keep menus and controls in `MCUI`. The launcher repository `metalnakls/minecraft` (`minecraft/` in the workspace) owns the runtime, launcher, general input, app identity, icons and Command or Command–Shift shortcuts.

Keep mixins, builds, branches and PRs with the same owner. Verify behavior across integrations before moving any responsibility.

## Mod configuration

When porting or updating a mod, inventory its upstream settings. Register every
supported user-facing option with the current Horizon SDK, including localized
labels, defaults, ranges and choices. Wire changes into the running mod and the
same persisted values used by shortcuts. Verify the installed Config page,
change a value, check its effect and confirm it survives a restart. Document
file-only or server-owned controls and queue missing settings before calling
the port complete.

## MCR pushes

Commit scoped changes locally and automatically push fast-forward updates
to the existing matching branch on the verified metalnakls repository or
fork. This covers the launcher, Horizon, shaders and all mod repositories.
Review the entire outgoing range for private information. Verify the
authenticated account and live destination before pushing. Check the
remote tip afterward and confirm sync before ending each turn.
Honor explicit local holds. Keep work local if the destination is missing
or unclear, HEAD is detached, the branches diverge or a privacy check fails.
Report the affected repository. Never push to a third-party upstream or
force-push. Branch and repository creation, PRs, tags, Pages deployments
and releases require separate approval.
