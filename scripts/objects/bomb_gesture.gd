extends RefCounted
## Hand targets are a presentation layer over the server's bomb trajectory.
## A release is derived from the new projectile, never from an input press.
const Game = preload("res://scripts/sim/match.gd")
const BombView = preload("res://scripts/objects/bomb_view.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")

var pickup := Vector3.INF
var _last_grip := Vector3.INF
var _origin := Vector3.INF
var _launch := Vector3.INF
var _stamp := -1.


func reset() -> void:
	pickup = Vector3.INF
	_last_grip = Vector3.INF
	_origin = Vector3.INF
	_launch = Vector3.INF
	_stamp = -1.


func take(at: Vector3) -> void:
	reset()
	pickup = at


func release_origin(ball: Game.Bomb) -> Vector3:
	if ball.mode >= Game.Bomb.BAT or ball.safe_owner or ball.age - ball.thrown_at >= .085:
		return Vector3.INF
	return _origin if ball.start == _launch and ball.thrown_at == _stamp else Vector3.INF


func sample(a: Face, f: Game.Fighter, game: Game, tool_hand: int, charge_hand: int) -> void:
	var grip: Vector3
	var forward := a.rig.global_basis.z.normalized()
	var side := a.rig.global_basis.x.normalized()
	var weight := 1.
	var spread := .39
	var below := .41
	if f.held == Game.BOMB:
		grip = BombView.grip_point(a, f.bomb_age, pickup)
		_last_grip = grip
		weight = smoothstep(0., .13, f.bomb_age)
		# The arms stretch on the catch, then settle under the live shell.
		spread += .17 * sin(PI * smoothstep(.08, .34, f.bomb_age))
		if f.bomb_age >= .2:
			pickup = Vector3.INF
	else:
		var shot: Game.Bomb
		for ball: Game.Bomb in game.bombs:
			if ball.owner != f.id or ball.safe_owner or ball.mode >= Game.Bomb.BAT:
				continue
			if ball.age - ball.thrown_at < .32 and not ball.velocity.is_zero_approx():
				shot = ball
		if shot == null:
			# The pickup cue can arrive one snapshot before its held flag.
			return
		if shot.start != _launch or shot.thrown_at != _stamp:
			_origin = _last_grip
			_last_grip = Vector3.INF
			_launch = shot.start
			_stamp = shot.thrown_at
		var t := shot.age - shot.thrown_at
		forward = Game.flat(shot.velocity).normalized()
		var high := shot.mode == Game.Bomb.HIGH
		var start := _origin if _origin.is_finite() else shot.point(0.)
		var through := smoothstep(0., .13, t)
		var reach := a.global_position + forward * (1.25 if high else 1.39)
		reach.y += (1.96 if high else .79) * f.stats.body_scale
		grip = start.lerp(reach, through)
		grip.y += (.22 if high else -.18) * sin(PI * through)
		below *= 1. - through
		spread += .23 * through
		weight = 1. - smoothstep(.13, .32, t)
	if f.ledge != 0 or f.carrying >= 0 or f.carried_by >= 0 or f.cast > 0. or f.diving or Game.hard_controlled(f):
		return
	for hand: int in [-1, 1]:
		if hand == tool_hand or charge_hand == 2 or hand == charge_hand:
			continue
		if (f.fist > 0. and f.hand == hand) or (f.charging and -f.hand == hand):
			continue
		a.set_item_hand(hand, grip + side * spread * hand - Vector3.UP * below, weight)
