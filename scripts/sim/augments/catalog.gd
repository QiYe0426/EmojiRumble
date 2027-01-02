extends RefCounted
## Built-in Hextech augment catalog (first batch: 17 universal augments).
## Pure simulation module — safe for both client and dedicated authority server.

const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")
const Registry = preload("res://scripts/sim/augments/augment_registry.gd")
const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")
const Effects = preload("res://scripts/sim/core/effect_catalog.gd")

enum Id {
	ONE_PUNCH = 1,
	LONG_ARM = 2,
	WING_CHUN = 3,
	REAPER = 4,
	STATIC_GLOVES = 5,
	BERSERKER = 6,
	JUGGERNAUT = 7,
	MINI_IMP = 8,
	SKYWALKER = 9,
	METEOR_SLAM = 10,
	PHANTOM_STEP = 11,
	SUPLEX_KING = 12,
	RAPID_CAST = 13,
	LIFE_DRAIN = 14,
	THORNS_SHIELD = 15,
	DEMOLITIONIST = 16,
	HAMMER_TIME = 17,
}


class OnePunchAugment extends AugmentDef:
	func _init() -> void:
		id = Id.ONE_PUNCH
		code = "one_punch"
		title = "一拳超人"
		description = "蓄力速度 +50%，蓄力重拳与冲拳的伤害及击飞额外 +50%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.charge_speed_scale *= 1.5

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.source == TraitHook.HitSource.PUNCH and ctx.heavy_punch and ctx.attacker.augments.has_augment(id):
			ctx.damage = maxi(1, roundi(float(ctx.damage) * 1.5))
			ctx.force *= 1.5


class LongArmAugment extends AugmentDef:
	func _init() -> void:
		id = Id.LONG_ARM
		code = "long_arm"
		title = "长臂猿人"
		description = "普攻索敌距离 +100%、开角 +50°"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.fist_range *= 2.0
		stats.fist_angle = minf(175.0, stats.fist_angle + 25.0)


class WingChunAugment extends AugmentDef:
	func _init() -> void:
		id = Id.WING_CHUN
		code = "wing_chun"
		title = "咏春连打"
		description = "普攻挥拳与后摇速度 +50%，三段连击最后一拳额外附带 1.2 秒减速"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.punch_speed_scale *= 1.5
		stats.fist_time /= 1.5

	func on_after_damage(ctx: TraitHook.HitContext) -> void:
		if ctx.self_hit or ctx.protected or ctx.victim.dead > 0.0:
			return
		if ctx.source == TraitHook.HitSource.PUNCH and ctx.attacker.combo == 3 and ctx.attacker.augments.has_augment(id):
			ctx.victim.slowed = maxf(ctx.victim.slowed, 1.2 * ctx.victim.stats.cc_duration_scale)
			ctx.game.effects.record(Effects.Id.SLOW, code, ctx.attacker.id, ctx.victim.id)


class ReaperAugment extends AugmentDef:
	func _init() -> void:
		id = Id.REAPER
		code = "reaper"
		title = "收割时刻"
		description = "对手受击越高击飞越强（300% 受击吃满 +100%）；每次击杀降低自身 35% 受击"
		tier = Tier.GOLD

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.attacker.augments.has_augment(id):
			var bonus := clampf(float(ctx.victim.hp) / 300.0, 0.0, 1.0)
			ctx.force *= 1.0 + bonus

	func on_ko(game, killer, _victim) -> void:
		if killer.augments.has_augment(id):
			var before: int = killer.hp
			killer.hp = maxi(0, killer.hp - 35)
			if killer.hp < before:
				game.effects.record(Effects.Id.HEAL, code, killer.id, killer.id)


