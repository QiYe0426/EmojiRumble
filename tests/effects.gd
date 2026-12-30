extends SceneTree
## Render the heaviest combinations without affecting game or physics time.
const Fx = preload("res://impact.gd")
const Frame = preload("res://impact_frame.gd")
const Rules = preload("res://match.gd")
const FighterView = preload("res://fighter_view.gd")
const STEP := 1.0/120.0
var camera := Camera3D.new()
var fx := Fx.new()
var frame := Frame.new()
var errors := 0
var peak := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors<8:
			printerr("FAIL ",reason)

func _advance(ticks: int) -> int:
	var most := 0
	for tick in ticks:
		fx._process(STEP)
		frame.advance(STEP,camera)
		var amount := fx._batch.visible_instance_count
		check(amount<Fx.CAP,"stamp budget exceeded")
		most = maxi(most,amount)
	peak = maxi(peak,most)
	return most

func _check_invulnerability() -> void:
	var actor := FighterView.new()
	root.add_child(actor)
	for skin in Rules.COUNT:
		actor.setup(skin)
		actor.set_invulnerability(Rules.LIGHT_STOP,0,0)
		var peak_flash := actor._invulnerable
		check(peak_flash > .9,"contact flash")
		for material in actor._paints:
			check(is_equal_approx(material.get_shader_parameter("invulnerable"),peak_flash),"full rig flash")
		actor.set_invulnerability(1./60.,0,0)
		check(actor._invulnerable < peak_flash and actor._invulnerable > 0.,"fade on release")
		actor.set_invulnerability(0,1./4.35,0)
		var revival := actor._invulnerable
		actor.set_invulnerability(0,.5/4.35,0)
		check(revival > actor._invulnerable + .6,"spawn pulses")
		actor.set_invulnerability(0,0,.08)
		check(actor._invulnerable > .8,"dash flash")
		actor.set_invulnerability(0,0,.024)
		check(actor._invulnerable == 0.,"flash clears when vulnerable")
	actor.queue_free()

func _run() -> void:
	_check_invulnerability()
	root.add_child(camera)
	camera.position = Vector3(0,3,7)
	camera.look_at(Vector3.UP)
	camera.current = true
	root.add_child(fx)
	root.add_child(frame)
	fx.local_id = 0
	# From the far shore the caster is outside normal particle range.
	# The end of the beam still arrives here on its first rendered frame.
	var start:=Vector3(-22.,8.,0.)
	camera.position=Vector3(22.,10.,6.)
	camera.look_at(start+Vector3.RIGHT*43.)
	fx.burst(Rules.SPECIAL,start,3,3,Vector3.RIGHT)
	check(_advance(1)>0,"a distant beam is visible near the defender on release")
	if DisplayServer.get_name()!="headless" and fx._used>0:
		var stamp:=fx._batch.get_instance_transform(0)
		check((stamp.origin+stamp.basis.x).is_equal_approx(start+Vector3.RIGHT*Rules.ICE_BEAM_RANGE),"full-length flash on first frame")
	fx.clear_all()
	camera.position=Vector3(0,3,7)
	camera.look_at(Vector3.UP)
	var density: Array[int] = []
	for level in range(1,4):
		fx.burst(Rules.HIT,Vector3.UP,0,18,Vector3.FORWARD,1,level)
		density.append(_advance(12))
		_advance(55)
		check(fx._cues.is_empty() and fx._used==0,"contact cleared")
	check(density[2]>density[1] and density[1]>density[0],"knockout, power and light use distinct layers")
	for effect in [Rules.TOXIN,Rules.ICE_FORM,Rules.ICE_GRAB,Rules.ICE_THROW,Rules.ICE_BREAK,
			Rules.SLAM,Rules.BOOM,Rules.REFLECT,Rules.FROST_FAN]:
		fx.burst(effect,Vector3.UP,0,0,Vector3.FORWARD,1)
		check(_advance(23)>2,"combat effect missing: %d"%effect)
		fx.clear_all()
	for i in Rules.COUNT:
		fx.burst(Rules.SPECIAL,Vector3.UP+Vector3.RIGHT*(i-2)*.52,i,i,Vector3.FORWARD)
	for n in 12:
		fx.demon_step(1,Vector3(0.,0.,-.4*(n+1)),Vector3.FORWARD)
	for i in Rules.COUNT:
		fx.burst(Rules.HIT,Vector3.UP+Vector3.RIGHT*(i-2)*.52,i,32,Vector3.FORWARD,(i+1)%Rules.COUNT,2)
		fx.burst(Rules.KNOCKOUT,Vector3.UP,i,(i+1)%Rules.COUNT,Vector3.FORWARD)
	frame.punch(Vector3.UP,Color.RED,1.,.32)
	frame.punch(Vector3.LEFT,Color.BLUE,.4,.15)
	_advance(12)
	check(frame.visible and frame._spot==Vector3.UP,"primary focus is stable")
	check(peak>100,"simultaneous effects submitted")
	_advance(133)
	check(not frame.visible and fx._used==0 and fx._cues.is_empty(),"nothing lingers after combat")
	frame.punch(Vector3.UP,Color.WHITE,.8,.2)
	_advance(2)
	frame.clear_all()
	fx.clear_all()
	check(not frame.visible and fx._batch.visible_instance_count==0,"restart clears visual effects")
	print("FX checks ",checks,", peak ",peak,"/",Fx.CAP,", individual impacts ",density,", failures ",errors)
	quit(1 if errors else 0)
