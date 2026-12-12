# Engineer unit (upgrades)

Owner's system, added 2026-12-12 (v862). The engineer unit is for the late game: it upgrades your other units so they
can keep up with the later waves. **Only the damage upgrade exists so far**; health, sight range and sight angle
will be added later in the same shape.

## How it plays
- Hotbar slot 6, card **ENGINEER TEAM** in the lobby SQUAD screen. Costs `EconomyConfig.Units.Engineer`, max
  `EngineerConfig.MaxPerPlayer` (1).
- Placing it uses the friend's square preview (`WarClient.UnitPlacementVisual`): Q / E rotate. The square is green
  where it can stand and red where the server would refuse (same rule as SHOP defences,
  `WarShared.DefensePlacementCheck`).
- One placement makes:
  - a **research depot**: plain blocks for now. It has a floor, two side walls and a roof, and is open at the front
    and back. Its parts cannot be hit or collided with, so vehicles drive straight through. The idea is to put it in
    front of the base so tanks pass through it and get upgraded.
  - **6 engineers**: plain orange blocks for now. Click one or drag a box to select them, then click the ground to
    walk there (X = stop, Esc = deselect). A yellow ring shows their upgrade radius.
- Upgrading:
  - A unit standing **inside the depot** is upgraded fast (`DepotTime` per level).
  - A unit **within `EngineerRadius` of the engineer team** is upgraded slowly (`EngineerTime` per level).
  - Progress is kept when the unit leaves the zone.
  - Every player's units can be upgraded (co-op), not only the engineer owner's.
- A small yellow label with a progress bar, e.g. `DMG 1/3  DEPOT`, floats over a unit while it is being upgraded.

## Numbers: `ReplicatedStorage.EngineerConfig`
All of these are proposals; the owner has not fixed them yet.

| Unit | Max levels | Damage per level | Depot time per level | Engineer time per level |
|---|---|---|---|---|
| BMP | 3 | +15 % | 8 s | 24 s |
| T-72 | 3 | +10 % | 10 s | 30 s |
| BM-21 | 2 | +15 % | 10 s | 30 s |
| Infantry | 3 | +10 % | 6 s | 18 s |
| Sniper | 2 | +15 % | 6 s | 18 s |

Other values:
- Engineer unit price: $300.
- Engineer team: 6 engineers, walk speed 6, health 60, upgrade radius 15.
- Depot: 14 × 8 × 20 studs, health 800.
- Enemies cannot hit the engineers or the depot yet.
- Upgrades are free (no money per level) for now.

## Code
- `ServerScriptService.EngineerServer` places the unit, walks the engineers and runs the upgrade tick (every
  0.25 s). It uses `Remotes.EngineerCommand` (`Place`, `Move`, `Stop`), and everything it makes goes to
  `Workspace.EngineerUnits`.
- `StarterPlayerScripts.EngineerControls` handles the hotbar slot, the preview, selection (it registers in
  `WarClient.UnitSelection` as `"Engineer"`), the command panel (`UnitCommandPanel`, title ENGINEERS) and the
  labels.
- Attributes on the upgraded unit model:
  - `UpgradeDamageLevel`, `UpgradeDamageMax`
  - `UpgradeDamageProgress` (0–1)
  - `UpgradeDamageMult` (1 + level × PerLevel)
  - `UpgradeStat` and `UpgradeBy` (`Depot` / `Engineers`), set only while it is being upgraded
- Unit kind:
  - Vehicles use `VehicleType` (no `VehicleType` = BMP).
  - Soldiers whose `InfantrySlot` is above `InfantryConfig.MaxPerPlayer` are snipers; the rest are infantry.

## How the damage upgrade reaches the weapons
- `WarServer.Damage.apply(..., firingUnit)` multiplies the damage by `firingUnit`'s `UpgradeDamageMult`.
- `Damage.radial` takes a new `opts.Unit` (the firing unit) and passes it on.
- The weapons pass their unit:
  - BMP shell (`TankCommands`, `Unit = st.Model`)
  - T-72 cannon and machine guns (`T72Systems`)
  - BM-21 rockets (`BM21Rockets`)
  - infantry and sniper rifles (`InfantryRifleCombat` already passed the soldier model)
- A tank shell that hits a soldier still uses the old kill-or-65 % rule, so the upgrade does not change it. It counts
  against vehicles and other targets.
- **For new weapons:** pass the firing unit model (`Damage.apply` 7th argument, or `Unit =` in `Damage.radial`
  opts), or the upgrade will not count for that weapon.
