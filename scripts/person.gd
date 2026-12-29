extends CharacterBody3D
const CITIZEN = "res://assets/people/citizen.glb"
var model: Node3D
var gait_rate:=1.0
var pace_multiplier:=1.0
var run_multiplier:=1.0
var footstep_volume:=0.0
var density_on:=true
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
var step_timer:=0.0
var step_audio:AudioStreamPlayer3D
var activity := "Walk"
var activity_time := 0.0
var next_activity := 4.0
var seated := false
var outfit_surfaces:Array[Dictionary]=[]
var phone:MeshInstance3D
var skeleton:Skeleton3D
var variant_palette:=[Color("#384656"),Color("#80544a"),Color("#3a725e"),Color("#a89161"),Color("#626d87")]

func setup(is_player: bool, shirt: Color, trousers: Color, skin: Color) -> void:
	controlled=is_player
	collision_layer=2 if controlled else 8
	collision_mask=1|4|8 if controlled else 1|4|2
	floor_snap_length=0.36
	floor_max_angle=deg_to_rad(49)
	safe_margin=0.004
	floor_constant_speed=true
	max_slides=8
	var cs:=CollisionShape3D.new()
	var shape:=CapsuleShape3D.new()
	shape.radius=0.27
	shape.height=1.77
	cs.shape=shape
	cs.position.y=0.89
	add_child(cs)
	model=Node3D.new()
	add_child(model)
	var female:=not controlled and (randi()%3==0)
	var path:= "res://assets/people/citizen_female.glb" if female else CITIZEN
	if not controlled:
		var variant:=randi()%3
		if variant>0:path=path.trim_suffix(".glb")+"_"+str(variant)+".glb"
	var human:Node3D=load(path).instantiate()
	model.add_child(human)
	if not controlled:
		var scale_:=randf_range(0.91,1.04)*(0.94 if female else 1.0)
		human.scale=Vector3(scale_*randf_range(0.92,1.06),scale_,scale_)
	phase_offset=randf()
	next_activity=4.0+phase_offset*18.0
	style_character(human,shirt,trousers,skin)
	make_phone()
	if controlled:make_steps()
	if animation_player:
		for key in animation_player.get_animation_list():
			var clip:=animation_player.get_animation(key)
			clip.loop_mode=Animation.LOOP_LINEAR
		play_clip("Idle",1.0)

func style_character(n:Node,shirt:Color,trousers:Color,skin:Color)->void:
	if n is AnimationPlayer: animation_player=n
	if n is Skeleton3D:skeleton=n
	if n is MeshInstance3D:
		var mesh:Mesh=n.mesh
		for i in mesh.get_surface_count():
			var mat:Material=mesh.surface_get_material(i)
			if not mat is StandardMaterial3D: continue
			var label:=str(mat.resource_name).to_lower()
			var copy:StandardMaterial3D=mat.duplicate()
			if "jacket" in label or "shirt" in label or "collar" in label or "pocket" in label:
				copy.albedo_color=shirt
				outfit_surfaces.append({"mesh":n,"surface":i,"mat":copy})
			elif "trouser" in label: copy.albedo_color=trousers
			elif "skin" in label:
				copy.albedo_color=Color.WHITE
				copy.subsurf_scatter_enabled=true
				copy.subsurf_scatter_strength=.11
			elif "hair" in label and not controlled: copy.albedo_color=[Color("#352925"),Color("#63513b"),Color("#9a7a4e"),Color("#26282a")][randi()%4]
			n.set_surface_override_material(i,copy)
	for c in n.get_children(): style_character(c,shirt,trousers,skin)

func play_clip(clip:String,rate:float)->void:
	if not animation_player: return
	if not animation_player.has_animation(clip): return
	if animation_state!=clip:
		animation_state=clip
		if is_instance_valid(phone):phone.visible=clip=="Phone"
		animation_player.play(clip,0.25)
		if not controlled and clip=="Walk": animation_player.seek(phase_offset*animation_player.get_animation(clip).length)
	gait_rate=lerpf(gait_rate,rate,.15)
	animation_player.speed_scale=gait_rate

