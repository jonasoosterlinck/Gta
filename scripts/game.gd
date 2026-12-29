extends Node3D
## World orchestration. Future missions can connect to vehicle/player signals.
signal vehicle_entered(vehicle: Node3D)
signal vehicle_exited(vehicle: Node3D)
signal district_changed(district: String)
const City = preload("res://scripts/city.gd")
const Person = preload("res://scripts/person.gd")
const Car = preload("res://scripts/car.gd")
const Hud = preload("res://scripts/hud.gd")
const SAVE_PATH = "user://aalst_progress_v1.json"
const SPAWN = Vector3(-29,0.30,27)
var city
var player
var cars: Array = []
var pedestrians: Array = []
var current_car
var hud
var camera: Camera3D
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var yaw := -0.13
var pitch := 0.10
var camera_mode := 0
var camera_ready := false
var camera_offset_timer := 0.0
var evening := false
var quality := 2
var paused := false
var map_open := false
var auto_save := 0.0
var last_area := ""
var smoke_test := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	smoke_test = "--smoke-test" in OS.get_cmdline_user_args()
	create_lighting()
	city = City.new()
	city.name="City"
	add_child(city)
	city.build()
	player = Person.new()
	player.name="Player"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.setup(true,Color("#384656"),Color("#39404b"),Color("#c9916d"))
	player.position=SPAWN
	create_vehicles()
	create_pedestrians()
	camera=Camera3D.new()
	camera.name="FollowCamera"
	camera.fov=63
	camera.near=0.12
	camera.far=460
	camera.current=true
	add_child(camera)
	var canvas := CanvasLayer.new()
	canvas.layer=10
	add_child(canvas)
	hud=Hud.new()
	hud.game=self
	canvas.add_child(hud)
	if not smoke_test: load_progress()
	apply_graphics()
	update_camera(1)
	if smoke_test: call_deferred("run_smoke_test")
	else: hud.notify("Welkom in Aalst — verken de stad")

func create_lighting() -> void:
	var world := WorldEnvironment.new()
	environment=Environment.new()
	var sky := Sky.new()
	sky_material=ProceduralSkyMaterial.new()
	sky_material.sky_top_color=Color("#5d87bf")
	sky_material.sky_horizon_color=Color("#d9e3eb")
	sky_material.ground_bottom_color=Color("#6b7164")
	sky_material.ground_horizon_color=Color("#c0c5ad")
	sky_material.sun_angle_max=9
	if ResourceLoader.exists("res://assets/materials/clouds.jpg"):
		sky_material.sky_cover=load("res://assets/materials/clouds.jpg")
		sky_material.sky_cover_modulate=Color(1.0,1.0,1.0,0.65)
	sky.sky_material=sky_material
	environment.background_mode=Environment.BG_SKY
	environment.sky=sky
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution=0.62
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure=1.04
	environment.tonemap_white=4.0
	environment.ambient_light_color=Color("#b7c8cf")
	environment.ambient_light_energy=0.66
	environment.fog_enabled=true
	environment.fog_light_color=Color("#b8c5c6")
	environment.fog_density=0.0014
	world.environment=environment
	add_child(world)
	sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-36,-47,0)
	sun.light_color=Color("#fff0d4")
	sun.light_energy=1.42
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=82
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias=0.045
	sun.shadow_normal_bias=0.65
	add_child(sun)

func create_vehicles() -> void:
	var colors := [Color("#ac4a3b"),Color("#3a7481"),Color("#c9c4ae"),Color("#758071"),Color("#464c55"),Color("#d0a25d"),Color("#a1b5b4")]
	for i in city.car_spawns.size():
		var entry: Dictionary = city.car_spawns[i]
		var car = Car.new()
		car.name="ParkedCar_%02d"%i
		car.process_mode=Node.PROCESS_MODE_PAUSABLE
		add_child(car)
		car.setup(colors[i%colors.size()],false,i%3)
		car.position=entry.p
		car.rotation.y=entry.yaw
		cars.append(car)
	for j in city.traffic_routes.size():
		var route: Array = city.traffic_routes[j]
		for k in range(2 if j<2 else 1):
			var car = Car.new()
			car.name="Traffic_%d_%d"%[j,k]
			car.process_mode=Node.PROCESS_MODE_PAUSABLE
			add_child(car)
			car.setup(colors[(j+k+3)%colors.size()],true,(j+k)%3)
			car.route=route.duplicate()
			car.route_index=(k*2+1)%route.size()
			car.position=route[k*2]+(route[car.route_index]-route[k*2]).normalized()*12.0
			var d: Vector3 = route[car.route_index]-car.position
			car.rotation.y=atan2(-d.x,-d.z)
			car.cruise=7.8+j*0.55
			cars.append(car)

