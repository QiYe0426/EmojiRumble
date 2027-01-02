extends RefCounted
## Authoritative three-round Hextech tournament orchestrator (4 or 6 players).
## Rounds 1 & 2 run two parallel Match arenas (2+2 or 3+3) with instant
## fast-forward for bot-only arenas and live spectating when humans are in
## the other fight. Round 3 merges all 4/6 players with +1 starting point
## per prior round win. Pure simulation — shared by solo, LAN host, and
## dedicated authority server.

const Game = preload("res://scripts/sim/match.gd")
const MatchPhase = preload("res://scripts/sim/core/match_phase.gd")
const DraftEngine = preload("res://scripts/sim/augments/draft_engine.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")

enum Stage {
	IDLE = 0,
	DRAFT = 1,
	FIGHT = 2,
	ROUND_BANNER = 3,
	FINISHED = 4,
}

const DRAFT_SECONDS := 18.0
const ROUND_BANNER_SECONDS := 2.4
const MAX_FAST_FORWARD_TICKS := 4200
# Keep at least this many augments in the pool before adding another auto-ban.
const MIN_BAN_POOL := 6

signal arena_effect(arena_idx: int, cue: int, at: Vector3, who: int, value: int, victim: int)
signal state_changed()
signal fight_started(round_num: int)

var stage: int = Stage.IDLE
var player_count: int = 4
var round_num: int = 0
var stage_left: float = 0.0
var human_mask: int = 0
var skins := PackedByteArray([0, 1, 2, 3, 4, 5])
var bonus_points := PackedInt32Array([0, 0, 0, 0, 0, 0])
var loadouts: Array[DraftEngine.Loadout] = []
var arenas: Array[Game] = []
var arena_masks := PackedInt32Array([0, 0])
var last_round_winners := PackedInt32Array([-1, -1])
var last_round_masks := PackedInt32Array([0, 0])
var banned := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var version_seq: int = 0

var _seed_used: int = 0
var _suppress_effects_arena: int = -1


func _init() -> void:
	for _i in Game.MAX_SEATS:
		loadouts.append(DraftEngine.Loadout.new())
	for idx in 2:
		var m := Game.new()
		m.arena_id = idx
		m.effect.connect(_on_arena_effect.bind(idx))
		arenas.append(m)


func _on_arena_effect(cue: int, at: Vector3, who: int, value: int, victim: int, arena_idx: int) -> void:
	if _suppress_effects_arena == arena_idx:
		return
	arena_effect.emit(arena_idx, cue, at, who, value, victim)


func is_active() -> bool:
	return stage != Stage.IDLE


func reset_idle() -> void:
	stage = Stage.IDLE
	round_num = 0
	stage_left = 0.0
	bonus_points.fill(0)
	arena_masks.fill(0)
	last_round_winners = PackedInt32Array([-1, -1])
	last_round_masks = PackedInt32Array([0, 0])
	banned.clear()
	_seed_used = 0
	for lo in loadouts:
		lo.clear()
	for m in arenas:
		m.active = false
		m.winner = -1
		m.active_mask = 0
	version_seq += 1


func start(count: int, skins_in: PackedByteArray, humans: int, seed_val: int = 0) -> void:
	AugmentCatalog.ensure_registered()
	player_count = 6 if count >= 6 else 4
	human_mask = humans & ((1 << player_count) - 1)
	for i in Game.MAX_SEATS:
		skins[i] = skins_in[i] if i < skins_in.size() else i
		loadouts[i].clear()
	bonus_points.fill(0)
	arena_masks.fill(0)
	last_round_winners = PackedInt32Array([-1, -1])
	last_round_masks = PackedInt32Array([0, 0])
	banned.clear()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	_seed_used = rng.seed
	round_num = 1
	_begin_draft()


