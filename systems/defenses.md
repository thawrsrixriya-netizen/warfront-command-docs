# Defenses (owner) — sandbags now, HMG / AA later

Defenses belong to the owner since 2026-11-29 (see RULES.md §1). Numbers: `ReplicatedStorage.DefenseConfig`.

## Sandbag walls — `WarServer.SandbagService` (started by `ServerScriptService.DefenseServer`)
- Uses the sandbags that are **already in the map**: every BasePart named `Sandbag` in Workspace (the friend's
  props, 333 bags). Nothing in the map was moved or renamed.
- At server start, bags that touch (closer than `LinkDistance` 1.6) form **one wall** (30 walls).
- **Curved whole-wall meshes** (one MeshPart = a whole curved sandbag wall, mesh ids in `MeshIds`, 15 in the map,
  named `MeshPart` at the top of Workspace) are one wall each, health `MeshWallHealth` (300). They are anchored at start.
  To add another sandbag mesh model, add its mesh id to `DefenseConfig.Sandbag.MeshIds`.
  Each bag gets the attribute `SandbagWall = <id>`.
- Wall health = bags × `HealthPerBag` (20), at least `MinHealth` (100). A 21-bag wall has 420.
- `Workspace.Defenses.SandbagWall<id>` is an invisible marker above each wall, with attributes `Health`,
  `MaxHealth`, `Bags` and a small health bar that shows once the wall is damaged.
- At 0 health the wall falls apart: the bags drop (unanchored) and vanish after `BreakCleanup` seconds.
- **Cover rule (no trench-style hiding):** a shot is blocked when its line passes a bag and the target stands at most
  `CoverDistance` (8 studs) behind that bag. The blocked bullet hits the wall and lowers its health instead.
  Standing behind the wall is enough; no crouching or special cover move. Sandbag walls never block the bot's line of
  sight (it sees over them and shoots the wall).
- API for other enemy weapons: `SandbagService.coverBetween(fromPos, targetPos) -> wall, hitPos | nil`,
  `SandbagService.damage(wall, amount)`, event `SandbagService.Broken(wallId)`.
- Our own bombs / skills do **not** damage sandbags (not decided yet).

## Static enemy rifleman (test bot) — `ServerScriptService.EnemyShooterServer`
- Model `Workspace.EnemyRifleman` (red dummy with a gun) stands behind the map next to the display aircraft and
  vehicles. The owner moves / copies it where needed. Any Model tagged `EnemyShooter` works the same.
- It **never walks**. It turns to the nearest of our infantry within `Range` (130) that it has a clear line to and
  shoots with the infantry auto-fire rhythm (semi shots, pauses, magazine 30, reload 2.5 s, 12 damage).
- It is an enemy (tag `Enemy`, `UnitType = Soldier`), so our units see and shoot it, and it shows the enemy HP bar.
  It is removed 3 s after death (no respawn). Not counted by the wave system.
- **Invincible test switch:** attribute `Invincible = true` on the model (set on `Workspace.EnemyRifleman`) → it takes
  no damage from anything (`Damage.apply` returns 0), so it keeps shooting for tests. Untick it to make it killable.
- Shot tracers reuse the infantry `Remotes.InfantryCommand` "Shot" event (the friend's `InfantryRifleFX`).

## Enemy damage to our units — `WarServer.Damage.applyToUnit(model, amount, source)`
- New in the owner's `Damage` module: enemy weapons hurt our infantry (models in `Workspace.CommandInfantry`)
  through this; event `Damage.UnitHit(model, amount, source)`. `Damage.apply` still only hurts enemies.
- Tanks / BMP have no health yet, so enemies do not shoot them.

## For the friend / ChatGPT
- Do not build defenses. Keep the map sandbags named `Sandbag`; new sandbag props with that name automatically
  become walls.
- Bot AI that shoots our units: call `Damage.applyToUnit` and check `SandbagService.coverBetween` first, so
  sandbags protect our units the same way.

## Buying and placing sandbags (SHOP) — `WarClient.DefensePlacement`, `ServerScriptService.DefenseServer`
- SHOP → SANDBAGS → **BUY** ($100, PLACEHOLDER, `EconomyConfig.Defenses.Sandbags.Cost`). A see-through curved
  sandbag wall follows the mouse: **hold Q / E** to rotate, **click** to place (green box = OK, red = blocked, the hint
  says why), **X / Esc / right click** cancels. Money is taken only when the wall is really placed.
- One bought wall = the curved sandbag mesh (`ReplicatedStorage.DefenseTemplates.Sandbags`), health 300
  (`DefenseConfig.Placeable.Sandbags`), max 20 per player. It protects exactly like the map walls.
- **Click any sandbag wall** (no other mode active): white outline + a panel with its health.
  Your own placed wall: **X**, then **X again within 3 s** removes it (deleted, **no money back**). Map walls and other
  players' walls cannot be removed. Esc or clicking elsewhere deselects.
- Server: `Remotes.DefenseCommand` — `("Place", "Sandbags", cframe)`, `("Remove", wallId)`; the server re-checks
  money, limit and the spot (`WarShared.DefensePlacementCheck`: flat ground, nothing solid in the way).
  Placed walls live in `Workspace.PlacedDefenses` (attributes `OwnerUserId`, `Placed`).
- Every wall part has attributes `SandbagWall` (id), `WallHealth`, `WallMaxHealth`.
- While placing, the InputMode is `DefensePlace`. Q / E / X are used only while placing or while a wall is selected.

## Heavy machine gun (HMG) — `WarServer.HMGService` (started by `DefenseServer`)
- SHOP → HEAVY MG → BUY: $200 (`EconomyConfig.Defenses.HMG`), max 5 per player, health 300
  (`DefenseConfig.Placeable.HMG`). Placed with the same ghost as sandbags (Q / E rotate, click place).
- Template `ReplicatedStorage.DefenseTemplates.HMG` (Model, PrimaryPart `Base`): `Wall` (sandbag mesh that carries the
  health and gives normal sandbag cover), `MG131` (`machine` = tripod, `Gun` = turning part), attachments
  `Base.GunMount`, `Base.GunnerSeat`, muzzle `HMGMuzzle`.
- **Gunner:** select infantry → G → click your own gun: the nearest free soldier of that squad walks to the seat
  (`ManningHMG = true`, state `st.HMG = {Phase = "Approach" | "Manned" | "Return"}`). Click the gun → G = out; he
  walks back to his squad centre. Without a gunner the gun does nothing.
- **Gun (`DefenseConfig.HMG`):** Range 250, Damage 18, Interval 0.4 s, Magazine 200, Reload 10 s, Arc 100°,
  Swivel ±30°, TurnSpeed 60°/s, ManualTurnSpeed 40°/s (hold Q / E while selected). Targets: `TargetPriority.choose`
  (centre base first) among seen enemies inside the arc with a clear shot.
- **Sight:** the nest is a Vision viewer (`VisionProfile = "HMG"`) only while manned: cone 100° / 90 + zoom 20° / 220.
- Attributes on the model: `Manned`, `Ammo`, `AmmoMax`, `ReloadUntil` (server time), `GunYaw` (degrees, relative),
  `SandbagWall` (id of its wall).
- Wall broken → gunner released, model removed after 4 s. X, X removes your own nest (no money back).
- FX: `CombatFX` "Shell" with style `"MG"` from `HMGMuzzle`.