func create_pedestrians() -> void:
	var shirts := [Color("#923d3c"),Color("#5e7d6a"),Color("#c4a36a"),Color("#696b79"),Color("#a6aeb2"),Color("#56647f")]
	for j in city.pedestrian_routes.size():
		var route: Array = city.pedestrian_routes[j]
		for k in range(3 if j<2 else 2):
			var npc = Person.new()
			npc.name="Pedestrian_%d_%d"%[j,k]
			npc.process_mode=Node.PROCESS_MODE_PAUSABLE
			add_child(npc)
			npc.setup(false,shirts[(j+k)%shirts.size()],Color("#45484a"),Color("#b78768").lightened(k*0.1))
			npc.route=route.duplicate()
			npc.route_index=(k+1)%route.size()
			npc.position=route[k%route.size()].lerp(route[npc.route_index],0.25+0.12*k)
			npc.walking_speed=1.25+k*0.14
			pedestrians.append(npc)

func focus_position() -> Vector3:
	return current_car.position if is_instance_valid(current_car) else player.position

func focus_heading() -> float:
	return current_car.rotation.y if is_instance_valid(current_car) else player.model.rotation.y

func area_name() -> String:
	var p := focus_position()
	if p.x>163: return "Dender • Kaaien"
	if absf(p.x)<64 and absf(p.z)<64: return "Grote Markt"
	if p.z < -65: return "Noordkwartier"
	if p.z > 65: return "Zuidkwartier"
	return "Centrum-Oost" if p.x>0 else "Centrum-West"

func quality_label() -> String:
	return ["Batterij","Gebalanceerd","Ultra"][quality]

func apply_graphics() -> void:
	if is_instance_valid(city): city.set_quality(quality)
	sun.shadow_enabled=quality>0
	sun.directional_shadow_max_distance=65 if quality==1 else 140
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality==2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	get_viewport().scaling_3d_scale=[0.60,0.80,1.0][quality]
	Engine.max_fps=60 if quality>0 else 30
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if quality==0 else Viewport.MSAA_2X if quality==1 else Viewport.MSAA_4X
	# Evening is intentionally still bright enough to explore without per-lamp costly lights.
	if evening:
		sun.rotation_degrees=Vector3(-15,-60,0)
		sun.light_color=Color("#ffc291")
		sun.light_energy=0.66
		environment.ambient_light_color=Color("#8292ba")
		environment.ambient_light_energy=0.82
		environment.fog_light_color=Color("#8c879c")
		sky_material.sky_top_color=Color("#48536f")
		sky_material.sky_horizon_color=Color("#d19d81")
		sky_material.sky_cover_modulate=Color(0.9,0.55,0.37,0.40)
	else:
		sun.rotation_degrees=Vector3(-36,-47,0)
		sun.light_color=Color("#fff0d4")
		sun.light_energy=1.42
		environment.ambient_light_color=Color("#b7c8cf")
		environment.ambient_light_energy=0.66
		environment.fog_light_color=Color("#b8c5c6")
		sky_material.sky_top_color=Color("#5d87bf")
		sky_material.sky_horizon_color=Color("#d9e3eb")
		sky_material.sky_cover_modulate=Color(1,1,1,0.65)

func _process(delta: float) -> void:
	if not is_instance_valid(hud): return
	if paused or map_open: return
	var look: Vector2 = hud.consume_look()
	if look.length()>0.0:
		yaw-=look.x*0.005
		pitch=clampf(pitch+look.y*0.0035,-0.05,0.85)
		camera_offset_timer=2.8
	camera_offset_timer=maxf(0,camera_offset_timer-delta)
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_RIGHT):
		if not is_instance_valid(current_car):
			yaw+=delta*(1 if Input.is_physical_key_pressed(KEY_LEFT) else -1)*1.5
	if is_instance_valid(current_car) and camera_offset_timer<=0.0:
		yaw=lerp_angle(yaw,current_car.rotation.y,minf(delta*3.1,1.0))
	update_camera(delta)
	var near_car = nearest_car()
	hud.hint="Tik AUTO om in te stappen" if near_car!=null and current_car==null else ""
	var area := area_name()
	if area!=last_area:
		last_area=area
		district_changed.emit(area)
	auto_save+=delta
	if auto_save>12.0 and not smoke_test:
		auto_save=0
		save_progress()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(hud) or paused or map_open: return
	var v: Vector2 = hud.movement
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if keyboard.length()>0: v=keyboard.limit_length()
	if current_car!=null:
		current_car.steer=v.x
		current_car.throttle=1.0 if hud.button_held("accelerate") or Input.is_physical_key_pressed(KEY_W) else maxf(0,-v.y)*0.75
		current_car.brake=1.0 if hud.button_held("brake") or Input.is_physical_key_pressed(KEY_S) else maxf(0,v.y)*0.75
	else:
		player.move_input=v
		player.camera_yaw=yaw
		player.sprint=hud.button_held("sprint") or Input.is_physical_key_pressed(KEY_SHIFT)

