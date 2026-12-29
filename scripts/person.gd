extends CharacterBody3D
const G = preload("res://scripts/geometry.gd")
var model: Node3D
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var knees: Array[Node3D] = []
var elbows: Array[Node3D] = []
var phase: float = 0.0
var move_input := Vector2.ZERO
var camera_yaw := 0.0
var sprint := false
var jump_requested := false
var controlled := true
var active := true
var route: Array = []
var route_index := 0
var walking_speed := 1.65
var top_color := Color("#40576b")
var pants_color := Color("#35404a")
var skin := Color("#c99672")

func setup(is_player: bool, shirt: Color, trousers: Color, skin_: Color) -> void:
	controlled = is_player
	top_color = shirt
	pants_color = trousers
	skin = skin_
	collision_layer = 2 if controlled else 0
	collision_mask = 1 | 4 if controlled else 1
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.82
	cs.shape = shape
	cs.position.y = 0.91
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	# Original faceted character: torso, articulated limbs, shoes, hair.
	G.mesh_profile(model,Vector3(0,1.23,0),Vector3(0.56,0.68,0.35),top_color,1.08)
	G.mesh_profile(model,Vector3(0,0.92,0),Vector3(0.44,0.28,0.31),pants_color,0.96)
	G.mesh_cylinder(model,Vector3(0,1.58,0),0.105,0.15,skin,Vector3.ZERO,8)
	var head := G.mesh_faceted_sphere(model,Vector3(0,1.72,-0.01),Vector3(0.29,0.33,0.28),skin)
	head.rotation.z = 0.035
	G.mesh_faceted_sphere(model,Vector3(0,1.82,0.024),Vector3(0.296,0.18,0.30),Color("#322820"))
	for k in range(9):
		var angle:=TAU*k/9.0
		G.mesh_faceted_sphere(model,Vector3(cos(angle)*0.08,1.886+sin(angle*2.0)*0.015,sin(angle)*0.084),Vector3(0.088,0.075,0.106),Color("#3c3028"))
	G.mesh_faceted_sphere(model,Vector3(0,1.75,0.094),Vector3(0.27,0.23,0.15),Color("#352a26"))
	for s in [-1,1]:
		G.mesh_faceted_sphere(model,Vector3(s*0.143,1.72,0.006),Vector3(0.052,0.085,0.053),skin)
		G.mesh_faceted_sphere(model,Vector3(s*0.063,1.75,-0.139),Vector3(0.035,0.022,0.018),Color("#d4cabc"))
		G.mesh_faceted_sphere(model,Vector3(s*0.063,1.75,-0.148),Vector3(0.016,0.017,0.011),Color("#2b2826"))
		var leg := Node3D.new()
		leg.position = Vector3(s*0.13,0.90,0)
		model.add_child(leg)
		legs.append(leg)
		G.mesh_profile(leg,Vector3(0,-0.19,0),Vector3(0.22,0.49,0.24),pants_color,1.1)
		var knee:=Node3D.new()
		knee.position=Vector3(0,-0.40,0)
		leg.add_child(knee)
		knees.append(knee)
		G.mesh_faceted_sphere(knee,Vector3(0,0,0),Vector3(0.18,0.19,0.19),pants_color)
		G.mesh_profile(knee,Vector3(0,-0.19,0),Vector3(0.19,0.45,0.21),pants_color.lightened(0.04),1.09)
		G.mesh_rounded(knee,Vector3(0,-0.43,-0.066),Vector3(0.22,0.14,0.34),Color("#3a3632"))
		G.mesh_rounded(knee,Vector3(0,-0.486,-0.066),Vector3(0.22,0.035,0.34),Color("#b9ac96"))
		G.mesh_box(knee,Vector3(0,-0.40,-0.145),Vector3(0.14,0.026,0.11),Color("#b5aaa0"))
		var arm := Node3D.new()
		arm.position = Vector3(s*0.268,1.43,0)
		arm.rotation.z = s*0.13
		model.add_child(arm)
		arms.append(arm)
		G.mesh_profile(arm,Vector3(0,-0.105,0),Vector3(0.19,0.32,0.20),top_color.darkened(0.06),1.12)
		var elbow:=Node3D.new()
		elbow.position=Vector3(0,-0.25,0)
		arm.add_child(elbow)
		elbows.append(elbow)
		G.mesh_faceted_sphere(elbow,Vector3(0,0,0),Vector3(0.14,0.15,0.15),top_color if controlled else skin)
		G.mesh_profile(elbow,Vector3(0,-0.12,0),Vector3(0.145,0.31,0.15),top_color if controlled else skin,1.16)
		G.mesh_faceted_sphere(elbow,Vector3(0,-0.27,0),Vector3(0.13,0.16,0.13),skin)
		G.mesh_faceted_sphere(elbow,Vector3(-s*0.048,-0.23,-0.025),Vector3(0.043,0.086,0.05),skin)
	# Distinct back detail on the player jacket.
	G.mesh_faceted_sphere(model,Vector3(0,1.70,-0.151),Vector3(0.051,0.061,0.06),skin.lightened(0.04))
	G.mesh_box(model,Vector3(0,1.646,-0.139),Vector3(0.062,0.012,0.013),skin.darkened(0.24))
	if controlled:
		# Denim pockets and seams, fitted jacket collar, ribbing and stitched panels.
		G.mesh_profile(model,Vector3(0,1.53,0),Vector3(0.24,0.11,0.26),top_color.darkened(0.24),1.05)
		G.mesh_rounded(model,Vector3(0,1.02,0),Vector3(0.50,0.10,0.35),top_color.darkened(0.20),"fabric")
		G.mesh_box(model,Vector3(0,1.26,-0.173),Vector3(0.028,0.46,0.023),Color("#747b85"))
		G.mesh_box(model,Vector3(0,1.30,0.179),Vector3(0.40,0.018,0.02),top_color.lightened(0.09))
		for s in [-1,1]:
			G.mesh_rounded(model,Vector3(s*0.119,0.91,0.157),Vector3(0.14,0.15,0.025),pants_color.lightened(0.08),"fabric")
			G.mesh_box(model,Vector3(s*0.12,0.93,0.174),Vector3(0.13,0.013,0.013),Color("#928273"))
			G.mesh_box(model,Vector3(s*0.16,1.16,-0.167),Vector3(0.12,0.035,0.02),top_color.darkened(0.15))

