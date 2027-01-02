extends RefCounted
## Translates authoritative combat cues into audio, VFX bursts, hit frames,
## camera recoil/shake, floating combat text, and match announcements.

const Game = preload("res://scripts/sim/match.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const BombView = preload("res://scripts/objects/bomb_view.gd")
const Pickup = preload("res://scripts/objects/pickup_view.gd")
const Victory = preload("res://scripts/replay/victory_director.gd")
const Room = preload("res://scripts/net/room.gd")

const ITEM_NAMES := ["炸弹", "闪电", "红心", "重锤"]
const ITEM_TEXT := ["炸弹投出！", "下次命中附加麻痹", "降低击飞百分比", "重锤出击"]
const CUES := ["hit", "punch", "jump", "dash", "pickup", "boom", "out", "spawn", "hit", "pickup", "jump", "boom",
	"", "", "", "throw", "slam", "reflect", "dash", "windup", "", "pierce", "lift", "throw", "crack", "toxin", "frost", "milestone"]

var announcement := ""
var announcement_time := 0.0
var announcement_actor := -1
var announcement_points := 0
var announcement_duration := 0.0
var skill_report := ""
var report_time := 0.0
var report_hits := 0
var notice := ""
var notice_time := 0.0
var _core_hits := 0


func reset_combat() -> void:
	_core_hits = 0
	announcement = ""
	announcement_time = 0.0
	announcement_actor = -1
	announcement_points = 0


func reset_round() -> void:
	skill_report = ""
	report_time = 0.0
	report_hits = 0
	notice_time = 0.0


func set_notice(message: String, duration: float) -> void:
	notice = message
	notice_time = duration


func tick_notice(dt: float) -> void:
	notice_time = maxf(0.0, notice_time - dt)


func tick_reports(dt: float, victory_active: bool, victory_elapsed: float, target_score: int = Game.LIMIT) -> void:
	report_time = maxf(0.0, report_time - dt)
	if victory_active:
		announcement_time = maxf(0.0, Victory.DURATION - victory_elapsed)
	elif announcement_points < target_score:
		announcement_time = maxf(0.0, announcement_time - dt)


func announce(w, id: int, points: int) -> void:
	var limit: int = w.game.ruleset.target_score
	if announcement_points >= limit or w.page != "game":
		return
	announcement_actor = id
	announcement_points = points
	announcement_duration = 1.75
	if points >= limit:
		w.input_ctrl.ranking_open = false
		announcement = w.player_name(id) + "  获胜！"
		announcement_duration = Victory.DURATION if w.game.ruleset.victory_replay_enabled else 1.75
	elif points == limit - 1:
		announcement = w.player_name(id) + "  进入赛点！"
		w.audio.play_cue("go", 0.84)
	else:
		announcement = w.player_name(id) + "  先拔头筹！"
		w.audio.play_cue("pickup", 1.0)
	announcement_time = announcement_duration
	notice_time = 0.0


func dispatch(w, cue: int, at: Vector3, who: int, value: int, victim: int) -> void:
	if cue == Game.MILESTONE:
		announce(w, who, value)
		return
	var game: Game = w.game
	var f: Game.Fighter = game.players[who]
	# Suppress tells attached to a hidden body. Actual collisions, thrown
	# bombs and the second cast still produce their normal feedback.
	if w.world_sync.concealed(w, f) and cue in [Game.SWING, Game.RUSH, Game.STEP, Game.SLAM, Game.PAD, Game.LUNGE, Game.TAKE, Game.USE_ITEM, Game.ICE_BREAK]:
		return
	if cue in [Game.TOXIN, Game.ICE_FORM, Game.ICE_GRAB, Game.ICE_THROW] and victim >= 0 and w.world_sync.concealed(w, game.players[victim]):
		return
	var me: int = w.view_slot()
	var close := at.distance_to(game.players[me].p) < 3.2
	var seen := game.visible_to(game.players[me], at)
	var involved: bool = not w.is_spectating() and (who == me or victim == me)
	var volume := 1.0 if involved else (0.32 if close else 0.075)
	var sound: String = CUES[cue]
	var force := 0
	var direction := f.dash_dir if cue == Game.RUSH else f.facing
	if cue in [Game.WINDUP, Game.SPECIAL, Game.FROST_FAN]:
		direction = Game.skill_axis(f)
	var contact := at
	var blast_contact := cue == Game.HIT and BombView.covers_hit(w.impact, at, Game.BLAST_RADIUS * f.stats.bomb_radius_mult + .08)
	if cue == Game.HIT and victim >= 0:
		var target := game.players[victim]
		var launch := not Game.armored(target) and (target.v.length() > 28.0 or target.hp >= 120)
		var heavy := value >= 24 or (f.fist > 0 and (f.strike_kind != 0 or f.combo == 3)) or target.hitstop > 2.5 / 60.
		force = 3 if launch else (2 if heavy else 1)
		var axis := Game.flat(at - f.p)
		if not axis.is_zero_approx():
			direction = axis.normalized()
		contact -= (at - f.p - Vector3.UP).normalized() * .62
		if force >= 2 and not blast_contact:
			sound = "heavy"
			if involved and seen:
				w.hit_frame.punch(contact, Face.tint(f.skin), 1.0 if launch else .78, .32 if launch else .22)
			if seen and not Game.armored(target) and not w.world_sync.concealed(w, target):
				w.smoke.launch(victim, at, f.skin, false)
	elif cue == Game.REFLECT:
		contact -= (at - f.p - Vector3.UP).normalized() * Pickup.BOMB_SIZE
	elif cue == Game.SPECIAL or cue == Game.FROST_FAN:
		sound = Visuals.skill_sfx(f.skin)
	elif cue == Game.PIERCE and value <= 0:
		sound = "vortex"
	if sound != "" and (involved or close or cue in [Game.BOOM, Game.SPECIAL, Game.KNOCKOUT]):
		w.audio.play_cue(sound, volume)
	if seen:
		match cue:
			Game.TAKE:
				if value == Game.BOMB:
					w.bomb_gestures[who].take(at)
			Game.USE_ITEM:
				if value in [Game.BOLT, Game.HEART]:
					w.charges[who].take(value, at)
				elif value == Game.HAMMER:
					w.hammers[who].take(at)
			Game.SWING:
				if value == 2:
					w.hammers[who].strike()
			Game.BOOM:
				BombView.explode(w.impact, at, w.camera)
		if cue <= Game.ICE_FORM and cue != Game.BOOM and not blast_contact:
			w.impact.burst(cue, contact, who, value, direction, victim, force)
	if seen and cue == Game.PIERCE and value > 0 and involved:
		w.hit_frame.punch(at, Face.tint(1), .61, .17)
	if seen and (involved or close):
		if cue == Game.STEP or cue == Game.SLAM:
			w.smoke.plant(at, Vector3.ZERO, 1.43 if cue == Game.SLAM else 0.83)
			w.world_sync.clear_air_time(who)
		elif cue == Game.RUSH or (f.grounded and (cue == Game.LUNGE or cue == Game.SWING)):
			w.smoke.plant(f.p, direction, 1.16 if cue != Game.SWING or value > 0 else 0.64)
	_handle_cue_feedback(w, cue, f, at, who, value, victim, close, seen, involved, volume)


func _handle_cue_feedback(w, cue: int, f: Game.Fighter, at: Vector3, who: int, value: int,
		victim: int, close: bool, seen: bool, involved: bool, volume: float) -> void:
	var me: int = w.me
	var cam = w.camera_rig
	match cue:
		Game.TOXIN:
			if seen and (involved or close):
				w.ui.float_text("毒 +%d%%" % value, at + Vector3.UP * 1.05 + w.view_forward().cross(Vector3.UP) * 1.18, Color("c2ff43"))
		Game.ICE_GRAB:
			w.world_sync.start_lift(victim, w.avatars[victim].position)
		Game.ICE_THROW:
			if who == me:
				cam.kick = 0.085
				w.world_sync.set_recoil(who, 0.87)
		Game.ICE_BREAK:
			if who == me or close:
				cam.kick = maxf(cam.kick, 0.075)
		Game.WINDUP:
			if f.skin == 1 and who == me:
				_core_hits = 0
			if who == me:
				report_time = 0.0
		Game.SPECIAL:
			if who == me and f.skin == 3:
				cam.ice_burst = 1.0
				cam.ice_power = lerpf(.42, 1.0, clampf(f.ice_charge / Game.ICE_CHARGE_FULL, 0.0, 1.0))
			if f.skin == 0 and (who == me or close):
				cam.wave_shake = 0.75
			if who == me and f.skin == 4:
				skill_report = "毒雾  ·  已释放"
				report_time = 0.80
				report_hits = 1
		Game.PIERCE:
			if value > 0:
				if who == me:
					_core_hits += 1
			elif involved:
				w.ui.float_text("吸入", at + Vector3.UP * 1.66, Color("e3b9ff"))
			if involved and value > 0:
				cam.kick = 0.12
				cam.lens_kick = 1.65
		Game.FROST_FAN:
			if who == me:
				skill_report = "冰霜减速   %d 人" % value if value else "冰霜减速   未命中"
				report_hits = value
				report_time = 1.05
		Game.SKILL_RESULT:
			if who == me:
				var label := "命中 %d 人" % value
				if f.skin == 1:
					label = "吸入%d人 · 伤到%d人" % [value, _core_hits]
				if value == 0:
					label = "被打断 · 冷却已重置" if victim == who else "未命中"
				skill_report = Game.hero(f.skin).skill_name + "   " + label
				report_hits = value
				report_time = 1.05
				if value > 0 and value < w.game.active_count() - 1:
					cam.lens_kick = 2.8 if f.skin == 0 else maxf(1.6, cam.lens_kick)
					if f.skin == 0:
						cam.wave_shake = 1.0
			if w.game.ruleset.sweep_enabled and value == w.game.active_count() - 1 and not w.winner_seen and w.room.mode != Room.GUEST:
				w.begin_sweep(Game.SWEEP_DURATION)
		Game.HIT:
			if involved or close:
				w.audio.play_cue("puff", volume * (1.0 if value >= 20 else 0.83))
			if value >= 10 and (value != Game.BLAST_DAMAGE or f.fist > 0):
				w.world_sync.add_recoil(who, 1.0 if value >= 24 or f.lunge > 0 else 0.74)
			if victim == me or who == me:
				cam.kick = maxf(cam.kick, 0.047 if value < 24 else 0.115)
				cam.kick_axis = f.hand
			if who == me and value >= 10:
				cam.lens_kick = maxf(cam.lens_kick, 1.25 if value < 24 else 2.35)
			if who == me:
				w.ui.float_text("+%d%%" % value, at + Vector3.UP * 0.85, Color("fff472"))
			elif victim == me:
				w.ui.float_text("+%d%%" % value, at + Vector3.UP * 0.65 - w.view_forward().cross(Vector3.UP) * 0.9, Color("ff937a"))
		Game.REFLECT, Game.THROW, Game.SLAM:
			w.world_sync.set_recoil(who, 0.85)
			if who == me:
				cam.kick = maxf(cam.kick, 0.12)
				cam.lens_kick = maxf(cam.lens_kick, 2.0)
				if cue != Game.SLAM:
					var words := "抓投" if cue == Game.THROW else ("踢走炸弹" if f.strike_kick else "打偏炸弹")
					w.ui.float_text(words, at + Vector3.UP * 1.65, Color("fff59b"))
		Game.BOOM:
			if close:
				cam.kick = 0.16
		Game.TAKE:
			if who == me:
				w.ui.float_text("拿到" + ITEM_NAMES[value], at + Vector3.UP * 1.10, Color("fff992"))
		Game.USE_ITEM:
			if who == me:
				w.ui.float_text(ITEM_TEXT[value], at + Vector3.UP * 1.0, Color("fff992"))
		Game.KNOCKOUT:
			if seen:
				w.smoke.launch(who, at + Vector3.UP * 0.20, f.skin, true)
			if value == me or who == me:
				cam.launch_view = 0.79
			if value == me:
				set_notice(("斩杀了  " if victim == who else "击飞了  ") + w.player_name(who) + "！", 1.55)
				cam.kick = 0.12
			elif who == me:
				notice_time = 0.0
				cam.kick = 0.15
