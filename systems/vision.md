# Vision + auto-fire (owner)

Files: `ReplicatedStorage.VisionConfig` (numbers), `ServerScriptService.WarServer.VisionService` (shared sight),
`ServerScriptService.WarServer.AutoFire` (infantry target picking), `StarterPlayerScripts.VisionDisplay` (cones/rings).
Never edit or remove `[SHARED:Vision]` blocks in the friend's infantry scripts.

## Rules of the game
- A unit SEES an enemy if the enemy is inside its sight cone (`VisionRange` studs, `VisionAngle` degrees, centred on
  the unit's facing) or inside `AwareRadius` (all directions), AND a raycast from the unit's eye to the enemy is not
  blocked. Parts with Transparency ≥ 0.9 do not block sight. Buildings/walls block sight and bullets; trees and bushes
  block sight only.
- Whatever any unit sees, every unit of every player sees. An enemy stays visible 5 s (`MemorySeconds`) after the last
  unit loses sight. Seen enemies get the attribute `Spotted = true`.
- A unit may only start shooting SEEN enemies (now, or in the last 5 s) within its `WeaponRange`. Clicking an enemy
  forces that target; when it dies the unit goes back to auto-fire. Units can move and shoot at the same time.
- **Target priority (since v564, `WarServer.TargetPriority`, all units):** enemies inside the centre base
  (`MatchPoints.CenterBase`) first, then the nearest. A unit keeps its current target while it is alive, in range and
  the shot is clear (even after it leaves our sight cones) and only switches for an enemy inside the base.
  API: `TargetPriority.choose(currentModel, fromPos, EnemyRegistry.all(false), canShoot(entry), canKeep(entry))`,
  `TargetPriority.inBase(pos)`, `TargetPriority.known(model)`.
- When a unit is shot it turns toward the shooter for `AlertSeconds`, so its cone can see the shooter. A squad turns
  together.
- Infantry profile today: cone 120° / 130 studs, aware 15, weapon 200. A 6-soldier squad is ONE viewer (one cone at
  the squad centre, average facing).

## When you make a NEW unit type (tank, BMP, special forces, MBT, enemy bot...)
1. Ask the owner for its numbers, then add a profile in `VisionConfig.Profiles` (only add; never change other entries):
   `Sniper = { VisionRange = 150, VisionAngle = 60, AwareRadius = 10, WeaponRange = 300, EyeHeight = 1.5 },`
2. On the SERVER, right after the unit is created:
```lua
local Vision = require(game.ServerScriptService.WarServer.VisionService)
Vision.register(model, {
    Team = "Player",            -- player units; enemy bots use "Enemy"
    Profile = "Sniper",         -- key in VisionConfig.Profiles
    GetYaw = function() return currentYaw end,  -- radians; facing = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
    GetEye = function() return root.Position + Vector3.new(0, 1.5, 0) end, -- nil when it cannot see (inside a vehicle)
    OnAttacked = function(fromPos) --[[turn the unit toward fromPos]] end,
    Group = "<ownerUserId>:<squadSlot>", -- OPTIONAL: same Group = ONE viewer (squad)
})
```
   Units that die or are destroyed are removed automatically.
3. To shoot, each server tick: `Vision.nearestVisible(position, profile.WeaponRange, "Player")`;
   `Vision.isVisible(model, "Player")` checks one enemy. Pass the owner Player as the 4th argument of
   `Damage.apply(model, amount, source, player)`. Infantry-like units can reuse `WarServer.AutoFire.update(st, rifleModule, "Profile")`.
4. Enemy weapons that hit a player unit must report it so the unit turns: `Vision.notifyAttacked(victimModel, shooterPosition)`
   (or `victimModel:SetAttribute("AttackedFrom", shooterPosition)`).
5. Enemy bots: register with `Team = "Enemy"`; they see player units with the same rules
   (`Vision.nearestVisible(position, range, "Enemy")`).
6. On screen: a unit shows its cone/ring when it has `VisionProfile` + `OwnerUserId` (set by register). Squads use the
   player attribute `InfantrySelectedSlots`; for other unit types ask the owner before changing VisionDisplay.
7. Bullets ignore trees and bushes (tags `TankReactiveTree`, `TankPassThroughVegetation`); sight does not.

## Fog of war: the dark map (owner, 2026-12-10)
- Places none of the player's units can see get a **thin dark shade lying on the ground** (like a cloud shadow, not white
  fog; roofs and trees are not covered); places a unit sees are clear. Cells are 4 studs.
  Sight = the same cones as above (`VisionConfig` profiles: cone + aware circle), cut short by buildings, trees and walls
  (parts with Transparency >= 0.9 do not block, same rule as the server).
- Server: `VisionService` sends the Player team's cones to all clients every tick on `Remotes.VisionCones`
  (packet `{ {eye, awareRadius, { {yaw, angleDeg, range}, ... } }, ... }`; squads merged like for spotting).
- Client: `StarterPlayerScripts.FogOfWar` draws the shade in `Workspace.ClientFX.FogOfWar`: each cell sits on its own ground
  height (raycast onto GroundAndTrenches / Terrain); the map is split in chunks and only chunks whose seen cells change
  are redrawn (cells with the same height merged into one part). Cells inside a cone are seen when nearer than the
  sight ray in their direction (no holes). Map size from the Workspace attributes `MiniMapCenter` / `MiniMapSize`.
  Numbers in
  `ReplicatedStorage.FogConfig` (CellSize 4, ChunkCells, Darkness 0.55, Lift, UpdateEvery, RaySpacing, HideUnseenEnemies).
- While the fog is on: enemies that are not `Spotted` are hidden on the client (LocalTransparencyModifier + their
  billboards), **sight cones are not drawn**, and **weapon range circles/arcs are dashed**.
  Displays read the player attribute `FogOfWar` (true/false).
- Test button top-right: `FOG OF WAR: ON / OFF (TEST)`. Default on (`FogConfig.DefaultOn`).
- New unit types: nothing extra to do — registering with `Vision.register` (Team "Player") is enough for it to clear
  the fog. Draw new sight cones only when `player:GetAttribute("FogOfWar") ~= true`.
