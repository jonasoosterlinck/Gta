extends CharacterBody3D
const G = preload("res://scripts/geometry.gd")
var model: Node3D
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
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
	G.mesh_profile(model,Vector3(0,1.22,0),Vector3(0.60,0.59,0.37),top_color,1.08)
	G.mesh_profile(model,Vector3(0,0.91,0),Vector3(0.48,0.27,0.33),pants_color,0.96)
	G.mesh_cylinder(model,Vector3(0,1.58,0),0.105,0.15,skin,Vector3.ZERO,8)
	var head := G.mesh_faceted_sphere(model,Vector3(0,1.76,-0.01),Vector3(0.31,0.37,0.30),skin)
	head.rotation.z = 0.035
	G.mesh_faceted_sphere(model,Vector3(0,1.89,0.045),Vector3(0.33,0.23,0.33),Color("#352a26"))
	G.mesh_faceted_sphere(model,Vector3(0,1.80,0.10),Vector3(0.30,0.23,0.17),Color("#352a26"))
	for s in [-1,1]:
		G.mesh_box(model,Vector3(s*0.075,1.79,-0.146),Vector3(0.035,0.025,0.014),Color("#292421"))
		var leg := Node3D.new()
		leg.position = Vector3(s*0.13,0.90,0)
		model.add_child(leg)
		legs.append(leg)
		G.mesh_profile(leg,Vector3(0,-0.20,0),Vector3(0.24,0.44,0.27),pants_color,1.1)
		G.mesh_profile(leg,Vector3(0,-0.57,0),Vector3(0.19,0.40,0.22),pants_color.lightened(0.05),1.10)
		G.mesh_box(leg,Vector3(0,-0.83,-0.06),Vector3(0.22,0.14,0.36),Color("#333437"))
		var arm := Node3D.new()
		arm.position = Vector3(s*0.35,1.44,0)
		arm.rotation.z = s*0.07
		model.add_child(arm)
		arms.append(arm)
		G.mesh_profile(arm,Vector3(0,-0.13,0),Vector3(0.22,0.28,0.24),top_color.darkened(0.06),1.16)
		G.mesh_profile(arm,Vector3(0,-0.37,0),Vector3(0.16,0.27,0.16),skin,1.22)
		G.mesh_faceted_sphere(arm,Vector3(0,-0.55,0),Vector3(0.15,0.18,0.16),skin)
	# Distinct back detail on the player jacket.
	if controlled:
		G.mesh_box(model,Vector3(0,1.30,0.183),Vector3(0.26,0.10,0.025),Color("#b69e73"))
		G.mesh_box(model,Vector3(0,1.13,0.18),Vector3(0.33,0.025,0.026),Color("#8d826b"))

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
		arms[i].rotation.x = lerpf(arms[i].rotation.x,-swing*0.67,minf(delta*13,1.0))
	model.position.y = absf(sin(phase))*0.038*minf(planar,1.0)