func update_camera(delta: float) -> void:
	var in_car := current_car!=null
	var distance := (7.4 if in_car else 3.9) if camera_mode==0 else (11.7 if in_car else 7.7)
	var height := (1.2 if in_car else 1.28)
	var focus := focus_position()+Vector3.UP*height
	var arm := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	var intended := focus+arm
	var collision := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(focus,intended,1)
	var hit := collision.intersect_ray(query)
	if not hit.is_empty():
		intended=hit.position+(focus-hit.position).normalized()*0.32
	if not camera_ready:
		camera.position=intended
		camera_ready=true
	else: camera.position=camera.position.lerp(intended,minf(delta*10,1.0))
	camera.look_at(focus+Vector3.UP*0.48,Vector3.UP)

func nearest_car():
	if current_car!=null or not is_instance_valid(player): return null
	var found = null
	var dist := 4.2
	for car in cars:
		if not car.available or absf(car.speed)>0.5: continue
		var d: float = car.position.distance_to(player.position)
		if d<dist:
			dist=d
			found=car
	return found

func enter_vehicle(car) -> void:
	if car==null or current_car!=null or not car.available: return
	current_car=car
	player.set_active(false)
	car.set_control(true)
	yaw=car.rotation.y
	camera_ready=false
	vehicle_entered.emit(car)
	hud.notify("Rijden • gas, rem en sturen")
	if not smoke_test: save_progress()

func exit_vehicle() -> bool:
	if current_car==null: return false
	if absf(current_car.speed)>2.0:
		hud.notify("Stop eerst om uit te stappen")
		return false
	var car = current_car
	var found := false
	var candidate := Vector3.ZERO
	var shape := CapsuleShape3D.new()
	shape.radius=0.36
	shape.height=1.8
	for local in [Vector3(-2,0,0),Vector3(2,0,0),Vector3(0,0,3.0),Vector3(0,0,-3.0)]:
		candidate=car.position+local.rotated(Vector3.UP,car.rotation.y)
		candidate.y=maxf(candidate.y,0.26)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape=shape
		query.transform=Transform3D(Basis.IDENTITY,candidate+Vector3.UP*0.94)
		query.collision_mask=1|4
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			found=true
			break
	if not found:
		hud.notify("Geen vrije ruimte naast de auto")
		return false
	car.set_control(false)
	current_car=null
	player.position=candidate
	player.model.rotation.y=car.rotation.y
	player.set_active(true)
	camera_ready=false
	vehicle_exited.emit(car)
	if not smoke_test: save_progress()
	return true

func action(key: String) -> void:
	match key:
		"pause":
			if map_open:
				map_open=false
				paused=false
			else: paused=not paused
			refresh_pause()
		"map":
			map_open=not map_open
			paused=false
			refresh_pause()
		"interact":
			if paused or map_open: return
			if current_car!=null: exit_vehicle()
			else:
				var car=nearest_car()
				if car!=null: enter_vehicle(car)
				else: hud.notify("Loop dichter naar een geparkeerde auto")
		"jump":
			if current_car==null and not paused and not map_open: player.jump_requested=true
		"camera":
			camera_mode=(camera_mode+1)%2
		"day":
			evening=not evening
			apply_graphics()
			save_progress()
		"quality":
			quality=(quality+1)%3
			apply_graphics()
			save_progress()
		"reset":
			reset_spawn()
			paused=false
			map_open=false
			refresh_pause()
			hud.notify("Terug op de Grote Markt")

func refresh_pause() -> void:
	get_tree().paused=paused or map_open
	hud.paused=paused
	hud.map_open=map_open
	hud.reset_inputs()
	if not smoke_test: save_progress()

