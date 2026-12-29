extends CharacterBody3D
const G = preload("res://scripts/geometry.gd")
const M = preload("res://scripts/materials.gd")
var model: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var controlled := false
var available := true
var speed: float = 0
var steer: float = 0
var throttle: float = 0
var brake: float = 0
var route: Array = []
var route_index := 0
var route_direction := 1
var cruise: float = 8.0
var car_name := "Stadshatchback"
var paint := Color("#b84c39")
var engine: AudioStreamPlayer3D
var wheel_spin := 0.0
var vehicle_kind := 0
var max_speed := 24.0
var mass_factor := 1.0
var health := 100.0
var gear := 1
var rpm := 950.0
var handbrake := false
var lights_on := false
var lights_manual := -1
var indicator := 0
var brake_lamps:Array[MeshInstance3D]=[]
var head_lamps:Array[MeshInstance3D]=[]
var headlights:Array[SpotLight3D]=[]
var turn_lamps:Array[MeshInstance3D]=[]
var lateral := Vector3.ZERO
var last_steer := 0.0
var ai_stopped := false
var detail_timer := 0.0
var stuck_timer := 0.0
var rider_animation:AnimationPlayer
var traffic_state := "Rijdt"
var horn_player:AudioStreamPlayer3D
var parked := true
var density_on:=true
var engine_volume_offset:=0.0
var vehicle_length:=4.0
var home_position:=Vector3.ZERO
var home_yaw:=0.0

