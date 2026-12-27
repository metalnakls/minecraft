# Minecraft development queue

Updated 2026-12-27 · launcher branch `rust`

## Release 8.0 · installed locally

- Assets · metalnakls · Installed 26.4.1 output 6 after the pre-swap check caught the layout change. Reused the verified cache and game files and filled the missing icons and language data. Previous assets retained. Verified the installed profile without developer overrides. A newer production release has not exercised the updater.
- Elytra centering · metalnakls · Queued for later. Center the additional Elytra slot and its item in the inventory at different GUI scales.
- Hotbar and trackpad · metalnakls · Review accidental and reversed hotbar scrolling, inertia and Shift on macOS. Consider hiding the Shift workaround after testing standard trackpad behavior.
- Controller camera · metalnakls · Queued. Review camera speed controls and the range of look sensitivity.
- Sleep HUD · metalnakls · Check whether the hotbar should be visible during sleep and compare the Rust client to vanilla.
- Sleep height warning · metalnakls · Investigate the intermittent 319 build height warning when using a bed. Record the targeted block, hand and packet order.
- Sugar cane · metalnakls · Queued. Check delayed breaking against instant breaking on local and hosted worlds. Compare acknowledgement timing, prediction and relevant server mods.
- Campfire HUD · metalnakls · In progress. Hide Healing Campfire regeneration in the top-right display only. Keep it in inventory. Preserve potion icons and other effects.
- Panorama FOV · metalnakls · Queued. Compare nonstandard fields of view including 84° with the default. Check Home, joining, gameplay and the return transition separately.
- Player settings · metalnakls · Restore the last known FOV, bindings and controller preferences after comparing earlier versions. Preserve player settings across asset refreshes and upgrades. Keep intentional changes.
- Distant Horizons coverage · metalnakls · Queued. Confirm active provider in the renderer. Selecting DH showed missing terrain and floating objects during rain. The built-in LOD path had been in use. Compare like-for-like and track fallbacks.
- Built-in LOD gaps · metalnakls · Queued separately. Reproduce holes along slopes and near the boundary with full terrain. Keep the unmerged LOD changes on hold.
- Frame generation brightness · metalnakls · Queued. Enabling interpolation washes out the image. Compare color conversion and exposure on real and generated frames with HDR and SDR.
- Metal frame generation · metalnakls · Queued. Evaluate native MetalFX frame interpolation on supported hardware with a fallback and measure latency.
- Inventory alternatives · metalnakls · Queued. Compare better-looking inventory mods with Rust support. Preserve existing sorting and key bindings.
- Offline player appearance · metalnakls · Investigate Living Horizon stand-ins missing custom skins and no longer walking. Check offline state separately from online MCUI relay.
- Home cards · metalnakls · In progress. Combine New World and Add Server into one stepped diagonal MCUI card. Expand the hovered side and center short rows including this card. Preserve keyboard navigation and the latest selection.
- PathSpeed transitions · metalnakls · Queued only. Ease into the existing bonus quickly. Hold it over brief dirt path gaps such as a single grass block. Ease back to normal after leaving the path. Compare other 26.4.1 path speed mods first. Then weigh configuration and a small patch.
- Combat through grass · metalnakls · [Swing Through Grass 1.1.0](https://modrinth.com/mod/swing-through-grass/version/QeMtauVx) passed on Fabric 26.4.1 with the staged Rust client. The hit through tall grass preserved both halves. Stone and distance blocked hits. Deploy only when empty. Skip a new backup as requested.
- Join preview · metalnakls · Joining showed a stale indoor capture before the outdoor arrival and a bright progress bar over the active HUD. Trace the capture location, resolution and transition through the first playable frame. Preserve the pixelated look.
- Startup · metalnakls · Reported unresponsive on first launch. About 35 seconds to the first loading frame including 4.9 seconds initializing the WebAssembly mod. Exact hang interval unknown. Proposed Home, hotbar and compact photo previews. Preserve responsiveness through the handoff. Waiting on design choice.
- Skin picker · metalnakls · Installed 0c766f1a929c over 3e0a24955ab5. MCUI 604f9af opens a PNG sheet in the game. The previous helper took 8.2 seconds and 2.2 seconds to request the panel. Signatures, payload and profile library hashes passed. W will try the picker.
- Tutorial and warnings · metalnakls · Installed 0c766f1a929c. Finished the tutorial under the profile lock. Update defaults exclude tutorial progress, multiplayer warnings, first server and accessibility onboarding. Tested migration from older receipts and confirmed the four settings remained intact after install.
- Independent builds · metalnakls · Implemented ./dev build --background with pause, resume, status and cancel. Verified after parent exit and with real SDK compilation. Cargo and both rustc processes stopped using CPU and resumed with unchanged PIDs. SDK builds fetch main and reject a stale checkout. The full build now refreshes exporter classes and regenerates computed tables on layout changes. Verified 5 to 6.
- 8.0 after relaunch · metalnakls · Installed af9a04bf3cc0 over 0c766f1a929c. Merged 122 commits since dc8643a492 through 6ba836b497 at SDK build start. Engine 2f3b34adde preserves the Metal hand format across HDR swaps. Fixed stale fixtures and a readback borrow. MCUI 57638a2 handles input before platform dispatch and uses the new server edit API. Elytra Slot 4028bf8 passes the item table directly. Living Horizon 2c056ba keeps held items on full models. Verified 141 hooks across 98 targets, 29 native mods plus IPN and all 31 installed library digests. LOD PRs remain on hold.
- Horizon sync · metalnakls · Merged the full 26.4.1 main tip dc8643a492 in 6d611b4942. The prior pin omitted 2356 commits after the version change. Doctor and SDK now compare with the last fetch. Reviewed 141 hooks across 98 targets. Updated Unbound for Replay Studio removal and Pet Respawn for the moved sleep method. All 98 targets resolved. Living Horizon’s settings replacement matched the original function. Integrated [faster API generation #28778](https://github.com/horizon-rust/horizon/pull/28778) and [renderer recovery #29375](https://github.com/horizon-rust/horizon/pull/29375). cbb159e2ea protects late pipeline setup and keeps the previous GUI state until success. API check and hook generator passed. All 29 native pins updated.
- Metal integration · metalnakls · ea0e99c22a restricts fast far draws to full packed records and skips empty draw counts. Keep the compact path separate in comparisons. Removed the extra Apple chip check after #25071. Auto selected MDI on M1 Pro and rendered terrain. Metal 2cc8f3dd reads packed UVs, light alpha and fog after #25685. Only the Metal library changed on rebuild. Verified rain in game. Check standalone file-backed shader transitions after #29606.
- Metal shadows · metalnakls · d1eecb07b9 draws dynamic and retained casters once per map. The main map stores terrain before drawing entities and uses the actual Metal projection for cache checks. The near cascade tracks the eye. Unused Metal shadow attachments now use 1×1 textures. The GPU cache miss and hit test passed with a moving caster. No setting change.
- Metal water · metalnakls · a3c498b2ae uses submitted fluid geometry for water, waterfalls and distant tiles. Dropped the CPU plane scan and duplicate bind update. Dry frames skip water copies, 19 bakes and three SSR depth passes. Verified water on and off in the same glass basin. At 3024×1964 and 50% scale the median of three 4 s GPU medians changed from 6.62 to 5.31 ms dry and 9.81 to 9.69 ms wet across the whole update. Dry runs hit the 120 FPS cap.
- Metal clouds · metalnakls · Reviewed. Volumetric clouds replace the stock mesh. Keep the directional dome for offscreen water reflections. Terrain and entities use different lighting shaders. The Metal post pass suppresses the engine tone curve on success.
- Sprint · metalnakls · Installed a98a13943e to track the server sprint flag with the client send baseline. [Horizon #5935](https://github.com/horizon-rust/horizon/issues/5935) covers the delayed flag. [#5938](https://github.com/horizon-rust/horizon/pull/5938) covered server prediction. On flat stone at 170 ms round trip the previous rapid restart loop flipped sprint 16 times in two seconds. Six timed holds with and without key repeat stayed stable after the first ten ticks. Double taps had no FOV dips. Rapid stop and restart can still show an initial correction.
- Copy · metalnakls · Queued. Rewrite launcher, update and game errors in W’s lowercase style. Say what happened and give the exact next step. Keep “wrong assets” and “assets version is wrong” as the asset titles.
- Local saves · metalnakls · The profile’s saves link has no target at the old Java location. Check the intended location with W before changing any links. Leave the worlds in place.

- 8.0 mob deaths · metalnakls · Living Horizon 710bfaf drops both copies and ignores stale reports for a departed mob. Signed stage 5803c3a33801 passed payload verification. On isolated Fabric 26.4.1 with Living Horizon 0.23.0 the previous client still drew a pig at 4.48 s after death. The new client kept the animation and showed no copy in eight frames after removal through 6.86 s. Player deaths unverified. See [524](https://github.com/MC-Skin-Creator/living-horizon/issues/524) and [548](https://github.com/MC-Skin-Creator/living-horizon/pull/548).
- 8.0 gameplay · metalnakls · Installed 5803c3a33801 over a6868202d686 under the profile lock. Verified signatures and payload before and after install. All 29 native mods plus IPN matched the profile. V switched Creative to Survival and back in the isolated world. On One the previous test client skipped the optional pack. Both inventory channels worked. The wing swap kept chest armor and both anvil previews matched the isolated Fabric test.
- 8.0 travel · metalnakls · The installed Rust client rode four curves and part of the next lap on isolated Fabric with no disconnect or decode errors. The same 2.5-second walk covered 10.53 blocks on stone and 16.12 on path. Two anvil damage and two repair actions retained facing and consumed two ingots with no obsidian loss. The server owns all three rules. See Play Hosting below. Icy mountain regeneration stays last and must protect the stronghold.
- 8.0 camera · metalnakls · Installed e89c09c7a77c over 5803c3a33801. Verified signatures, payload and 29 native mods plus IPN. Unbound 23abdb9 smooths grounded climbs in first and third person before camera collision. On matched 60 fps climbs a fixed edge moved backward on 2 frames instead of 17 over frames 36–104. Descent and a six-block climb with test step height 1.0 reached the expected heights. Restored 0.6.
- 8.0 rendering · metalnakls · Metal 8d690839 improves diagonal texture filtering and roof transitions. Surface probe passed. Checked rider contact and labels in the isolated build. Verify indoor labels and repeat packed and full far terrain on a route with matching frame limits and resident geometry. The first samples were not comparable.

- 2026-12-27 · Baseline 7631a66bbda2 passed the 37-mod hosted login and clean exit before adding three native mods. Horizon and seven client mods remain local only. Pet Respawn, Strong Leads and Free Name Tags have no owned remote.
- Companion · Staged 7631a66bbda2 passed Fabric 26.4.1 r8 on loopback and One. All three rules registered. Keep Xaero register_minimap_status_effects=false and register_status_effects=false. Rust rejects mob_effect registry sync. Check saved pets without changing the rules.
- Updater · metalnakls · W requested a full update test later in a separate checkout. Use a separate app and profile and a signed newer build. Exercise detection, download, asset preparation, verification, installation and relaunch. Check settings and dismissed prompts and recovery after failure. Earlier checks reached Current on the live feed and simulated installation. Keep the installed game and public feed untouched.

- 2026-12-27 · Signed app 351f342ade3e replaced 123bf4ffdfb6 under exclusive lock. Verified payload before and after swap. Muted isolated launch reached the first frame with prepared resources. Old test-only chunkmap was refused. No public release.
1. Loading · metalnakls · Installed b368ba23eb95 over a5ab4b6df2c9 under the profile lock. Verified signatures, payload, 29 native mods, patch and IPN. Show My World e8ee099 keeps a generated panorama in memory on first visit and retries incomplete captures. Muted Fabric joins showed the first-visit landscape through the optional pack reload and then the destination’s own preview on rejoin through Loading terrain. The disposable server and pack host were stopped and the original fixture settings restored.
2. Minecraft 26.4.1 · Installed 5803c3a33801 showed edge-to-edge End poetry and visible F3 and Diorama controls offscreen. Physical notch check pending.
3. Installed 29 native mods plus IPN with Metal Shaders 8d690839 and Spatial GUI 0.1.4. DH native upstream 53e116b already included. See Play Hosting migration below.
- Spatial GUI · metalnakls · W dropped the 0.1.5 update. Leave installed 0.1.4 in place.
4. Elytra Slot 0.4.1 · metalnakls · On installed 5803c3a33801 a local Survival flight with a chestplate spent two durability points. Mending restored both and seven of eight XP remained. Four Unbreaking III flights spent one point total. Isolated Fabric swaps previously survived reconnect.
5. On e89c09c7a77c a second player saw the armor toggle hide the worn helmet and chestplate without unequipping either. Connected glass retained outside edges on blocks and panes with the Continuity packs enabled.
6. Manual verification · W will handle the outstanding gameplay and visual checks. Keep the isolated test account fall as a test observation only. No regular player report.
- Skins on Home · metalnakls · Installed a5ab4b6df2c9 over e89c09c7a77c. Verified signatures, payload, 29 native mods plus IPN. MCUI 8bae70e and launcher 2eaedade add the unlabeled Home player and local PNG picker. History keeps 22 unique decoded skins per profile. Scroll, three right-clicks and a full restart retained the right image. Auto, Classic and Slim sit below Show Armor. The installed app restored Slim. Physical trackpad and native panel interaction remain manual.
- Multiplayer skins · metalnakls · Tested the private mcui 1.0.0 relay on Fabric with two muted 8.0 clients. mcui:skin_v1 delivered different images and arm models in both directions on join, late join and rejoin. One was empty and offline. Verified 6,127 files in a fresh backup before uploading the single tested jar. SHA-256 readback matched. Started once. One loaded 42/42 mods including mcui with no startup errors. No live login.
- Armor visibility · metalnakls · Passed with a helmet and a chestplate worn on separate clients. Both Show Armor switches changed independently without removing equipment. Living Horizon fc51221 retained the correct skins and both armor settings at 160 blocks with no nearby player entities in either client. Confirmed the reverse visibility change at that distance.
- DHMaps · metalnakls · Installed DHMaps d918a2b and Diorama 44ec2a6. Retain the full 17 × 17 shared window and keep shared surfaces until the live mesh is ready. Four coverage and handoff-related cache checks passed. Opened the map on isolated Fabric with the player at Y 224 and saw the island surface. The original server forest and biome colors remain unverified.

## Release 7.0 · installed locally

- 2026-12-20 · Installed and verified signed revision 123bf4ffdfb6 over 42d1e0ec2190. Show My World 846cda9 selects the panorama on connection and keeps the normal connection HUD during server pack reload. Reproduced the logo on the previous build. Nine tests passed and 14 muted offscreen frames from two loopback joins showed the cached or first-visit panorama with no logo. The pack completed on both runs. Check a hosted join through terrain entry.

- 2026-12-20 · Installed signed revision f176c06536ba over e28cfebee312. Verified payload, signature and removal of the local shader toggle binding. Includes horse orbit, per-server chat warning and server pin recovery. Verify mounted free look and repeated joins. LAN reopening is remembered per world.
- 2026-12-20 · Installed signed revision b319e75b3dc8 over f176c06536ba. Verified SDK 8cc78c2d5e, all 25 native packages, IPN, signature and installed payload. The packaged client negotiated the common play channel in a loopback configuration test. Server recovery confirmed. Check server edits. Nine panorama, six camera and eight map tests passed.
- 2026-12-20 · Installed signed 7.0 revision 42d1e0ec2190. Verified 25 native mods and IPN. Two launcher and seven camera tests passed. In offscreen MapTest the spyglass showed unobstructed terrain on foot and while riding. A stone block directly behind the mounted player hid the local model. Removing it restored rear view.
- 2026-12-20 · Silent offscreen runs required in the shared workspace instructions. Verified the muted client log on MapTest.

Installed 2026-12-20 after clean exit under the exclusive profile lock. Verified both versions before the swap and the installed signature and payload afterward. Profile revision 5fd18afa3930 → e28cfebee312. First play on the installed build and visual comparison of horse and zombie armor remain pending. No public release.

1. DHMaps · primary map on M. The 1.7.2 Fabric reference, Rust camera roll change and local shared terrain adapter are separate revisions. The dedicated Diorama channel supplies missing surface tiles around the orbit center for drawing and picking. Live chunks take precedence. Terrain uses daylight and plains tint pending biome fidelity checks. Server operator pins are world-owned. Local storage rejects direct regular multiplayer edits. Death markers stay local and legacy imports require confirmation. Three geometry and thirteen map tests passed. Signed stage verified with 25 native mods and IPN. M opened and closed the map offscreen. Verify on a compatible dedicated server, including restart persistence, panning and live terrain takeover. Drawing tools are out of scope.
2. Continuity · pack emission, custom layer routing and manual glass culling connected. Six glass tests passed. Verify with a resource pack. Diorama safe area and F3 fixes built. Ten protocol, editor and coordinate tests passed. Offscreen MapTest confirmed F3 disappears on K and returns on close. Verify physical notch alignment.
3. Upstream · rechecked 16 tracked branches. Spatial GUI now uses upstream 0.1.2 metadata with the newer SDK. Eight crosshair tests passed including fire charge and inventory visibility. IPN 2.3.9 adds 26.4 support only. Horizon main still pins 26.3. Keep distant terrain shimmer queued pending an upstream fix.
4. Verify settings after restart and multiplayer behavior including Hide Armor, shared map state and mount placement.


- Engine · rebased the engine-only changes on d444f57319. The client and renderer check passed. The previous tip remains recoverable locally. SDK bf464bba60 passed deep verification. All 25 native packages built with the combined hooks. The unpatched compiler built from the upstream pin. IPN built and passed verification. Signed stage passed payload checks. Both isolated players joined the same loopback world and closed cleanly. The legacy profiles contained extra mods. Verify gameplay against the clean release selection. Local install superseded by 7.0.
- Mounts · Verified mounted orbit and horse spyglass zoom and return. Horse and zombie armor aligned at rest. Check moving armor. On isolated Fabric 26.4.1 with 41 mods both installed 8.0 clients boarded normally and kept separate positions in flight. With a pig and sheep both saw four seats 2.40 blocks apart and 3.40 across. Horizon [9569](https://github.com/horizon-rust/horizon/issues/9569) closed with [9589](https://github.com/horizon-rust/horizon/pull/9589).
- Rust LAN seating · metalnakls · Deferred. Clients draw separate seats but the integrated LAN host reported both players on the front point with normal boarding and /ride. Check live distance on the host and compare Game::position_rider with the acting passenger’s boarding order on the next SDK pass. No rebuild needed for Fabric.
- Shaders · standalone shader source updated through 15ec1a40 with wgpu 31.0.1. Shader owner verified the published rust branch and Metal probes. Added the CORTAO notice. Native linkage passed. Compare in-world rendering.
- Launcher and menus · Java-free resource preparation passed a fresh fetch and offline reuse. Download progress and retry handling passed focused checks. Gray cards and shared panorama changes passed layout and menu tests. Live verification remains open for all four below.

Distribution · use metalnakls/minecraft on rust for the launcher and release assets. The 6.0 release included separate Horizon and mod source archives. The engine checkout tracks horizon-rust/horizon for upstream reads only. Do not push local engine changes there.

- MCUI · da8f33c. Discovered LAN worlds appear after the most recent card using the built-in scanner. Respect multiplayer availability and the warning gate. LAN cards have no edit or delete actions. Legacy list destinations return to Home. Nine layout tests passed. Rebuilt and verified signed 7.0 stage. Offscreen Cancel from Edit World and Add Server both reached Home. Verify discovery on a real LAN and disconnect navigation. Loopback mode suppresses announcements.

## Workspace maintenance · 2026-12-13

- Skin lookup · metalnakls · The launcher disables the legacy shared roster. A fallback in the engine still searches resolved players when that roster is empty. Review removal without losing the one-time local picker import or live MCUI sharing.

- Launcher owner · local portability complete. Launcher, MCUI and shader repositories now travel with the workspace. Retired old installer outputs and engine build caches. Preserved unpushed launcher edits in Git. Kept the shared SDK and native tools. Relative links and product receipts support relocation. Verified the SDK, 25 mod repositories and two portability tests. External move complete. Verified all files and Git checkouts and repeated SDK and mod checks directly on the mounted workspace. Use the external workspace exclusively without a home-directory alias. Automatic fast-forward sync applies to existing owned branches after privacy checks.
- Launcher owner · complete. Cleared 31 old native builds and six superseded engine cache sets. All 24 native mods target the verified 708857853d SDK. Retired four Codex engine worktrees after preserving their history locally. Moved the active Rust shader checkout beside Horizon and verified the mod link, source digest and offline Cargo metadata. Retired the remaining detached worktrees and consolidated Horizon into one primary checkout at 708857853d. Preserved committed history locally. Verified the SDK and all 25 mods after consolidation.

## Install report and gameplay requests · 2026-12-13

- **Launcher owner · 6.0 published.** GitHub release assets verified against the signed package. Check propagation of the Pages feed separately.
- **Creepers · 2026-12-13.** JJ’s exact Vanilla Tweaks Anti Creeper Grief 1.1.18 pack sets ExplosionRadius to zero as accepted. Hash verified in six local 26.3 saves. Older formats unchanged. Verified on Play Hosting in One. Enabled after one verified save and restart on Play Hosting. Local gameplay check pending.
- **Pet survival · local worlds and Play Hosting.** Rust 79f1918 left a named wolf pending while a nearby hostile blocked sleep. On successful sleep it returned once with the original UUID, owner and name. Fabric restart, multiple pets, immediate sleep, other-owner and equipment checks passed. Keep permanent invulnerability off.
- **Anvil wear.** Keep the ordinary 12% chance in Survival with Anvil Restoration.
- **Name tags.** Free Name Tags 0f0accf passed pickup at zero XP on the installed local host and isolated Fabric. Iron axe renames still cost one level and could not be taken at zero XP. Both prices confirmed on the hosted server without taking the outputs.
- **Leashes · 2026-12-27.** [Strong Leads](https://modrinth.com/mod/strong-leads) passed on isolated Fabric. In the installed client Rust d668863 moved a leashed pig to a safe block near its holder after an 18-block move. A fence tie and deliberate release both kept the pig in place.

## Release 6 · 2026-12-13

1. Unbound Third Person · priority. Local port c549221. Camera-relative steering, orbit, five presets, mount and flight handling, interaction alignment and zoom. Two SDK tests passed. Check movement, F5, collision, profile persistence and MCUI mount handoff in game. Transparent collision overrides and Java shortcut parity remain open.
2. MCUI 7e75097 releases the mouse on Command-comma. MCUI 5d35cd7 refreshes the hidden cursor after switching apps and uncovering a Space. Two simulated checks passed. Verify the combined build and both transitions in game.
3. Show My World b8b0c07 captures 2048 × 1024 previews and seeds missing server captures during play. MCUI 9c17848 enlarges server images. Eight preview tests and six layout tests passed. Check quick disconnect, revisit and restart with two servers.
4. Country Roads b50f484 with RoadWeaver fallback bec2867. Automatic Overworld generation and old-chunk survey. Skip lived-in chunks and detected construction. Test on a non-player world first. Verify local stake, road continuity and old-chunk performance. Fabric stake block entity and registry mapping remain unverified. No hosted changes.
5. Veinminer 770f2db is server-only. Local Survival breaks automatically traverse connected matching ore with a suitable tool. Cap of 64 including the initial block. Three tests passed. Check durability, drops, claims and unmodified multiplayer.
6. DHMaps 5c515da defaults to M. Diorama 7b24749 defaults to K. Click a local pin to open the existing editor with Save and Delete. Four projection and sky tests passed. Distant Horizons 344bb8b preserves opaque face flags. Compare the same hillside in game. The orbit camera uses only the loaded dimension. No cross-dimension preview.
7. Single-click Home launch · MCUI 9c17848 installed for worlds. MCUI a5f2e7e removes the second click for saved servers. Seven layout tests passed. Standalone build verified. Combined cursor build paused before installation. Check first click on an unselected server, Edit, Delete, arrow navigation and locked saves in game.

Integration owner · 2026-12-13. SDK 708857853d reused. All 24 native mods linked with 89 injections. IPN receipt verified. Signed local 6.0 stage passed existing and absent profile preflight with all 25 mods. 32 focused SDK tests plus six MCUI layout tests and the release selection test passed. Live checks above remain open. Installed local 6.0 via locked swap from 5.0 revision `588b12facb08` to `6d61a66d0a95`. Carried forward Metal `6eca196` via shader-only refresh. Verified both app signatures, installed payload, icon catalog and IPN. Released the installed 6.0 binaries including Metal e6588b4 with verified revisions for all 25 mods and local resource packs excluded.

**Server-side harvesting.** Play Hosting owner verified RightClickHarvest 4.7.2 and JamLib 2.3.3 against the published checksums. World saved. One approved restart completed. Both mods loaded and a player reconnected. Crop behavior still needs a live check. No client mod required on Play Hosting.

## 7.0 · launcher verification

- **Update stalls at 0% · launcher and MCUI · implemented pending live checks 2026-12-19.** Reported during the 6.0 rollout. Download stays at 0% and clicking Update briefly shows “Unavailable”. Reproduce on the installed updater. Trace the first received byte, progress reports and UI state through failure and retry. Distinguish a stalled transfer from stale progress. Test slow starts and interrupted downloads. Verify progress advances, a retry clears stale errors and the verified update installs after a clean exit.

- **Java-free first launch · launcher owner · implemented pending live checks 2026-12-19.** Remove the hard stop in prepare.sh when the local 26.3 client JAR is missing. Reuse verified resources when available. Otherwise download the required client and server files, libraries and assets from official sources using the pinned manifest and verify their hashes. Replace the Java-dependent resource preparation step. Do not require Minecraft J or download, bundle or run a JVM, java, javac or other Java tools on the player’s Mac. Verify this during setup and gameplay. Show progress and allow retry after interruption. Preserve existing profiles and saves. Verify the public installer reaches Home and opens a world on a clean Mac with no Minecraft J, Java or cached resources. Confirm the next launch works offline without downloading again.

- MCUI owner · carry over single-click server launch and cursor recovery after app and Space switches. Both changes are in source only. Build and verify the combined fixes in the client. Keep the unfinished camera experiment paused.

## 7.0 · gameplay and menus

- **Shared menu panorama · Show My World and MCUI · implemented pending live checks 2026-12-19.** Options shows the stock cave after Home displays the selected world or server. MCUI currently draws the preview directly on Home. Let Show My World supply the active preview to the shared menu panorama renderer. Every existing and future panorama surface should inherit it without per-screen overrides. Use the stock fallback only when the mod is disabled or no preview is available. Preserve live gameplay backgrounds. Verify Home → Options → nested menus → Home and audit all other panorama surfaces. Repeat after changing worlds and servers and restarting. Check for flashes of the old panorama.

- **Home Polaroid cards · MCUI · implemented pending live checks 2026-12-19.** Keep the Polaroid layout. Center the full server icon at its original aspect ratio inside the preview without cropping or stretching. A square icon stays square with equal space on both sides. Keep the player count and connection badge legible. Replace the bright white card stock on worlds, servers, New World and Add Server with a softer gray. Try the button gray first. Check caption contrast and hover and selection states.

Unbound Third Person · all ten bindings and the collision option are in source. Test mounted behavior on the new SDK.

Viper Tree Feller · local Survival port. Three planner tests passed. Nether stems and advanced falling modes were scope notes from the port and are outside the requested work.

Upstream review · checked 16 default branches. Spatial GUI has metadata changes for an older engine. Metal changes integrated. No blanket Java feature parity claimed.

See the shared map verification plan below. Keep death markers local.

## Backlog · unscheduled

- Dolby Atmos · metalnakls · Queued for investigation. Start from Horizon’s positional sound sources and [Directional Audio #24084](https://github.com/horizon-rust/horizon/pull/24084). That path mixes stereo headphone output. Check supported macOS spatial output and avoid applying two headphone filters. Keep stereo fallback.
- Distant terrain · metalnakls · On hold by request. Watch [3D LOD planning #27632](https://github.com/horizon-rust/horizon/pull/27632) and [target pixel detail #27640](https://github.com/horizon-rust/horizon/pull/27640) for fixes to close terrain detail and replanning after base FOV changes. Do not apply either to 8.0.

BlockRunner stays disabled after the login failure. PathSpeed is the selected replacement. MCUI owns the quick mode switch.

### Candidates · no installation selected

- 2026-12-27 · 26.4.1 server candidates include [PathSpeed](https://modrinth.com/mod/pathspeed), [Anvil Restoration](https://modrinth.com/mod/anvil-restoration) for ingot repairs and [Name Tag Tweaks](https://modrinth.com/mod/name-tag-tweaks) for command naming. Verify XP cost and permissions. [Smooth Minecarts](https://modrinth.com/mod/smooth-minecarts) lists 26.4 and requires experimental minecart improvements. No exact owner-sleep pet revival or compatible Strong Leads and Better Gamemode builds confirmed. Keep existing rules.

Respawnable Pets requires a client and per-pet activation. Name Tag Upgrade requires a client. Strong Leads is already installed on the server. Anvils Don’t Break removes wear entirely. Keep the existing 12% until a selection is made.

This file owns the project queue. Update it in place at each handoff. Record the source revision, installed revision, evidence and next check separately. Git preserves earlier states. Keep private captures, player details and machine logs out of the repo.

## Details and 5.0 history

**5.0 scope.** The local ad hoc signed app passed deep signature verification and offline payload checks with existing and absent profile paths. Verified the compiled grass icon catalog and bundled IPN hash. Installed via locked bundle swap on 2026-12-12. Both signatures and installed payload verified. Published [5.0](https://github.com/metalnakls/minecraft/releases/tag/rust-5.0) at `095514b4` with 22 mods. Pages feed `0d8a0410` verified live alongside the installer. Download SHA-256 `f88775fa6667d8aa1216b83770f9f6fea6462078df0142e1abaee98c66e82bcd` matches the signed manifest accepted by 4.0. Live gameplay and upgrade checks remain pending. Shift is first. Validate existing features. Use the current priorities above. Do not hold 5.0 for those items.

**5.0 verification · Shift on macOS.** Input owner. W reported crouching worked with Shift+Option but not reliably with Shift alone. The local Karabiner double-tap Caps Lock rule used lazy Shift. All four mappings now exclude Minecraft. Configuration validation and reload passed. The previous 4.0 lacked engine repair `40f88113d1`. Main `708857853d` includes it. Keep this open until physical input passes. Test Shift alone while still and moving, release, rapid repeats, Shift+Option, Command and focus changes. Cover hold and toggle modes without breaking double-tap sprint. Synthetic key input cannot establish Karabiner behavior.

- **Quick Survival ↔ Creative switcher mod · backlog.** Queued 2026-12-12. Switch directly between the two modes when permitted. Verify singleplayer and multiplayer. Reflect the server-confirmed mode and handle denied requests.

- **[Country Roads](https://www.curseforge.com/minecraft/mc-mods/country-roads) · release 6.** Independent Rust implementation using the MIT village planner. Fifteen SDK tests passed. Existing chunks use the same routes as generation. On load skip high inhabited time and survey for nearby construction. Natural materials alone cannot identify every build. Confirm a fresh generated road and an older chunk boundary before rollout.

- **Server visuals on Home · release 6.** Increase panorama detail beyond the current 1024 × 512 capture and make the tiny server icons larger. Check source image limits and rendered size at Retina scale. Preserve existing previews and measure cache cost.

- **Show My World and MCUI · release 6.** A multiplayer server on Home keeps showing the default panorama. Trace capture on pause and disconnect through the cache write and server selection key. Verify the same preview after reopening Home and after restart. Compare two servers and a local world.

- **Standalone Metal shader mod · refactor complete · 5.0 validation pending.** Renderer owner · 2026-12-12. Interface `b5da47e0db` integrated on main through `708857853d`. Use the coordinated 5.0 SDK rebuild. Keep the canceled engine port excluded.
  - Mod `metal_shaders` on `minecraftmetalshaders` branch `rust` at `5f28ca7` targets `708857853d`. It includes upstream snapshot `387fe19` plus separate integration and fixes. Launcher `90c54fcb` adds the custom native build, signed packaging and a path to rebuild only the mod when its inputs change. The mod branch remains local. The binary shipped with 5.0.
  - Passed 8 unit and 10 offscreen GPU tests on the updated engine frame layout. 11 launcher and packaging tests passed. A native probe registered 71 options on 10 pages and rendered a sky LUT twice across a shader-only change. The probe used a separate contract library with cached 4.0 SDK dependencies. All 42 comparison files including the probe, contract, engine, SDK metadata, shared hook and other native libraries retained their hashes.
  - 5.0 SDK and signed bundle verified with all 22 mods. Integration owner to verify live client and renderer behavior, missing and disabled provider fallback, live shader selection and persistence. Use the existing Metal settings page. Inventory remaining upstream settings and PTGI separately. Superseded locally by 6.0.
- **Waterfall sides and multiplayer rain · installed locally on 6.0.** Renderer · 2026-12-13. Metal `3407b86` runs the neutral drop helper before remote particle admission. Confirmed both generated calls and compiled 90 injections against SDK `708857853d`. Metal `bd0e812` limits absorption to an approximate one-block waterfall sheet and separates wave refraction from geometric thickness. Offscreen Metal test failed before and passed after with opaque walls at 12 and 48 blocks. Ordinary water retains depth response. Signed local revision `68513dae7727` passed payload verification. Replaced `6d61a66d0a95` under the profile lock and verified installed signatures, library hashes and payload. Check the cave and rainy server in game.

- **Orange sunset fog · installed locally on 5.0.** Renderer · 2026-12-13. Metal `6eca196` softens the forward scattering peak in low-angle volumetric fog. In the offscreen Metal test with a shaded wall 64 blocks away the sunward red channel fell from 53.22 to 0.42 with ambient unchanged. Verified installed signature and payload after locked swap from `58b5be99303c` to `588b12facb08`. Only the shader library changed among native mods. Check the village again at sunset.

- **Clear water and blue rain impacts · installed locally on 5.0.** Renderer · 2026-12-13. Reported on installed 5.0 with Clear selected. Metal `3f77283` removes cyan absorption and the biome fog fallback for missed underwater reflections. `2719c58` gives rain droplets a neutral sprite while Metal is active. Eight unit checks passed. The offscreen Metal test verified that underwater Clear reflections ignore biome fog colour. A 5.0 particle engine probe changed Rain while preserving swimming splashes and smoke. Built and verified signatures of the standalone mod and the combined hook with 81 injections against the existing 5.0 SDK in isolation. Installed both in local 5.0 profile revision `f371312ad415` via locked swap from `8028da513de5`. Verified the installed signatures and offline payload. Engine and other mod libraries unchanged. W reported a white cast on that revision. Installed shader-only follow-up `4d34de0` in local 5.0 revision `58b5be99303c`. Restored the original absorption model with a softer blue tint and limited sun in the underwater reflection fallback. Rain hook unchanged. Five unit checks and the Metal surface test passed. Verified installed signature and payload after the locked swap. Check the pool in game from above and below. Public 5.0 is unchanged.

- **Blocky water · implementation ready for 5.0 checks.** Renderer · 2026-12-12. `fe0f10b` smooths sky and block light at shared water corners. Launcher `a915d6bd` stages the two upload hooks. Continuity `bf75172` aligns the shared upload signatures. All five combined injections generated. Three corner tests passed. Upload helper type-checked with cached 4.0 metadata. `5f28ca7` limits broad sunset glints to grazing angles. Water rendered identically at a fixed clock and changed after one second offscreen. Live motion still needs comparison. Verify compilation with the final SDK and compare the cave pool in game. Keep 4.0 clear water and foam fixes.

- **F3 and Diorama safe areas · 7.0.** Fullscreen terrain now fills the window independently of the inset controls. F3 yields to the map while open. Check map coverage and control hit areas separately from the debug overlay on notched and external displays.
- **DHMaps terrain gaps · 7.0.** Reproduced Horizon #24141 on M1 Pro. The Auto fallback to conventional terrain restored solid ground in MapTest. Explicit renderer choices remain available. Muted offscreen checks passed near terrain with Metal lighting on and off and a zoomed-out Metal view with built-in LOD at 64 chunks. Verify the original server forest under the same lighting. Separate holes occurred with the alternative Distant Horizons provider at high altitude. Review upstream PR #25071 before retiring the fallback.
- **DHMaps sky · implemented.** Renderer · 2026-12-12. `a50a4cd` separates Daylight from Clear weather. Both default off and follow the world. Independent combinations and fade tested. Verify dawn and night with shaders on and off in 5.0.
- **5.0 settings · source changes ready for validation.** Six pages wired including Sound Physics attenuation. Check Continuity and persistence across all 21 mods. Verify MCUI armor on loopback. W and Lisa own Home and update verification. Use the main engine checkout.

**MCUI · 5.0** — Armor visibility implemented in `e61ee4d`. The 4.0 client sent the setting only to Horizon and integrated worlds. MCUI now sends changes on other servers using the skin customization byte. Verified Java 26.3 byte forwarding in server code. The native MCUI build and both armor tests passed. Check two clients on join, toggle and reconnect before release. Proxies that filter the high bit can prevent sync. 4.0 Pages and release downloads verified.

Published [4.0](https://github.com/metalnakls/minecraft/releases/tag/rust-4.0) from `7b778fa6`. The 3.0 archive had two native mods and one WebAssembly mod. The 4.0 download matched the signed feed and passed payload preflight for fresh and existing profiles. Verified 20 native mods plus IPN against all 21 public repositories. Release packaging rejects missing or unreviewed mods. The 5.0 feed supersedes 4.0. Check a fresh installation and the 3.0 upgrade in game when available.

Follow the main checkout’s queue across worktrees. A plan alone grants no permission to change or publish anything.

| Priority | Owner | Status and next action |
| --- | --- | --- |
| 1 | Input | Verify physical Shift without Option on the installed 5.0 client. See the acceptance steps above. |
| 2 | Engine | Merged on main. 284 input, sprint and renderer checks passed. Terra verified all 649 SDK files for `708857853d` and the executable arm64 client. All 21 native mods built with 80 hook injections after refreshing exporters and seven dependency locks. Both ride camera tests passed. IPN built and verified. Installed 5.0 and verified 4.0 in staging. |
| 3 | Renderer | Check the standalone Metal mod, blocky water and distant shimmer on the same route in 5.0. |
| 4 | Maps | DHMaps is preferred. Check map navigation and player visibility for 5.0. Shared waypoints are in 7.0 integration. |
| 5 | Mod maintainers | Check six newly wired settings pages and Continuity. Further Sound Physics and RoadWeaver work remains deferred. |
| 6 | Launcher | W and Lisa will verify the 5.0 update and Home interactions. |
| 7 | Launcher icon | Done · 2026-12-12. Light is unchanged. Dark uses modern Cobblestone. Clear and Tinted use pixel reflections with no inner frame. Verified the compiled SVG layers and all six native previews on macOS 26 and 27. Installed catalog matches the 5.0 compiler output. |

## Metal shader port · 2026-12-12

Canceled by W on 2026-12-12. Build stopped before installation. Do not merge or ship the engine port `06dcf63f7f` or its 4.0 integration `3cdbe18634`. The app remains on `f19bcf059c`. No gameplay or offscreen tests ran. The detached upstream snapshot `c7fcc20588` contains 84 Metal sources and four profiles from GaelQuinta/minecraft-metal-shaders at `619ae935e1c373aa15c75af99b2416a9715eca03` for reference during standalone mod work.

## Installed baseline

| Component | State | Next check |
| --- | --- | --- |
| Local Minecraft 6.0 | Engine `708857853d`, MCUI `9c17848`, Metal `6eca196`. Verified 24 native mods plus IPN. | Live gameplay checks pending. |
| Previous Minecraft 5.0 | Staged after swap. Engine `708857853d` and MCUI `cdb6771`. Verified 21 native mods plus IPN and the dynamic icon. | First launch and live Shift check pending. |
| Previous Minecraft 4.0 | Signed app verified with engine `f19bcf059c`, launcher `5400add4`, MCUI `a93f6c1`. All 20 native libraries and IPN verified against the installed profile. | Test the latest Home and update states on screen. The public archive excludes local resource packs. |
| Horizon | Main `708857853d` includes the upstream merge, Shift repair and standalone provider interface. Resumed SDK build passed deep verification. | SDK client verified against SHA-256 `b31700d3b45fd8cb7fcb6116b02a5496dcd6bda00d016949fbe0b9757eaf11e4` before signing. |
| Diorama | Rust port `bd08f46` on `rust`, including settings `776c79f`. Java comparison pending below. | Test reconnects and restrictions. Defer waypoint exchange to release 7. |
| DHMaps | Independent Rust port `e544942` on branch `rust`. K opens the orbit map on 5.0. Release 6 uses M. | Check camera settings and return to gameplay. Keep Diorama and DHMaps as the only map mods. |

## 1. Distant terrain shimmer · high priority

**Renderer · 2026-12-13 · installed on local 6.0.** Metal `e6588b4` filters repeating far textures at one texel per pixel. At five camera offsets the offscreen Metal test measured green 0.00056–1.72070 before and 0.40112 throughout after. Two-pixel stripes retained contrast. Four-texel seam and water checks passed. Verified standalone library hash. Verified locked swap from `68513dae7727` to `5fd18afa3930` with strict signature and payload checks. Only the Metal library changed. Player settings unchanged. [Upstream #98](https://github.com/GaelQuinta/minecraft-metal-shaders/pull/98) addresses stationary temporal upscaling. This engine includes a still-cycle adaptation but the tested Rust profile has TAA off. Verify the live ridge separately with the camera still and moving. Preserve the installed camera mod. Unbound orbit experiment `f6a0176` remains paused and uninstalled.

**Renderer · 2026-12-12 · partial fix.** Metal mod `57c6313` reproduces a brightness jump on fixed geometry when a four-texel footprint crosses a tiled sprite boundary. Repeat sampling with explicit mip selection on packed far faces stabilized all four offscreen camera offsets. Near faces retain the host sampler. This does not verify DH tile transitions or stationary ridge flicker. Keep the route comparison open.

The visible defect is flickering distant blocks while standing, panning or moving. Near-block softness, map tiles and water animation are separate reports. Anti-aliasing did not eliminate it. Keep full LOD, shaders, the configured render scale, native HUD and TAA off in the player profile.

1. Capture the same ridge, camera, time and render distance while stationary, slowly rotating, then crossing a detail boundary. Record short sequences, frame times and visible tile changes. One still cannot establish temporal stability.
2. In an isolated test profile compare local far terrain with DH server terrain, then the same geometry with shaders off. Check rock and grass edges separately from water. If only a tile swap flashes, follow coverage and seam ownership. If fixed geometry still sparkles, compare depth bias, mip selection, shadows and the Metal resolve at the same camera pose.
3. Trace DH input through `crates/horizon-client/src/lod_net.rs`, the terrain mesh and coverage in `crates/horizon-client-render/src/lod/`, then `gfx/lod.rs` and the Metal finishing passes. Review local changes `3a4934db1f` and `b8d5c19ea1`. Related upstream reports [7590](https://github.com/horizon-rust/horizon/issues/7590) and [4360](https://github.com/horizon-rust/horizon/issues/4360) concern water. Check their fixes before assigning the same cause to land.
4. Accept when repeated paths show stable distant edges and transitions with no new holes, ghosting or near-terrain blur. Record p95 and p99 alongside the moving 60 FPS target.

**Cold-load lag · release 7.** The first 542 frames including startup averaged 42.7 FPS with a 1.88 s maximum. The next 6,503 averaged 54.8 FPS. The player reported smooth play during that run. Another launch rebuilt 3,127 of the first 4,096 mesh requests versus 1,603 previously. The finished mesh cache measured 510 MiB against a 512 MiB cap. Eviction is a hypothesis. Compare two identical routes across restart, preserving the cache. Record hit rate, segment turnover, main-thread stalls, GPU passes and chunk generation separately. Living Horizon animation also ran in a smooth sample. Do not infer causation from sampling frequency.

## 2. Horizon update

| Layer | Owner and current boundary |
| --- | --- |
| Upstream | [horizon-rust/horizon](https://github.com/horizon-rust/horizon/compare/d89cc79506...8e1dd44003) main moved from `d89cc79506` to `8e1dd44003`. At review, 150 upstream commits touched 902 paths. |
| Integration | Engine checkout owns windowing, input, terrain, rendering and SDK hooks. Launcher owns build receipts, profile migration, signatures and updates. Each mod owns its code and SDK manifest. |
| Local behavior | Preserve macOS fullscreen restoration, NotchFill, adaptive half-resolution world and Metal passes, native HUD, per-display HDR, refresh tracking, scroll scaling, Command-comma, Low Power Mode, preview transitions and separate native libraries. |

**Merged on main.** Included Shift `40f88113d1` and 156 upstream commits through `e42f66f356`. Resolved the seven files below. Integrated provider `b5da47e0db` and final shader menu checks in `708857853d`. The client check and all 284 focused tests passed. 21 native manifests pinned. Recheck Continuity, Dynamic Crosshair and Living Horizon against the new SDK. The 4.0 installation stays intact.

| Conflict under the engine root | Preserve and test |
| --- | --- |
| `Cargo.lock` | Resolve from the merged manifests with pinned tooling. Inspect dependency deltas. |
| `crates/horizon-client-render/src/gfx.rs`, `gfx/surface_setup.rs`, `gfx/world_post.rs`, `shader_ui.rs` under the same source root | Trace surface format through HDR changes, shader selection, scaled world and final HUD composition. Test switching displays and disabling HDR. |
| `crates/horizon-client/src/game.rs` and `crates/horizon-client/src/sprint.rs` | Check movement, controller ownership, focus, shortcuts and menu transitions. Test missed Shift press and release with hold and toggle modes. |

Prioritize [shared far-terrain sampling cache](https://github.com/horizon-rust/horizon/pull/21231), [terrain allocations](https://github.com/horizon-rust/horizon/pull/21602), [shader bind groups](https://github.com/horizon-rust/horizon/pull/21949) and [single inventory shortcut dispatch](https://github.com/horizon-rust/horizon/pull/22067). The sampling cache and our finished meshes in `lod/finished.rs` have different owners. Measure each. Confirm Metal actually uses a changed rendering path before attributing gains to it.

## 3. DHMaps and Diorama

- **Navigation · implemented in source.** Diorama `64d3eb9` and DHMaps `5809184` add WASD panning. Check camera-relative motion, editor focus, recentering and closing with the configured map key. Verify player position stays fixed.
- **Player visibility.** Show all server-reported players irrespective of team. The server owner verified `far-players=everyone` on disk. A restart is required for activation. Verify with two clients. Show Mobs defaults off. Keep player and item settings independent.
- **Diorama server · 2026-12-12.** Fabric 26.3 loads Diorama 0.13.0. Shared exploration and drawings are enabled on the server. Operator pins are world-owned and dimension-specific. Both regular players are operators. No custom server component is needed for operator edits.

| Layer | Owner and current boundary |
| --- | --- |
| Upstream | [Java reference](https://github.com/SunkenInTime/diorama/tree/8b46174ece10890c1ada4648cf5f45a35a00cc78) defines behavior and the server protocol. [Rust master](https://github.com/ikbenvlad/diorama-horizon/tree/84912962fa470f201907940059a751c739482181) already matches our upstream base. Java changes require a separate comparison. |
| Integration | [Our Rust fork](https://github.com/metalnakls/diorama-horizon/tree/rust) lives in `mods/diorama/mixins/diorama/engine`. Follow `src/integration/runtime.rs` from connection, keyboard and packet hooks to `server.rs`, `share.rs`, the tile store and UI. |
| Local behavior | Keep the working store from `97cfc4f`, 22 registered settings, K/J/U defaults for 6 and multiplayer support. Keep death markers local. Regular multiplayer pins belong to the world. Review the incomplete DTL2 and context-menu drafts before adopting them. |

- [ ] **Server state.** Compare `3566a1a`, `d84d373` and `bd37214`. Test join, dimension change, a second hello, delayed old packets and reconnect to another server. Ensure radar restrictions and remote players never leak across visits. Check version 2 packets against the Java server. Server policy owns distant player visibility.
- [ ] **Remaining gaps.** Test shared terrain on a dedicated server. Cave exploration masking and DH database import are incomplete. Track plugin overlays separately. Check whether each Java GPU baker or Waystones fix has an equivalent path here before porting it.
- [ ] Run `cargo test --locked --lib` from `mods/diorama` with an excluded Cargo target. Test saved tiles, minimap zoom, dragging and reconnects in the packaged client. Verify settings after restart.

### Release 6 · live checks

- Follow the current release order at the top.

### Release 7 · shared waypoints · integration

Maps owner · 2026-12-20. Both maps use the same authoritative server list. 14 focused protocol, recovery and editor checks passed. Recovered on Fabric 26.3 with Diorama 0.13.0. The earlier build registered too late. The replacement negotiates c:version and c:register during configuration. Verify a new empty world independently. Keep the write confirmation gate.

- [ ] **Global waypoints by default.** Verify both maps display one live world list from the server. Route normal create, move, rename and delete from either map through Diorama operator commands. No chat broadcast or manual Add step. Wait for server confirmation and handle collisions, rejected edits and reconnects. Both maps must refresh while open. Display markers on maps only. Never publish death markers.
- [x] **Existing pins.** Server acknowledged all requested regular pins. Originals preserved. Confirmed deletions must never replay. Death markers remain local.
- [ ] **Acceptance.** In 8.0 two cleanly separated profiles saw server pins across a reconnect. A fresh profile displayed a distinct landmark in DHMaps while its chunk was unloaded. Both maps refreshed after console deletes. A test death stayed out of the server list. Verify two simultaneous operator edits, rename, restart, dimension isolation and chat suppression.

## 4. Mod and settings queue

- **MCUI.** Riding camera `b0a9e95` switches to rear third person on mount and respects manual overrides. Two focused tests passed. Check boats and horses in game.
- **Unbound Third Person · release 6.** Xeonz 1.0.6 reference. See current port and acceptance checks at the top.
- **Shader style reset.** Launcher `acaceb7` adds opt-in reset and restore. In-memory checks passed. Verify on a built launcher without changing performance preferences.

**4.0 has 21 managed mods installed.** Validate the full 5.0 selection after packaging. A registered control can be inert. For each option compare upstream defaults, label, range and persistence. Change it in Options → Mods, check the owning feature immediately, restart and verify the override survives an update.

| Status | Mods and open work |
| --- | --- |
| Registered, verify in game (12) | Diorama, Spatial GUI, Living Horizon, Distant Horizons, AppleSkin, Chat Heads, ShulkerBoxTooltip, 3D Skin Layers, Not Enough Animations, Mouse Tweaks, Inventory Profiles Next and AmbientSounds. AmbientSounds currently supplies cave and wind loops. Other recordings, air-pocket scanning, crossfades and pitch curves remain. |
| Wired in source · verify with packs | Continuity controls custom shader block layers, pack emissive textures and manual glass culling. Check reloads and restarts. |
| Wired in source · verify in game (6) | Dynamic Crosshair JSON5 and live reload, OrthoCamera JSON controls, Presence Footsteps gain and wet mix, DHMaps camera and distant fog options, Show My World capture and fade options, Sound Physics Remastered attenuation. Sound Physics remains low priority. |
| Review ownership (2) | MCUI uses inline controls. RoadWeaver has server-owned datapack behavior and deferred feature gaps. Inventory these before adding client settings. |
| Ports | Veinminer in 6. Viper Tree Feller in 7. BlockRunner including `blockrunner:block_speeds` on `minecraft:block` and server join in backlog. |

## 5. Next integration and acceptance

- [ ] Keep the running app, SDK and shader checkout intact during integration. Use main with the merged Shift fix. Coordinate rendering changes with the shader owner. Preserve each mod as a separately replaceable library or WebAssembly package.
- [ ] Run focused tests before building. For engine changes finalize one clean engine revision, check hook targets and update each native pin. Reuse the SDK and compiler caches. Follow [local development](README.md#local-development) for `./dev doctor`, `./dev sdk`, `./dev mods`, `./dev wasm` and packaging. Mod-only changes use the matching cached SDK.
- [ ] Verify Home at 40% optical logo center and 60% row top, most recent entry selected, two actions to its left, dirt fallback, server counts, sticky LAN and both panorama directions. Check safe areas on all screens. Verify the update button through checking, available, downloading, verifying, ready and retry.
- [ ] Verify the signed installed app, mod hashes and profile overrides. Record cold and warm runs with full LOD. Confirm new and existing player profiles before publishing. A source push does not release an app.

## Ideas

- Evaluate a larger finished-mesh cache only if a controlled restart comparison confirms eviction. Keep current defaults during diagnosis.

## Queue
- 2026-12-27 — Basement sunlight leak · Metal Shaders 0f48226d checks the full map for missing roof shadows and limits direct light under cover. Offscreen Metal roof regression passed. Compare the room and chests with the opening sealed and exposed in game.
- 2026-12-27 — Mountain and horse shadows · 0f48226d corrects shadow fade and bias. 204cf901 adds ridden horse contact. Verify hillside shadows and hoof contact in game before changing any mount geometry.
- 2026-12-27 — Name tag bloom · Future Horizon rebuild. Metal Shaders 221481cc removes the brightness cap from 89a60c99. Exclude normal and see-through tags from bloom while preserving original brightness, team colors, transparency, occlusion and world lighting. Verify against bright sky and in a dark room at high bloom.
- 2026-12-27 — Play Hosting migration · Restored One from the verified 26.3 backup. All 5961 world files matched before startup. Fabric 26.4.1 r8 passed with 34 mods before the 37-mod update. MCR 8.0 joined for 180 muted frames and exited cleanly. Verified keep inventory and all three Companion game rules. Keep both Xaero status effect registrations off. SeedGen bound in three dimensions. Both resource packs loaded. Temporary builds cleared. Preserve the backup and private patch sources. Check existing stream seams and bridges plus raised channels flagged offline. Offline Fabric verified stretched leads and manual release, six-log felling, wheat replant and 11000 ticks of animal aging. Backup scan found 165 road columns with deck blocks above water. Check crossings in game, shared pins, terrain, tooltip and sound behavior. Check armor with wings, minecart options and free tag renaming.
- 2026-12-27 — Icy mountain chunks · Only after the migration and all other work. Identify exact chunks and protect the nearby End stronghold before any regeneration.
- 2026-12-27 — Private Fabric support · Fresh backup verified 6117 files including 5965 in One before activation. All 37 mods loaded on Play Hosting including Elytra Slot, Pet Respawn and Free Name Tags. Both channels advertised live. Staged MCR 8.0 rendered 180 frames with DH and Diorama and disconnected normally. Gameplay checks below were offline. Tested chest armor with glide and wear, rejected replay, free tag pickup at zero XP and paid axe control. Two named wolves survived the pending queue across restart with the right owner and no gear duplication. Immediate sleep retry passed. Verified mcr:free_name_tags_v1 and mcr:elytra_v1 in both play registration lists on a Fabric loopback login. See Hosted inventory checks and Server travel and anvil support for subsequent live results.
- 2026-12-27 — Hosted inventory checks · Local swaps preserved chest armor. Zero XP tag pickup passed and paid axe pickup was blocked. Corrected slot alignment passed mouse clicks after reconnect. Disposable server stopped. One was empty. Isolated login negotiated both channels. Isolated client declined the optional pack. Live clicks equipped wings beside chest armor and returned exactly one pair to the hotbar. Removed both marked items and reversed both test advancements. Verified empty inventory and wing slot after disconnect. Live previews at zero XP showed a free tag and one level for an axe. Canceled both without anvil wear. Removed test items and temporary chunk loading. Verified saved starting position and rotation with empty inventory and wings. Investigate the isolated account’s fall without movement input before travel. Health ended at 16.33 and hunger at 17. · owner: metalnakls
- 2026-12-27 — Server travel and anvil support · PathSpeed 1.5.0 with Architectury API 23.3.6 and Anvil Restoration 2.7 with Collective 9.8 passed local 26.4.1 gameplay checks. Dirt paths ran at 1.5× and stone at 1×. Anvils repaired one stage per ingot and lost one stage per obsidian use. All four downloads matched publisher hashes. Fresh world exposed a missing Country Roads survey ticket in the private patch. Restoring registration fixed the crash with manual stakes still off. Smooth Minecarts 0.3.0+26.1 beta rounded the local test loop with Minecart Improvements enabled. MCR 8.0 stayed mounted across four curves and into the next lap with zero decode errors. Verified the 6122-file offline backup. One loaded all 41 mods including the corrected Country Roads build without startup errors. Verified saved minecart feature and both rules at 6 and 3. Gameplay tests were local. · owner: metalnakls

## Completed
- 2026-12-27 — Metal Shaders upstream · ad8e5c25 tracks mc/26.4 bf33efcf including DH composite and sky occluder as reference sources. No new settings.
