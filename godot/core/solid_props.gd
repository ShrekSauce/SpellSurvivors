class_name SolidProps
extends RefCounted
## Which spawned things are solid, and how big. Maps have their trees, rocks and fences (MapDef blockers); the things the run puts on top of the
## ground (chests, altars, shrines, the props of the team objectives) are solid too, so nobody walks through them. The list is rebuilt from the
## managers' state (which co-op clients receive in every snapshot, so a client's prediction sees the same circles as the host).
## Not solid: pickups (gold, gems, shards, the orb: you collect them by touching), the moving light, every enemy but the totems
## (which stand still), the treasure goblin. Projectiles ignore all of it, as they ignore trees and rocks (MapCollision).
## Every radius is smaller than the interaction radius minus the wizard's radius (0.5), so a wizard pressed against the edge can still use it:
## chest use 1.7, altar ring 2.8 / 3.6, shrine 3.0 / curse 1.9, rift 2.3, pedestal 2.2, brazier 1.3.

static var enabled := true         # dev: `--no-solid-props` turns every prop back into walk-through scenery (before / after bot comparisons)

const CHEST_R := 0.8
const ALTAR_R := [0.9, 1.4]        # AltarManager.Tier: ELITE, CHAMPION (the central crystal; the pillars stay walk-through so the ring is reachable)
const SHRINE_R := [0.9, 0.55]      # ShrineManager.Kind: CHARGE (the stone), CURSE (the obelisk)
const RIFT_R := 0.8
const PEDESTAL_R := 0.9
const BRAZIER_R := 0.45
const TOTEM_R := 0.55
const CRYSTAL_R := 0.9             # the Defend-the-crystal crystal

const GAP := 1.6                   # free width kept between a prop and the nearest tree / rock / wall / other prop when one is placed (1.6 wizard diameters)
const GAP_MIN := 1.0               # the least, once the first tries failed in a cramped clearing: still wide enough to walk through

## The clearance to ask of MapCollision.spawn_ok for a prop of radius `r` on try number `attempt` (of `soft_from`).
static func room(r: float, attempt := 0, soft_from := 20) -> float:
	return r + (GAP if attempt < soft_from else GAP_MIN)

## Flat (x, y, r) triples of everything solid right now.
static func build(chests: ChestManager, shrines: ShrineManager, altars: AltarManager, obj: ObjectiveManager, enemies: EnemyManager = null) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	if not enabled:
		return a
	if chests != null:
		for i in chests.count:
			if chests.opened[i] == 0 or chests.restocks():   # a taken chest that stands again keeps its collision; one that is gone does not
				_add(a, chests.pos[i], CHEST_R)
	if altars != null:
		for i in altars.count:
			_add(a, altars.pos[i], ALTAR_R[altars.tier[i]])
	if shrines != null:
		for i in shrines.count:
			_add(a, shrines.pos[i], SHRINE_R[shrines.kind[i]])
	if obj != null and obj.state != ObjectiveManager.State.NONE:
		match obj.kind:
			ObjectiveManager.Kind.RIFTS:
				for p in obj.pts:
					_add(a, p, RIFT_R)
			ObjectiveManager.Kind.ORB:
				if obj.pts.size() >= 2:
					_add(a, obj.pts[1], PEDESTAL_R)
			ObjectiveManager.Kind.BRAZIERS:
				for p in obj.pts:
					_add(a, p, BRAZIER_R)
			ObjectiveManager.Kind.DEFEND:
				if obj.state == ObjectiveManager.State.ACTIVE:
					_add(a, obj.center, CRYSTAL_R)
	if enemies != null:   # the totems (objective and ambush ones): enemies that never move, so they are scenery to walk round
		for p in enemies.totem_positions():
			_add(a, p, TOTEM_R)
	return a

static func _add(a: PackedFloat32Array, p: Vector2, r: float) -> void:
	a.append(p.x)
	a.append(p.y)
	a.append(r)