func setup(color: Color, traffic: bool = false, profile: int = 0) -> void:
	floor_snap_length = 0.6
	floor_max_angle=deg_to_rad(48)
	paint=color
	vehicle_kind=profile
	parked=not traffic
	available=not traffic and profile!=4 and profile!=6
	car_name=["Stadshatchback","Compact sedan","Bestelwagen","Taxi","Stadsbus","Fiets","Stadspatrouille"][profile%7]
	collision_layer=4
	collision_mask=1|4|8|2
	if profile==4:
		setup_bus()
		return
	if profile==5:
		setup_bike()
		return
	max_speed=22.0 if profile==2 else 26.0
	mass_factor=1.35 if profile==2 else 1.0
	collision_layer = 4
	collision_mask = 1 | 4 | 8 | 2
	var collider := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.82,1.25,4.45 if profile%3==1 else 4.0)
	collider.shape = sh
	collider.position.y = 0.71
	add_child(collider)
	model = Node3D.new()
	add_child(model)
	var body_length := 4.0 if profile%3!=1 else 4.45
	vehicle_length=body_length
	var upper_height := 0.74 if profile%3!=2 else 1.05
	var shell:=MeshInstance3D.new()
	shell.mesh=G.car_shell_mesh()
	shell.scale=Vector3(1.83,0.79,body_length)
	shell.position=Vector3(0,0.57,0)
	shell.material_override=M.surface("paint",paint,false)
	model.add_child(shell)
	G.mesh_rounded(model,Vector3(0,0.84,-body_length*0.33),Vector3(1.58,0.10,body_length*0.29),paint.lightened(0.02),"paint",Vector3(-0.03,0,0))
	G.mesh_box(model,Vector3(0,0.29,0),Vector3(1.63,0.23,body_length-0.16),Color("#313639"))
	var cabin := MeshInstance3D.new()
	cabin.mesh = G.cabin_mesh()
	cabin.scale = Vector3(1.54,upper_height,2.28)
	cabin.position = Vector3(0,0.87+upper_height/2,0.19)
	cabin.material_override = M.surface("glass",Color("#425660"),false)
	model.add_child(cabin)
	G.mesh_rounded(model,Vector3(0,0.89+upper_height,0.20),Vector3(1.32,0.13,1.55),paint,"paint")
	for sx in [-1,1]:
		G.mesh_rounded(model,Vector3(sx*0.745,0.89+upper_height*0.5,0.21),Vector3(0.075,upper_height*0.85,0.085),paint,"paint")
		G.mesh_rounded(model,Vector3(sx*0.721,0.90+upper_height*0.49,-0.85),Vector3(0.08,upper_height*1.04,0.10),paint,"paint",Vector3(0.30,0,0))
		G.mesh_rounded(model,Vector3(sx*0.97,1.0,-0.73),Vector3(0.27,0.15,0.30),paint,"paint")
		G.mesh_rounded(model,Vector3(sx*0.97,1.0,-0.57),Vector3(0.21,0.12,0.025),Color("#a8b8bf"),"glass")
		G.mesh_box(model,Vector3(sx*0.89,0.75,0.34),Vector3(0.038,0.05,0.19),Color("#2a3335"))
		G.mesh_rounded(model,Vector3(sx*0.62,0.70,-body_length/2-0.01),Vector3(0.47,0.20,0.09),Color("#e2e8dd"),"glass")
		head_lamps.append(G.mesh_rounded(model,Vector3(sx*0.62,0.69,-body_length/2-0.057),Vector3(0.36,0.055,0.015),Color("#fff5d5"),"light"))
		brake_lamps.append(G.mesh_rounded(model,Vector3(sx*0.66,0.69,body_length/2+0.01),Vector3(0.36,0.21,0.085),Color("#b53936"),"glass"))
		turn_lamps.append(G.mesh_box(model,Vector3(sx*.78,.62,body_length/2+.065),Vector3(.17,.065,.025),Color("#e9a23c")))
		G.mesh_box(model,Vector3(sx*0.66,0.66,body_length/2+0.055),Vector3(0.30,0.05,0.018),Color("#e8c1ac"))
		# Door shut lines, sill and handle.
		for zz in [-0.73,0.25,1.11]:
			G.mesh_box(model,Vector3(sx*0.899,0.60,zz),Vector3(0.008,0.38,0.015),paint.darkened(0.35))
		G.mesh_box(model,Vector3(sx*0.902,0.42,0.0),Vector3(0.032,0.055,2.1),Color("#4c4a49"))
		for z in [-1.25,1.25]:
			var pivot := Node3D.new()
			pivot.position = Vector3(sx*0.85,0.36,z)
			model.add_child(pivot)
			var spin := Node3D.new()
			pivot.add_child(spin)
			wheels.append(spin)
			if z<0: front_wheels.append(pivot)
			G.mesh_cylinder(spin,Vector3.ZERO,0.35,0.27,Color("#26282a"),Vector3(0,0,PI/2),24)
			G.mesh_cylinder(spin,Vector3(sx*0.14,0,0),0.19,0.035,Color("#858a87"),Vector3(0,0,PI/2),24)
			for spoke in range(5):
				var t:=TAU*spoke/5.0
				G.mesh_rounded(spin,Vector3(sx*0.177,cos(t)*0.085,sin(t)*0.085),Vector3(0.028,0.19,0.047),Color("#b9bab3"),"metal",Vector3(t,0,0))
			G.mesh_cylinder(spin,Vector3(sx*0.18,0,0),0.065,0.035,Color("#4b4d4c"),Vector3(0,0,PI/2),18)
	for z in [-body_length/2,body_length/2]:
		G.mesh_box(model,Vector3(0,0.37,z),Vector3(1.78,0.16,0.17),Color("#333a3c"))
		G.mesh_box(model,Vector3(0,0.55,z*1.013),Vector3(0.42,0.14,0.025),Color("#d7d4be"))
	G.mesh_box(model,Vector3(0,0.63,-body_length/2-0.032),Vector3(0.61,0.13,0.042),Color("#222e32"))
	if profile==3:
		G.mesh_rounded(model,Vector3(0,1.77,.12),Vector3(.62,.19,.33),Color("#f2c65c"),"light")
		vehicle_label(Vector3(0,1.77,-.06),"TAXI",Color("#283032"),.004)
	if profile==6:
		G.mesh_rounded(model,Vector3(0,1.77,.13),Vector3(.93,.15,.25),Color("#527caa"),"glass")
		for sx in [-1,1]:
			G.mesh_box(model,Vector3(sx*.914,.63,.1),Vector3(.014,.22,1.9),Color("#566f94"))
	add_vehicle_audio()
	setup_headlights()

func make_engine_loop() -> AudioStreamWAV:
	# Original synthesized mechanical hum (not music or borrowed audio).
	var rate := 22050
	var frames := 2205
	var bytes := PackedByteArray()
	bytes.resize(frames*2)
	for i in frames:
		var t := float(i)/rate
		var signal_ := sin(TAU*60*t)*0.42 + sin(TAU*120*t)*0.20 + sin(TAU*180*t)*0.09 + sin(TAU*300*t)*0.025
		var sample := int(signal_*16000)
		bytes.encode_s16(i*2,sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav

func vehicle_label(p:Vector3,s:String,c:Color,scale_:float)->void:
	var l:=Label3D.new()
	l.text=s
	l.font_size=32
	l.pixel_size=scale_
	l.modulate=c
	l.position=p
	l.rotation.y=PI
	model.add_child(l)

func add_collider(s:Vector3,y:float)->void:
	var cs:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=s
	cs.shape=shape
	cs.position.y=y
	add_child(cs)

func add_vehicle_audio()->void:
	engine=AudioStreamPlayer3D.new()
	engine.max_distance=22
	engine.unit_size=3
	engine.volume_db=-23
	engine.stream=make_engine_loop()
	add_child(engine)
	horn_player=AudioStreamPlayer3D.new()
	horn_player.max_distance=48
	horn_player.unit_size=6
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=22050
	var bytes:=PackedByteArray()
	bytes.resize(10000*2)
	for i in range(10000):
		var t:=float(i)/22050.0
		var env:=minf(1.0,float(i)/700.0)*minf(1.0,float(10000-i)/1300.0)
		var sample:=sin(TAU*430*t)*.55+sin(TAU*535*t)*.33
		if vehicle_kind==5:sample=sin(TAU*1350*t)*exp(-t*5.0)
		bytes.encode_s16(i*2,int(sample*env*8500))
	wav.data=bytes
	horn_player.stream=wav
	horn_player.volume_db=-13
	add_child(horn_player)

func setup_headlights()->void:
	for sx in [-1,1]:
		var light:=SpotLight3D.new()
		light.position=Vector3(sx*.64,.7,-vehicle_length*.5-.06)
		light.rotation_degrees.x=-6
		light.light_color=Color("#e7e8d7")
		light.light_energy=2.1
		light.spot_range=28
		light.spot_angle=32
		light.shadow_enabled=false
		light.visible=false
		model.add_child(light)
		headlights.append(light)

func setup_bus()->void:
	max_speed=17.0
	mass_factor=2.5
	vehicle_length=8.0
	add_collider(Vector3(2.4,2.95,8.0),1.55)
	model=Node3D.new()
	add_child(model)
	G.mesh_rounded(model,Vector3(0,1.68,0),Vector3(2.45,3.0,8.0),paint,"paint")
	G.mesh_rounded(model,Vector3(0,2.34,-3.93),Vector3(2.22,1.42,.12),Color("#374e5d"),"glass")
	G.mesh_rounded(model,Vector3(0,2.96,-3.93),Vector3(2.19,.28,.14),Color("#242d32"),"plain")
	vehicle_label(Vector3(0,2.96,-4.03),"CENTRUM",Color("#eccc77"),.006)
	for sx in [-1,1]:
		for i in range(5):
			G.mesh_box(model,Vector3(sx*1.226,2.27,-2.95+i*1.42),Vector3(.034,1.15,1.24),Color("#415d6a")).material_override=M.surface("glass",Color("#415d6a"),false)
			G.mesh_box(model,Vector3(sx*1.24,1.38,-2.95+i*1.42),Vector3(.032,.16,1.36),Color("#cfd6c9"))
		for z in [-2.4,2.4]:
			var pivot:=Node3D.new()
			pivot.position=Vector3(sx*1.14,.49,z)
			model.add_child(pivot)
			var spin:=Node3D.new()
			pivot.add_child(spin)
			wheels.append(spin)
			if z<0:front_wheels.append(pivot)
			G.mesh_cylinder(spin,Vector3.ZERO,.49,.33,DARK_COLOR(),Vector3(0,0,PI/2),24)
			G.mesh_cylinder(spin,Vector3(sx*.19,0,0),.28,.05,Color("#a0a9a7"),Vector3(0,0,PI/2),20)
		brake_lamps.append(G.mesh_box(model,Vector3(sx*.9,1.1,4.0),Vector3(.35,.25,.07),Color("#a33b35")))
		head_lamps.append(G.mesh_box(model,Vector3(sx*.84,.84,-4.0),Vector3(.46,.20,.07),Color("#efe1c0")))
	G.mesh_box(model,Vector3(1.245,1.7,-2.2),Vector3(.04,2.0,1.2),Color("#303e45"))
	add_vehicle_audio()
	setup_headlights()

func DARK_COLOR()->Color:
	return Color("#282d30")

func rod(a:Vector3,b:Vector3,rad:float,color:Color)->void:
	var mesh:=G.mesh_cylinder(model,(a+b)*.5,rad,a.distance_to(b),color,Vector3.ZERO,10)
	mesh.basis=Basis(Quaternion(Vector3.UP,(b-a).normalized()))

func setup_bike()->void:
	max_speed=10.4
	mass_factor=.45
	vehicle_length=1.85
	add_collider(Vector3(.64,1.7,1.88),.89)
	model=Node3D.new()
	add_child(model)
	var rear:=Vector3(0,.35,.64)
	var front:=Vector3(0,.35,-.65)
	for p in [rear,front]:
		var pivot:=Node3D.new()
		pivot.position=p
		model.add_child(pivot)
		var spin:=Node3D.new()
		pivot.add_child(spin)
		wheels.append(spin)
		if p.z<0:front_wheels.append(pivot)
		var rim:=TorusMesh.new()
		rim.inner_radius=.31
		rim.outer_radius=.35
		rim.rings=24
		rim.ring_segments=12
		var node:=MeshInstance3D.new()
		node.mesh=rim
		node.material_override=M.surface("plain",DARK_COLOR(),false)
		node.rotation.z=PI/2
		spin.add_child(node)
		G.mesh_cylinder(spin,Vector3.ZERO,.045,.12,Color("#b8c2c2"),Vector3(0,0,PI/2),12)
		for j in range(8):
			var a:=TAU*j/8
			var spoke:=G.mesh_box(spin,Vector3(0,sin(a)*.16,cos(a)*.16),Vector3(.012,.012,.32),Color("#a4b1b2"),Vector3(-a,0,0))
	var crank:=Vector3(0,.47,.03)
	var seat:=Vector3(0,.94,.33)
	var handle:=Vector3(0,.99,-.48)
	for pair in [[rear,seat],[rear,crank],[crank,seat],[crank,handle],[seat,handle],[handle,front]]:
		rod(pair[0],pair[1],.035,paint)
	G.mesh_rounded(model,seat+Vector3.UP*.035,Vector3(.21,.08,.32),DARK_COLOR())
	rod(handle,handle+Vector3.UP*.12,.028,DARK_COLOR())
	rod(handle+Vector3(-.25,.12,0),handle+Vector3(.25,.12,0),.025,DARK_COLOR())
	rod(crank+Vector3(-.17,0,0),crank+Vector3(.17,0,0),.04,DARK_COLOR())
	for sx in [-1,1]:G.mesh_box(model,crank+Vector3(sx*.19,.01,0),Vector3(.13,.05,.18),DARK_COLOR())
	var human:Node3D=load("res://assets/people/citizen.glb").instantiate()
	human.position=Vector3(0,.15,.10)
	human.scale=Vector3.ONE*.92
	model.add_child(human)
	rider_animation=find_animation(human)
	if rider_animation and rider_animation.has_animation("Pedal"):
		rider_animation.get_animation("Pedal").loop_mode=Animation.LOOP_LINEAR
		rider_animation.play("Pedal")
	human.visible=not parked
	human.name="Rider"
	add_vehicle_audio()

func find_animation(n:Node)->AnimationPlayer:
	if n is AnimationPlayer:return n
	for child in n.get_children():
		var result:=find_animation(child)
		if result:return result
	return null

func horn()->void:
	if horn_player and DisplayServer.get_name()!="headless":horn_player.play()

func set_control(on: bool) -> void:
	controlled=on
	clear_controls()
	if not on:stop_motion()
	model.visible=true
	detail_timer=0
	if vehicle_kind==5 and model.has_node("Rider"):model.get_node("Rider").visible=on or not parked
	if on and vehicle_kind!=5 and not engine.playing and DisplayServer.get_name()!="headless":engine.play()
	elif not on:engine.stop()
	for light in headlights:light.visible=on and lights_on

func clear_controls()->void:
	throttle=0
	brake=0
	steer=0
	handbrake=false

func stop_motion()->void:
	speed=0
	lateral=Vector3.ZERO
	velocity=Vector3.ZERO
	last_steer=0
	clear_controls()

func set_lights(on:bool)->void:
	lights_on=on
	for l in headlights:l.visible=on and controlled
	for n in head_lamps:n.material_override=M.surface("light" if on else "glass",Color("#e9e9cf"),false)

func set_density(on:bool)->void:
	if parked or controlled:return
	if density_on==on:return
	density_on=on
	visible=on
	collision_layer=4 if on else 0
	collision_mask=1|4|8|2 if on else 0
	if not on:
		stop_motion()
		if engine:engine.stop()
	else:
		detail_timer=0
		model.visible=true

func _physics_process(delta:float)->void:
	if not density_on and not controlled:return
	var game:=get_parent()
	detail_timer-=delta
	if detail_timer<=0.0:
		detail_timer=.4
		var near:bool=position.distance_squared_to(game.focus_position())<225.0*225.0
		model.visible=near or controlled
		var dark:bool=(is_instance_valid(game.atmosphere) and game.atmosphere.is_dark()) if lights_manual<0 else bool(lights_manual)
		if dark!=lights_on:set_lights(dark)
		if not controlled and not route.is_empty() and vehicle_kind!=5 and is_instance_valid(engine):
			var audible:=position.distance_squared_to(game.focus_position())<25.0*25.0
			if audible and DisplayServer.get_name()!="headless":
				if not engine.playing:engine.play()
				engine.pitch_scale=.75+absf(speed)*.085
				engine.volume_db=-27+engine_volume_offset
			elif engine.playing:engine.stop()
		if not near and not controlled and not route.is_empty():return
	if not model.visible and not controlled:return
	var wet:=float(game.atmosphere.wetness) if is_instance_valid(game.atmosphere) else 0.0
	var grip:=1.0-wet*.40
	var accel:=0.0
	var old_speed:=speed
	last_steer=move_toward(last_steer,steer,delta*3.0)
	if controlled:
		if throttle>.05:
			accel=(6.3/mass_factor)*throttle*(.82+.18*grip)
			if speed<0:accel*=1.6
			speed=move_toward(speed,max_speed*(.48+.52*health/100),delta*accel)
		elif brake>.05:
			speed=move_toward(speed,-(3.0 if vehicle_kind==5 else 7.0),delta*(13.0*grip if speed>0 else 3.2)*brake)
		else:speed=move_toward(speed,0,delta*(1.15+absf(speed)*.045))
		if handbrake:speed=move_toward(speed,0,delta*16*grip)
		var turn:=clampf(absf(speed)/2.0,0,1.0)
		rotation.y-=last_steer*turn*signf(speed)*delta*(1.78 if vehicle_kind!=5 else 2.4)/(1+absf(speed)*.045)*grip
	elif not route.is_empty():
		var target:Vector3=route[route_index]
		var d:=target-position
		d.y=0
		if d.length()<2.3:
			route_index=(route_index+1)%route.size()
			target=route[route_index]
			d=target-position
			d.y=0
		var aim:=atan2(-d.x,-d.z)
		var err:=wrapf(aim-rotation.y,-PI,PI)
		rotation.y=lerp_angle(rotation.y,aim,minf(delta*2.7,1.0))
		last_steer=clampf(-err*1.8,-1,1)
		var stop:=false
		if is_instance_valid(game.traffic):stop=game.traffic.should_stop(self)
		var ray:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*.8,position+Vector3.UP*.8-transform.basis.z*(vehicle_length*.5+maxf(2.6,absf(speed)*1.3)),1|2|4|8,[get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and absf(hit.normal.y)<.65:stop=true
		ai_stopped=stop
		traffic_state="Wacht" if stop else "Rijdt"
		speed=move_toward(speed,0.0 if stop else cruise*(.4 if absf(err)>.6 else 1.0),delta*(9.0 if stop else 3.2))
		if speed<.2 and not stop:stuck_timer+=delta
		else:stuck_timer=maxf(0,stuck_timer-delta)
		if stuck_timer>5:
			route_index=(route_index+1)%route.size()
			stuck_timer=0
	else:speed=move_toward(speed,0,delta*6)
	gear=-1 if speed<-.3 else (0 if absf(speed)<.5 else clampi(ceili(speed/5.5),1,6))
	rpm=lerpf(rpm,950.0+absf(speed)*160.0/maxf(1,absf(gear))+(800.0*throttle),minf(delta*5,1.0))
	if controlled and engine:
		engine.pitch_scale=clampf(rpm/1500.0,.62,2.7)
		engine.volume_db=-19+engine_volume_offset
	var forward:=-global_transform.basis.z
	var desired:=forward*speed
	lateral=lateral.lerp(desired,minf(delta*(4.0 if handbrake else 12.0)*grip,1.0))
	velocity.x=lateral.x
	velocity.z=lateral.z
	if not is_on_floor():velocity.y-=delta*18
	else:velocity.y=0
	move_and_slide()
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y)<.55:
			if controlled and absf(old_speed)>3.5:health=maxf(12,health-absf(old_speed)*.62)
			speed*=.33
			lateral*=.25
			break
	wheel_spin-=speed*delta/(.35 if vehicle_kind!=4 else .49)
	for w in wheels:w.rotation.x=wheel_spin
	for w in front_wheels:w.rotation.y=-last_steer*.36
	model.rotation.z=lerpf(model.rotation.z,-last_steer*minf(absf(speed)/12.0,1.0)*(.25 if vehicle_kind==5 else .052),minf(delta*7,1.0))
	model.rotation.x=lerpf(model.rotation.x,clampf((old_speed-speed)*.16,-.05,.05),minf(delta*10,1.0))
	var braking:=brake>.08 or handbrake or ai_stopped or speed<old_speed-.08
	for lamp in brake_lamps:lamp.material_override=M.surface("light" if braking else "glass",Color("#de3730") if braking else Color("#812e30"),false)
	for i in turn_lamps.size():
		var on:=indicator==(i*2-1) and int(Time.get_ticks_msec()/400)%2==0
		turn_lamps[i].material_override=M.surface("light" if on else "plain",Color("#e7a443") if on else Color("#9b6331"),false)
	if rider_animation:rider_animation.speed_scale=clampf(absf(speed)/4.3,.04,2.3)
