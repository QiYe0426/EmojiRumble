extends Node
## Procedural one-shot effects. Web warms up the sounds across menu frames.

const RATE := 24000
const VOICES := 14
# Length in seconds, maximum amplitude, pitch variation.
const CUES := {
	"puff": [0.208,0.34,0.12],
	"vortex": [0.281,0.31,0.045],
	"frost": [0.300,0.26,0.035],
	"lift": [0.178,0.23,0.055],
	"crack": [0.362,0.36,0.07],
	"toxin": [0.168,0.22,0.08],
	"windup": [0.185,0.20,0.015],
	"pierce": [0.215,0.38,0.03],
	"shock": [0.49,0.58,0.01],
	"slice": [0.087,0.22,0.085],
	"sweep": [0.135,0.29,0.04],
	"rocket": [0.342,0.46,0.03],
	"chill": [0.324,0.31,0.025],
	"bubble": [0.396,0.36,0.06],
	"charm": [0.371,0.34,0.02],
	"punch": [0.101, 0.19, 0.10],
	"hit": [0.136, 0.46, 0.085],
	"heavy": [0.214, 0.53, 0.065],
	"block": [0.132, 0.34, 0.070],
	"parry": [0.249, 0.35, 0.035],
	"throw": [0.181, 0.28, 0.074],
	"slam": [0.310, 0.52, 0.050],
	"reflect": [0.205, 0.34, 0.055],
	"jump": [0.175, 0.20, 0.05],
	"dash": [0.227, 0.22, 0.08],
	"pickup": [0.270, 0.22, 0.03],
	"boom": [0.610, 0.51, 0.05],
	"out": [0.966, 0.33, 0.045],
	"spawn": [0.262, 0.16, 0.04],
	"go": [0.352, 0.24, 0.0],
	"click": [0.062, 0.15, 0.03],
	"win": [0.650, 0.27, 0.0],
	"lose": [0.552, 0.24, 0.0]
}

var muted := false:
	set(value):
		muted = value
		if muted:
			for voice in _voices:
				voice.volume_db = -80.0

var _streams: Dictionary = {}
var _remaining: Array = []
var _voices: Array[AudioStreamPlayer] = []
var _last: Dictionary = {}
var _last_power: Dictionary = {}
var _bus: StringName
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Keep the limiter local to combat effects, including overlapping explosions.
	_bus = StringName("RumbleEffects_%s" % get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _bus)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -2.0
	AudioServer.add_bus_effect(index, limiter)
	if OS.has_feature("web"):
		_remaining = CUES.keys()
	else:
		set_process(false)
		for key: String in CUES:
			_streams[key] = _synthesize(key, CUES[key][0])
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = _bus
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
		_voices.append(voice)


func _process(_dt: float) -> void:
	if _remaining.is_empty():
		set_process(false)
		return
	var key: String = _remaining.pop_back()
	if not _streams.has(key):
		_streams[key] = _synthesize(key, CUES[key][0])


func _exit_tree() -> void:
	var index := AudioServer.get_bus_index(_bus)
	if index > 0:
		AudioServer.remove_bus(index)


func play_cue(key: String, strength: float = 1.0) -> void:
	if muted or strength <= 0.0 or not CUES.has(key):
		return
	if not _streams.has(key):
		_streams[key] = _synthesize(key, CUES[key][0])
	var now := Time.get_ticks_msec()
	# A distant bot hit should never suppress the local player's impact.
	if now - int(_last.get(key, -100)) < 32 and strength <= float(_last_power.get(key,0.0)) + 0.12:
		return
	# Leave room for nearby contacts and round signals without stealing voices.
	var limit := VOICES - 5
	if key in ["win","lose","go"]:
		limit = VOICES
	elif strength >= 0.5 and key in ["hit","heavy","block","parry","slam","reflect","throw"]:
		limit = VOICES - 2
	for i in limit:
		var voice := _voices[i]
		if voice.playing:
			continue
		var spread: float = CUES[key][2]
		voice.pitch_scale = 1.0 + _rng.randf_range(-spread, spread)
		voice.volume_db = linear_to_db(CUES[key][1] * minf(strength, 1.0))
		voice.stream = _streams[key]
		voice.play()
		_last[key] = now
		_last_power[key] = strength
		return


# Phase of a glide that settles exponentially on its final frequency.
static func _glide(t: float, start: float, end: float, rate: float) -> float:
	return TAU * (end * t + (start - end) * (1.0 - exp(-rate * t)) / rate)


