# Changelog

Newest first. Each entry: date, Roblox place version (`vNNN` = the Team Create save), what changed, and
**Impact on the friend's work** (what ChatGPT must do or avoid). Written by Claude for the owner's changes.
The friend's big changes arrive as `change-report` Issues; Claude links them here when they affect shared systems.

---

## 2026-12-12 (v867): Upgrade labels for vehicles; squads upgrade as one unit
- Vehicles (BMP, T-72, BM-21) showed no upgrade label, in the depot or outside it.
  - Cause: BillboardGuis do not show in this game.
  - Fix: the labels are now Frames in the `EngineerControls` ScreenGui, moved over the unit every frame. This is
    the same idea as the friend's TankLabels.
  - Vehicle labels sit higher, above the depot sign.
- Infantry and sniper squads are upgraded as one unit: one shared level and progress for the whole squad, in the
  depot and from the engineer team. Before, each soldier had his own progress.
- A fully upgraded unit no longer keeps the "DEPOT" mark while it stays inside the depot.
- Tested in Play:
  - A BMP in the depot and a BMP with the team in the field both show their label.
  - All 6 soldiers of a squad had the same level, progress and multiplier (L1, 0.80, x1.10).
- **Impact (friend):** none.

## 2026-12-12 (v865): Engineers are one team, sent to 1 or 2 chosen units
- The 6 engineers are one team: clicking any of them selects all.
- The team upgrades only units it is sent to: select the team, press U (or the panel button), then click a vehicle
  or a soldier (= his squad), like boarding. The team walks over, follows the unit and upgrades it.
- Up to 2 units at once (the team splits 3 + 3).
- Speed: on 1 unit, `EngineerTime × SoloFactor` (0.5, infantry 0.75); on 2 units, plain `EngineerTime`. The depot is
  unchanged.
- Other changes:
  - New `EngineerConfig` keys: `MaxTargets`, `FollowDistance`, `SoloFactor`.
  - New remote action `EngineerCommand:FireServer("Upgrade", unit)`.
  - The depot holds `Target` ObjectValues pointing at the chosen units.
  - One upgrade label per squad (was one per soldier).
- Tested in Play:
  - With the team on 1 BMP: 12 s per level (24 × 0.5).
  - With the team on BMP + infantry: 24 s and 18 s per level. When the BMP reached max, the whole team moved to the
    infantry.
  - Real mouse: click the team, press U, click the BMP. The BMP became the target.
- **Impact (friend):** none.

## 2026-12-12 (v862): New engineer unit (damage upgrade), hotbar slot 6
- New late-game unit **ENGINEER TEAM** (lobby card, hotbar 6, $300, max 1). Placing it makes a research depot (plain
  blocks, open front and back) plus 6 engineers (plain blocks).
- Units inside the depot get a damage upgrade fast; units near the engineers (who walk anywhere) get it slower.
  Levels and times differ per unit kind. All numbers are proposals in the new `ReplicatedStorage.EngineerConfig`.
  Details: [systems/engineer.md](systems/engineer.md).
- New: `ServerScriptService.EngineerServer`, `StarterPlayerScripts.EngineerControls`, `Remotes.EngineerCommand`,
  `Workspace.EngineerUnits`.
- Changed:
  - `WarServer.Damage`: multiplies by the firing unit's `UpgradeDamageMult`; `Damage.radial` takes `opts.Unit`.
  - BMP shell (`TankCommands`), `T72Systems` and `BM21Rockets` now pass their unit model.
  - `EconomyConfig.Units.Engineer` and a `LobbyItemsConfig` card added.
  - `LobbyUI.SquadScreen`: the unit picker moves up when it is taller than the screen (7 cards = 4 rows).
- Backups are in `ServerStorage.BeforeEngineer`.
- Tested in Play:
  - Placed by hotbar + mouse, $300 charged.
  - A BMP driving into the depot reached damage level 3 (×1.45; a test hit did 14.5 instead of 10).
  - Engineers walked to an infantry squad and upgraded it at the slow rate.
  - The squad picker shows all 7 unit cards.
- **Impact (friend):**
  - When you add or change a weapon of a player unit, pass the firing unit model: 7th argument of `Damage.apply`, or
    `Unit = model` in `Damage.radial` opts. Otherwise the engineer upgrade does not count for that weapon.
  - `InfantryRifleCombat` already does this inside the `[SHARED:Vision]` block, so no change is needed there.
  - Keep the `UpgradeDamage*` attributes on units (do not clear them).
  - Engineer models can come later: put them in place of the blocks in `EngineerServer.buildEngineer` /
    `buildDepot`.

## 2026-12-10 (v795) — Fog of war taken out again
- The owner tried the fog of war (v792 / v794) and did not like it: back to the old view (dashed sight cones, solid
  weapon circles, all enemies visible). No test button.
- `VisionService`, `VisionDisplay`, `BMPVisionDisplay`, `WarClient.DefensePlacement` are exactly as before v792
  (only the fog edits were undone). `FogOfWar` + `FogConfig` parked in `ServerStorage.FogOfWarParked`;
  `Remotes.VisionCones` removed.
- Kept: the `Workspace.GroundAndTrenches` fix from v792 (Ground + Trenches back inside it).
- **Impact (friend):** the `[SHARED:FogOfWar]` block in `BMPVisionDisplay` is gone — nothing to keep there any more.

## 2026-12-10 (v794) — Fog of war is now a thin shadow on the ground, 4-stud cells
- Owner asked for a look like Gates of Hell: the unseen area is a thin dark shade (Transparency 0.55) lying on the
  ground (follows hills and trenches; roofs and trees stay uncovered) instead of a dark sheet above the map.
- Cells 4 studs (was 8); only map chunks whose seen cells change are redrawn; seen cells are found per cell
  (no holes inside the cone).
- Tested in Play: about +1–2 ms per frame (18 → 19–20 ms in Studio) with a squad walking; ~500 shade parts.
- **Impact (friend):** none; only `FogOfWar` and `FogConfig` changed.

## 2026-12-10 (v792) — Fog of war: unseen map is dark, weapon circles dashed
- New dark-map fog of war (like the Gates of Hell RTS view): what no friendly unit can see is dark; what a unit sees is
  clear, using the same sight cones + line of sight as VisionService. Enemies nobody sees are hidden.
- With the fog on, sight cones are no longer drawn (the dark map shows sight); weapon range circles/arcs become dashed
  (infantry, BMP/T-72/BM-21, HMG nest). Test button top-right `FOG OF WAR: ON / OFF (TEST)`.
