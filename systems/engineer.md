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
  - **6 engineers = one team** (plain orange blocks for now). Clicking any of them, or dragging a box, selects all 6.
    Click the ground to walk there (X = stop, Esc = deselect).
- Upgrading:
  - A unit standing **inside the depot** is upgraded fast (`DepotTime` per level).
  - **Sending the team to units** (since v865) works like boarding a vehicle or a bunker: select the team, press
    **U** (or the "Upgrade a unit" button), then click one of your units. A vehicle counts as one unit; a soldier
    counts as his whole squad.
  - The team walks to the unit, stands in a ring around it, follows it, and upgrades it while it is within
    `EngineerRadius`.
  - The team can work on **2 units at once** (press U again for the second). It splits 3 + 3, and a third choice
    replaces the oldest. A yellow ring marks each chosen unit.
  - Speed:
    - Team on **1 unit**: `EngineerTime × SoloFactor`. That is 50 % of the time for vehicles and snipers (T-72:
      15 s) and 75 % for infantry (18 → 13.5 s).
    - Team on **2 units**: plain `EngineerTime` for each (T-72 30 s, infantry 18 s).
  - When a unit is fully upgraded or dies, the team drops it; a team left with one unit goes back to the 1-unit
    speed. Walking the team somewhere else, or X, forgets the chosen units.
  - Units the team was not sent to are no longer upgraded just by standing near the engineers.
  - Progress is kept when the unit leaves the zone.
  - **A squad is one unit** (since v867): the whole squad shares one level and one progress bar, and every soldier
    gets the same damage bonus, both in the depot and from the team.
  - Every player's units can be upgraded (co-op), not only the engineer owner's.
- Upgrade label:
  - Shows "DMG level/max" with a progress bar, plus "DEPOT" while inside the depot.
  - There is one label per vehicle and one per squad.
  - Since v867 the label is drawn on the screen layer and moved every frame, like the friend's TankLabels.
    BillboardGuis do not show in this game, so vehicles had no label before.
- A small yellow label with a progress bar, e.g. `DMG 1/3  DEPOT`, floats over a unit while it is being upgraded.

## Numbers: `ReplicatedStorage.EngineerConfig`
All of these are proposals; the owner has not fixed them yet.

The owner kept these numbers for now (2026-12-12). "Engineer time" is the time per level with the team on 2 units;
with the team on 1 unit it is × 0.5 (infantry × 0.75), set by `SoloFactor`.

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