class StaticGlovesAugment extends AugmentDef:
	func _init() -> void:
		id = Id.STATIC_GLOVES
		code = "static_gloves"
		title = "静电手套"
		description = "每命中 3 次普攻，下次攻击附带免费闪电麻痹 0.45 秒"
		tier = Tier.GOLD

	func on_after_damage(ctx: TraitHook.HitContext) -> void:
		if ctx.self_hit or ctx.depth > 0 or not ctx.attacker.augments.has_augment(id):
			return
		var idx: int = ctx.attacker.augment_index(id)
		if idx < 0:
			return
		var stacks: int = ctx.attacker.augments.stacks[idx]
		if stacks >= 3:
			if not ctx.protected and ctx.victim.dead <= 0.0:
				ctx.victim.clear_buffers()
				ctx.victim.paralysis = maxf(ctx.victim.paralysis, 0.45 * ctx.victim.stats.cc_duration_scale)
				ctx.attacker.augments.stacks[idx] = 0
				ctx.game.effects.record(Effects.Id.PARALYSIS, code, ctx.attacker.id, ctx.victim.id)
		elif ctx.source == TraitHook.HitSource.PUNCH:
			ctx.attacker.augments.stacks[idx] = mini(3, stacks + 1)
			ctx.game.effects.record(Effects.Id.STATIC_CHARGE, code, ctx.attacker.id, ctx.attacker.id)


class BerserkerAugment extends AugmentDef:
	func _init() -> void:
		id = Id.BERSERKER
		code = "berserker"
		title = "越战越勇"
		description = "每 25% 受击获得 +8% 伤害与 +4% 移速（无上限）"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.hp_speed_per_25 += 0.04

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.attacker.hp >= 25 and ctx.attacker.augments.has_augment(id):
			var tiers := floori(float(ctx.attacker.hp) / 25.0)
			ctx.damage = maxi(1, roundi(float(ctx.damage) * (1.0 + float(tiers) * 0.08)))


class JuggernautAugment extends AugmentDef:
	func _init() -> void:
		id = Id.JUGGERNAUT
		code = "juggernaut"
		title = "巨无霸"
		description = "体型放大 50%，受击击飞 -50%，普攻距离与击飞 +50%，移速 -50%"
		tier = Tier.GOLD
		excludes = PackedInt32Array([Id.MINI_IMP])

	func compute_stats(_fighter, stats) -> void:
		stats.body_scale *= 1.5
		stats.knockback_taken_mult *= 0.5
		stats.fist_range *= 1.5
		stats.knockback_mult *= 1.5
		stats.run_speed *= 0.5


class MiniImpAugment extends AugmentDef:
	func _init() -> void:
		id = Id.MINI_IMP
		code = "mini_imp"
		title = "迷你小鬼"
		description = "体型缩小 30%，移速 +30%、受控时长 -30%，受击击飞 +30%"
		tier = Tier.GOLD
		excludes = PackedInt32Array([Id.JUGGERNAUT])

	func compute_stats(_fighter, stats) -> void:
		stats.body_scale *= 0.7
		stats.run_speed *= 1.3
		stats.cc_duration_scale *= 0.7
		stats.knockback_taken_mult *= 1.3


class SkywalkerAugment extends AugmentDef:
	func _init() -> void:
		id = Id.SKYWALKER
		code = "skywalker"
		title = "空中飞人"
		description = "变为四段跳，在空中造成的伤害与击飞 +100%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.max_jumps = maxi(stats.max_jumps + 2, 4)

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and not ctx.attacker.grounded and ctx.attacker.augments.has_augment(id):
			ctx.damage *= 2
			ctx.force *= 2.0


class MeteorSlamAugment extends AugmentDef:
	func _init() -> void:
		id = Id.METEOR_SLAM
		code = "meteor_slam"
		title = "陨石天降"
		description = "空中下砸冲击波半径 +100%、伤害与击飞 +50%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.slam_radius_mult *= 2.0

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.source == TraitHook.HitSource.SLAM and ctx.attacker.augments.has_augment(id):
			ctx.damage = maxi(1, roundi(float(ctx.damage) * 1.5))
			ctx.force *= 1.5