- New: `StarterPlayerScripts.FogOfWar`, `ReplicatedStorage.FogConfig`, `Remotes.VisionCones` (sent by `VisionService`).
  Changed: `VisionService`, `VisionDisplay`, `WarClient.DefensePlacement` (HMG lines). Backups: `ServerStorage.FogBefore`.
- `Workspace.GroundAndTrenches` was empty/missing again (Ground and Trenches were inside a `Workspace.Model`); moved them
  back into `GroundAndTrenches` (attribute `RestoredFrom`). Size is the same as before (501 x 947).
- Tested in Play: infantry squad clears its cone and aware circle, blocked by trees/buildings; enemy in sight shown,
  others hidden; dashed ring visible; button turns everything back to the old view.
- **Impact (friend):** `BMPVisionDisplay` got a small `[SHARED:FogOfWar]` block at the start of `cone()` and on the BMP
  weapon ring — keep it. New sight drawings should be skipped when the player attribute `FogOfWar` is true. Keep
  `Ground` and `Trenches` inside `Workspace.GroundAndTrenches` (the fog and minimap measure the map from it).

## 2026-12-04 — Map points restored after the map was grouped into `Workspace.Model`
- The friend grouped ~1,100 map objects into one `Workspace.Model`. That pulled out things the code finds by name:
  `MatchPoints.CenterBase`, all waypoints of `MatchPoints.EnemyPaths` (the 3 path folders were empty), and
  `Workspace.GroundAndTrenches`. Result: no waves ("no paths" error), no CENTER BASE capture, broken minimap ground,
  capture outline and infantry trench pathing.
- Fixed by the owner (only moved, nothing changed or deleted; each moved object has attribute `RestoredFrom`):
  `GroundAndTrenches` → Workspace; `CenterBase` → `MatchPoints`; waypoints back into their folders by position:
  `Path1_South` 1 (-66, 556) → 6 centre, `Path2_West` 1 (-321, 248) → 5 centre, `Path3_East` 1 (180, 315) → 6 centre.
  One extra waypoint `1` at (201, 241) (off the map, over the baseplate) was left in `Workspace.Model`.
- Tested in Play: CENTER BASE bar back, minimap ground back; wave 1 enemies spawn on all three paths and walk inward.
- **Impact (friend, important):** when tidying the map, never move `Workspace.MatchPoints` or anything inside it, and keep
  `Workspace.GroundAndTrenches` directly under Workspace (see systems/map-points.md). Group other props as you like.

## 2026-12-04 (v708) — SQUAD screen rebuilt: holo table with 6 pads (layout "B+")
- Owner picked layout B+ from 3 mock-ups. The squad is now 6 **pads on a holographic table** with the real 3D unit
  models; **pad number = hotbar key** in the match (empty pads stay empty in the hotbar).
- Click a pad → picker with model pictures (move/swap between pads, `[ SHOP ]` for not owned); hover → SWAP / REMOVE
  card; loadout points bar. Small COMMANDER card with your own 3D avatar (drag to turn); BRIEFING; skill/defense tiles
  with the same picker; difficulty + START at the bottom.
- New `ServerScriptService.LobbyModelsServer`: copies the unit templates (read only) to `ReplicatedStorage.LobbyModels`
  for display.
- Tested in Play: T-72 on pad 3, BM-21 on pad 5 → START → hotbar 1 BMP, 2 INF, 3 T-72, 4 empty, 5 BM-21, 6 empty;
  `LobbyUnits` = `BMP,Infantry,T72,,BM21,`. No errors from the lobby.
- **Impact:** for the friend — when you add a new unit with a lobby card, tell the owner its template name (one line in
  `LobbyModelsServer`). Don't rename the 4 templates listed above.

## 2026-12-03 (v683) — Lobby scene: owner's joke face in the truck stays put
- The owner placed an accessory `Workspace.Sigma joker face` in the cab of a Grad truck (a joke). Its Handle was not
  anchored, so it fell out in Play. Handle anchored + CanCollide off (no scripts inside, checked). Seen in Play.
- Final spot (owner placed it, v687): looking out of the right-side door window of the middle truck (~5.67, 4.3,
  -1536.17), pushed 0.2 studs inside so it does not poke through. (Before: driver seat facing the windshield; it
  stuck out of the right door window before). Old CFrame kept in the Handle attribute `OldCFrame`.
- **Impact:** none — just don't delete it by accident 😄 (it is loose in Workspace near the trucks).

## 2026-12-03 (v676) — Lobby scene: friend's new soldier look kept in place
- The friend updated the soldier in the Grad scene (lobby background): new face, blood on the bandage. The scene
  parts are now loose in Workspace (ungrouped).
- One new part (the blood decal on the bandage) was **not anchored**, so it would fall in Play. It is anchored now
  (position unchanged). Checked in Play up close: face, blood, radio and hair all stay; no loose parts near the
  soldier.
- **Impact:** for the friend — anchor every decorative part in the lobby scene (or weld it to something anchored).
  Keep the scene where it is (the lobby camera `LobbyTheme.HomeCamera` points at it).

## 2026-12-03 (v675) — PLAY map: cross-hair follows the mouse exactly
- Bug: the two cross-hair lines on the map sat ~58 px below the mouse (and the CURSOR grid / elevation readout used
  the same wrong point). Cause: `UserInputService:GetMouseLocation()` counts the top bar (GuiInset) but GUI
  `AbsolutePosition` does not. Fix in `LobbyUI.PlayScreen`: subtract `GuiService:GetGuiInset()` before use.
- Tested in Play: mouse on Dolvin Village → lines cross on the marker, readout GRID F-36 (= its config position).
- **Impact:** none for the friend. Tip for any GUI code: convert `GetMouseLocation()` with `GetGuiInset()` before
  comparing it with `AbsolutePosition`.

## 2026-12-03 (v669) — NEXT / START / BACK look like PLAY; black-white touch on the map's left column
- New shared module `StarterPlayerScripts.LobbyUI.HudButton`: the home page PLAY look (gold gradient, stripes, black
  round icon, small line + big italic title, corner marks, hover grow + thick white edge).
- PLAY map: **NEXT** (gold when a playable place is selected, otherwise dark with the reason) and **BACK** (dark,
  gold strip). SQUAD: **START** (gold with ≥1 unit) and **BACK**. Clicks / behaviour unchanged.
