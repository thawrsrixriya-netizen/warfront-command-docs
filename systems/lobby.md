# Lobby (owner) — `StarterPlayerScripts.LobbyUI`

The lobby is a **screen inside the game place** (2D menus; since v623 the home page shows the live 3D map behind them; no separate lobby place for now). It is the first thing a
player sees on join, drawn over the match.

## Theme — `ReplicatedStorage.LobbyTheme` (2026-11-29; lobby pages use its `Hud` table since v665)
- "Field ops": charcoal panels, **thin white lines**, white bold text (Gotham Black), **sand/khaki accent** for
  hover, selected items and the main buttons (START, NEXT). Red only for warnings. All lobby screens read their
  colours from `LobbyTheme`; change a colour there and every screen follows.

## Home page (2026-12-03, v623) — live 3D map behind the menu
- The background is **the real map, live**: the camera looks at the friend's **BM-21 Grad rocket scene**
  (trucks firing, soldier in front, around x 5 / z -1540). Camera numbers: `LobbyTheme.HomeCamera`
  (`Eye`, `Look`, `FOV` 62, `Yaw` / `Pitch` = degrees it turns toward the mouse, `Slide`). The client keeps that area
  streamed in (`RequestStreamAroundAsync`) while the lobby is open.
- **Mouse drift:** moving the mouse turns the camera a little toward it and moves the menu a little the other way,
  plus a slow idle sway. The menu frames are never rotated (a rotated parent turns off `ClipsDescendants`).
- Layout (from the owner's reference picture; its currency bar, promo card and bottom-right tiles left out):
  top-left **player card** (headshot, display name, @name), **logo** "WARFRONT / COMMAND" (italic, sand), then the
  menu: big sand **PLAY** (subtitle "SELECT MAP • SQUAD • DEPLOY"), **UNIT**, **SHOP**, **TRADE** (`SOON`).
  Top-right squares: **Leaderboard**, **Settings**. Dark fades on the left / top / bottom keep the text readable.
- **Hover:** the button grows (×1.06), gets a thick white outline, its text slides right and the sand strip widens.
  Click = small press bounce.
- The page background is see-through only on the home page; behind the PLAY map and SQUAD screens it is solid as before.
- While the lobby is open, the other ScreenGuis (match HUD, minimap, test buttons...) are switched off and switched
  back on when it closes (only the ones the lobby switched off). Screens with DisplayOrder above 50 (loading screens)
  are left alone. On close the camera goes back to the character (`Custom`, FOV restored).
- Backup of the old 2D home page: `ServerStorage.LobbyBefore3DHome`.
- **Colours (since v666): gold + white + black** on every lobby page (`LobbyTheme.Hud`): black backgrounds, gold
  lines / contour lines / labels / corner marks, thin white edges, bright gold for PLAY / NEXT / START and the selected
  item. (v665 was cyan + orange; backup `ServerStorage.LobbyBeforeGold`.) The `Hud` key names stay (`Cyan` = main
  gold, `Orange` = bright gold, `Edge` = white). The old keys at the top of `LobbyTheme` stay for `BM21RocketHUD`.
- **Page change wipe:** PLAY, BACK and NEXT play a short wipe (black band with a gold edge sweeps left → right, ~0.5 s);
  the pages swap while it covers the screen.
- **Buttons (since v669):** NEXT, START and BACK use the shared module `LobbyUI.HudButton` — the same look as the
  home page PLAY button (bright gold gradient, stripes, black round icon, small line above a big italic title, gold
  corner marks; hover grows with a thick white edge). NEXT / START are "Primary" (gold when usable, dark + muted text
  otherwise); BACK is "Secondary" (dark, gold strip, like UNIT / SHOP). API in the module header.
- **Map left column (since v669):** black card with a white edge behind globe / radar / signal / cursor; white
  headings, white radar sweep and blips, signal bars mixed white and gold.
## PLAY screen (battlefield map) — `LobbyUI.PlayScreen` (child module) + `ReplicatedStorage.LobbyMapConfig`
**Tactical HUD style since 2026-12-03 (v663)**, colours from `LobbyTheme.Hud` (gold + white + black since v666; was cyan + orange).
Backup of the old version: `ServerStorage.PlayScreenBeforeHUD`.
- **Top bar:** `MAP` title, "OPERATIONS MAP // THEATER: VELMORIA", orange hatching, **BACK** (top right).
- **Centre = the map** (between the two columns, with corner marks, A–I / 10–90 coordinates and a cross-hair that
  follows the mouse):
  - land of the fictional country **Velmoria** (coastline + islands from `LobbyMapConfig`);
  - **topographic contour lines**: a height field = `LobbyMapConfig.Mountains` (bumps) + noise, rising from the coast;
    marching squares turns it into lines (every 4th line brighter). The bright line is the coast; 3 faint lines in
    the sea follow the coast (depth). Rebuilt when the screen size changes (~4,300 thin Frames, 60 fps in Studio);
  - grid every 10 % with small + marks, rivers (blue), dashed roads, country / sea names;
  - **markers** (square + name + `[ AVAILABLE ]` / `[ LOCKED ]`). Only **Dolvin Village** is playable.
- **Left column:** rotating globe + REGION / BATTLEFIELDS (open / total, from the config), radar with a sweep and one
  blip per battlefield, signal bars (decoration), and a live **CURSOR** readout (grid square, elevation from the
  height field, LAND / SEA).
- **Right column:** **TARGET AREA** panel — empty text until a marker is clicked, then name, grid code, status chip
  (AVAILABLE green / LOCKED orange), picture (`Image` in the config, empty = `[ NO IMAGE ]`), info text and the
  4-slot **weather forecast** (possible weather lit, the rest dimmed; forecast only). Under it **NEXT »**: orange when a
  playable place is selected → SQUAD screen; otherwise grey with the reason.
- An orange line runs from the selected marker to the panel; the selected marker pulses an orange ring.
- **Animation:** on open the columns slide in and the contour lines draw in level by level; a scan line sweeps the map
  every 6 s; the map (more) and the columns (less) drift with the mouse.
- Edit names, positions, coastline, mountains (= contour hills), rivers, roads and weather in `LobbyMapConfig`.
- The SQUAD screen uses the same HUD style (since v664).

## SQUAD screen (after NEXT) — `LobbyUI.SquadScreen` + `ReplicatedStorage.LobbyItemsConfig`
**Layout "B+" since 2026-12-04 (v708)** — owner picked it from 3 mock-ups. Backup of the previous version:
`ServerStorage.SquadScreenBeforeBPlus`. Colours `LobbyTheme.Hud`; everything sits on a 1600 × 900 stage scaled to the
screen (UIScale), so the layout keeps its proportions.
- **Centre — holo table with 6 pads = the squad.** Pad number = hotbar key in the match (pad 4 empty → hotbar 4
  empty). Back row pads 1–3 are smaller, front row 4–6 bigger (perspective). Each filled pad shows the unit's real 3D
  model turning slowly (ViewportFrame) and a chip `[key] NAME pts`.
  - Click a pad → picker beside it with model pictures; status per unit: points, `ON PAD n` (picking it moves/swaps
    it here), `HERE`, `[ SHOP ]` (not owned). `EMPTY THIS SLOT` clears the pad. Esc / click outside closes.
  - Hover a filled pad → card with name, points, key, **SWAP** (opens the picker) and **REMOVE**.
  - Loadout points bar above the table (`used / LoadoutPoints`). Too many points → message in the picker.
- **Left:** COMMANDER card = your own 3D avatar (a copy of your character; drag to turn), BRIEFING (target,
  waves + difficulty, units, skills, defense — live), a short how-to.
- **Right:** SKILL tiles 1–3 and DEFENSE tiles 1–4 → click opens the same picker (list style).
- **Bottom:** difficulty EASY 20 / NORMAL 30 / HARD 35 / NIGHTMARE 40 (selected = gold) + **START** (HudButton, gold
  with ≥ 1 unit). Top: title + target, P2 invite (soon), BACK.
- **Unit models:** `ServerScriptService.LobbyModelsServer` copies the friend's unit templates (ServerStorage
  `CommandTankTemplate` = BMP, `CommandInfantryTemplate` = Infantry, `CommandT72Template` = T72, `CommandBM21Template`
  = BM21) into `ReplicatedStorage.LobbyModels` at server start (scripts/sounds removed, anchored). The templates are not
  changed. New unit with a lobby card → add one line to its `MAP`.
