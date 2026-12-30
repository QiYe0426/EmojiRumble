extends SceneTree
## Real combat HUD and both views of a moving cloaked fighter.
## Optional output folder captures the frames using the active renderer.

const Game = preload("res://match.gd")
var world
var frame := 0
var faults := 0
var output := ""
const DELAY_TICKS:=27 # 0.45 s at 60 Hz

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		output=OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
		DirAccess.make_dir_recursive_absolute(output)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func check(ok:bool, desc:String) -> void:
	if not ok:
		faults+=1
		if faults<8:
			printerr("FAIL ",frame,": ",desc)

func capture(label:String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png")==OK,label)

func _start() -> void:
	world.activate("start")
	world.game.countdown=0.
	world.game.clock=92.
	world.game.set_skin(1,1)
	world.game.set_skin(2,2)
	world._apply_fighters()
	for drop in world.game.drops:
		drop.delay=30.
	for f in world.game.players:
		if not f.active:
			continue
		f.next_think=9.
		f.shield=0.
		f.p=Vector3([0.,-1.2,3.6][f.id],0.,[4.,-.4,-2.][f.id])
		f.p.y=Game.level(f.p)
		f.aim=Vector3.FORWARD if f.id==0 else Vector3.BACK
		f.facing=f.aim
	world._reset_orbit=true
	world._recenter()

# Stand still, run, jump, turn and stop. All corners land on even ticks
# so a 30 Hz guest can reconstruct the same path between packets.
func _point(tick:int) -> Vector3:
	var t:=float(tick)
	var x:=clampf((t-18.)/36.,0.,1.)
	var z:=clampf((t-54.)/24.,0.,1.)
	var jump:=maxf(0.,1.-absf(t-42.)/16.)
	return Vector3(-1.9+3.5*x,1.45*jump,-.4-1.7*z)

func _check_echo(tick:int,guest:bool) -> void:
	var other=world.game.players[1]
	var actor=world.avatars[1]
	if not guest or tick%2==0:
		# The guest first sees a snapshot partway through this cloak.
		other.stealth=Game.STEALTH_TIME-tick/60.-(1.2 if guest else 0.)
		other.p=_point(tick)
		other.facing=Vector3.LEFT if tick>=54 else Vector3.BACK
		other.grounded=other.p.y<=0.
		if guest:
			world.room.updates+=1
	world._update_world(1./60. if guest else 0.)
	world._update_camera(0.)
	var delayed:=maxi(0,tick-DELAY_TICKS)
	var echo:=actor.get_node_or_null("DevilEcho") as MultiMeshInstance3D
	check(actor.visible and echo!=null and echo.is_visible_in_tree(),"continuous particle echo, tick %d"%tick)
	check(not actor._rig.is_visible_in_tree(),"no solid face, horns, hands or shoes under the cloud")
	check(actor.position.distance_to(_point(delayed))<.001,"delayed trajectory, tick %d guest %s"%[tick,guest])
	if echo and (delayed<52 or delayed>=54):
		var face:=Vector3.LEFT if delayed>=54 else Vector3.BACK
		check(echo.basis.z.dot(face)>.99,"only delayed direction, tick %d"%tick)
	if echo and tick==0:
		check(echo.multimesh.instance_count>=500,"volumetric particle field")
		check(echo.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"cloud casts no shadow")
	if echo:
		var wake=echo.material_override.get_shader_parameter("wake")
		check(wake is PackedVector4Array and wake.size()>2,"time samples for particle trail")
		if wake is PackedVector4Array:
			for i in wake.size():
				var trail_tick:=maxi(0,delayed-i*2)
				var offset:=Vector3(wake[i].x,wake[i].y,wake[i].z)
				check((actor.position+offset).distance_to(_point(trail_tick))<.002,"trail only follows the old path, tick %d"%tick)
	check(not world.smoke._wakes.has(1),"old smoke cleared")
	for props in [world.shadows,world.hammers,world.held_bombs,world.exits,world.ices]:
		check(not props[1].visible,"no visible props")
	check(not actor._halo.visible and not actor._signals.visible,"no combat tells")
	if not guest:
		world.ui.queue_redraw()
		if tick in [0,23,43,52,60,69,78,88,98,121]:
			capture("echo_%03d"%tick)

func _check_guest() -> void:
	var other=world.game.players[1]
	var actor=world.avatars[1]
	other.stealth=0.
	other.dead=.5
	world._update_world(0.)
	check(not actor.visible and not actor._veiled,"death removes echo")
	other.dead=0.
	world.room.mode=world.Room.GUEST
	for tick in 140:
		_check_echo(tick,true)
	other.stealth=0.
	other.p=Vector3(-3.,0.,0.)
	world._update_world(1./60.)
	check(actor.visible and not actor._veiled and actor.position.is_equal_approx(other.p),"immediate reveal on guest")
	check(actor._rig.is_visible_in_tree() and actor.has_node("DevilEcho") and not actor.get_node("DevilEcho").visible,"guest switches back to normal rig")
	world.room.mode=world.Room.SINGLE

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	frame+=1
	if frame>=33 and frame<=154:
		_check_echo(frame-33,false)
		return false
	match frame:
		2:
			check(world._automated and AudioServer.is_bus_mute(0),"silent session")
			world.audio.muted=true
			world.ui.nickname.text="海岛高手"
			world.activate("save_nickname")
			world.activate("solo")
			world.activate("count:3")
			world.activate("select")
			world.activate("skin1")
		3:
			world.activate("skin2")
			capture("red")
		5:
			world.activate("skin1")
			capture("selection")
		7:
			_start()
		14:
			capture("before")
		15:
			world._keys=Game.SKILL|Game.SKILL_UP
		24:
			var actor=world.avatars[0]
			check(world.game.players[0].stealth>5. and actor._veiled and actor.visible,"local veil")
			check(actor._rig.is_visible_in_tree(),"the caster still sees their own translucent fighter")
			check(actor._paints[0].get_shader_parameter("paint")!=null,"retained portrait")
			actor.set_aim_fade(1.)
			for paint in actor._paints:
				check(is_equal_approx(paint.get_shader_parameter("aim_fade"),.88),"all parts fade")
			actor.set_aim_fade(0.)
			capture("self")
		25:
			world.arm=4.8
			world.pitch=-.36
			world._update_camera(0.)
			capture("self_low")
		26:
			world.arm=world.DEFAULT_ARM
			world.pitch=.305
			world._update_camera(0.)
		27:
			world._keys=Game.SKILL|Game.SKILL_UP
		29:
			check(not world.avatars[0]._veiled and world.game.players[0].cast>0.,"visible on second cast")
			_start()
		32:
			world.set_process(false)
			world.set_physics_process(false)
			var other=world.game.players[1]
			world.smoke.launch(other.id,other.p,other.skin,false)
			other.hammer=5.
			other.bolt=5.
			other.held=Game.BOMB
		155:
			_check_guest()
			world.set_process(true)
			world.set_physics_process(true)
			world.game.players[1].stealth=.02
		160:
			var actor=world.avatars[1]
			check(not actor._veiled and actor.visible and world.shadows[1].visible,"visible on expiry")
			check(actor._rig.is_visible_in_tree() and actor.has_node("DevilEcho") and not actor.get_node("DevilEcho").visible,"the particle field vanishes on expiry")
			check(world.hammers[1].visible and world.held_bombs[1].visible,"props restored")
			check(actor.position.distance_to(world.game.players[1].p)<.1,"true position")
			capture("revealed")
		162:
			world.pitch=PI*.5
		164:
			check(world.avatars[0]._aim_fade>.8,"aiming down clears sightline")
			capture("down")
		166:
			world.pitch=-PI*.5
		168:
			check(world.avatars[0]._aim_fade>.8,"aiming up clears sightline")
			capture("up")
		170:
			world.avatars[0].set_aim_fade(1.)
			world.avatars[0].set_stealth(true)
			world.activate("home")
			check(not world.avatars[0]._veiled and world.avatars[0]._aim_fade==0.,"menu opacity")
			if world._automated and FileAccess.file_exists(world.settings_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(world.settings_path))
			print("Stealth views: ",faults," failures")
			quit(1 if faults else 0)
	return false