func set_active(on: bool) -> void:
	active=on
	move_input=Vector2.ZERO
	sprint=false
	jump_requested=false
	visible=on
	collision_layer=(2 if controlled else 8) if on else 0
	collision_mask=(1|4|8 if controlled else 1|4|2) if on else 0
	velocity=Vector3.ZERO
	if animation_player:
		if on:
			animation_state=""
			play_clip("Idle",1.0)
		else: animation_player.pause()

func _physics_process(delta:float)->void:
	if not active or not density_on: return
	if not controlled:
		distance_check-=delta
		if distance_check<=0:
			distance_check=0.35+phase_offset*0.25
			var focus:Vector3=get_parent().focus_position()
			var now_near:=position.distance_squared_to(focus)<225.0*225.0
			if now_near!=nearby:
				nearby=now_near
				model.visible=nearby
				collision_layer=8 if nearby and not seated else 0
				collision_mask=1|4|2 if nearby and not seated else 0
				if nearby: animation_state=""
				elif animation_player: animation_player.pause()
		if not nearby: return
		if seated:
			play_clip("Sit",.92)
			return
		if activity_time>0:
			activity_time-=delta
		else:
			activity="Walk"
			next_activity-=delta
			if next_activity<0:
				next_activity=10+randf()*22
				activity=["Phone","Talk","Idle"][randi()%3]
				activity_time=2.5+randf()*4
	var target:=Vector3.ZERO
	var speed:=walking_speed
	if controlled:
		var forward:=-Vector3(sin(camera_yaw),0,cos(camera_yaw))
		var right:=Vector3(cos(camera_yaw),0,-sin(camera_yaw))
		target=right*move_input.x+forward*(-move_input.y)
		var running:=sprint and move_input.length()>.15
		speed=4.15*run_multiplier if running else 1.42*pace_multiplier
		if jump_requested and is_on_floor(): velocity.y=4.8
		jump_requested=false
	elif not route.is_empty() and activity_time<=0:
		var d:Vector3=route[route_index]-position
		d.y=0
		if d.length()<0.7:
			if route_index==route.size()-1: route_direction=-1
			elif route_index==0: route_direction=1
			route_index=clampi(route_index+route_direction,0,route.size()-1)
			d=route[route_index]-position
			d.y=0
		target=d.normalized()
		# Yield to passing vehicles rather than clipping through them.
		var ray:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*.75,position+Vector3.UP*.75+target*1.8,4)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():target=Vector3.ZERO
		# Gentle avoidance of other pedestrians, giving space instead of walking through bodies.
		if target.length()>.1:
			var side:=Vector3(-target.z,0,target.x)
			var bodyray:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*.8,position+Vector3.UP*.8+target*1.25,2|8,[get_rid()])
			if not get_world_3d().direct_space_state.intersect_ray(bodyray).is_empty():
				var avoid:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*.8,position+Vector3.UP*.8+side*.8,1|4|8,[get_rid()])
				if get_world_3d().direct_space_state.intersect_ray(avoid).is_empty():target=(target+side*.48).normalized()
				else:target*=.25
	target=target.limit_length()
	velocity.x=move_toward(velocity.x,target.x*speed,delta*4.8)
	velocity.z=move_toward(velocity.z,target.z*speed,delta*4.8)
	if not is_on_floor(): velocity.y-=16.0*delta
	elif velocity.y<0: velocity.y=0
	if target.length()>0.05: model.rotation.y=lerp_angle(model.rotation.y,atan2(-target.x,-target.z),minf(delta*5.2,1.0))
	var before:=position
	var grounded:=is_on_floor()
	var intended:=Vector3(velocity.x,0,velocity.z)*delta
	move_and_slide()
	if grounded and intended.length()>.008 and Vector2(position.x-before.x,position.z-before.z).length()<intended.length()*.54:
		try_step(intended)
	var planar:=Vector2(position.x-before.x,position.z-before.z).length()/maxf(delta,0.001)
	if not controlled:
		stuck=stuck+delta if planar<0.15 and target.length()>0.2 else maxf(0,stuck-delta*2)
		if stuck>1.3 and route.size()>1:
			route_direction=-route_direction
			route_index=clampi(route_index+route_direction,0,route.size()-1)
			stuck=0
	if controlled and is_instance_valid(step_audio):
		step_timer-=delta
		if planar>.24 and is_on_floor() and step_timer<=0:
			step_timer=0.46/maxf(.55,gait_rate) if planar<2.6 else .35/maxf(.70,gait_rate)
			step_audio.pitch_scale=randf_range(.86,1.08)
			step_audio.volume_db=(-17.0 if planar>2.65 else -22.0)+footstep_volume
			if DisplayServer.get_name()!="headless":step_audio.play()
	if controlled and not is_on_floor():play_clip("Jump",.9)
	elif not controlled and activity_time>0:play_clip(activity,.94+phase_offset*.12)
	elif planar<0.12: play_clip("Idle",0.9+phase_offset*0.18)
	elif planar>2.50: play_clip("Run",clampf(planar/3.1,0.7,1.5))
	else: play_clip("Walk",clampf(planar/1.10,0.35,1.65))