- Map left column: black card with a white edge, white headings, white radar sweep / blips, white + gold signal bars.
- Backup: `ServerStorage.LobbyBeforeHudButton`.
- Tested in Play: home → map → SQUAD → back → back → map → SQUAD → START reaches the match, no errors.
- **Impact:** none for the friend.

## 2026-12-03 (v666–667) — Lobby colours: gold + white + black
- Owner's request: gold as the main colour instead of cyan, white edges, black in the middle. All three lobby pages
  (home, PLAY map, SQUAD) changed together through `LobbyTheme.Hud`.
- Gold: lines, contour lines, labels, corner marks, radar / globe, wipe edge. White: thin frame edges, coastline,
  rivers. Bright gold fill: PLAY / NEXT / START, selected marker, equipped items. Backgrounds black.
- `Hud` gained `Edge` (white); frame strokes on all pages now use it. Other `Hud` key names unchanged.
- Backup of the cyan/orange version: `ServerStorage.LobbyBeforeGold`.
- Tested in Play: home → map → SQUAD → START reaches the match, no errors.
- **Impact:** none for the friend.

## 2026-12-03 (v665) — One colour scheme for the whole lobby (cyan + orange) + page wipe
- The home page was sand/black while the PLAY map and SQUAD pages are cyan/orange. Now all three use the same
  colours from **`LobbyTheme.Hud`**: navy, cyan lines and frames, orange PLAY / NEXT / START and selected items.
- Home page: orange PLAY with cyan corner marks, cyan-edged UNIT / SHOP / TRADE, orange "COMMAND" in the logo.
  The 3D Grad scene behind it is unchanged.
- PlayScreen and SquadScreen no longer have their own colour lists; they read `LobbyTheme.Hud`.
- Changing page (PLAY, BACK, NEXT) plays a short wipe: a navy band with a cyan edge sweeps across the screen.
- The old `LobbyTheme` keys are untouched (also used by `BM21RocketHUD`). Backup: `ServerStorage.LobbyBeforeColorA`.
- Tested in Play: home → map → back → map → SQUAD → back → SQUAD → START reaches the match, no errors.
- **Impact:** none for the friend. `BM21RocketHUD` colours unchanged.

## 2026-12-03 (v664) — SQUAD screen in the same tactical HUD style
- Lobby → PLAY → NEXT → **SQUAD** now matches the new map screen: navy, cyan lines, orange for START / selected.
- New: **BRIEFING** readout next to START (target, difficulty, units / skills / defense equipped, loadout — live),
  avatar in an **OPERATOR** frame with a moving scan line, slide-in on open. START is orange only when at least one
  unit is equipped.
- Behaviour unchanged (equip / unequip, loadout points, difficulty, START → loading screen → match, `LobbyUnits`,
  `LobbyDifficulty`). Backup: `ServerStorage.SquadScreenBeforeHUD`.
- Tested in Play: map → NEXT → SQUAD, HARD selected, START → match (InLobby false, camera back on the character),
  no errors.
- **Impact:** none for the friend.