func set_human_mask(mask: int) -> void:
	human_mask = mask & ((1 << player_count) - 1)
	for m in arenas:
		if not m.active:
			continue
		for f in m.players:
			f.human = f.active and bool(human_mask & (1 << f.id))
	if stage == Stage.DRAFT:
		var changed := false
		for slot in player_count:
			if not (human_mask & (1 << slot)) and not loadouts[slot].confirmed and not loadouts[slot].offer.is_empty():
				var pick_id := loadouts[slot].offer[rng.randi_range(0, loadouts[slot].offer.size() - 1)]
				loadouts[slot].add(pick_id)
				loadouts[slot].confirmed = true
				loadouts[slot].offer.clear()
				changed = true
		if changed:
			version_seq += 1
			state_changed.emit()
		if human_mask != 0 and all_humans_confirmed():
			_begin_fight()
	elif stage == Stage.FIGHT and round_num < 3:
		_check_bot_fast_forward()


func confirmed_mask() -> int:
	var mask := 0
	for slot in player_count:
		if loadouts[slot].confirmed:
			mask |= 1 << slot
	return mask


func all_humans_confirmed() -> bool:
	for slot in player_count:
		if (human_mask & (1 << slot)) and not loadouts[slot].confirmed:
			return false
	return true


func pick_augment(slot: int, augment_id: int) -> bool:
	if stage != Stage.DRAFT or slot < 0 or slot >= player_count:
		return false
	var lo := loadouts[slot]
	if lo.confirmed or not (augment_id in lo.offer):
		return false
	if not lo.add(augment_id):
		return false
	lo.confirmed = true
	lo.offer.clear()
	version_seq += 1
	state_changed.emit()
	if all_humans_confirmed():
		_begin_fight()
	return true


func _begin_draft() -> void:
	stage = Stage.DRAFT
	stage_left = DRAFT_SECONDS
	for m in arenas:
		m.active = false
		m.winner = -1
	for slot in player_count:
		var lo := loadouts[slot]
		lo.confirmed = false
		lo.rerolls_left = 0
		lo.offer = DraftEngine.roll_offer_for_loadout(lo, skins[slot], -1, 3, rng, banned)
		if not (human_mask & (1 << slot)) and not lo.offer.is_empty():
			var choice := lo.offer[rng.randi_range(0, lo.offer.size() - 1)]
			lo.add(choice)
			lo.confirmed = true
			lo.offer.clear()
	version_seq += 1
	state_changed.emit()


func _assign_arenas() -> void:
	if round_num == 3:
		arena_masks[0] = (1 << player_count) - 1
		arena_masks[1] = 0
		return
	if round_num == 1 or last_round_winners[0] < 0 or last_round_winners[1] < 0:
		var order: Array[int] = []
		for i in player_count:
			order.append(i)
		# Deterministic Fisher-Yates using tournament rng
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := order[i]
			order[i] = order[j]
			order[j] = tmp
		var half := player_count / 2
		var m0 := 0
		var m1 := 0
		for i in half:
			m0 |= 1 << order[i]
		for i in range(half, player_count):
			m1 |= 1 << order[i]
		arena_masks[0] = m0
		arena_masks[1] = m1
		return
	# Round 2 Swiss-style pairing based on Round 1 winners.
	var w0: int = last_round_winners[0]
	var w1: int = last_round_winners[1]
	if player_count == 4:
		var winners_mask := (1 << w0) | (1 << w1)
		var losers_mask := ((1 << 4) - 1) & ~winners_mask
		arena_masks[0] = winners_mask
		arena_masks[1] = losers_mask
		return
	# 6-player Round 2: each R1 winner leads one table, mixed with one loser from each R1 table.
	var losers_a: Array[int] = []
	var losers_b: Array[int] = []
	for slot in 6:
		if slot == w0 or slot == w1:
			continue
		if last_round_masks[0] & (1 << slot):
			losers_a.append(slot)
		else:
			losers_b.append(slot)
	if losers_a.size() >= 2 and rng.randi_range(0, 1) == 1:
		losers_a.reverse()
	if losers_b.size() >= 2 and rng.randi_range(0, 1) == 1:
		losers_b.reverse()
	var table_a := 1 << w0
	var table_b := 1 << w1
	if losers_b.size() >= 2 and losers_a.size() >= 2:
		table_a |= (1 << losers_b[0]) | (1 << losers_a[0])
		table_b |= (1 << losers_a[1]) | (1 << losers_b[1])
	else:
		# Defensive fallback if masks were unusual
		var rest := losers_a + losers_b
		for idx in rest.size():
			if idx < 2:
				table_a |= 1 << rest[idx]
			else:
				table_b |= 1 << rest[idx]
	arena_masks[0] = table_a
	arena_masks[1] = table_b


