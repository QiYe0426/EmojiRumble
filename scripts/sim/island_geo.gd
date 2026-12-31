extends RefCounted
## Pure island heightfield and springboard layout shared by simulation and view.

const Forts = preload("res://scripts/sim/fort_geo.gd")
const RADIUS := 23.76
const SEA_LEVEL := -7.0
const PADS := [Vector2(-16.35, -9.7), Vector2(19.1, 0), Vector2(3., 15.)]


# Ease in and out over the first and last fifth of each bank. A steady
# middle grade limits peak slope without moving the flat landings.
static func _ramp(start: float, end: float, v: float) -> float:
	var t := clampf((v - start) / (end - start), 0., 1.)
	if t < .2:
		return 3.125 * t * t
	if t > .8:
		return 1. - 3.125 * (1. - t) * (1. - t)
	return 1.25 * t - .125


static func height_at(x: float, z: float) -> float:
	if x * x + z * z <= 6.6 * 6.6:
		return 0.
	var y := 0.
	# Both ends of the bridge have a flat, full-width landing. The last
	# 4 cm fit the walk-up tolerance and keep the grass below the planks.
	if x > 7.6 and absf(z) < 15.:
		var along := absf(z)
		var bend := smoothstep(7., 13., along) * (-.64 if z < 0. else .74)
		# Extend the level shoulder past the bridge by one body radius.
		# Keep the tunnel low all the way to the piers, then rise inside
		# the piers so the approach meets both ends without a narrow gap.
		var deck: AABB = Forts.BLOCKS[Forts.BRIDGE]
		var bank := 1. - _ramp(deck.size.x * .5 + .58, 5.64, absf(x - deck.get_center().x - bend))
		var high := (deck.end.y - .04) * _ramp(2.24, deck.end.z - .57, along)
		high *= 1. - smoothstep(9.65 if z < 0. else 8.5, 15., along)
		var cut := .62 * (1. - smoothstep(1.55, 3.38, along))
		y = bank * (high - cut)
	# A long summit overlooking the north lane, with an approach on each
	# side. The southwest lookout is lower and blends into the south dune.
	if z < -9.7:
		var ridge := Vector2(maxf(absf(x) - 1., 0.), z + 16.85)
		y = maxf(y, 3.65 * (1. - _ramp(2.5, 7.15, ridge.length())))
	elif z > 6.85:
		var hill := Vector2((x + 11.) * 1.04, (z - 12.7) * .97)
		y = maxf(y, 2.2 * (1. - _ramp(2.28, 5.55, hill.length())))
		if z > 15.:
			var dune := Vector2(.54 * (x + 1.5), z - 19.7)
			y += 1.66 * (1. - smoothstep(1.56, 4.7, dune.length()))
	# This low flank gives enough lift for a running jump onto the back of
	# the fortress. The entire fort and all crate footprints stay at zero.
	if x < -17.2:
		y += 1.95 * _ramp(17.46, 20.88, -x) * (1. - smoothstep(1.8, 7.35, absf(z + 1.8)))
	if z < -7. and x > -14.:
		var gully := Vector2(.66 * (x + 10.3), z + 14.6)
		y -= .56 * (1. - smoothstep(.89, 2.45, gully.length()))
	# The three springboard aprons do not overlap any solid footprint.
	var p := Vector2(x, z)
	var pad: Vector2 = PADS[0] if x < 0. else (PADS[1] if x > 9. else PADS[2])
	var r2 := p.distance_squared_to(pad)
	if r2 < 2.8 * 2.8:
		return lerpf(.1, y, smoothstep(1.38, 2.8, sqrt(r2)))
	return y