## 2026-12-03 (v663) — PLAY map screen redrawn as a tactical HUD
- Lobby → PLAY now looks like a military HUD (owner's reference picture): dark navy, **cyan topographic contour
  lines** on the Velmoria map, orange for the selected place. Same island, names, markers and weather data.
- Left column: globe, radar, signal bars and a live cursor readout (grid / elevation / land-sea). Right column: TARGET
  AREA panel (name, status, picture, info, weather) + **NEXT »** (orange when playable).
- Animation: columns slide in and the contour lines draw in when the screen opens, a scan line sweeps the map, and
  the map drifts with the mouse.
- Contour hills come from `LobbyMapConfig.Mountains`. Backup: `ServerStorage.PlayScreenBeforeHUD`.
- Tested in Play: draws in, ~4,300 contour line Frames at 60 fps, Dolvin → NEXT opens SQUAD, no errors.
- **Impact:** none for the friend (owner's lobby screen). `PlayScreen.new / Open / Close / Selected` unchanged.

## 2026-12-03 (v624) — Lobby scene fix: hair and rocket flames stay in place
- In the friend's Grad rocket scene (the lobby background) the soldier's hair (`Handle`) and 18 flame / smoke decal
  parts (`Part`, flat planes with a Back-face Decal) were **not anchored**, so they fell over when the game started:
  the hair dropped off and the yellow rocket flames vanished in Play (they only looked right in Edit).
- Fix (positions unchanged): the hair is welded to the soldier's head (`HairWeld`, WeldConstraint, CanCollide off),
  the 18 decal parts are anchored. Checked in Play: hair stays, flames show behind the rockets.
- **Impact:** for the friend — decorative parts in scenes must be anchored (or welded to something anchored),
  otherwise they fall when the game runs. The flame decals are one-sided: they show only from the camera side.

## 2026-12-03 (v623) — Lobby home page: live 3D map background
- The home page now shows **the real map live** behind the menu: the camera looks at the friend's BM-21 Grad rocket
  scene. Camera and menu drift with the mouse; hovering a button makes it grow with a white outline.
- New layout: player card + "WARFRONT COMMAND" logo top-left, big sand **PLAY** + UNIT / SHOP / TRADE (SOON) on the
  left, Leaderboard / Settings squares top-right. PLAY → map → SQUAD → START works as before.
- While the lobby is open other ScreenGuis are hidden and come back when it closes; the camera returns to the character.
- Camera numbers: `LobbyTheme.HomeCamera` (replaces the unused `HomeImage`). Backup: `ServerStorage.LobbyBefore3DHome`.
- Tested in Play: scene streams in, mouse drift + hover work, PLAY → START reaches the match with HUD and camera back,
  no lobby errors.
- **Security:** a new malware copy was found and quarantined: Script `Workspace.BufferPool` (junk-code dropper) that
  shows a fake **"Error 501 / Studio dependency"** window asking you to paste `require(...GetAsync(...))` into the
  command bar. **Never run that code.** Moved (disabled) to `ServerStorage.MalwareQuarantine_20261203`. It probably came
  in with a Toolbox model — check recent inserts.
- **Impact:** don't move or remove the Grad rocket scene without telling the owner (it is the lobby background).
  Full-screen GUIs are hidden while the lobby is open unless their DisplayOrder is above 50.

## 2026-12-03 (v601) — Balance: heavy MG and AC-130 guns
- Heavy MG (`DefenseConfig.HMG`): **18 damage every 0.4 s** (was 20 every 0.6 s).
- AC-130 (`WarConfig` AC-130 `Guns`): heavy (big) **100 damage every 5 s** (was 30 / 1.5 s); secondary (middle)
  **30 every 1.5 s** (was 15 / 3 s); both machine guns **18 every 0.3 s** each (was 2 / 0.2 s). Blast sizes unchanged.
- Only numbers changed (existing `WarConfig` keys, nothing renamed). Checked in Play: new values load, no errors.
- **Impact:** none for the friend.

## 2026-12-03 (v595) — Heavy machine gun (HMG) in the SHOP
- SHOP → HEAVY MG → BUY (**$200**, max **5** per player, health **300** like bought sandbags). Placed like sandbags:
  hold Q / E to rotate, click to place. Model: the MG 131 on a low sandbag wall
  (`ReplicatedStorage.DefenseTemplates.HMG`).
- It needs **one soldier**: select infantry → **G** (Enter) → click the gun. The nearest free soldier of that squad
  runs to the seat and crouches behind the gun. To take him out: click the gun → **G**; he runs back to his squad.
- While manned: sight **100° / 90** and zoom **20° / 220** (dashed), gun **250** range (solid), 100° arc.
  Magazine 200, reload 10 s, 20 damage every 0.6 s (changed in v601), one target (base first, then nearest — `TargetPriority`).
  The gun turns ±30° by itself toward targets; **hold Q / E** while the gun is selected turns its rest direction.
- Click the gun (or its gunner): panel "HEAVY MG" with health, ammo / reload, and the lines on the ground.
- When the wall breaks, the gunner is released and the nest disappears after 4 s.
- New: `WarServer.HMGService`; numbers in `DefenseConfig.HMG`; price `EconomyConfig.Defenses.HMG`.
  `Remotes.DefenseCommand` new actions `("Man", wallId, soldier)`, `("Unman", wallId)`, `("Swivel", wallId, ±1)`.
- Tested in Play: buy / place, G + click mans it, fires at a bot (ammo goes down, gun turns), Q / E stop at ±30°,
  G sends the gunner back, no errors. Wall break not tested yet.
- **Impact (friend):** `InfantryService` and `InfantryControls` got small `[SHARED:HMG]` lines: a soldier with
  `st.HMG` is driven by `HMGService.step` (skipped by squad commands, his own eye is off while manned), new
  `Service.state(model)` / `Service.squad(player, slot)`, and the G (Board) click accepts your own HMG. A gunner
  (attribute `ManningHMG`) cannot be click-selected; clicking him selects the gun. Keep these lines.
  Backup: `ServerStorage.BeforeHMG`.

## 2026-12-03 (v584) — Sight / range lines no longer sink into the map
- All unit lines (infantry `VisionDisplay`, BMP / T-72 / BM-21 `BMPVisionDisplay`) float **0.6 studs** above the
  ground (was 0.2) and every edge is drawn in pieces of at most **10 studs** that each follow the ground. Before, a
  cone edge was one straight line from the unit to the far end (up to 450 studs), so it cut through hills and
  buildings. Rings use enough pieces too (max 160–200).
- `BMPVisionDisplay`: new `[SHARED:LineLift]` helpers `STEP` / `follow()` before `cone()`.
- Tested: lines visible over the terrain with T-72 + BMP selected; frame rate the same with or without the lines.
- **Impact (friend):** new cones in `BMPVisionDisplay` should go through `cone()` (or `follow()` for straight
  edges). Backup: `ServerStorage.BeforeLineLift`.

## 2026-12-03 (v581) — CLEAR ALL TEST BOTS button
- Red **CLEAR ALL TEST BOTS** button on top of the bot test buttons (admins only): removes everything in
  `Workspace.TestBots` (`Remotes.BotTest:FireServer("Clear")`). Tested: 4 bots → 0, no errors.
- **Impact:** none.

## 2026-12-03 (v580) — Test tools: spawn bots; loadout points 9999
- Admins only: four buttons above "SHOOT DOWN (TEST)": **BOT: NORMAL**, **BOT: INVINCIBLE**, **BOT: SHOOTER**,
  **BOT: SHOOTER INVINCIBLE**. Press one, then click the ground to place bots (keep clicking for more); X / Esc /
  right click / the same button stops. Bots face you, go to `Workspace.TestBots` (max 60) and vanish 3 s after dying.
  Shooters are static riflemen run by `EnemyShooterServer` (tag `EnemyShooter`).
  Files: `StarterPlayerScripts.BotTestButtons`, `ServerScriptService.BotTestServer`, `ServerStorage.BotTestTemplate`
  (copy of the red test rifleman), `Remotes.BotTest` (`"Spawn", kind, pos` / `"Clear"`).
- The Studio-only "Place T-72" button in `TankControls` was removed (the T-72 is in the hotbar).
- `LobbyItemsConfig.LoadoutPoints` = **9999** (TEST value; the real limit was 10).
- **Impact (friend):** you can use these buttons to test your bots / units (admin accounts only). Backup:
  `ServerStorage.BeforeBotTest`.

## 2026-12-03 (v578) — AC-130 shots start at the real guns
- New Attachments in `ReplicatedStorage.AC130Template` (`GunshipWeapons`): `MuzzleMG1` (GAU-12 barrel tip),
  `MuzzleMG2` (side port 2.4 studs behind it), `MuzzleSecondary` (40 mm Bofors), `MuzzleHeavy` (105 mm howitzer).
  Before, every gun fired from the centre of the plane.
- `AC130Combat` sends `("Shell", from, to, time, style, ownerUserId, "Muzzle<GunId>")`; `CombatFXClient` finds the
  plane it draws (`workspace.AC130Visuals.AC130_<UserId>`) and starts the tracer + flash at that Attachment.
- Tested: 151 shots in 25 s, every one started at its gun (5–12 studs from the old centre point).
- **Impact (friend):** keep these Attachments if you change the AC-130 model. Backup: `ServerStorage.BeforeAC130MuzzleFX`.

## 2026-12-02 (v569) — HUNT button (H): units go and find the enemies themselves
- New **"H  Hunt"** row in the left command column for infantry, BMP and T-72 (not BM-21); key **H** while the menu
  is open. Toggle: ON stays on until pressed again or until the unit gets a manual order (Move / Fire / Stop / Watch …).
- Server `WarServer.HuntService` (+ `ServerScriptService.HuntServer`), every 1 s per hunting unit:
  - already shooting → holds still and keeps shooting;
  - else picks a known enemy (inside the centre base first, then nearest) and goes to a firing spot 70 studs
    (vehicles) / 40 studs (infantry) away that can **see** it; units hunting the same enemy fan out (30° steps,
    16 studs apart) so vehicles don't jam;
  - no enemy known → **patrols** points around and through the centre base (radii 45 / 15 / 70 / 30, 80° apart,
    4 s look-around at each);
  - vehicles drive a **PathfindingService route** around buildings (this map has no `TankRoad` parts, so the normal
    move drove straight into walls); no progress for 8 s → another spot / another way round.
- Debug attributes on units: `Hunting`, `HuntGoal`, `HuntState`. Remote: `Remotes.HuntCommand ("Set", {models}, on)`.
- Tested: 2 vehicles with enemies hidden deep in the base → they patrolled in, spotted them and fired (2,472 damage
  in 24 s); 3 vehicles with no enemies spread round the base ≥ 20 studs apart, no jam; an infantry squad patrolled
  79 studs into the base in 12 s; button shows "H  Hunt: ON" in sand.
- **Impact (friend):** small `[SHARED:Hunt]` additions in your `TankCommands` (manual order ends HUNT; HuntService
  drives through `moveTank`) and `InfantryService` (manual order ends HUNT). Backup: `ServerStorage.BeforeHunt`.
  **H** is now a reserved key (see RULES.md).

## 2026-12-02 (v564) — One target rule for every unit: base first, no hesitation
- New owner module `WarServer.TargetPriority`, used by infantry (`AutoFire`), BMP (`BMPVision`), T-72
  (`T72Systems`) and BM-21 (`BM21Rockets`):
  1. Enemies **inside the centre base** (`MatchPoints.CenterBase` footprint) are shot first, then the nearest.
  2. A unit **keeps its current target** while it is alive, in range and the shot is clear — even after it walks
     out of our sight cones — and only drops it for an enemy inside the base. (Before, BMP / T-72 re-picked the
     nearest enemy every frame, so with many enemies the turret kept swinging and never fired.)
  3. New targets: seen by our team now **or in the last 5 s** (`TargetPriority.MemorySeconds`).
  - BM-21: if any visible enemy in range is inside the base, only those count; it keeps its aim while that group is
    ≥ 75% the size of the best group (less turning back and forth).
- Tested: 6 enemies inside the base (90 studs) + 6 outside (40 studs, closer): in 15 s the base group took 3,184
  damage, the outside group 8; BMP changed target once; all 6 soldiers aimed only into the base. Enemies moved
  behind our units: still shot (512 damage in 4 s).
- **Impact (friend):** edits in your `BMPVision` (`[SHARED:TargetPriority]` block) and `T72Systems` (nearest prefers
  the base, sticky `st.T72Target`). Backup: `ServerStorage.BeforeTargetPriority`. New units: pick targets with
  `TargetPriority.choose` (see systems/vision.md).

## 2026-12-01 (v561) — BM-21 rocket panel on screen
- New `StarterPlayerScripts.BM21RocketHUD`: a small panel above each of your BM-21s shows rockets left (`27 / 40` + bar)
  and the state (`MOVING`, `READY IN 6s`, `NO TARGET`, `AIMING`, `FIRING`, `RELOAD 5:12`). `BM21Rockets` adds the
  attribute `RocketsReadyAt` for the standing-still countdown. Tested in Play (ready countdown, firing, reload view).
- **Impact:** none.

## 2026-12-01 (v559) — BM-21 rocket artillery
- New automatic rocket fire for the BM-21 (`WarServer.BM21Rockets`, `ReplicatedStorage.BM21Config`): range 500,
  30-stud blast, 75 dmg/rocket, 0.75 s, 40 rockets then 400 s reload, must stand still 10 s, aims at the biggest
  visible enemy group, turns first, 75% land 0–50 studs off, flight 1–6 s by distance. See systems/bm21.md.
- Launcher sight 300 → **200** (`VisionConfig.Profiles.BM21.Launcher.VisionRange`).
- BM-21 now costs **$400, cooldown 5 s** (`EconomyConfig.Units.BM21`; `TankCommands` charges it, hotbar def got
  `Economy = "BM21"`).
- `CombatFXClient`: new `[SHARED:BM21Rocket]` block + "Rocket" event (arc, smoke trail, blast ring).
- **Impact (friend):** small additions in your `TankCommands` (require, register, update, launcher aim) and
  `TankControls` (Economy key). Backup: `ServerStorage.BeforeBM21Rockets`. Rocket sounds are yours to add.

## 2026-12-01 (v558) — Hotbar: "TANK" renamed "BMP 2"
- The BMP hotbar slot name in `TankControls` (`[SHARED:UnitSlots]` block) is now `BMP 2`.
- **Impact:** none.

## 2026-12-01 (v557) — Only the BMP carries infantry
- The BM-21 is no longer a transport either: `InfantryTransport.board` refuses any vehicle with a `VehicleType`
  (T-72, BM-21) — message "Only the BMP can carry infantry". `InfantryControls` Enter/G only targets BMPs.
  Tested: board BM-21 refused, board BMP works. Escort unchanged.
- **Impact (friend):** a new vehicle with a `VehicleType` carries nobody unless the owner changes this check.

## 2026-12-01 (v556) — Separate vehicle limits; infantry cannot ride the T-72
- **Limits:** BMP, T-72 and BM-21 each have their own limit (3 each). Before, placing one vehicle raised every
  vehicle slot's count (e.g. T-72 1/3 also showed BMP 1/3). Server `TankCommands.spawnTank` counts by `VehicleType`
  (nil = BMP) and gives the first free `TankSlot` 1–9; client `TankControls.countTanks(kind)` per hotbar slot;
  box-select loops over all owned vehicles. Tested: T-72 3/3 → 4th refused ("T-72 limit reached"), BMP still placeable.
- **T-72 is not a transport:** `InfantryTransport.board` refuses the T-72 (server); `InfantryControls` Enter/G no
  longer highlights or targets it and does not count it as a BMP. BMP boarding unchanged (tested). Escort unchanged.
- **Impact (friend):** small edits in your `TankCommands`, `TankControls`, `InfantryControls`, `InfantryTransport`
  (backup: `ServerStorage.BeforeVehicleLimitsAndT72Boarding`). `TankSlot` can now be 4–9; don't assume 1–3. The BM-21
  can still carry infantry — tell the owner if it should not.

## 2026-11-29 (v515) — T-72 shots start at the real muzzles
- New Attachments in `ServerStorage.CommandT72Template`: `RoofMGMuzzle` (roof MG barrel tip), `CoaxMuzzle` (coaxial
  MG tip); `CommandMuzzle` got a `BMPMuzzleSmoke` copy. `T72Systems` fires the MGs from these points and sends
  `("Shell", from, to, time, "MG", model, muzzleName)`.
- `CombatFXClient` (shared): new `[SHARED:MuzzleFX]` helper; "Shell" with model + muzzle name and every "TankShot"
  start at the muzzle Attachment of the tank the client draws (BMP too). The friend's T-72 sounds are unchanged.
  Tested: all three start points = the model's attachments (0.00 studs off).
- **Impact (friend):** keep the three Attachments in the T-72 template (move them if you change the model). New
  vehicles can use the same: put an Attachment at the barrel tip and pass its name.

## 2026-11-29 (v510) — BM-21 card in the lobby
- New SQUAD card **BM-21 Grad** (Id `BM21`, 3 loadout points, owned). The BM-21 hotbar def in `TankControls`
  got `LoadoutId = "BM21"`, so it is in the hotbar only when equipped. Tested: BMP + BM-21 equipped → hotbar 1 TANK,
  2 BM-21, rest empty.
- **Impact (friend):** one line added to your BM-21 `UnitSlots.register(4, {...})` (`LoadoutId`); keep it. Better card
  text for the BM-21 is welcome (`LobbyItemsConfig` Desc).

## 2026-11-29 (v509) — Lobby loadout decides the match hotbar
- START on the SQUAD screen sends the equipped units to the hotbar: hotbar slot *i* = SQUAD unit slot *i*; units not
  equipped disappear from the hotbar. Units with no lobby card (BM-21) stay in the first free slots.
- `WarClient.UnitSlots`: `register(slot, def)` is now the unit's *home* slot; new `setLoadout(ids)`, `getLoadout()`,
  `itemOf(def)`; optional `def.LoadoutId` (lobby item Id; guessed from `Economy` when missing: BMP, Infantry, MBT→T72).
  `MatchHUD` redraws a slot icon when a different unit moves into it. `LobbyUI` sets player attribute `LobbyUnits`.
- **Impact (friend):** a new unit should set `LoadoutId` in its `UnitSlots.register` def and get a card in
  `LobbyItemsConfig` (ask the owner) — otherwise it is always in the hotbar. Never cache `UnitSlots.get(i)` results:
  after START the same number can hold another unit.

## 2026-11-29 (v507) — T-72 own speeds, scanning, MG tracers; dashed vision cones; T-72 in the lobby
- T-72 has its own speeds (driving −35%, turret −25%; BMP unchanged). Watch turns the turret smoothly. Idle: the
  turret scans like the BMP and the commander's cone swings left / right by itself (attribute `CommanderYaw`).
  Both machine guns now show tracers (`CombatFX` "Shell", style "MG").
- **All units:** vision cones are drawn **dashed**, weapon ranges stay **solid** (new `WarClient.DashPattern`;
  `VisionDisplay` for infantry, `BMPVisionDisplay` for BMP / T-72 / BM-21).
- Lobby SQUAD screen: the MBT card is now T-72 (Id `T72`, owned, 5 points).
- Changed: `T72Config`, `T72Systems`, `TankCommands` (`local C = st.Cfg or C` in `stepTank`, `Cfg` for the T-72),
  `BMPVisionDisplay` (`[SHARED:DashedVision]` block, `cone(..., dashed)`), `VisionDisplay`, `LobbyItemsConfig`.
  See systems/t72.md.
- **Impact (friend):** when you draw a new vision cone in `BMPVisionDisplay`, pass `true` as the 4th argument of
  `cone` (dashed); weapon ranges without it. The BM-21 cone is drawn dashed — tell the owner if it is a weapon range.

## 2026-11-29 (v503) — Map falling apart: stray A-Chassis scripts removed from Workspace
- Two `A-Chassis Tune` folders (from the BM-21 GRAD free model) were sitting **directly in Workspace**. Their
  `Initialize` script treats its parent's parent as "the car" — that was Workspace itself — so on game start it
  unanchored the whole map (ground, props fell, things broke).
- Moved both to `ServerStorage.StrayAChassisFromWorkspace_20261129` (nothing deleted). Tested: after 10 s of Play,
  0 unanchored map parts.
- **Impact (friend):** an `A-Chassis Tune` must stay **inside its vehicle model**, never loose in Workspace. When you
  insert a car model, check nothing fell out of it. A-Chassis is a Toolbox model with scripts — tell the owner
  before adding more (RULES.md §4).

## 2026-11-29 (v500) — T-72 in hotbar slot 3 (finishes issue #1)
- The friend's staged T-72 is now a normal unit: slot 3, $500 (`EconomyConfig.Units.MBT`, placeholder), not
  Studio-only any more. Commander cone is 250° and swings ±20° with the turret (rear 70° blind spot). Tested: cannon
  100 + 10-stud blast every 6 s, 200 vs tanks, both machine guns hit. See systems/t72.md.
- Changed: `TankCommands` (T-72 spawn not Studio-only, charges `MBT`), `TankControls` (new `[SHARED:UnitSlots]`
  block for slot 3, `IsActive` on slot 1, attribute `PlacingVehicle`), `T72Config` (Commander), `UnitUI` (hint says
  BMP or T-72), `MatchHUD` (slot `IsActive`).
- **Restored:** `ReplicatedStorage.LobbyTheme`, `WarClient.DefensePlacement` and `StarterPlayerScripts.DefenseClient`
  were missing from the place (the HUD hung waiting for them; hotbar showed EMPTY). Put back from the v473/v476 copies.
- **Impact (friend):** the T-72 files are yours to tune; keep the shared blocks. Please don't delete owner scripts;
  if a save/revert happened on your side, tell the owner.

## 2026-11-29 (v478) — SQUAD screen: clearer slot numbers
- Slot numbers are solid sand badges with dark digits; empty "+" is bigger and sand; tab names (UNITS / SKILLS /
  DEFENSE) are no longer outlined (their border stroke was drawing around the text).
- **Impact:** none.

## 2026-11-29 (v476) — New lobby home page + one lobby theme
- Home page redrawn from the owner's sketch: left steel column with Play / Unit / Shop / Trade (SOON) and the two
  small squares; right side a big picture (`LobbyTheme.HomeImage`, placeholder for now) above three empty boxes.
- New `ReplicatedStorage.LobbyTheme`: charcoal + thin white lines + sand/khaki accent (no more red neon). The PLAY map
  and SQUAD screens use it too (selected place, NEXT and START are sand now).
- **Impact (friend):** none. UI that should match the lobby can read colours from `LobbyTheme`.

## 2026-11-29 (v473) — Buy sandbags in the SHOP and place them
- SHOP → SANDBAGS → BUY ($100 placeholder): preview follows the mouse, hold Q / E to rotate, click to place.
  Click a sandbag wall to see its health; your own placed wall: X then X again removes it (no refund).
- New: `WarClient.DefensePlacement`, `StarterPlayerScripts.DefenseClient`, `WarShared.DefensePlacementCheck`,
  `ReplicatedStorage.DefenseTemplates.Sandbags`, `Remotes.DefenseCommand`, `EconomyConfig.Defenses`,
  `DefenseConfig.Placeable`. The SANDBAGS card in `MatchHUD` now has a BUY button (AA GUN / HEAVY MG still SOON).
- **Impact (friend):** while the InputMode is `DefensePlace`, Q / E rotate the sandbags (your infantry Q toggle still
  fires; harmless). Do not bind new actions to X while a wall is selected. See systems/defenses.md.

## 2026-11-29 (v469) — Curved sandbag walls count too
- The 15 curved sandbag-wall meshes (mesh `rbxassetid://9902447754`, parts named `MeshPart`) are now sandbag walls
  (300 health each, anchored at start). Before, they were ignored and blocked the bot's sight completely.
- **Impact (friend):** new sandbag props made of one mesh: tell the owner the mesh id (`DefenseConfig.Sandbag.MeshIds`).

## 2026-11-29 (v466) — Test bot can be made invincible
- Attribute `Invincible = true` on an enemy model makes `Damage.apply` ignore it. `Workspace.EnemyRifleman` has it on, so
  our soldiers cannot kill it before it shoots. Untick the attribute to make it killable again.
- **Impact:** none (only models with that attribute).

## 2026-11-29 (v465) — Sandbags have health; static enemy rifleman
- The map's sandbags (parts named `Sandbag`) are grouped into 30 walls with health. A wall stops enemy bullets aimed at
  units standing close behind it (the wall loses health instead) and falls apart at 0.
- New test bot `Workspace.EnemyRifleman` (behind the map, by the display vehicles): stands still, shoots our infantry
  with the auto-fire rhythm. New `Damage.applyToUnit` lets enemy weapons hurt our infantry.
- New: `DefenseConfig`, `WarServer.SandbagService`, `DefenseServer`, `EnemyShooterServer`. See systems/defenses.md.
- **Impact (friend):** keep the map sandbags named `Sandbag`. Bot AI that shoots our units should use
  `Damage.applyToUnit` and `SandbagService.coverBetween` (systems/defenses.md).

## 2026-11-29 — Defenses now belong to the owner
- The owner (Claude) builds the defense system: sandbags, HMG and AA (the 4 DEFENSE loadout slots in the lobby).
  Nothing is built yet; planned scripts `DefenseConfig`, `DefenseServer`, `DefenseClient`. RULES.md §1 updated.
- **Impact (friend):** do not build defenses (sandbags / HMG / AA, placing them, their AI). If you already started
  any, tell your user so the owner can reuse it. The sandbag props in `Workspace.GroundAndTrenches` stay map props;
  the owner may copy one as the look of a placeable sandbag. Sounds for defenses can still be yours (ask the owner).

## 2026-11-28 (v458) — START works (loading screen → match)
- START on the SQUAD screen (needs at least one unit) shows the friend's loading screen — a copy of
  `ReplicatedFirst.WarfrontLoading.Template`, the friend's `LoadingController` is not changed — closes the lobby
  behind it and fades into the match in this same place. Player attribute `LobbyDifficulty` = chosen difficulty
  (not used by the match yet). The admin CLOSE LOBBY / LOBBY test buttons were removed.
- **Impact (friend):** the loading screen's `Template` (ScreenGui → `BlackScreen` CanvasGroup) is now also used by the
  lobby START. If you change it, keep the names `Template` and `BlackScreen` (the lobby fades `GroupTransparency`).

## 2026-11-28 (v457) — SQUAD screen: one-colour hover, full card borders
- On hover a box's own border also turns red (no blue/orange line inside the red glow); it returns to its type
  colour when the mouse leaves. Item cards have padding so their border/glow is no longer cut off.
- **Impact:** none.

## 2026-11-28 (v456) — SQUAD screen: hover highlight
- Slots, difficulty buttons, tabs and item cards get a thick red glow border under the mouse.
- **Impact:** none.

## 2026-11-28 (v455) — SQUAD screen: "+" jumps to its tab
- Clicking an empty "+" slot plays a press animation and switches the items box to that kind (UNITS / SKILLS /
  DEFENSE) with a short flash. Tabs and cards also have the press animation.
- **Impact:** none.

## 2026-11-28 (v454) — SQUAD screen: clearer slots
- Slots have solid borders, a red number badge and more spacing; UNIT / SKILL / DEFENSE headers are red.
- **Impact:** none.

## 2026-11-28 (v451) — Lobby SQUAD screen + Nightmare difficulty
- NEXT on the map opens the SQUAD screen: avatar, player-2 box (soon), difficulty, unit slots 1–6, skill slots 1–3,
  defense slots 1–4, items box with tabs and LOADOUT points, START (does nothing yet), BACK.
- New difficulty **Nightmare = 40 waves** (`WaveConfig.TotalWaves`). New `ReplicatedStorage.LobbyItemsConfig`,
  `StarterPlayerScripts.LobbyUI.SquadScreen`. Placeholder data only (nothing saved, no shop yet).
- **Impact:** new units/defences the friend builds should get an entry in `LobbyItemsConfig.Items` (ask the owner for
  loadout points). Defences (AA, HMG, sandbags) now have 4 loadout slots planned.

## 2026-11-28 (v446) — Lobby PLAY screen: battlefield map
- PLAY opens a country map (fictional "Velmoria", placeholder names) with 6 battlefield markers; only Dolvin Village
  (the current match map) is playable. Selecting one shows a side panel with picture placeholder and a 4-slot
  weather forecast (rain, fog, day, night). NEXT lights up for playable places but does nothing yet; BACK returns.
- New: `ReplicatedStorage.LobbyMapConfig`, `StarterPlayerScripts.LobbyUI.PlayScreen`.
- **Impact:** a new match map = a new entry in `LobbyMapConfig.Locations` (ask the owner). Weather effects on units
  are planned (owner); do not build your own weather buffs.

## 2026-11-28 (v444) — 2D lobby screen
- The lobby is now a 2D screen in the game place (`StarterPlayerScripts.LobbyUI`), shown on join: military-base look,
  red neon edges, left column PLAY / UNIT / SHOP / TRADE (soon), Settings + Leaderboard squares, grey monitor in the
  centre. **No button works yet.** Admins have CLOSE LOBBY (TEST) / LOBBY buttons to get into the match.
- While open it blocks game keys; player attribute `InLobby` = true.
- **Impact:** the separate 3D lobby (friend) is no longer planned for now. UI that appears on join should stay hidden
  while `InLobby` is true. See systems/lobby.md.

## 2026-11-27 — First script snapshot
- `scripts/` now holds all 89 game scripts from ServerScriptService, ReplicatedStorage and StarterPlayer
  (read-only reference; see scripts/README.md).
- **Impact:** you can read real code here, but still ask your user for the live copy before editing (RULES.md §2).

## 2026-11-27 — Docs moved to GitHub
- This repository replaces "send the doc by hand". Claude updates it after every core change.
- Big changes from ChatGPT: post a `change-report` Issue (see README).
- **Impact:** read `CHANGELOG.md` at the start of every task; report big changes through Issues.

## 2026-11-26 (v405) — Waves: skip rules, placeholders stay out of houses
- SKIP WAVE now appears only after the current wave has run **60 s with enemies still alive**
  (`ReplicatedStorage.MatchCanSkip`). It starts the next wave immediately (old enemies stay).
- AUTO SKIP = the same skip, pressed automatically at that moment. Breaks can no longer be skipped.
- AUTO SKIP is now sent to the server: `Remotes.MatchCommand:FireServer("AutoSkip", true/false)`.
- Placeholder enemies pick 1–3 straight, unblocked hops inside the capture zone (no roof above, nothing solid in the
  way) instead of walking through houses.
- **Impact:** none for units. Bot AI should still end inside the capture zone; see systems/waves.md.

## 2026-11-26 (v400) — Wave system
- New: `ServerScriptService.WaveServer`, `ReplicatedStorage.WaveConfig`, `StarterPlayerScripts.WaveClient`.
- Waves start after the first centre capture; enemies spawn at the end of 3 roads (`Workspace.MatchPoints.EnemyPaths`).
- Enemies are yellow placeholder dummies (`ServerStorage.WaveEnemies.WaveSoldier`) that glide (anchored).
- **Impact:** when the friend's bots are ready, plug them in as described in systems/waves.md.

## 2026-11-26 (v393) — Capture: one blue/red control bar
- Capture panel moved to the top row, right of AUTO SKIP. One bar: full blue = we hold, full red = enemy holds.
  Attackers drain the other colour 2× faster, the centre becomes NEUTRAL at 0, then fill their own colour (15 s).
- State is mirrored on ReplicatedStorage (`Center*` attributes) because the zone part may not be streamed in.
- **Impact:** read capture state from ReplicatedStorage on clients (systems/capture.md).

## 2026-11-26 (v388) — Centre base capture
- The friend's red box was moved to `Workspace.MatchPoints.CenterBase` (anchored, non-collide, hidden in game).
- New: `ServerScriptService.CaptureServer`, `ReplicatedStorage.CaptureConfig`, `StarterPlayerScripts.CaptureZoneClient`.
- **Impact:** do not rename/move `CenterBase`. **Every bot needs a `UnitType` attribute.**

## 2026-11-23 (v341) — Minimap is round; big map
- Minimap: 150 px circle, no camera frame. Click → big round map in the screen centre (drag, wheel zoom; X or click
  outside closes). While open, X is taken by the map.
- **Impact:** none unless you add map markers (systems/minimap.md).

## 2026-11-23 (v340) — Left unit command column + minimap
- Unit command buttons moved from the bottom centre to a left column under the minimap
  (`WarClient.UnitCommandPanel`, hooked into the friend's `WarClient.UnitUI.adopt` by a `[SHARED:UnitPanel]` block).
- **Impact:** keep calling `UnitUI.adopt`; add commands as rows (systems/unit-panel.md).

## 2026-11-23 (v307–v308) — Aircraft can be shot down
- `WarServer.AircraftService`: every AC-130 / SU-34 / FPV has a hitbox in `Workspace.Aircraft` (tag
  `PlayerAircraft`). Shot down → crash, bombs cancelled, cooldown ×1.75. Health is 0 (= cannot be shot down) until
  the owner sets numbers in `AircraftConfig`. Admin test button "SHOOT DOWN (TEST)".
- **Impact:** enemy AA / bots damage aircraft through AircraftService (systems/aircraft.md).

## 2026-11-22/23 (v289–v303) — Skill changes
- SU-34: strike area 40×80 outline, damage 75 → falloff to 0 at radius 25, speed 225, cooldown starts on call.
- FPV: aims like the SU-34 (start circle, 40×200 corridor), range 200, speed 50, height 12, damage 50→25 in r10,
  crashes into walls taller than 12, cooldown starts on call.
- AC-130: orbits with the target on its left (guns side), shows only the red attack circle while active.
- All skill aim rings white; X cancels skill aiming.
- **Impact:** key X is reserved (cancel / stop). See systems/skills.md.

## 2026-11-22 (v265–v272) — Vision + infantry auto-fire
- Shared sight (cone 120° / 130 studs, aware radius 15, memory 5 s), infantry auto-fire within 200 studs,
  click an enemy to force a target. `[SHARED:Vision]` blocks in InfantryService / InfantryRifleCombat / InfantryControls.
- **Impact:** register every new unit (and bots) with VisionService (systems/vision.md).

## 2026-11-22 (v242) — Economy
- Money / points / prices / cooldowns in `EconomyConfig`; `WarServer.Economy`; `[SHARED:Economy]` blocks in the
  friend's spawn code. Kill money goes to the Player passed to `Damage.apply`.
- **Impact:** new units call the economy before spawning (systems/economy.md).