func reset_spawn() -> void:
	if current_car!=null:
		current_car.set_control(false)
		current_car.speed=0
		current_car=null
	player.position=SPAWN
	player.set_active(true)
	player.model.rotation.y=-0.13
	yaw=-0.13
	pitch=0.10
	camera_ready=false
	if not smoke_test: save_progress()

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and is_instance_valid(hud):
		match e.physical_keycode:
			KEY_E: action("interact")
			KEY_SPACE: action("jump")
			KEY_C: action("camera")
			KEY_M: action("map")
			KEY_ESCAPE: action("pause")
			KEY_R: action("reset")

func save_progress() -> void:
	if not is_instance_valid(player) or smoke_test: return
	var p := focus_position()
	var data := {"version":1,"position":[p.x,p.y,p.z],"yaw":yaw,"heading":focus_heading(),"evening":evening,"quality":quality,"vehicle":cars.find(current_car) if current_car!=null else -1}
	var f := FileAccess.open(SAVE_PATH+".tmp",FileAccess.WRITE)
	if f==null: return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(SAVE_PATH+".tmp",SAVE_PATH)

func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary or data.get("version",0)!=1: return
	var pos = data.get("position",[])
	if not pos is Array or pos.size()!=3: return
	var p := Vector3(float(pos[0]),float(pos[1]),float(pos[2]))
	if not p.is_finite() or absf(p.x)>202 or absf(p.z)>202 or p.y < -1 or p.y>20: return
	quality=clampi(int(data.get("quality",2)),0,2)
	evening=bool(data.get("evening",false))
	yaw=float(data.get("yaw",0))
	var index := int(data.get("vehicle",-1))
	if index>=0 and index<cars.size() and cars[index].available:
		var car=cars[index]
		car.position=p
		car.rotation.y=float(data.get("heading",0))
		current_car=car
		player.set_active(false)
		car.set_control(true)
	else:
		player.position=p
		player.model.rotation.y=float(data.get("heading",0))

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_WM_CLOSE_REQUEST:
		if is_instance_valid(hud): hud.reset_inputs()
		save_progress()

func run_smoke_test() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert(city.instance_count>73000,"V2 detailed city must be present")
	assert(ResourceLoader.exists("res://assets/materials/cobble.jpg"),"V2 PBR materials must be generated")
	assert(ResourceLoader.exists("res://assets/materials/cobble_n.jpg"),"V2 normal map must be generated")
	assert(city.ROADS.size()==5)
	assert(cars.size()>10)
	assert(pedestrians.size()>5)
	# Test independent joystick and action finger IDs.
	hud.center=Vector2(120,600)
	hud.button_regions={"sprint":Rect2(1100,530,110,110)}
	hud.start_touch(10,Vector2(120,544))
	hud.start_touch(11,Vector2(1150,585))
	assert(hud.movement.y < -0.9 and hud.button_held("sprint"),"multitouch must preserve joystick while holding action")
	hud.end_touch(11)
	assert(hud.movement.y < -0.9 and not hud.button_held("sprint"))
	hud.end_touch(10)
	assert(hud.movement==Vector2.ZERO)
	var before: Vector3 = player.position
	hud.movement=Vector2(0,-1)
	for i in range(50): await get_tree().physics_frame
	hud.movement=Vector2.ZERO
	assert(before.distance_to(player.position)>1.0,"walking must move the player")
	# Belfry front wall cannot be walked through.
	player.position=Vector3(-19,0.27,-32)
	player.velocity=Vector3.ZERO
	hud.movement=Vector2(0,-1)
	for i in range(100): await get_tree().physics_frame
	hud.movement=Vector2.ZERO
	assert(player.position.z > -36.1 and player.position.z < -34.0,"building must block the player")
	var car=cars[1]
	player.position=car.position+Vector3(-2.1,0.05,0)
	await get_tree().physics_frame
	action("interact")
	assert(current_car!=null,"enter vehicle")
	var start: Vector3 = current_car.position
	hud.pressed["accelerate"]=true
	for i in range(100): await get_tree().physics_frame
	hud.pressed["accelerate"]=false
	assert(start.distance_to(current_car.position)>1.0,"driving must move the vehicle")
	current_car.speed=0
	await get_tree().physics_frame
	assert(exit_vehicle(),"exit vehicle")
	assert(player.active)
	action("pause")
	assert(get_tree().paused)
	action("pause")
	assert(not get_tree().paused)
	action("map")
	assert(map_open)
	action("map")
	assert(not map_open)
	action("day")
	action("quality")
	reset_spawn()
	print("SMOKE PASS: city, pedestrians, multitouch logic, walking, building collision, entering, driving, exiting, pause, map, graphics, reset")
	get_tree().quit(0)