- `state.Units` has 6 entries, `""` = empty pad; START → `LobbyUnits` e.g. `"BMP,Infantry,T72,,BM21,"` and
  `UnitSlots.setLoadout` keeps pad = hotbar slot (an empty string matches no unit, so that slot stays empty).
- **Units loadout → match hotbar (2026-11-29, v509):** on START the equipped units decide the hotbar: hotbar slot *i* =
  SQUAD unit slot *i* (keys 1–6 follow). Units that are not equipped are not in the hotbar. Units that have no lobby
  card yet stay available in the first free slots (none today). Without the lobby (Studio test with the
  lobby skipped) every unit stays on its normal slot. Player attribute `LobbyUnits` = the equipped ids, e.g. `"Infantry,T72"`.
  This is client-side only for now (the server does not check the loadout yet).
- Lobby unit cards: Infantry (2 pts), BMP (3), **T-72** (Id `T72`, was "MBT", 5), **BM-21** (Id `BM21`, 3),
  Special Forces (SHOP).
- **Still placeholder:** nothing is saved, the shop does not exist, "Owned" is fixed in `LobbyItemsConfig`. Skills and
  defense slots and the difficulty do not change the match yet.

## Behaviour today
- PLAY → map → NEXT → SQUAD → START works; **UNIT, SHOP, TRADE, Settings, Leaderboard and PLAYER 2 do nothing yet**
  (hover only). The owner designs each screen next.
- While open it covers the match and swallows game keys (1–6, M, WASD, arrows, Space, Q, E, Z, F, T, C, G, X), so
  nothing happens in the match behind it. Player attribute `InLobby` = true while open.
- **START** shows the friend's loading screen (a copy of `ReplicatedFirst.WarfrontLoading.Template`), closes the lobby
  behind it and fades into the match in this same place (separate match places come later). The chosen difficulty is
  stored in the player attribute `LobbyDifficulty` (not used by the match yet). The admin CLOSE LOBBY / LOBBY test
  buttons were removed.

## For the friend / ChatGPT
- Don't build another lobby UI; the friend's earlier 3D lobby plan is replaced by this 2D screen.
- Lobby systems (unit shop, LOADOUT, levels, Gem currency, saving) belong to the owner; propose ideas via your user.
- If your scripts show UI on join, check `player:GetAttribute("InLobby")` and stay hidden while it is true.
- **The home camera points at the Grad rocket scene in the map.** If you move, delete or rebuild that scene (or the
  soldier in front of it), tell the owner so `LobbyTheme.HomeCamera` can be moved too. Keep its effects running in
  the place (they are the lobby background).
- New full-screen ScreenGuis are hidden while the lobby is open; give a loading screen DisplayOrder above 50 if it
  must show over the lobby.
- Every decorative part in that scene must stay **anchored** (or welded to an anchored part); loose parts fall when the
  game runs (v624 fixed the hair and 18 flame/smoke decal parts; v676 the blood decal of the new soldier look).