func _begin_fight() -> void:
	for slot in player_count:
		var lo := loadouts[slot]
		if not lo.confirmed and not lo.offer.is_empty():
			lo.add(lo.offer[0])
			lo.confirmed = true
			lo.offer.clear()
	_assign_arenas()
	var rules := MatchPhase.Ruleset.hextech_round(round_num)
	var init_scores := bonus_points if round_num == 3 else PackedInt32Array([0, 0, 0, 0, 0, 0])
	stage = Stage.FIGHT
	stage_left = 0.0
	arenas[0].player_count = player_count
	arenas[0].reset_arena(arena_masks[0], init_scores, skins, human_mask, loadouts, rules, 0, rng.randi())
	if round_num < 3:
		arenas[1].player_count = player_count
		arenas[1].reset_arena(arena_masks[1], init_scores, skins, human_mask, loadouts, rules, 1, rng.randi())
	else:
		arenas[1].active = false
		arenas[1].winner = -1
		arenas[1].active_mask = 0
	version_seq += 1
	fight_started.emit(round_num)
	state_changed.emit()


func arena_for_slot(slot: int) -> int:
	if round_num == 3 or arena_masks[1] == 0:
		return 0
	return 1 if (arena_masks[1] & (1 << slot)) else 0


func is_spectating(slot: int) -> bool:
	if stage != Stage.FIGHT or round_num >= 3:
		return false
	var own := arena_for_slot(slot)
	return arenas[own].winner >= 0 and arenas[1 - own].winner < 0


func viewed_arena_for_slot(slot: int) -> int:
	if stage != Stage.FIGHT or round_num >= 3:
		return 0
	var own := arena_for_slot(slot)
	if arenas[own].winner >= 0 and arenas[1 - own].winner < 0:
		return 1 - own
	return own


func viewed_game_for_slot(slot: int) -> Game:
	return arenas[viewed_arena_for_slot(slot)]


func control(slot: int, dir: Vector3, buttons: int, look: Vector3 = Vector3.ZERO, throw_range: float = 7.0) -> void:
	if stage != Stage.FIGHT or slot < 0 or slot >= player_count:
		return
	var a_idx := arena_for_slot(slot)
	if arenas[a_idx].winner >= 0:
		return
	arenas[a_idx].control(slot, dir, buttons, look, throw_range)


func ice_step(slot: int, point: Vector3, upper: bool) -> bool:
	if stage != Stage.FIGHT or slot < 0 or slot >= player_count:
		return false
	var a_idx := arena_for_slot(slot)
	if arenas[a_idx].winner >= 0:
		return false
	return arenas[a_idx].ice_step(slot, point, upper)


func place_vortex(slot: int, point: Vector3) -> bool:
	if stage != Stage.FIGHT or slot < 0 or slot >= player_count:
		return false
	var a_idx := arena_for_slot(slot)
	if arenas[a_idx].winner >= 0:
		return false
	return arenas[a_idx].place_vortex(slot, point)


func _fast_forward_arena(idx: int) -> void:
	var m := arenas[idx]
	if m.winner >= 0 or not m.active:
		return
	_suppress_effects_arena = idx
	var ticks := 0
	while m.winner < 0 and ticks < MAX_FAST_FORWARD_TICKS:
		m.tick(1.0 / 60.0)
		ticks += 1
	if m.winner < 0:
		m.winner = m.leader()
	_suppress_effects_arena = -1


func _check_bot_fast_forward() -> void:
	if stage != Stage.FIGHT or round_num >= 3:
		return
	if arenas[0].winner >= 0 and arenas[1].winner < 0 and (arena_masks[1] & human_mask) == 0:
		_fast_forward_arena(1)
	elif arenas[1].winner >= 0 and arenas[0].winner < 0 and (arena_masks[0] & human_mask) == 0:
		_fast_forward_arena(0)


