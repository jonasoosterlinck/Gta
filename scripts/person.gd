extends CharacterBody3D
const CITIZEN = "res://assets/people/citizen.glb"
var model: Node3D
var animation_player: AnimationPlayer
var animation_state := ""
var move_input := Vector2.ZERO
var camera_yaw := 0.0
var sprint := false
var jump_requested := false
var controlled := true
var active := true
var route: Array = []
var route_index := 0
var route_direction := 1
var walking_speed := 1.65
var stuck := 0.0
var distance_check := 0.0
var nearby := true
var phase_offset := 0.0

func setup(is_player: bool, shirt: Color, trousers: Color, skin: Color) -> void:
	controlled=is_player
	collision_layer=2 if controlled else 0
	collision_mask=1|4
	floor_snap_length=0.36
	floor_max_angle=deg_to_rad(49)
	safe_margin=0.025
	var cs:=CollisionShape3D.new()
	var shape:=CapsuleShape3D.new()
	shape.radius=0.27
	shape.height=1.77
	cs.shape=shape
	cs.position.y=0.89
	add_child(cs)
	model=Node3D.new()
	add_child(model)
	var human:Node3D=load(CITIZEN).instantiate()
	model.add_child(human)
	if not controlled:
		var scale_:=randf_range(0.94,1.06)
		human.scale=Vector3(scale_*randf_range(0.92,1.06),scale_,scale_)
	phase_offset=randf()
	style_character(human,shirt,trousers,skin)
	if animation_player:
		for key in animation_player.get_animation_list():
			var clip:=animation_player.get_animation(key)
			clip.loop_mode=Animation.LOOP_LINEAR
		play_clip("Idle",1.0)

func style_character(n:Node,shirt:Color,trousers:Color,skin:Color)->void:
	if n is AnimationPlayer: animation_player=n
	if n is MeshInstance3D:
		var mesh:Mesh=n.mesh
		for i in mesh.get_surface_count():
			var mat:Material=mesh.surface_get_material(i)
			if not mat is StandardMaterial3D: continue
			var label:=str(mat.resource_name).to_lower()
			var copy:StandardMaterial3D=mat.duplicate()
			if "jacket" in label or "shirt" in label: copy.albedo_color=shirt
			elif "trouser" in label: copy.albedo_color=trousers
			elif "skin" in label: copy.albedo_color=skin
			elif "hair" in label and not controlled: copy.albedo_color=[Color("#352925"),Color("#63513b"),Color("#9a7a4e"),Color("#26282a")][randi()%4]
			n.set_surface_override_material(i,copy)
	for c in n.get_children(): style_character(c,shirt,trousers,skin)

func play_clip(clip:String,rate:float)->void:
	if not animation_player: return
	if not animation_player.has_animation(clip): return
	if animation_state!=clip:
		animation_state=clip
		animation_player.play(clip,0.18)
		if not controlled and clip=="Walk": animation_player.seek(phase_offset*animation_player.get_animation(clip).length)
	animation_player.speed_scale=rate

func set_active(on: bool) -> void:
	active=on
	visible=on
	collision_layer=2 if on and controlled else 0
	collision_mask=(1|4) if on else 0
	velocity=Vector3.ZERO
	if animation_player:
		if on:
			animation_state=""
			play_clip("Idle",1.0)
		else: animation_player.pause()

func _physics_process(delta:float)->void:
	if not active: return
	if not controlled:
		distance_check-=delta
		if distance_check<=0:
			distance_check=0.35+phase_offset*0.25
			var focus:Vector3=get_parent().focus_position()
			var now_near:=position.distance_squared_to(focus)<155.0*155.0
			if now_near!=nearby:
				nearby=now_near
				model.visible=nearby
				if nearby: animation_state=""
				elif animation_player: animation_player.pause()
		if not nearby: return
	var target:=Vector3.ZERO
	var speed:=walking_speed
	if controlled:
		var forward:=-Vector3(sin(camera_yaw),0,cos(camera_yaw))
		var right:=Vector3(cos(camera_yaw),0,-sin(camera_yaw))
		target=right*move_input.x+forward*(-move_input.y)
		speed=4.7 if sprint else 1.95
		if jump_requested and is_on_floor(): velocity.y=4.8
		jump_requested=false
	elif not route.is_empty():
		var d:Vector3=route[route_index]-position
		d.y=0
		if d.length()<0.7:
			if route_index==route.size()-1: route_direction=-1
			elif route_index==0: route_direction=1
			route_index=clampi(route_index+route_direction,0,route.size()-1)
			d=route[route_index]-position
			d.y=0
		target=d.normalized()
	target=target.limit_length()
	velocity.x=move_toward(velocity.x,target.x*speed,delta*8.0)
	velocity.z=move_toward(velocity.z,target.z*speed,delta*8.0)
	if not is_on_floor(): velocity.y-=16.0*delta
	elif velocity.y<0: velocity.y=0
	if target.length()>0.05: model.rotation.y=lerp_angle(model.rotation.y,atan2(-target.x,-target.z),minf(delta*8.0,1.0))
	var before:=position
	move_and_slide()
	var planar:=Vector2(position.x-before.x,position.z-before.z).length()/maxf(delta,0.001)
	if not controlled:
		stuck=stuck+delta if planar<0.15 and target.length()>0.2 else maxf(0,stuck-delta*2)
		if stuck>1.3 and route.size()>1:
			route_direction=-route_direction
			route_index=clampi(route_index+route_direction,0,route.size()-1)
			stuck=0
	if planar<0.12: play_clip("Idle",0.9+phase_offset*0.18)
	elif planar>2.65: play_clip("Run",clampf(planar/4.5,0.7,1.25))
	else: play_clip("Walk",clampf(planar/1.55,0.55,1.4))
