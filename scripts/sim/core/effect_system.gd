extends RefCounted
## Match-local observations. Queries read the same clocks as the simulation.
## Events stay local to the authority and require no history or snapshot fields.
const Catalog = preload("res://scripts/sim/core/effect_catalog.gd")
const Controls = preload("res://scripts/sim/core/control_system.gd")
const Fighter = preload("res://scripts/sim/core/fighter.gd")
const Heroes = preload("res://scripts/sim/heroes/hero_registry.gd")
const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")
const Hit = TraitHook.HitSource
const Id = Catalog.Id
const Tag = Catalog.Tag

signal applied(effect_id: int, source: StringName, actor_id: int, target_id: int)


func record(effect_id: int, source: StringName, actor_id: int, target_id: int) -> void:
	if applied.has_connections():
		applied.emit(effect_id, source, actor_id, target_id)


func record_damage(ctx: TraitHook.HitContext) -> void:
	if ctx.final_damage <= 0 or not applied.has_connections():
		return
	var id := Id.DAMAGE
	match ctx.source:
		Hit.POISON:
			id = Id.POISON_DAMAGE
		Hit.PROC:
			id = Id.REFLECT_DAMAGE
	record(id, ctx.effect_source(), ctx.attacker.id, ctx.victim.id)


## Called only in the confirmed motion branch. Some skills replace the
## standard impulse before the next tick and report their own motion.
func record_impact(ctx: TraitHook.HitContext) -> void:
	if not applied.has_connections():
		return
	var source := ctx.effect_source()
	var actor: int = ctx.attacker.id
	var target: int = ctx.victim.id
	record(Id.HIT_STUN, source, actor, target)
	if ctx.wall_launch:
		record(Id.WALL_ARMED, source, actor, target)
	if ctx.source == Hit.THROW:
		record(Id.GRAB_THROW, source, actor, target)
	elif ctx.source != Hit.SKILL or Id.KNOCKBACK in ctx.attacker.hero().effect_ids:
		if not ctx.dir.is_zero_approx():
			record(Id.KNOCKBACK, source, actor, target)
		record(Id.LAUNCH, source, actor, target)


static func active_ids(f: Fighter) -> Array[int]:
	var ids: Array[int] = []
	if not f.active or f.dead > 0.0:
		return ids
	var controls := Controls.active_mask(f)
	for kind in Catalog.CONTROL_IDS:
		if controls & kind:
			ids.append(Catalog.CONTROL_IDS[kind])
	if f.wall_armed:
		ids.append(Id.WALL_ARMED)
	if f.frozen > 0.0 and f.ice_cracked:
		ids.append(Id.ICE_CRACKED)
	if f.carried_by >= 0:
		ids.append(Id.ICE_CARRIED)
	if f.carrying >= 0:
		ids.append(Id.ICE_CARRY)
	if f.ice_flight > 0.0:
		ids.append(Id.ICE_FLIGHT)
	if f.bleeding > 0.0:
		ids.append(Id.BLEEDING)
	if f.hunt > 0.0:
		ids.append(Id.HUNT)
	if f.poisoned > 0.0:
		ids.append(Id.POISONED)
	if f.stealth > 0.0:
		ids.append(Id.STEALTH)
	if f.devil_energy > 0:
		ids.append(Id.VORTEX_CHARGE)
	if f.ice_steps > 0:
		ids.append(Id.BLINK_CHARGE)
	if f.is_armored():
		ids.append(Id.ARMOR)
	if f.shield > 0.0:
		ids.append(Id.SHIELD)
	if f.bolt > 0.0:
		ids.append(Id.BOLT)
	if f.hammer > 0.0:
		ids.append(Id.HAMMER)
	if f.held == Catalog.Item.BOMB:
		ids.append(Id.HELD_BOMB)
	if f.hitstop > 0.0:
		ids.append(Id.HITSTOP)
	if f.dash > 0.0:
		ids.append(Id.DASH)
	if f.dash > 0.025:
		ids.append(Id.DASH_PROTECTION)
	if f.dash_followup > 0.0:
		ids.append(Id.DASH_FOLLOWUP)
	if f.combo_left > 0.0 and f.combo > 0:
		ids.append(Id.COMBO)
	if f.recoil_velocity != Vector3.ZERO:
		ids.append(Id.RECOIL)
	if f.lunge > 0.0:
		ids.append(Id.LUNGE)
	if Heroes.Devil.is_rift_running(f):
		ids.append(Id.RIFT)
	if f.ledge != 0:
		ids.append(Id.LEDGE)
	var ice_cast := f.cast_pending and f.skin == Heroes.Id.ICE
	if ice_cast and not f.grounded:
		ids.append(Id.ICE_GLIDE)
	if f.charging or ice_cast:
		ids.append(Id.CHARGING)
	if f.punch_pending or f.cast_pending or f.dive_windup > 0.0:
		ids.append(Id.WINDUP)
	elif f.recovery > 0.0 or f.cast > 0.0 or f.fist > 0.0:
		ids.append(Id.RECOVERY)
	if f.diving:
		ids.append(Id.DIVE)
	if f.dive_recovery > 0.0:
		ids.append(Id.DIVE_RECOVERY)
	return ids


static func has_active(f: Fighter, mask: int) -> bool:
	for id in active_ids(f):
		if Catalog.has(id, mask):
			return true
	return false


## Areas can outlive their owners. They never count as statuses on the owner.
static func areas(game) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cloud in game.clouds:
		if cloud.left > 0.0:
			result.append({"id": Id.POISON_CLOUD, "owner": cloud.owner, "center": cloud.p, "left": cloud.left})
	for f in game.players:
		if f.active and f.vortex_left > 0.0:
			result.append({"id": Id.VORTEX, "owner": f.id, "center": f.vortex_center, "left": f.vortex_left})
	return result
