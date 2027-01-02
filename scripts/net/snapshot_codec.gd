extends RefCounted
## Binary serializer, deserializer, and strict validator for protocol v18.
## Supports sparse arena active_mask (parallel Hextech arenas), unlimited
## Demolitionist bombs, Hextech tournament state sync, and augment loadouts.

const Game = preload("res://scripts/sim/match.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const ByteStream = preload("res://scripts/net/byte_stream.gd")

const SWEEP_CUE := 255
const HEADER_BYTES := 28


static func _active_mask_of(game: Game) -> int:
	var mask := 0
	for slot in Game.MAX_SEATS:
		if slot < game.players.size() and game.players[slot].active:
			mask |= 1 << slot
	return mask


static func pack_snapshot(game: Game, sweep_id: int) -> PackedByteArray:
	var replay := game.winning_victim >= 0
	var critical := game.winner >= 0 or game.sweep_left > 0.0 or game.draft_left > 0.0
	var flags := Protocol.SNAP_FLAG_CRITICAL if critical else 0
	var mask := _active_mask_of(game)
	var w := ByteStream.Writer.new(1500)

	# --- Header (28 bytes) ---
	w.u8(Protocol.VERSION)
	w.u8(game.player_count)
	w.u8(game.ruleset.mode)
	w.u8(game.phase)
	w.u8(flags)                                     # offset 4: Protocol.SNAPSHOT_FLAGS_OFFSET
	w.u8(mask)
	w.u8(game.arena_id)
	w.u8(game.ruleset.round_index)
	w.u8(game.ruleset.target_score)
	w.u8(game.winner + 1)
	w.u8(game.winning_victim + 1)
	w.u8(game.sweep_owner + 1)
	w.u8(0 if replay else mini(game.bombs.size(), Game.MAX_BOMBS))
	w.u8(0 if replay else game.clouds.size())
	w.u16(sweep_id)
	w.f32(game.clock)
	w.f32(game.countdown)
	w.f16(game.sweep_left)
	w.f16(game.draft_left)

	# --- Active Fighters (183 bytes each + 1 while touching or kicking) ---
	for slot in Game.MAX_SEATS:
		if mask & (1 << slot):
			_write_fighter(w, game.players[slot])

	# --- Pickups (6 drops, 10 bytes each) ---
	for d in game.drops:
		w.s16(roundi(d.p.x * 1000.0))
		w.s16(roundi(d.p.y * 1000.0))
		w.s16(roundi(d.p.z * 1000.0))
		w.f16(d.delay)
		w.u8(d.kind)
		w.u8(d.swapped_by + 1)

	if replay:
		w.u8(game.winning_path.size())
		w.vec3(game.winning_origin)
		w.vec3(game.players[game.winning_victim].ko_dir)
		for p in game.winning_path:
			w.vec3(p)
		return w.finish()

	# --- Live Bombs ---
	var bomb_cap := mini(game.bombs.size(), Game.MAX_BOMBS)
	for i in bomb_cap:
		var b := game.bombs[i]
		w.vec3(b.start)
		w.vec3(b.velocity)
		w.u8(b.owner)
		w.u8((b.mode & 3) | (0x80 if b.safe_owner else 0))
		w.u16(roundi(b.thrown_at * 60.0))
		w.u16(roundi(b.age * 60.0))

	# --- Live Zones (poison clouds & future deployables) ---
	for z in game.clouds:
		w.u8(z.kind)
		w.u8(z.owner)
		w.u8(int(z.airborne))
		w.vec3(z.p)
		w.f16(z.radius)
		w.f16(z.pulse)
		w.f32(z.left)

	return w.finish()


static func _write_fighter(w: ByteStream.Writer, f: Game.Fighter) -> void:
	# Kinematics & orientation (28B)
	w.vec3(f.p)
	w.half_vec3(f.v)
	w.f32(f.facing.x)
	w.f32(f.facing.z)
	w.s16(roundi(clampf(f.attack_pitch / Game.MAX_ELEVATION, -1.0, 1.0) * 32767.0))

	# Discrete identity, links & flags (15B)
	w.u16(f.hp)
	w.u16(f.damage)
	w.u8(f.skin)
	w.u8(f.score)
	w.u8(f.held + 1)
	w.u8(f.carried_by + 1)
	w.u8(f.carrying + 1)
	w.u8(f.ice_thrower + 1)
	w.u8(f.reaction_skin + 1)
	w.u8(f.ledge)
	var flags := (
		int(f.grounded)
		| (int(f.human) << 1)
		| (int(f.hand > 0) << 2)
		| (int(f.diving) << 3)
		| (int(f.charging) << 4)
		| (int(f.ice_held) << 5)
		| (int(f.dash_followup > 0.0) << 6)
		| (int(f.punch_pending) << 7)
		| (int(f.cast_pending) << 8)
		| (int(f.strike_bomb) << 9)
		| (int(f.strike_kick) << 10)
		| (int(f.bolt > 0.0) << 11)
		| (int(f.ice_cracked) << 12)
		| (int(f.vortex_cycle) << 13)
		| (int(f.wall_kick_used) << 14)
	)
	w.u16(flags)
	w.u8((f.strike_kind & 3) | ((f.combo & 3) << 2) | ((f.cast_hits & 15) << 4))

	# Timers & strike geometry (68B)
	w.f32(f.strike_reach)
	w.f32(f.travel)
	w.f16(f.dead)
	w.f16(f.shield)
	w.f16(f.dash)
	w.f16(f.cooldown)
	w.f16(f.flash)
	w.f16(f.power)
	w.f16(f.fist)
	w.f16(f.hammer)
	w.f16(f.skill_cd)
	w.f16(f.frozen)
	w.f16(f.cast)
	w.f16(f.cast_length)
	w.f16(f.stun)
	w.f16(f.wall_stun)
	w.f16(f.paralysis)
	w.f16(f.bleeding)
	w.f16(f.slowed)
	w.f16(f.poisoned)
	w.f16(f.combo_left)
	w.f16(f.throw_cd)
	w.f16(f.hitstop)
	w.f16(f.lunge)
	w.f16(f.strike_delay)
	w.f16(f.dive_windup)
	w.f16(f.dive_recovery)
	w.f16(f.ice_flight)
	w.f16(f.pull_left)
	w.f16(f.bomb_age)
	w.f16(f.throw_range)
	w.f16(f.strike_angle)

	# Combat & climb vectors (48B)
	w.half_vec3(f.reaction_dir)
	w.half_vec3(f.ko_dir)
	w.half_vec3(f.ko_start)
	w.half_vec3(f.ledge_top if f.ledge else Vector3.ZERO)
	w.vec3(f.impact_dir)
	w.half_vec3(f.pull_vector)
	w.half_vec3(f.strike_offset)

	# Hero-agnostic capability clocks (21B — no union overloading by skin!)
	w.f16(f.stealth)
	w.u8(f.devil_energy)
	w.f16(f.vortex_left)
	w.s16(roundi(f.vortex_center.x * 1000.0))
	w.s16(roundi(f.vortex_center.z * 1000.0))
	w.f16(f.hunt)
	for slot in Game.MAX_SEATS:
		w.u8(f.hunt_damage[slot])
	w.f16(f.ice_charge)
	w.u8(f.ice_steps)
	w.u8(f.blink_serial)

	# 60 Hz clocks for the guest's kick cue, hang warning and movement preview.
	var touch_ticks := roundi(f.wall_touch * 60.0)
	var push_ticks := roundi(f.kick_push * 60.0)
	w.u8(touch_ticks)
	w.u8(roundi(f.hang_elapsed * 60.0))
	w.u8(push_ticks)
	if touch_ticks or push_ticks:
		# Independent of aim. A full circle in 256 steps keeps axes exact.
		w.u8(roundi(atan2(f.wall_inward.z, f.wall_inward.x) * 256.0 / TAU) & 255)


static func _parse_snapshot(data: PackedByteArray) -> Dictionary:
	if data.size() < HEADER_BYTES or data.size() > Protocol.MAX_PACKET_BYTES:
		return {}
	var r := ByteStream.Reader.new(data)
	var ver := r.u8()
	var count := r.u8()
	var mode := r.u8()
	var _phase := r.u8()
	var _flags := r.u8()
	var active_mask := r.u8()
	var arena_id := r.u8()
	var round_index := r.u8()
	var target_score := r.u8()
	var winner_plus := r.u8()
	var victim_plus := r.u8()
	var sweep_owner_plus := r.u8()
	var bomb_count := r.u8()
	var zone_count := r.u8()
	var sweep_id := r.u16()
	var clock := r.f32()
	var countdown := r.f32()
	var sweep_left := r.f16()
	var draft_left := r.f16()
	if not r.ok or ver != Protocol.VERSION or count < 2 or count > Game.MAX_SEATS:
		return {}
	if mode > Game.Mode.HEXTECH or active_mask == 0 or active_mask >= (1 << count) or arena_id > 1:
		return {}
	if round_index > 3 or target_score < 1 or target_score > 20:
		return {}
	if winner_plus > count or victim_plus > count:
		return {}
	if victim_plus != 0 and (winner_plus == 0 or winner_plus == victim_plus):
		return {}
	if sweep_owner_plus > count or sweep_left < 0.0 or sweep_left > Game.SWEEP_DURATION + 0.02:
		return {}
	if sweep_left > 0.0 and sweep_owner_plus == 0:
		return {}
	if bomb_count > Game.MAX_BOMBS or zone_count > Game.MAX_SEATS:
		return {}

	var fighters: Dictionary = {}
	for slot in Game.MAX_SEATS:
		if not (active_mask & (1 << slot)):
			continue
		var fd := _read_fighter_dict(r, slot, count)
		if fd.is_empty():
			return {}
		fighters[slot] = fd

	var drops: Array = []
	for _d in Game.DROP_COUNT:
		var px := r.s16() * 0.001
		var py := r.s16() * 0.001
		var pz := r.s16() * 0.001
		var delay := r.f16()
		var kind := r.u8()
		var swapped_plus := r.u8()
		if not r.ok or kind > Game.HAMMER or swapped_plus > Game.MAX_SEATS:
			return {}
		drops.append({"p": Vector3(px, py, pz), "delay": delay, "kind": kind, "swapped_by": swapped_plus - 1})

	var replay := victim_plus != 0
	var winning_origin := Vector3.ZERO
	var winning_ko_dir := Vector3.ZERO
	var winning_path := PackedVector3Array()
	var bombs: Array = []
	var zones: Array = []

	if replay:
		if bomb_count != 0 or zone_count != 0:
			return {}
		var path_len := r.u8()
		if path_len < 1 or path_len > Game.REPLAY_POINTS:
			return {}
		winning_origin = r.vec3()
		winning_ko_dir = r.vec3()
		for _p in path_len:
			winning_path.append(r.vec3())
	else:
		for _b in bomb_count:
			var b_start := r.vec3()
			var b_vel := r.vec3()
			var b_owner := r.u8()
			var b_mode_raw := r.u8()
			var b_thrown := r.u16()
			var b_age := r.u16()
			var b_safe := (b_mode_raw & 0x80) != 0
			var b_mode := b_mode_raw & 3
			if not r.ok or b_owner >= count or (b_mode_raw & 0x7c) != 0 or b_age > roundi(Game.BOMB_FUSE * 60.0) or b_thrown > b_age:
				return {}
			bombs.append({
				"start": b_start, "velocity": b_vel, "owner": b_owner,
				"mode": b_mode, "safe_owner": b_safe, "thrown_at": b_thrown / 60.0, "age": b_age / 60.0,
			})
		for _z in zone_count:
			var z_kind := r.u8()
			var z_owner := r.u8()
			var z_air := r.u8()
			var z_pos := r.vec3()
			var z_rad := r.f16()
			var z_pulse := r.f16()
			var z_left := r.f32()
			if not r.ok or z_owner >= count or z_air > 1 or z_rad <= 0.0:
				return {}
			zones.append({
				"kind": z_kind, "owner": z_owner, "airborne": bool(z_air),
				"p": z_pos, "radius": z_rad, "pulse": z_pulse, "left": z_left,
			})

	if not r.ok or r.remaining() != 0:
		return {}

	return {
		"count": count,
		"mode": mode,
		"active_mask": active_mask,
		"arena_id": arena_id,
		"round_index": round_index,
		"target_score": target_score,
		"winner": winner_plus - 1,
		"winning_victim": victim_plus - 1,
		"sweep_owner": sweep_owner_plus - 1,
		"sweep_id": sweep_id,
		"clock": clock,
		"countdown": countdown,
		"sweep_left": sweep_left,
		"draft_left": draft_left,
		"fighters": fighters,
		"drops": drops,
		"replay": replay,
		"winning_origin": winning_origin,
		"winning_ko_dir": winning_ko_dir,
		"winning_path": winning_path,
		"bombs": bombs,
		"zones": zones,
	}


static func _read_fighter_dict(r: ByteStream.Reader, slot: int, count: int) -> Dictionary:
	var p := r.vec3()
	var v := r.half_vec3()
	var fx := r.f32()
	var fz := r.f32()
	var pitch_raw := r.s16()
	var hp := r.u16()
	var dmg := r.u16()
	var skin := r.u8()
	var score := r.u8()
	var held_plus := r.u8()
	var carried_by_plus := r.u8()
	var carrying_plus := r.u8()
	var ice_thrower_plus := r.u8()
	var reaction_plus := r.u8()
	var ledge := r.u8()
	var flags := r.u16()
	var meta := r.u8()

	var strike_reach := r.f32()
	var travel := r.f32()
	var dead := r.f16()
	var shield := r.f16()
	var dash := r.f16()
	var cooldown := r.f16()
	var flash := r.f16()
	var power := r.f16()
	var fist := r.f16()
	var hammer := r.f16()
	var skill_cd := r.f16()
	var frozen := r.f16()
	var cast := r.f16()
	var cast_length := r.f16()
	var stun := r.f16()
	var wall_stun := r.f16()
	var paralysis := r.f16()
	var bleeding := r.f16()
	var slowed := r.f16()
	var poisoned := r.f16()
	var combo_left := r.f16()
	var throw_cd := r.f16()
	var hitstop := r.f16()
	var lunge := r.f16()
	var strike_delay := r.f16()
	var dive_windup := r.f16()
	var dive_recovery := r.f16()
	var ice_flight := r.f16()
	var pull_left := r.f16()
	var bomb_age := r.f16()
	var throw_range := r.f16()
	var strike_angle := r.f16()

	var reaction_dir := r.half_vec3()
	var ko_dir := r.half_vec3()
	var ko_start := r.half_vec3()
	var ledge_top := r.half_vec3()
	var impact_dir := r.vec3()
	var pull_vector := r.half_vec3()
	var strike_offset := r.half_vec3()

	var stealth := r.f16()
	var devil_energy := r.u8()
	var vortex_left := r.f16()
	var vx := r.s16() * 0.001
	var vz := r.s16() * 0.001
	var hunt := r.f16()
	var hunt_damage := PackedByteArray()
	hunt_damage.resize(Game.MAX_SEATS)
	for s in Game.MAX_SEATS:
		hunt_damage[s] = r.u8()
		if hunt_damage[s] > Game.HUNT_FINISH:
			return {}
	var ice_charge := r.f16()
	var ice_steps := r.u8()
	var blink_serial := r.u8()
	var wall_touch := r.u8() / 60.0
	var hang_elapsed := r.u8() / 60.0
	var kick_push := r.u8() / 60.0
	var wall_inward := Vector3.ZERO
	if wall_touch > 0.0 or kick_push > 0.0:
		var angle := r.u8() * TAU / 256.0
		wall_inward = Vector3(cos(angle), 0.0, sin(angle))

	if not r.ok or pitch_raw == -32768 or not HeroRegistry.valid_id(skin):
		return {}
	if held_plus > Game.HAMMER + 1 or carried_by_plus > count or carrying_plus > count or ice_thrower_plus > count:
		return {}
	if carried_by_plus == slot + 1 or carrying_plus == slot + 1:
		return {}
	if reaction_plus > HeroRegistry.count() or ledge > 2 or (meta & 3) > 2:
		return {}
	if wall_touch > Game.WALL_WINDOW or hang_elapsed > Game.HANG_LIMIT or kick_push > Game.KICK_PUSH_TIME:
		return {}
	if devil_energy > Game.VORTEX_COST or vortex_left < 0.0 or vortex_left > Game.VORTEX_DURATION + 0.05:
		return {}
	if vortex_left > 0.0 and Vector2(vx, vz).length() > Game.Terrain.RADIUS + 0.05:
		return {}
	if stealth < 0.0 or stealth > Game.STEALTH_TIME + 0.05 or wall_stun < 0.0 or paralysis < 0.0 or bleeding < 0.0:
		return {}
	if bomb_age < 0.0 or bomb_age > Game.BOMB_FUSE + 0.05 or ice_steps >= Game.MAX_SEATS:
		return {}
	if ledge > 0:
		if bool(flags & 1) or dead > 0.0 or frozen > 0.0 or carried_by_plus > 0 or carrying_plus > 0:
			return {}
		var delta := ledge_top - p
		if Game.flat(ledge_top).length() > Game.Terrain.RADIUS + 0.05 or Game.flat(delta).length() > 2.5 or delta.y < -0.35 or delta.y > 3.5:
			return {}

	return {
		"p": p, "v": v, "facing": Vector3(fx, 0.0, fz),
		"attack_pitch": pitch_raw * Game.MAX_ELEVATION / 32767.0,
		"hp": hp, "damage": dmg, "skin": skin, "score": score,
		"held": held_plus - 1, "carried_by": carried_by_plus - 1,
		"carrying": carrying_plus - 1, "ice_thrower": ice_thrower_plus - 1,
		"reaction_skin": reaction_plus - 1, "ledge": ledge,
		"wall_touch": wall_touch, "hang_elapsed": hang_elapsed, "kick_push": kick_push, "wall_inward": wall_inward,
		"flags": flags, "meta": meta,
		"strike_reach": strike_reach, "travel": travel,
		"dead": dead, "shield": shield, "dash": dash, "cooldown": cooldown,
		"flash": flash, "power": power, "fist": fist, "hammer": hammer,
		"skill_cd": skill_cd, "frozen": frozen, "cast": cast, "cast_length": cast_length,
		"stun": stun, "wall_stun": wall_stun, "paralysis": paralysis,
		"bleeding": bleeding, "slowed": slowed, "poisoned": poisoned,
		"combo_left": combo_left, "throw_cd": throw_cd, "hitstop": hitstop,
		"lunge": lunge, "strike_delay": strike_delay, "dive_windup": dive_windup,
		"dive_recovery": dive_recovery, "ice_flight": ice_flight, "pull_left": pull_left,
		"bomb_age": bomb_age, "throw_range": throw_range, "strike_angle": strike_angle,
		"reaction_dir": reaction_dir, "ko_dir": ko_dir, "ko_start": ko_start,
		"ledge_top": ledge_top, "impact_dir": impact_dir, "pull_vector": pull_vector,
		"strike_offset": strike_offset,
		"stealth": stealth, "devil_energy": devil_energy, "vortex_left": vortex_left,
		"vortex_xz": Vector2(vx, vz), "hunt": hunt, "hunt_damage": hunt_damage,
		"ice_charge": ice_charge, "ice_steps": ice_steps, "blink_serial": blink_serial,
	}


static func validate_snapshot(data: PackedByteArray) -> bool:
	return not _parse_snapshot(data).is_empty()


static func apply_snapshot(game: Game, data: PackedByteArray, sweep_id_in: int, snapshot_sweep_id_in: int) -> Dictionary:
	var parsed := _parse_snapshot(data)
	if parsed.is_empty() or parsed.count != game.player_count:
		return {"ok": false}
	if game.players.size() != Game.MAX_SEATS or game.drops.size() != Game.DROP_COUNT:
		return {"ok": false}

	game.active_mask = parsed.active_mask
	game.arena_id = parsed.arena_id
	game.ruleset.mode = parsed.mode
	game.ruleset.round_index = parsed.round_index
	game.ruleset.round_total = 3 if parsed.mode == Game.Mode.HEXTECH else 1
	game.ruleset.target_score = parsed.target_score
	game.ruleset.match_duration = 60.0 if (parsed.mode == Game.Mode.HEXTECH and parsed.round_index in [1, 2]) else 120.0
	game.ruleset.sweep_enabled = not (parsed.mode == Game.Mode.HEXTECH and parsed.round_index in [1, 2])
	game.ruleset.victory_replay_enabled = game.ruleset.sweep_enabled
	game.clock = parsed.clock
	game.countdown = parsed.countdown
	game.draft_left = parsed.draft_left
	game.winner = parsed.winner
	game.winning_victim = parsed.winning_victim

	var next_snapshot_sweep_id := snapshot_sweep_id_in
	var sid: int = parsed.sweep_id
	if sid >= sweep_id_in and sid >= snapshot_sweep_id_in:
		next_snapshot_sweep_id = sid
		if sid > sweep_id_in:
			game.sweep = null
		game.sweep_owner = parsed.sweep_owner
		game.sweep_left = parsed.sweep_left

	for slot in Game.MAX_SEATS:
		var f := game.players[slot]
		if not parsed.fighters.has(slot):
			f.active = false
			continue
		var d: Dictionary = parsed.fighters[slot]
		f.active = true
		f.p = d.p
		f.v = d.v
		f.facing = d.facing
		f.attack_pitch = d.attack_pitch
		f.hp = d.hp
		f.damage = d.damage
		if f.skin != d.skin:
			f.skin = d.skin
		f.score = d.score
		f.held = d.held
		f.carried_by = d.carried_by
		f.carrying = d.carrying
		f.ice_thrower = d.ice_thrower
		f.reaction_skin = d.reaction_skin
		f.ledge = d.ledge
		f.wall_touch = d.wall_touch
		f.hang_elapsed = d.hang_elapsed
		f.kick_push = d.kick_push
		f.wall_inward = d.wall_inward
		var fl: int = d.flags
		f.grounded = bool(fl & 1)
		f.human = bool(fl & 2)
		f.hand = 1 if fl & 4 else -1
		f.diving = bool(fl & 8)
		f.charging = bool(fl & 16)
		f.ice_held = bool(fl & 32)
		f.dash_followup = 0.085 if fl & 64 else 0.0
		f.punch_pending = bool(fl & 128)
		f.cast_pending = bool(fl & 256)
		f.strike_bomb = bool(fl & 512)
		f.strike_kick = bool(fl & 1024)
		f.bolt = 1.0 if fl & 2048 else 0.0
		f.ice_cracked = bool(fl & 4096)
		f.vortex_cycle = bool(fl & 8192)
		f.wall_kick_used = bool(fl & 16384)
		var m: int = d.meta
		f.strike_kind = m & 3
		f.combo = (m >> 2) & 3
		f.cast_hits = (m >> 4) & 15
		f.strike_reach = d.strike_reach
		f.travel = d.travel
		f.dead = d.dead
		f.shield = d.shield
		f.dash = d.dash
		f.cooldown = d.cooldown
		f.flash = d.flash
		f.power = d.power
		f.fist = d.fist
		f.hammer = d.hammer
		f.skill_cd = d.skill_cd
		f.frozen = d.frozen
		f.cast = d.cast
		f.cast_length = d.cast_length
		f.stun = d.stun
		f.wall_stun = d.wall_stun
		f.paralysis = d.paralysis
		f.bleeding = d.bleeding
		f.slowed = d.slowed
		f.poisoned = d.poisoned
		f.combo_left = d.combo_left
		f.throw_cd = d.throw_cd
		f.hitstop = d.hitstop
		f.lunge = d.lunge
		f.strike_delay = d.strike_delay
		f.dive_windup = d.dive_windup
		f.dive_recovery = d.dive_recovery
		f.ice_flight = d.ice_flight
		f.pull_left = d.pull_left
		f.bomb_age = d.bomb_age
		f.throw_range = d.throw_range
		f.strike_angle = d.strike_angle
		f.reaction_dir = d.reaction_dir
		f.ko_dir = d.ko_dir
		f.ko_start = d.ko_start
		f.ledge_top = d.ledge_top
		f.impact_dir = d.impact_dir
		f.pull_vector = d.pull_vector
		f.strike_offset = d.strike_offset
		f.stealth = d.stealth
		f.devil_energy = d.devil_energy
		f.vortex_left = d.vortex_left
		if f.vortex_left > 0.0:
			var vxz: Vector2 = d.vortex_xz
			f.vortex_center = Vector3(vxz.x, Game.level(Vector3(vxz.x, 0.0, vxz.y)), vxz.y)
		else:
			f.vortex_center = Vector3.ZERO
		f.hunt = d.hunt
		f.hunt_damage = d.hunt_damage
		f.ice_charge = d.ice_charge
		f.ice_steps = d.ice_steps
		f.blink_serial = d.blink_serial

	# Recompute visual strike lock once every seat position & stealth is current.
	for f in game.players:
		if f.active and f.punch_pending and f.strike_angle > 0.0 and not f.strike_bomb:
			var target := Game.strike_target(f, f.strike_kind, Game.attack_axis(f), game.players, f.strike_lock)
			f.strike_lock = target.id if target else -1
		else:
			f.strike_lock = -1

	for idx in Game.DROP_COUNT:
		var dd: Dictionary = parsed.drops[idx]
		var drop := game.drops[idx]
		drop.p = dd.p
		drop.delay = dd.delay
		drop.kind = dd.kind
		drop.swapped_by = dd.swapped_by

	if parsed.replay:
		game.winning_origin = parsed.winning_origin
		game.players[game.winning_victim].ko_dir = parsed.winning_ko_dir
		game.winning_path = parsed.winning_path
		game.bombs.clear()
		game.clouds.clear()
	else:
		var b_list: Array = parsed.bombs
		while game.bombs.size() < b_list.size():
			game.bombs.append(Game.Bomb.new())
		game.bombs.resize(b_list.size())
		for idx in b_list.size():
			var bd: Dictionary = b_list[idx]
			var b := game.bombs[idx]
			var changed: bool = (
				b.start != bd.start or b.velocity != bd.velocity
				or b.thrown_at != bd.thrown_at or b.mode != bd.mode or b.flight_time() <= 0.0
			)
			b.start = bd.start
			b.velocity = bd.velocity
			b.owner = bd.owner
			b.mode = bd.mode
			b.safe_owner = bd.safe_owner
			b.thrown_at = bd.thrown_at
			b.reflected_at = bd.thrown_at if b.mode >= 2 else -1.0
			b.age = bd.age
			if changed:
				b.rebuild()

		var z_list: Array = parsed.zones
		while game.clouds.size() < z_list.size():
			game.clouds.append(Game.Zone.new())
		game.clouds.resize(z_list.size())
		for idx in z_list.size():
			var zd: Dictionary = z_list[idx]
			var z := game.clouds[idx]
			z.kind = zd.kind
			z.owner = zd.owner
			z.airborne = zd.airborne
			z.p = zd.p
			z.radius = zd.radius
			z.pulse = zd.pulse
			z.left = zd.left

	return {"ok": true, "snapshot_sweep_id": next_snapshot_sweep_id, "arena_id": parsed.arena_id}


static func pack_sweep(game: Game, sweep_id: int) -> PackedByteArray:
	var shot := game.sweep
	var w := ByteStream.Writer.new(40 + shot.hits.size() * 80)
	w.u8(SWEEP_CUE)
	w.u8(shot.caster)
	w.u8(shot.skin)
	w.u8(int(shot.airborne) | (int(shot.hand > 0) << 1))
	w.u16(sweep_id)
	w.f32(game.sweep_left)
	w.f32(shot.power)
	w.vec3(shot.origin)
	w.vec3(shot.facing)
	w.u8(shot.hits.size())
	for hit in shot.hits:
		w.u8(hit.id)
		w.u8(
			int(hit.frozen)
			| (int(hit.armored) << 1)
			| (int(hit.core) << 2)
			| (int(hit.stuck_in_ice) << 3)
			| (int(hit.ice_cracked) << 4)
		)
		w.f32(hit.time)
		w.vec3(hit.at)
		w.vec3(hit.facing)
		w.vec3(hit.source)
		w.vec3(hit.dir)
		w.vec3(hit.velocity)
		w.vec3(hit.ice_dir)
	return w.finish()


static func unpack_sweep(data: PackedByteArray, player_count: int) -> Dictionary:
	var r := ByteStream.Reader.new(data)
	var tag := r.u8()
	var caster := r.u8()
	var skin := r.u8()
	var flags := r.u8()
	var serial := r.u16()
	var remaining := r.f32()
	var power := r.f32()
	var origin := r.vec3()
	var facing := r.vec3()
	var hit_count := r.u8()
	if not r.ok or tag != SWEEP_CUE or caster >= player_count or not HeroRegistry.valid_id(skin) or flags > 3:
		return {}
	if remaining <= 0.0 or remaining > Game.SWEEP_DURATION + 0.0001 or power < 0.0 or power > 1.0:
		return {}
	if hit_count != player_count - 1:
		return {}
	var shot := Game.Sweep.new()
	shot.caster = caster
	shot.skin = skin
	shot.airborne = bool(flags & 1)
	shot.hand = 1 if flags & 2 else -1
	shot.power = power
	shot.origin = origin
	shot.facing = facing
	var seen := 1 << caster
	for _i in hit_count:
		var hid := r.u8()
		var hflags := r.u8()
		var htime := r.f32()
		var hat := r.vec3()
		var hfacing := r.vec3()
		var hsource := r.vec3()
		var hdir := r.vec3()
		var hvel := r.vec3()
		var hice_dir := r.vec3()
		if not r.ok or hid >= player_count or (seen & (1 << hid)) or hflags > 31 or htime < 0.0 or htime > 8.0:
			return {}
		seen |= 1 << hid
		var hit := Game.Contact.new()
		hit.id = hid
		hit.frozen = bool(hflags & 1)
		hit.armored = bool(hflags & 2)
		hit.core = bool(hflags & 4)
		hit.stuck_in_ice = bool(hflags & 8)
		hit.ice_cracked = bool(hflags & 16)
		if (hit.stuck_in_ice and hit.frozen) or (hit.ice_cracked and not hit.stuck_in_ice):
			return {}
		hit.time = htime
		hit.at = hat
		hit.facing = hfacing
		hit.source = hsource
		hit.dir = hdir
		hit.velocity = hvel
		hit.ice_dir = hice_dir
		shot.hits.append(hit)
	if not r.ok or r.remaining() != 0:
		return {}
	return {"serial": serial, "remaining": remaining, "shot": shot}


## Low-frequency reliable codec for Hextech augment loadouts (sent only after draft).
static func pack_loadouts(game: Game) -> PackedByteArray:
	var w := ByteStream.Writer.new(64)
	w.u8(game.player_count)
	for slot in game.player_count:
		var picked: PackedInt32Array = game.players[slot].augments.picked
		w.u8(picked.size())
		for aug_id in picked:
			w.u16(aug_id)
	return w.finish()


static func apply_loadouts(game: Game, data: PackedByteArray) -> bool:
	AugmentCatalog.ensure_registered()
	var r := ByteStream.Reader.new(data)
	var count := r.u8()
	if not r.ok or count != game.player_count:
		return false
	var lists: Array[PackedInt32Array] = []
	for _slot in count:
		var n := r.u8()
		if not r.ok or n > 16:
			return false
		var ids := PackedInt32Array()
		for _j in n:
			ids.append(r.u16())
		lists.append(ids)
	if not r.ok or r.remaining() != 0:
		return false
	for slot in count:
		game.players[slot].augments.set_picked(lists[slot])
		game.players[slot].recompute_stats()
	return true


static func pack_loadouts_from_array(player_count: int, loadouts: Array, visible_mask: int = -1) -> PackedByteArray:
	var w := ByteStream.Writer.new(64)
	w.u8(player_count)
	for slot in player_count:
		var show := visible_mask < 0 or bool(visible_mask & (1 << slot))
		var picked: PackedInt32Array = loadouts[slot].picked if show and slot < loadouts.size() and loadouts[slot] != null else PackedInt32Array()
		w.u8(picked.size())
		for aug_id in picked:
			w.u16(aug_id)
	return w.finish()


## Reliable Hextech tournament meta-state packet tailored per viewer slot.
## Sends only the recipient's own draft offer and picked cards (no peeking!).
static func pack_hex_state(tournament, viewer_slot: int) -> PackedByteArray:
	var w := ByteStream.Writer.new(64)
	w.u8(tournament.stage)
	w.u8(tournament.round_num)
	w.f16(tournament.stage_left)
	w.u8(tournament.confirmed_mask())
	w.u8(tournament.human_mask)
	w.u8(tournament.arena_masks[0])
	w.u8(tournament.arena_masks[1])
	w.u8(tournament.last_round_winners[0] + 1)
	w.u8(tournament.last_round_winners[1] + 1)
	w.u8(tournament.arenas[0].winner + 1)
	w.u8(tournament.arenas[1].winner + 1)
	for slot in Game.MAX_SEATS:
		w.u8(tournament.bonus_points[slot])
	var has_slot: bool = viewer_slot >= 0 and viewer_slot < tournament.loadouts.size()
	var picked: PackedInt32Array = tournament.loadouts[viewer_slot].picked if has_slot else PackedInt32Array()
	var offer: PackedInt32Array = tournament.loadouts[viewer_slot].offer if has_slot else PackedInt32Array()
	w.u8(picked.size())
	for aug_id in picked:
		w.u16(aug_id)
	w.u8(offer.size())
	for aug_id in offer:
		w.u16(aug_id)
	return w.finish()


static func unpack_hex_state(data: PackedByteArray, player_count: int) -> Dictionary:
	AugmentCatalog.ensure_registered()
	var r := ByteStream.Reader.new(data)
	var stage := r.u8()
	var round_num := r.u8()
	var stage_left := r.f16()
	var confirmed_mask := r.u8()
	var human_mask := r.u8()
	var mask_a := r.u8()
	var mask_b := r.u8()
	var last_w0 := r.u8() - 1
	var last_w1 := r.u8() - 1
	var live_w0 := r.u8() - 1
	var live_w1 := r.u8() - 1
	var bonus := PackedInt32Array()
	bonus.resize(Game.MAX_SEATS)
	for slot in Game.MAX_SEATS:
		bonus[slot] = r.u8()
	var picked_n := r.u8()
	if not r.ok or picked_n > 16:
		return {}
	var picked := PackedInt32Array()
	for _i in picked_n:
		picked.append(r.u16())
	var offer_n := r.u8()
	if not r.ok or offer_n > 8:
		return {}
	var offer := PackedInt32Array()
	for _i in offer_n:
		offer.append(r.u16())
	if not r.ok or r.remaining() != 0:
		return {}
	if stage > 4 or round_num > 3 or stage_left < 0.0:
		return {}
	if last_w0 >= player_count or last_w1 >= player_count or live_w0 >= player_count or live_w1 >= player_count:
		return {}
	return {
		"stage": stage,
		"round_num": round_num,
		"stage_left": stage_left,
		"confirmed_mask": confirmed_mask,
		"human_mask": human_mask,
		"arena_masks": PackedInt32Array([mask_a, mask_b]),
		"last_winners": PackedInt32Array([last_w0, last_w1]),
		"live_winners": PackedInt32Array([live_w0, live_w1]),
		"bonus_points": bonus,
		"picked": picked,
		"offer": offer,
	}
