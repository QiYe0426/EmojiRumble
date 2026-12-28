extends RefCounted
## Add one cast pose to the freshly sampled locomotion pose. All offsets
## are in rig space (+Z forward), with no animation clocks or root motion.

const Rules = preload("res://match.gd")


static func apply(actor, skin: int, progress: float, hand: int) -> void:
	if progress <= 0.0 or progress >= 1.0 or skin < 0 or skin >= Rules.COUNT:
		return
	# The two halves have different durations. The contact pose is always
	# sampled at 1, even if a network update skips the previous key poses.
	var hit: float = Rules.CAST_DELAY[skin] / Rules.CAST_LENGTH[skin]
	var t := progress / hit if progress < hit else 1.0 + (progress-hit)/(1.0-hit)
	var h := -1.0 if hand < 0 else 1.0
	match skin:
		0: _laugh(actor,t)
		1: _rift(actor,t,h)
		2: _rocket(actor,t,h)
		3: _frost(actor,t,h)
		4: _poison(actor,t,h)
		5: _heart(actor,t,h)


static func _pulse(t: float, start: float, peak: float, end: float) -> float:
	if t < peak:
		return smoothstep(start,peak,t)
	return 1.0-smoothstep(peak,end,t)


static func _hop(t: float, start: float, end: float) -> float:
	var u := clampf((t-start)/(end-start),0.0,1.0)
	return 4.0*u*(1.0-u)


static func _head(actor, shift: Vector3, angles: Vector3, shape: Vector3) -> void:
	var head: MeshInstance3D = actor._head
	head.position += shift
	head.basis = Basis.from_euler(angles) * head.basis * Basis.from_scale(shape)


# X is measured outward from each limb. The glove's additional stretch
# along its line of travel maintains volume independently of inflation.
static func _glove(actor, side: float, x: float, y: float, z: float,
		size: float, depth: float = 1.0) -> void:
	var fist: MeshInstance3D = actor._fists[1 if side>0 else 0]
	fist.position += Vector3(side*x,y,z)
	var width := size/sqrt(depth)
	fist.scale *= Vector3(width,width,size*depth)


static func _shoe(actor, side: float, x: float, y: float, z: float,
		pitch: float, bank: float) -> void:
	var shoe: MeshInstance3D = actor._shoes[1 if side>0 else 0]
	shoe.position += Vector3(side*x,y,z)
	shoe.rotation += Vector3(pitch,bank*side*0.46,bank*side)


static func _laugh(actor, t: float) -> void:
	# Scrunch up, scoop with both hands, then open into a jumping star.
	# Arms crest a little after the face. Feet spread before the landing.
	var gather := _pulse(t,0.0,0.32,0.69)
	var fold := _pulse(t,0.20,0.67,0.97)
	var leap := _hop(t,0.73,1.54)
	var burst := _pulse(t,0.69,1.02,1.52)
	var open := _pulse(t,0.75,1.19,1.74)
	var land := _pulse(t,1.37,1.59,1.86)
	var rise := _pulse(t,1.61,1.83,2.0)
	var lift := 0.10*gather-0.34*fold+0.56*leap-0.25*land+0.075*rise
	_head(actor,Vector3(0,lift,-0.11*fold+0.12*burst),
		Vector3(0.35*fold-0.53*burst+0.24*land,0,0.09*(gather-rise)),
		Vector3(1.0+0.24*fold+0.15*open+0.19*land,
			1.0-0.36*fold+0.29*burst-0.30*land+0.09*rise,1.0+0.13*fold-0.19*burst+0.12*land))
	for side: float in [-1.0,1.0]:
		_glove(actor,side,0.19*gather-0.46*fold+0.66*open+0.28*land,
			0.49*gather-0.19*fold+0.74*leap+0.64*open-0.18*land,
			0.51*fold+0.32*burst-0.59*open,1.0+0.19*fold+0.44*burst)
		_shoe(actor,side,0.15*fold+0.42*open+0.25*land,0.49*leap+0.11*open,
			0.29*burst-0.25*open,-0.53*leap,0.62*open)