static func _synthesize(key: String, duration: float) -> AudioStreamWAV:
	var noise := RandomNumberGenerator.new()
	noise.seed = key.hash()
	var count := roundi(duration * RATE)
	var pcm := PackedFloat32Array()
	pcm.resize(count)
	var peak := 0.001
	var low := 0.0
	var mid := 0.0
	var high := 0.0
	var dc := 0.0
	var smooth := 0.0
	var attack := 0.0008 if key in ["hit","heavy","block","parry","reflect","slam"] else 0.0025
	for i in count:
		var t := float(i) / RATE
		var x := t / duration
		# Separate soft air, moving wind and low rumble from one noise source.
		var white := noise.randf_range(-1.0, 1.0)
		high += 0.55 * (white - high)
		mid += 0.20 * (white - mid)
		low += 0.046 * (white - low)
		dc += 0.011 * (white - dc)
		var air := high - mid
		var wind := (mid - low) * 1.7
		var rumble := (low - dc) * 4.2
		var s := 0.0
		match key:
			"puff":
				# A short opening consonant followed by a falling breath.
				var breath:=maxf(0,t-0.016)
				var mouth:=_glide(breath,520,165,23)
				s=(wind*1.52+air*(1.2-0.95*x)+rumble*0.43+0.20*sin(mouth)*wind)*71*breath*exp(-30*breath)
				s+=0.41*air*exp(-116*absf(t-0.011))
			"vortex":
				var phase:=_glide(t,120,480,6)
				s=(1.45*wind+rumble+0.36*sin(phase)*sin(0.54*phase))*sin(PI*x)
				s+=(0.58*air+0.41*sin(_glide(t,245,61,18)))*exp(-8*t)
			"frost","crack":
				var shatter:=key=="crack"
				for j in 5:
					var age:=t-0.012*j*(1.0+0.35*j)
					if age>=0:
						var tone:=TAU*age*(1187+213*j+63*j*j)
						s+=(0.46*sin(tone)+0.21*sin(tone*1.62)+0.46*air)*exp(-age*35.0)
						if shatter:
							s+=(wind*3+rumble*1.8+air*2)*exp(-age*90)
				s+=wind*sin(PI*x)*(0.44 if shatter else 0.88)
			"lift","toxin":
				var phase:=_glide(t,120,810 if key=="lift" else 360,14)
				s=(sin(phase)+wind*0.5+sin(phase*1.65)*0.32)*exp(-24*t)
				s+=(air+0.53*wind)*sin(PI*x)*exp(-6*t)
			"windup":
				s=(wind*0.5+air*0.6+0.22*sin(_glide(t,165,990,4)))*x*sin(PI*x)
			"pierce":
				s=(air*1.8+wind+0.55*sin(_glide(t,1920,465,37.0)))*exp(-22*t)
				s+=0.18*sin(_glide(t,2450,1850,24.0))*exp(-14*t)
			"shock":
				s=(1.8*rumble+0.68*sin(_glide(t,180,48,27.0)))*exp(-8.0*t)
				s+=(1.8*air+wind)*exp(-49.0*t)
			"slice","sweep":
				# Pre-contact air follows the arc. Only a hit gets a crack.
				var wide := key=="sweep"
				var cut := sin(PI*x)
				var whistle := _glide(t,1240 if not wide else 590,133,16)
				s = (1.3*wind + air*(1.55-x) + 0.29*sin(whistle))*cut*cut
				if wide:
					s += (rumble+0.49*sin(_glide(t,253,70,22)))*cut
			"rocket":
				s = (1.3*rumble+wind+0.4*sin(_glide(t,240,61,38)))*exp(-7*t)
				s += (air+wind)*sin(PI*x)*(0.77+0.23*sin(184*t))
			"chill":
				var beam := _glide(t,1992,455,9)
				s = (air+0.48*wind+0.27*sin(beam+sin(beam*1.56)))*exp(-5*t)
				s += (wind+0.38*sin(beam*0.25))*sin(PI*x)
			"bubble":
				for j in 4:
					var age := t-0.053*j*(1.0+0.18*j)
					if age>=0.0:
						s += (0.97*sin(_glide(age,98+32*j,390+157*j,18))+wind)*age*77*exp(-37*age)
			"charm":
				var glint := _glide(t,386,1590,7.6)
				s = (wind+0.6*sin(glint+0.62*sin(glint*1.58)))*exp(-8*t)
				s += (air+sin(_glide(t,633,148,4.3))*0.35)*sin(PI*x)
			"punch":
				# Empty swing: a brief wind cut, with no bass transient.
				var rush := (1.0-exp(-141.0*t))*exp(-31.0*t)
				s = (wind + air*(0.9-x) + 0.16*sin(_glide(t,717,183,42))) * rush
			"hit","heavy":
				# A dry crack precedes the quickly falling body resonance.
				var heavy := key == "heavy"
				var p := _glide(t,271,71,73) if heavy else _glide(t,337,122,99)
				s = (1.05*sin(p) + 0.38*sin(2.18*p)) * exp((-23.0 if heavy else -42.0)*t)
				s += (1.97*wind + 1.37*air + 0.84*sin(_glide(t,1490,538,190))) * exp(-144.0*t)
				var slap := maxf(0.0,t-(0.018 if heavy else 0.009))
				s += (wind + 0.61*rumble) * 355.0*slap*exp(-149.0*slap)
				if heavy:
					s += (0.66*rumble + 0.36*sin(_glide(slap,143,84,77))) * exp(-20.0*t)
			"block":
				var p := _glide(t,484,196,104)
				s = (sin(p) + 0.56*sin(2.72*p) + 0.76*wind) * exp(-41.0*t)
				s += (1.9*air + 0.56*rumble) * exp(-146.0*t)
			"parry":
				var p := TAU*t
				s = (0.8*sin(728*p) + 0.41*sin(1218*p) + 0.14*sin(1842*p)) * exp(-18.5*t)
				s += (1.16*wind + 0.70*air + sin(_glide(t,388,151,123))) * exp(-69.0*t)
			"throw":
				var arc := sin(PI*x)
				s = (1.20*wind + 0.35*air + 0.26*sin(_glide(t,177,729,9.0))) * arc * exp(-8.0*t)
				s += (0.72*rumble + sin(_glide(t,346,114,52))) * exp(-36.0*t)
			"slam":
				var p := _glide(t,205,59,56)
				s = (1.38*sin(p) + 0.38*sin(2.41*p) + 0.89*rumble) * exp(-15.0*t)
				s += (1.7*wind + 1.24*air) * exp(-57.0*t)
				var rubble := maxf(0.0,t-0.031)
				s += (wind+rumble)*sin(rubble*83.0)*exp(-12.0*rubble)
			"reflect":
				var p := _glide(t,234,924,33)
				s = (sin(p) + 0.28*sin(p*1.61)) * exp(-17.0*t)
				s += (1.25*air + wind + sin(_glide(t,485,130,67))) * exp(-68.0*t)
			"jump":
				var p := TAU * t * (214.0 + 311.0 * x)
				s = (sin(p) + 0.18 * sin(1.94 * p) + 0.22 * wind) * sin(PI * x) * exp(-1.5 * x)
			"dash":
				var rush := (1.0 - exp(-100.0 * t)) * exp(-11.0 * t)
				s = (0.7 * rumble + wind + 0.68 * air + 0.16 * sin(_glide(t, 740, 112, 15))) * rush
			"pickup":
				var p := _glide(t, 435, 1140, 29)
				s = (sin(p) + 0.23 * sin(1.61 * p) + 0.10 * sin(2.39 * p)) * exp(-14.0 * t)
			"boom":
				s = 1.2 * sin(_glide(t, 184, 54, 33)) * exp(-11.0 * t)
				s += 1.8 * rumble * exp(-6.0 * t) + 0.98 * wind * exp(-9.0 * t)
				s += 1.4 * air * exp(-30.0 * t)
			"out":
				var p:=_glide(t,239,1230,2.8)+0.61*sin(65.0*t)
				s=(0.32*sin(p)+1.66*wind+0.75*rumble)*sin(PI*pow(x,0.68))*(1-x)
				var launch:=maxf(0,t-0.093)
				s+=(air+wind+rumble)*58*launch*exp(-24*launch)
				var spark:=maxf(0,t-0.786)
				s+=sin(15760.0*spark)*exp(-25*spark)*0.24
			"spawn":
				s = (wind + 0.45 * air) * exp(-24.0 * absf(t - 0.116))
				var pop := maxf(0.0, t - 0.106)
				s += sin(_glide(pop, 280, 694, 34)) * exp(-20.0 * pop)
			"go":
				var p := _glide(t, 260, 675, 58) + 0.19 * sin(158.0 * t)
				s = (sin(p) + 0.28 * sin(p * 1.98) + air * 0.3) * (1.0 - x)
			"click":
				s = (sin(_glide(t, 980, 335, 116)) + 0.42 * air) * exp(-65.0 * t)
			"win":
				# A single rising whistle and a spray of confetti.
				var p := _glide(t, 215, 1070, 6) + 0.36 * sin(71.0 * t)
				s = (sin(p) + 0.19 * sin(1.85 * p)) * exp(-4.8 * t)
				var burst := maxf(0.0, t - 0.235)
				var crackles := (0.32 + 0.68 * pow(sin(93.0 * burst), 6.0))
				s += (air + 0.78 * wind) * crackles * burst * 50.0 * exp(-10.0 * burst)
			"lose":
				var p := _glide(t, 470, 78, 5.6) + 1.1 * sin(55.0 * t)
				s = (sin(p) + 0.22 * sin(2.1 * p) + 0.24 * wind) * (1.0 - x)
		var envelope := smoothstep(0.0, attack, t) * smoothstep(0.0, 0.022, float(count - 1 - i) / RATE)
		smooth += 0.56 * (tanh(s) - smooth)
		pcm[i] = smooth * envelope
		peak = maxf(peak, absf(pcm[i]))

	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, roundi(32000.0 * pcm[i] / peak))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream
