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

func setup(color: Color, traffic: bool = false, profile: int = 0) -> void:
	floor_snap_length = 0.6
	floor_max_angle=deg_to_rad(48)
	paint = color
	available = not traffic
	car_name = ["Stadshatchback","Compact sedan","Stadsbestelwagen"][profile%3]
	collision_layer = 4
	collision_mask = 1 | 4
	var collider := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.82,1.25,4.0)
	collider.shape = sh
	collider.position.y = 0.71
	add_child(collider)
	model = Node3D.new()
	add_child(model)
	var body_length := 4.0 if profile%3!=1 else 4.45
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
		G.mesh_rounded(model,Vector3(sx*0.62,0.69,-body_length/2-0.057),Vector3(0.36,0.055,0.015),Color("#fff5d5"),"light")
		G.mesh_rounded(model,Vector3(sx*0.66,0.69,body_length/2+0.01),Vector3(0.36,0.21,0.085),Color("#b53936"),"glass")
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
	engine = AudioStreamPlayer3D.new()
	engine.max_distance = 15
	engine.unit_size = 3
	engine.volume_db = -22
	engine.stream = make_engine_loop()
	add_child(engine)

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

func set_control(on: bool) -> void:
	controlled = on
	throttle = 0
	brake = 0
	steer = 0
	if on and not engine.playing and DisplayServer.get_name()!="headless": engine.play()
	elif not on: engine.stop()

func _physics_process(delta: float) -> void:
	if controlled:
		if throttle>0.05:
			speed = move_toward(speed,23.0,delta*7.0*throttle)
		elif brake>0.05:
			speed = move_toward(speed,-6.0,delta*(17.0 if speed>0 else 4.0)*brake)
		else:
			speed = move_toward(speed,0,delta*2.6)
		var turn_scale := clampf(absf(speed)/3.0,0.0,1.0)
		rotation.y -= steer*turn_scale*signf(speed)*delta*1.64/(1.0+absf(speed)*0.029)
		engine.pitch_scale = 0.78+absf(speed)*0.064+throttle*0.16
	elif not route.is_empty():
		var target: Vector3 = route[route_index]
		var d := target-position
		d.y = 0
		if d.length()<2.3:
			if route_index==route.size()-1: route_direction=-1
			elif route_index==0: route_direction=1
			route_index=clampi(route_index+route_direction,0,route.size()-1)
			target=route[route_index]
			d=target-position
		var aim := atan2(-d.x,-d.z)
		var err := wrapf(aim-rotation.y,-PI,PI)
		rotation.y = lerp_angle(rotation.y,aim,minf(delta*2.9,1.0))
		speed = move_toward(speed,cruise*(0.5 if absf(err)>0.42 else 1.0),delta*3.4)
	else:
		speed = move_toward(speed,0,delta*8.0)
	var forward := -global_transform.basis.z
	velocity.x = forward.x*speed
	velocity.z = forward.z*speed
	if not is_on_floor(): velocity.y -= delta*18
	else: velocity.y = 0.0
	move_and_slide()
	if get_slide_collision_count()>0:
		for i in get_slide_collision_count():
			if absf(get_slide_collision(i).get_normal().y)<0.6:
				speed *= 0.32
				break
	wheel_spin -= speed*delta/0.35
	for wheel in wheels: wheel.rotation.x = wheel_spin
	for wheel in front_wheels: wheel.rotation.y = -steer*0.36 if controlled else 0.0
	model.rotation.z = lerpf(model.rotation.z,-steer*minf(absf(speed)/18.0,1.0)*0.035,minf(delta*6,1.0))