class PhantomStepAugment extends AugmentDef:
	func _init() -> void:
		id = Id.PHANTOM_STEP
		code = "phantom_step"
		title = "鬼步连闪"
		description = "冲刺冷却 -50%，冲刺速度 +20%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.dash_cd *= 0.5
		stats.dash_speed *= 1.2


class SuplexKingAugment extends AugmentDef:
	func _init() -> void:
		id = Id.SUPLEX_KING
		code = "suplex_king"
		title = "过肩摔王"
		description = "抓投冷却 -50%、距离 +50%，抓投与投冰的伤害及击飞 +100%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.throw_cd *= 0.5
		stats.throw_range *= 1.5

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.source in [TraitHook.HitSource.THROW, TraitHook.HitSource.ICE_FLIGHT] and ctx.attacker.augments.has_augment(id):
			ctx.damage *= 2
			ctx.force *= 2.0


class RapidCastAugment extends AugmentDef:
	func _init() -> void:
		id = Id.RAPID_CAST
		code = "rapid_cast"
		title = "极速施法"
		description = "专属技能冷却 -50%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.skill_cd_scale *= 0.5


class LifeDrainAugment extends AugmentDef:
	func _init() -> void:
		id = Id.LIFE_DRAIN
		code = "life_drain"
		title = "生命吸取"
		description = "造成伤害时降低自身相当于 35% 伤害量的受击值"
		tier = Tier.GOLD

	func on_after_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.final_damage > 0 and ctx.attacker.augments.has_augment(id):
			var before: int = ctx.attacker.hp
			ctx.attacker.hp = maxi(0, ctx.attacker.hp - roundi(float(ctx.final_damage) * 0.35))
			if ctx.attacker.hp < before:
				ctx.game.effects.record(Effects.Id.HEAL, code, ctx.attacker.id, ctx.attacker.id)


class ThornsShieldAugment extends AugmentDef:
	const RECHARGE := 3.0
	const RADIUS := 3.5
	const RETURN_DAMAGE := 15
	const PUSH_FORCE := 14.0

	func _init() -> void:
		id = Id.THORNS_SHIELD
		code = "thorns_shield"
		title = "反震护盾"
		description = "每 3 秒获得一层反震护盾，下次受击时震飞周围 3.5 米敌人并返还 15% 伤害"
		tier = Tier.GOLD

	func on_tick(_game, fighter, dt: float) -> void:
		var idx: int = fighter.augment_index(id)
		if idx >= 0 and fighter.augments.timers[idx] > 0.0:
			fighter.augments.timers[idx] = maxf(0.0, fighter.augments.timers[idx] - dt)

	func on_after_damage(ctx: TraitHook.HitContext) -> void:
		if ctx.self_hit or ctx.depth > 0 or ctx.victim.dead > 0.0 or not ctx.victim.augments.has_augment(id):
			return
		var defender = ctx.victim
		var idx: int = defender.augment_index(id)
		if idx < 0 or defender.augments.timers[idx] > 0.0:
			return
		defender.augments.timers[idx] = RECHARGE
		var game = ctx.game
		game.effects.record(Effects.Id.THORNS, code, defender.id, defender.id)
		game.emit_cue(game.SLAM, defender.p, defender.id, 0)
		var hit_attacker := false
		for g in game.players:
			if game.winner >= 0:
				break
			if g == defender or not g.active or g.dead > 0.0 or g.shield > 0.0 or g.dash > 0.025:
				continue
			var delta: Vector3 = game.flat(g.p - defender.p)
			if delta.length() > RADIUS or absf(g.p.y - defender.p.y) > 2.2:
				continue
			if not game.clear_line(defender.p + Vector3.UP, g.p + Vector3.UP):
				continue
			var dir: Vector3 = delta.normalized() if delta.length() > 0.01 else defender.facing
			game.combat.apply_hit(defender, g, dir, RETURN_DAMAGE, PUSH_FORCE, 0.0, false, false, 0.0, TraitHook.HitSource.PROC, ctx.depth + 1)
			if g == ctx.attacker:
				hit_attacker = true
		var atk = ctx.attacker
		if not hit_attacker and game.winner < 0 and atk.active and atk.dead <= 0.0 and atk.shield <= 0.0 and atk.dash <= 0.025:
			var back: Vector3 = game.flat(atk.p - defender.p)
			var dir: Vector3 = back.normalized() if back.length() > 0.01 else -atk.facing
			game.combat.apply_hit(defender, atk, dir, RETURN_DAMAGE, 5.0, 0.0, false, false, 0.0, TraitHook.HitSource.PROC, ctx.depth + 1)