## A swept 17 cm step handles modelled curbs; never skips through solid walls.
func try_step(motion:Vector3)->void:
	if get_slide_collision_count()==0:return
	# A floor contact with zero travel can also be a triangulation seam.
	if not is_on_floor():return
	var start:=global_transform
	var rise:=Vector3.UP*.17
	if test_move(start,rise):return
	var raised:=start
	raised.origin+=rise
	if test_move(raised,motion):return
	raised.origin+=motion
	var landing:=KinematicCollision3D.new()
	if not test_move(raised,Vector3.DOWN*.34,landing):return
	if landing.get_normal().y<.72:return
	var dst:=raised.origin+landing.get_travel()
	if dst.y<start.origin.y-.055 or dst.y>start.origin.y+.175:return
	global_position=dst
	velocity.y=0

func set_density(on:bool)->void:
	if controlled:return
	if density_on==on:return
	density_on=on
	visible=on
	collision_layer=8 if on and nearby and not seated else 0
	collision_mask=1|4|2 if on and nearby and not seated else 0
	if not on:
		velocity=Vector3.ZERO
		if animation_player:animation_player.pause()
	else:
		distance_check=0
		animation_state=""

func change_outfit(index:int)->void:
	var color:Color=variant_palette[posmod(index,variant_palette.size())]
	for entry in outfit_surfaces:
		entry.mat.albedo_color=color

func make_phone()->void:
	if not is_instance_valid(skeleton):return
	var index:=-1
	for i in skeleton.get_bone_count():
		var n:=skeleton.get_bone_name(i).to_lower()
		if n=="rhand" or "righthand" in n:
			index=i
			break
	if index<0:return
	var attachment:=BoneAttachment3D.new()
	attachment.bone_idx=index
	skeleton.add_child(attachment)
	phone=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=Vector3(.059,.115,.011)
	phone.mesh=box
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#24343d")
	mat.metallic=.6
	mat.roughness=.28
	phone.material_override=mat
	phone.position=Vector3(0,-.045,.025)
	attachment.add_child(phone)
	phone.visible=false

func make_steps()->void:
	step_audio=AudioStreamPlayer3D.new()
	step_audio.max_distance=6.0
	step_audio.unit_size=1.0
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=22050
	var bytes:=PackedByteArray()
	bytes.resize(4200*2)
	var prev:=0.0
	for i in range(4200):
		var t:=float(i)/22050.0
		var noise:=randf_range(-1,1)
		prev=lerpf(prev,noise,.22)
		var env:=minf(1,t*120)*exp(-t*23)
		var signal_:=prev*.65+noise*.18+sin(TAU*88*t)*.35
		bytes.encode_s16(i*2,int(signal_*env*14500))
	wav.data=bytes
	step_audio.stream=wav
	add_child(step_audio)