func _finish_prelim_round() -> void:
	last_round_winners = PackedInt32Array([arenas[0].winner, arenas[1].winner])
	last_round_masks = PackedInt32Array([arena_masks[0], arena_masks[1]])
	if arenas[0].winner >= 0 and arenas[0].winner < bonus_points.size():
		bonus_points[arenas[0].winner] += 1
	if arenas[1].winner >= 0 and arenas[1].winner < bonus_points.size():
		bonus_points[arenas[1].winner] += 1
	_choose_round_ban()
	stage = Stage.ROUND_BANNER
	stage_left = ROUND_BANNER_SECONDS
	version_seq += 1
	state_changed.emit()


## Picks made this round, in seat order. Reads the loadout history because every
## seat drafts exactly one augment per round.
func _round_picks(round_index: int) -> PackedInt32Array:
	var picks := PackedInt32Array()
	for slot in player_count:
		var picked := loadouts[slot].picked
		if round_index >= 0 and round_index < picked.size():
			picks.append(picked[round_index])
	return picks


func _all_picks() -> PackedInt32Array:
	var picks := PackedInt32Array()
	for slot in player_count:
		var picked := loadouts[slot].picked
		for round_index in mini(round_num, picked.size()):
			picks.append(picked[round_index])
	return picks


static func _count_picks(picks: PackedInt32Array) -> Dictionary:
	var counts := {}
	for aug_id in picks:
		if aug_id > 0:
			counts[aug_id] = int(counts.get(aug_id, 0)) + 1
	return counts


## Bans the most-picked augment of the round just finished for the rest of the
## tournament. Ties fall back to the series pick count, then a seeded draw.
func _choose_round_ban() -> void:
	if AugmentRegistry.count() - banned.size() <= MIN_BAN_POOL:
		return
	var round_counts := _count_picks(_round_picks(round_num - 1))
	var best := 0
	for aug_id in round_counts:
		if not (aug_id in banned):
			best = maxi(best, int(round_counts[aug_id]))
	if best <= 0:
		return
	var tied: Array[int] = []
	for aug_id in round_counts:
		if not (aug_id in banned) and int(round_counts[aug_id]) == best:
			tied.append(aug_id)
	if tied.size() > 1:
		var series := _count_picks(_all_picks())
		var best_series := 0
		for aug_id in tied:
			best_series = maxi(best_series, int(series.get(aug_id, 0)))
		var narrowed: Array[int] = []
		for aug_id in tied:
			if int(series.get(aug_id, 0)) == best_series:
				narrowed.append(aug_id)
		tied = narrowed
	if tied.size() > 1:
		tied.sort()
		var tie_rng := RandomNumberGenerator.new()
		tie_rng.seed = _seed_used + round_num * 7919 + banned.size() * 104729
		banned.append(tied[tie_rng.randi_range(0, tied.size() - 1)])
	else:
		banned.append(tied[0])


func tick(dt: float, advance_final_sweep: bool = true) -> void:
	match stage:
		Stage.DRAFT:
			stage_left = maxf(0.0, stage_left - dt)
			if stage_left <= 0.0 or all_humans_confirmed():
				_begin_fight()
		Stage.FIGHT:
			if round_num < 3:
				var w0_before := arenas[0].winner
				var w1_before := arenas[1].winner
				if arenas[0].winner < 0:
					arenas[0].tick(dt)
				if arenas[1].winner < 0:
					arenas[1].tick(dt)
				_check_bot_fast_forward()
				if arenas[0].winner >= 0 and arenas[1].winner >= 0:
					_finish_prelim_round()
				elif (w0_before < 0 and arenas[0].winner >= 0) or (w1_before < 0 and arenas[1].winner >= 0):
					version_seq += 1
					state_changed.emit()
			else:
				var m := arenas[0]
				if m.winner < 0:
					if m.sweep_left > Game.SWEEP_BANNER:
						if advance_final_sweep:
							m.sweep_left = Game.advance_sweep(m.sweep_left, dt, m.active_count() - 1)
					else:
						m.tick(dt)
				if m.winner >= 0:
					stage = Stage.FINISHED
					version_seq += 1
					state_changed.emit()
		Stage.ROUND_BANNER:
			stage_left = maxf(0.0, stage_left - dt)
			if stage_left <= 0.0:
				round_num += 1
				_begin_draft()
		Stage.FINISHED:
			if advance_final_sweep and arenas[0].sweep_left > 0.0:
				arenas[0].sweep_left = Game.advance_sweep(arenas[0].sweep_left, dt, arenas[0].active_count() - 1)