class DemolitionistAugment extends AugmentDef:
	func _init() -> void:
		id = Id.DEMOLITIONIST
		code = "demolitionist"
		title = "爆破专家"
		description = "冲刺时在脚下放出一颗不伤自己的定时炸弹，所有炸弹爆炸范围 +50%、击飞 +30%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.bomb_radius_mult *= 1.5
		stats.bomb_force_mult *= 1.3

	func on_action(game, fighter, action: int) -> void:
		if action == TraitHook.ActionKind.DASH and fighter.augments.has_augment(id):
			game.spawn_dash_bomb(fighter)


class HammerTimeAugment extends AugmentDef:
	const INTERVAL := 10.0
	const DURATION := 5.0

	func _init() -> void:
		id = Id.HAMMER_TIME
		code = "hammer_time"
		title = "神锤降临"
		description = "每回合开局及此后每 10 秒自动获得 5 秒重锤，所有重锤命中击飞额外 +30%"
		tier = Tier.GOLD

	func compute_stats(_fighter, stats) -> void:
		stats.hammer_knockback_mult *= 1.3

	func on_tick(game, fighter, dt: float) -> void:
		if game.countdown > 0.0 or fighter.dead > 0.0:
			return
		var idx: int = fighter.augment_index(id)
		if idx < 0:
			return
		if fighter.augments.timers[idx] <= 0.0:
			var before: float = fighter.hammer
			fighter.hammer = maxf(fighter.hammer, DURATION)
			fighter.augments.timers[idx] = INTERVAL
			if fighter.hammer > before:
				game.effects.record(Effects.Id.HAMMER, code, fighter.id, fighter.id)
			game.emit_cue(game.USE_ITEM, fighter.p + Vector3.UP, fighter.id, game.HAMMER)
		else:
			fighter.augments.timers[idx] = maxf(0.0, fighter.augments.timers[idx] - dt)

	func on_before_damage(ctx: TraitHook.HitContext) -> void:
		if not ctx.self_hit and ctx.source == TraitHook.HitSource.PUNCH and ctx.hammer_hit and ctx.attacker.augments.has_augment(id):
			ctx.force *= ctx.attacker.stats.hammer_knockback_mult


static func register_all() -> void:
	Registry.register(OnePunchAugment.new())
	Registry.register(LongArmAugment.new())
	Registry.register(WingChunAugment.new())
	Registry.register(ReaperAugment.new())
	Registry.register(StaticGlovesAugment.new())
	Registry.register(BerserkerAugment.new())
	Registry.register(JuggernautAugment.new())
	Registry.register(MiniImpAugment.new())
	Registry.register(SkywalkerAugment.new())
	Registry.register(MeteorSlamAugment.new())
	Registry.register(PhantomStepAugment.new())
	Registry.register(SuplexKingAugment.new())
	Registry.register(RapidCastAugment.new())
	Registry.register(LifeDrainAugment.new())
	Registry.register(ThornsShieldAugment.new())
	Registry.register(DemolitionistAugment.new())
	Registry.register(HammerTimeAugment.new())


static func ensure_registered() -> void:
	if Registry.count() == 0:
		register_all()
