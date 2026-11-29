# Lobby (2D, owner) — `StarterPlayerScripts.LobbyUI`

The lobby is now a **2D screen inside the game place** (no separate 3D lobby place for now). It is the first thing a
player sees on join, drawn over the match.

## Theme — `ReplicatedStorage.LobbyTheme` (2026-11-29)
- "Field ops": charcoal panels, **thin white lines**, white bold text (Gotham Black), **sand/khaki accent** for
  hover, selected items and the main buttons (START, NEXT). Red only for warnings. All lobby screens read their
  colours from `LobbyTheme`; change a colour there and every screen follows.

## Home page (owner's sketch, 2026-11-29)
- One frame with white edges. **Left column** (steel with faint diagonal streaks): black buttons with white edges
  `Play`, `Unit`, `Shop`, `Trade` (`SOON`); two small squares bottom-left: **Settings** and **Leaderboard**.
  Hover: sand edge + text, press animation.
- Double white line, then the **right side**: a big picture on top (`LobbyTheme.HomeImage`; empty = text
  `TEMPORARY IMAGE`), a double line, and **three empty boxes** below (content later).

## PLAY screen (battlefield map) — `LobbyUI.PlayScreen` (child module) + `ReplicatedStorage.LobbyMapConfig`
- PLAY opens a full-screen **country map** of the fictional country **Velmoria** (placeholder names): dark
  topographic style — land, islands, mountain relief, rivers, dashed roads, coordinate grid, sea name.
- **Markers** (diamond + underlined name) = battlefields. Today only **Dolvin Village** (the current match map) is
  playable; the other 5 show `LOCKED`.
- Click a marker → it turns red, a red line runs to the **right panel**: name, status (AVAILABLE / LOCKED),
  picture placeholder (`Image` in the config, empty for now), short info, and a **4-slot weather forecast**
  (RAIN, FOG, DAY, NIGHT; possible weather lit, the rest dimmed). Forecast only — players cannot pick weather.
  Planned: weather buffs/nerfs units (e.g. night = shorter sight, day = longer sight).
- **NEXT** (bottom right) turns red for a playable place and opens the SQUAD screen. **BACK** (top right) returns to the menu.
- Edit names, positions, coastline, mountains, rivers, roads and weather in `LobbyMapConfig` (owner's file).

## SQUAD screen (after NEXT) — `LobbyUI.SquadScreen` + `ReplicatedStorage.LobbyItemsConfig`
- Top: the player's avatar (tall box), a "+" box for PLAYER 2 (invite — soon), **START** (red; with at least one unit it starts the match, see below)
  and **BACK** (returns to the map). The chosen place is shown under the SQUAD title.
- Bottom, left to right: **difficulty** EASY 20 / NORMAL 30 / HARD 35 / **NIGHTMARE 40** waves (new difficulty;
  `WaveConfig.TotalWaves.Nightmare = 40`), **UNIT** slots 1–6, **SKILL** slots 1–3 + **DEFENSE** slots 1–4, and the
  **items box** (things bought in the shop): tabs UNITS / SKILLS / DEFENSE, item cards, a details strip and
  **LOADOUT used/10** (units cost loadout points: infantry 2, BMP 3, special forces 3, MBT 5).
- Click a card to equip/unequip it; click a filled slot to empty it. Not-owned items show `SHOP`.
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