static func _rift(actor, t: float, h: float) -> void:
	# Six ticks to wind up. Carve once with the leading side and reverse
	# the bank as the free hand crosses through. Skid before the dash ends.
	var run_end: float = 1.0+Rules.DEVIL_RUN/(Rules.CAST_LENGTH[1]-Rules.DEVIL_START)
	var coil := _pulse(t,0.0,0.58,1.06)
	var rush := smoothstep(0.51,1.08,t)*(1.0-smoothstep(run_end-0.21,run_end+0.06,t))
	var bank := cos(PI*smoothstep(1.03,run_end-0.12,t))*rush
	var cut := _pulse(t,1.02,1.35,run_end)
	var skid := _pulse(t,run_end-0.27,run_end+0.01,2.0)
	_head(actor,Vector3(h*(0.18*coil-0.14*bank),-0.26*coil-0.15*rush+0.18*cut-0.24*skid,
			-0.29*coil+0.48*rush-0.22*skid),
		Vector3(0.33*coil+0.41*rush-0.42*skid,h*(0.48*coil-0.23*bank),h*(0.25*coil-0.59*bank)),
		Vector3(1.0+0.17*coil-0.11*rush+0.18*skid,1.0-0.23*coil-0.17*rush-0.23*skid,
			1.0+0.34*rush+0.12*coil))
	for side: float in [-1.0,1.0]:
		var lead := side*h
		_glove(actor,side,0.16*coil-0.09*rush+0.50*cut+0.32*skid,
			0.07*coil+0.30*rush+lead*(0.27*coil-0.39*bank)+0.29*skid,
			-0.63*lead*coil+0.12*rush+lead*1.03*bank+0.48*skid,
			1.0+0.30*rush,1.0+0.43*rush)
		_shoe(actor,side,0.12*coil+0.16*rush+0.28*skid,
			(0.43+0.12*lead)*rush+0.12*cut,lead*(0.27*coil+0.23*bank-0.15*skid)-0.93*rush+0.24*skid,
			0.94*rush-0.26*skid,0.24*rush)


static func _rocket(actor, t: float, h: float) -> void:
	# Shift onto the back foot. The hip turns first, then the glove whips
	# past the outside of the head. Leave a short follow-through for the FX.
	var sight := _pulse(t,0.0,0.29,0.66)
	var load := _pulse(t,0.12,0.71,1.02)
	var turn := _pulse(t,0.61,0.88,1.10)
	var drive := smoothstep(0.70,1.02,t)*(1.0-smoothstep(1.13,1.62,t))
	var flight := _hop(t,0.76,1.47)
	var fire := _pulse(t,0.78,1.09,1.46)
	var brake := _pulse(t,1.29,1.56,1.92)
	var reset := _pulse(t,1.58,1.82,2.0)
	_head(actor,Vector3(h*(0.23*load-0.30*drive+0.09*brake),
			0.08*sight-0.24*load+0.26*flight-0.24*brake+0.07*reset,-0.37*load+0.51*drive-0.25*brake),
		Vector3(-0.20*load+0.29*drive-0.19*brake,h*(0.70*load-0.40*drive),
			h*(-0.34*load+0.33*drive-0.17*brake)),
		Vector3(1.0+0.15*load-0.10*drive+0.14*brake,1.0-0.22*load-0.11*drive-0.20*brake+0.07*reset,
			1.0+0.28*drive+0.13*load))
	_glove(actor,h,0.20*load+0.47*turn-0.68*drive+0.31*brake,
		0.31*sight+0.23*load+0.38*turn+0.48*drive-0.14*brake,
		-1.03*load+1.67*drive+0.33*fire-0.12*brake,
		1.0+0.86*load+0.69*turn+1.28*drive,1.0+0.38*turn-0.16*fire)
	_glove(actor,-h,-0.20*load+0.29*drive,0.42*load+0.25*flight+0.13*brake,
		0.54*load-0.83*drive+0.37*brake,1.0+0.17*load)
	_shoe(actor,h,0.19*load+0.15*brake,0.61*flight,-0.32*load-0.82*drive+0.29*brake,0.87*flight,0.19*flight)
	_shoe(actor,-h,0.14*load+0.22*brake,0.39*load+0.31*flight,0.35*load+0.46*drive-0.21*brake,
		-0.69*load-0.32*flight,0.28*load)


static func _frost(actor, t: float, h: float) -> void:
	# Gather above the brow, then form a two-handed aperture centred on
	# the ray at y=1. The heels slide apart to take the beam's recoil.
	var rise := _pulse(t,0.0,0.50,0.99)
	var gather := _pulse(t,0.19,0.68,1.05)
	var sweep := _pulse(t,0.63,0.85,1.07)
	var lock := smoothstep(0.65,1.0,t)*(1.0-smoothstep(1.49,1.96,t))
	var hop := _hop(t,0.55,1.23)
	var push := _pulse(t,0.79,1.0,1.27)
	var kick := _pulse(t,1.0,1.27,1.64)
	var thaw := _pulse(t,1.44,1.74,2.0)
	_head(actor,Vector3(0.07*h*rise,0.13*rise-0.23*gather+0.25*hop-0.19*kick+0.08*thaw,
			-0.29*gather+0.14*push-0.39*kick-0.08*lock),
		Vector3(-0.41*gather+0.16*push-0.22*kick,0.19*h*rise,0.12*h*(rise-thaw)),
		Vector3(1.0+0.13*gather+0.16*kick,1.0+0.14*rise-0.21*gather-0.16*kick,
			1.0-0.09*rise+0.13*push-0.10*kick))
	for side: float in [-1.0,1.0]:
		var stagger := side*h
		_glove(actor,side,0.19*rise-0.43*gather+0.13*sweep-0.41*lock+0.31*thaw,
			0.54*rise+0.88*gather+0.38*sweep+0.34*lock-0.12*kick-0.13*thaw,
			0.20*gather+0.52*sweep+1.00*lock-0.20*kick,
			1.0+0.23*gather+0.31*lock,1.0+0.32*sweep)
		_shoe(actor,side,0.18*gather+0.26*lock,0.23*hop,
			stagger*(0.24*gather+0.36*lock)-0.21*kick,0.40*hop-0.13*kick,0.19*lock)