func set_active(on: bool) -> void:
	active = on
	visible = on
	collision_layer = 2 if on and controlled else 0
	collision_mask = (1 | 4 if controlled else 1) if on else 0
	velocity = Vector3.ZERO

func _physics_process(delta: float) -> void:
	if not active: return
	var target := Vector3.ZERO
	var speed := walking_speed
	if controlled:
		var forward := -Vector3(sin(camera_yaw),0,cos(camera_yaw))
		var right := Vector3(cos(camera_yaw),0,-sin(camera_yaw))
		target = right*move_input.x + forward*(-move_input.y)
		speed = 6.7 if sprint else 3.65
		if jump_requested and is_on_floor():
			velocity.y = 5.2
		jump_requested = false
	elif not route.is_empty():
		var d: Vector3 = route[route_index]-position
		d.y = 0
		if d.length()<0.65:
			route_index = (route_index+1)%route.size()
		else:
			target = d.normalized()
	target = target.limit_length()
	velocity.x = move_toward(velocity.x,target.x*speed,delta*24)
	velocity.z = move_toward(velocity.z,target.z*speed,delta*24)
	if not is_on_floor(): velocity.y -= 19.0*delta
	else: velocity.y = minf(velocity.y,0.0) if velocity.y<0 else velocity.y
	if target.length()>0.05:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(-target.x,-target.z),minf(delta*13,1.0))
	move_and_slide()
	var planar := Vector2(velocity.x,velocity.z).length()
	phase += delta*planar*2.7
	var amount := minf(planar/2.5,1.0)*0.70
	if not is_on_floor(): amount*=0.35
	for i in range(2):
		var swing := sin(phase+i*PI)*amount
		legs[i].rotation.x = lerpf(legs[i].rotation.x,swing,minf(delta*13,1.0))
		knees[i].rotation.x=lerpf(knees[i].rotation.x,maxf(0.0,-swing)*0.95,minf(delta*14,1.0))
		elbows[i].rotation.x=lerpf(elbows[i].rotation.x,-0.17-maxf(0.0,swing)*0.35,minf(delta*14,1.0))
		arms[i].rotation.x = lerpf(arms[i].rotation.x,-swing*0.67,minf(delta*13,1.0))
	model.position.y = absf(sin(phase))*0.038*minf(planar,1.0)
