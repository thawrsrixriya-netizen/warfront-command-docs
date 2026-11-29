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