static func _poison(actor, t: float, h: float) -> void:
	# A lopsided heave: puff up, pull both feet underneath, then land
	# belly-first. The expanding cloud knocks the dazed head to one side.
	var sway := _pulse(t,0.0,0.31,0.66)
	var air := _hop(t,0.26,0.98)
	var bloat := _pulse(t,0.26,0.69,1.08)
	var stamp := _pulse(t,0.74,1.0,1.38)
	var spread := _pulse(t,0.84,1.22,1.69)
	var wobble := _pulse(t,1.10,1.38,1.72)-0.48*_pulse(t,1.49,1.75,2.0)
	_head(actor,Vector3(h*(0.22*sway-0.16*bloat+0.23*wobble),
			-0.19*sway+0.44*air-0.40*stamp+0.14*wobble,-0.17*bloat+0.26*stamp-0.14*spread),
		Vector3(-0.47*bloat+0.49*stamp-0.16*spread,h*(0.36*sway-0.23*bloat),
			h*(-0.42*sway+0.31*bloat-0.48*wobble)),
		Vector3(1.0+0.19*bloat+0.40*stamp-0.07*wobble,1.0-0.19*sway+0.16*bloat-0.46*stamp+0.14*wobble,
			1.0+0.19*bloat+0.21*stamp))
	for side: float in [-1.0,1.0]:
		_glove(actor,side,-0.35*sway+0.11*bloat+0.30*stamp+0.51*spread,
			0.24*sway+0.78*air-0.23*stamp+0.32*spread+side*h*0.30*wobble,
			0.57*sway-0.32*bloat+0.42*stamp-0.42*spread,1.0+0.22*bloat+0.24*stamp)
		_shoe(actor,side,-0.08*air+0.39*stamp+0.25*spread,0.58*air,
			-0.32*air+0.17*stamp+side*h*0.19*wobble,0.88*air,0.31*air+0.18*stamp)


static func _heart(actor, t: float, h: float) -> void:
	# Blow a kiss, cast both arms wide, then sweep the caught opponents
	# back to the chest. The trailing leg stays kicked up until the catch.
	var tip := _pulse(t,0.0,0.34,0.74)
	var kiss := _pulse(t,0.12,0.64,0.99)
	var offer := _pulse(t,0.56,0.83,1.17)
	var cast := _pulse(t,0.72,1.03,1.40)
	var scoop := _pulse(t,1.06,1.31,1.56)
	var hug := _pulse(t,1.24,1.57,1.95)
	var hop := _hop(t,0.65,1.52)
	var settle := _pulse(t,1.42,1.62,1.91)
	_head(actor,Vector3(h*(-0.16*tip+0.15*cast-0.12*hug),
			0.09*tip-0.17*kiss+0.42*hop-0.22*settle,-0.22*kiss+0.31*cast-0.33*hug),
		Vector3(-0.14*kiss+0.18*cast-0.36*hug,h*(0.39*tip-0.22*cast),
			h*(0.39*kiss-0.29*cast+0.21*hug)),
		Vector3(1.0+0.09*kiss-0.11*cast+0.17*settle,1.0-0.16*kiss+0.21*cast-0.23*settle,
			1.0+0.12*cast+0.08*hug))
	for side: float in [-1.0,1.0]:
		_glove(actor,side,0.17*tip-0.50*kiss+0.62*cast-0.49*hug,
			0.29*kiss+0.36*offer+0.79*cast+0.35*scoop+0.04*hug+side*h*0.14*cast,
			0.52*kiss+0.65*offer+0.79*cast+0.98*scoop+0.51*hug,
			1.0+0.16*kiss+0.35*cast+0.19*hug)
	_shoe(actor,h,0.20*cast,0.28*tip+0.70*hop,-0.32*tip-0.67*hop+0.19*settle,1.18*hop,0.49*cast)
	_shoe(actor,-h,-0.08*tip+0.18*settle,0.30*hop,0.32*hop-0.19*settle,-0.50*hop,0.19*hop)
