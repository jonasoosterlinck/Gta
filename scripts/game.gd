extends Node3D
## World orchestration. Future missions can connect to vehicle/player signals.
signal vehicle_entered(vehicle: Node3D)
signal vehicle_exited(vehicle: Node3D)
signal district_changed(district: String)
const City = preload("res://scripts/city.gd")
const Person = preload("res://scripts/person.gd")
const Car = preload("res://scripts/car.gd")
const Hud = preload("res://scripts/hud.gd")
const Atmosphere=preload("res://scripts/atmosphere.gd")
const Traffic=preload("res://scripts/traffic.gd")
const SAVE_PATH = "user://aalst_progress_pc_v10.json"
const LEGACY_SAVE_PATH = "user://aalst_progress_pc_v10_backup.json"
const Settings=preload("res://scripts/settings.gd")
const StreetHD=preload("res://scripts/street_hd.gd")
const Heritage=preload("res://scripts/heritage.gd")
var heritage_detail
var settings:=Settings.new()
var street_hd
var selected_street:=-1
const START_YAW = 1.30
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
var yaw := START_YAW
var pitch := 0.10
var camera_mode := 0
var camera_ready := false
var camera_offset_timer := 0.0
var evening := false
var quality := 2
var paused := false
var map_open := false
var map_return_paused := false
var auto_save := 0.0
var last_area := ""
var street_update := 0.0
var smoke_test := false
var atmosphere
var traffic
var last_vehicle
var ready_to_play:=false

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
	player.setup(true,Color("#293846"),Color("#34404b"),Color("#c99e80"))
	player.position=city.spawn
	player.model.rotation.y=START_YAW
	atmosphere=Atmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(self)
	create_vehicles()
	create_pedestrians()
	traffic=Traffic.new()
	add_child(traffic)
	camera=Camera3D.new()
	camera.name="FollowCamera"
	camera.fov=63
	camera.near=0.12
	camera.far=1800
	camera.current=true
	add_child(camera)
	var canvas := CanvasLayer.new()
	canvas.layer=10
	add_child(canvas)
	hud=Hud.new()
	hud.game=self
	canvas.add_child(hud)
	# Defer physics-dependent facade and junction placement until collision world is ready.
	await get_tree().physics_frame
	await get_tree().physics_frame
	traffic.setup(self)
	city.validate_public_anchors()
	heritage_detail=Heritage.new()
	add_child(heritage_detail)
	heritage_detail.setup(self)
	create_street_pedestrians()
	street_hd=StreetHD.new()
	add_child(street_hd)
	street_hd.setup(self)
	if not smoke_test:settings.load_settings()
	if not smoke_test: load_progress()
	apply_graphics()
	update_camera(1)
	ready_to_play=true
	if not smoke_test and DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if smoke_test:call_deferred("run_smoke_test")
	else:hud.notify("Aalst District PC • 7,84 km² • WASD + muis")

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
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		environment.ssao_enabled=true
		environment.ssao_radius=1.6
		environment.ssao_intensity=1.35
		environment.ssil_enabled=true
		environment.ssil_radius=3.0
		environment.ssr_enabled=true
		environment.glow_enabled=true
		environment.glow_intensity=.22
		environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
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
		car.setup(colors[i%colors.size()],false,5 if i%11==8 else (3 if i%7==5 else i%3))
		car.position=entry.p
		car.rotation.y=entry.yaw
		car.home_position=car.position
		car.home_yaw=car.rotation.y
		cars.append(car)
	for j in city.traffic_routes.size():
		var route: Array = city.traffic_routes[j]
		for k in range(2 if j in [2,3,7,9] else 1):
			var car = Car.new()
			car.name="Traffic_%d_%d"%[j,k]
			car.process_mode=Node.PROCESS_MODE_PAUSABLE
			add_child(car)
			var profile:int=4 if j in [2,7] and k==0 else (5 if k==1 and j in [3,9] else (6 if j==5 else (3 if j in [1,6] else j%3)))
			car.setup(colors[(j+k+3)%colors.size()],true,profile)
			car.route=route.duplicate()
			var begin:=floori(route.size()*.42*k)
			car.route_index=(begin+1)%route.size()
			car.position=route[begin]
			var d: Vector3 = route[car.route_index]-car.position
			car.rotation.y=atan2(-d.x,-d.z)
			car.home_position=car.position
			car.home_yaw=car.rotation.y
			car.cruise=(4.5 if profile==5 else 6.0)+float(j%4)*0.45
			cars.append(car)

func create_pedestrians() -> void:
	var shirts := [Color("#923d3c"),Color("#5e7d6a"),Color("#c4a36a"),Color("#696b79"),Color("#a6aeb2"),Color("#56647f")]
	for j in city.pedestrian_routes.size():
		var route: Array = city.pedestrian_routes[j]
		for k in range(2 if j<7 or j%5==0 else 1):
			var npc = Person.new()
			npc.name="Pedestrian_%d_%d"%[j,k]
			npc.process_mode=Node.PROCESS_MODE_PAUSABLE
			add_child(npc)
			npc.setup(false,shirts[(j+k)%shirts.size()],Color("#45484a"),[Color("#c9916d"),Color("#e0b59b"),Color("#8b583e"),Color("#ae8061"),Color("#d6aa8a")][j%5])
			npc.route=route.duplicate()
			var begin:=mini(route.size()-2,floori(k*route.size()*.38))
			npc.route_index=(begin+1)%route.size()
			npc.position=route[begin].lerp(route[npc.route_index],0.24+0.55*k)
			npc.walking_speed=1.20+float(j%6)*0.095
			pedestrians.append(npc)
	for j in city.terrace_positions.size():
		var p:Vector3=city.terrace_positions[j]
		for k in range(2):
			var npc=Person.new()
			npc.name="Terrace_%d_%d"%[j,k]
			npc.process_mode=Node.PROCESS_MODE_PAUSABLE
			add_child(npc)
			npc.setup(false,shirts[(j+k)%shirts.size()],Color("#45484a"),Color("#bd9277"))
			npc.position=p+Vector3((-.84 if k==0 else .84),.02,0)
			npc.model.rotation.y=-PI/2 if k==0 else PI/2
			npc.seated=true
			npc.collision_layer=0
			npc.collision_mask=0
			pedestrians.append(npc)

func create_street_pedestrians()->void:
	var i:=0
	var palette=[Color("#344959"),Color("#a9937c"),Color("#7a705b"),Color("#384d64"),Color("#697c70")]
	for route in city.v8_routes:
		var npc=Person.new()
		npc.name="StreetWalker_%02d"%i
		npc.process_mode=Node.PROCESS_MODE_PAUSABLE
		add_child(npc)
		npc.setup(false,palette[i%palette.size()],Color("#45484b"),Color("#c7a18d"))
		npc.route=route.duplicate()
		npc.route_index=1
		npc.position=route[0]
		npc.position.y=city.ground_at(npc.position)
		npc.walking_speed=1.15+float(i%5)*.09
		pedestrians.append(npc)
		i+=1

func cfg(key:String)->int:
	return settings.getv(key)

func apply_settings()->void:
	if not is_instance_valid(city):return
	var detail:=cfg("detail")
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		environment.ssao_enabled=detail>0
		environment.ssil_enabled=detail==2
		environment.ssr_enabled=detail==2
		environment.glow_enabled=detail>0
	city.set_quality(detail)
	sun.shadow_enabled=cfg("shadow")>0
	sun.directional_shadow_max_distance=[0,85,180,320][cfg("shadow")]
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if cfg("shadow")>=2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	get_viewport().scaling_3d_scale=[.60,.75,.90,1.0][cfg("resolution")]
	Engine.max_fps=[30,45,60,90,120][cfg("fps")]
	get_viewport().msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][cfg("aa")]
	camera.far=[450,850,1300,1800][cfg("distance")]
	camera.fov=[55,63,72,82][cfg("camera")]
	if is_instance_valid(street_hd):street_hd.level=cfg("texture")
	player.pace_multiplier=[.82,1.,1.18][cfg("walk")]
	player.run_multiplier=[.82,1.,1.18][cfg("sprint")]
	var count: int=roundi(pedestrians.size()*[0.0,.38,.72,1.0][cfg("people")])
	for i in pedestrians.size():pedestrians[i].set_density(i<count)
	var j:=0
	for car in cars:
		if not car.parked:
			car.set_density(j<roundi(60*[0.,.40,.75,1.0][cfg("traffic")]))
			j+=1
		car.engine_volume_offset=[-70.,-10.,0.,5.][cfg("engine")]
	player.footstep_volume=[-70.,-10.,0.,5.][cfg("steps")]
	AudioServer.set_bus_mute(0,cfg("master")==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.001,float(cfg("master"))/4)))
	if is_instance_valid(atmosphere):atmosphere.apply()
	if not smoke_test:settings.save()

func clear_controls()->void:
	if is_instance_valid(player):
		player.move_input=Vector2.ZERO
		player.sprint=false
		player.jump_requested=false
	if is_instance_valid(current_car):current_car.clear_controls()
	if is_instance_valid(hud):hud.reset_inputs()

func leave_current_vehicle()->void:
	if is_instance_valid(current_car):
		current_car.set_control(false)
		current_car=null

func place_player(p:Vector3)->void:
	player.position=p
	player.set_active(true)
	player.velocity=Vector3.ZERO
	clear_controls()
	camera_ready=false

func visit_street(index:int)->void:
	if index<0 or index>=city.public_anchors.size():return
	var a:Dictionary=city.public_anchors[index]
	var safe:Dictionary=city.safe_walk_position(a.p,a.get("alternatives",[]),[player.get_rid()])
	if safe.is_empty():
		hud.notify("Straat tijdelijk bezet: probeer opnieuw")
		return
	leave_current_vehicle()
	place_player(safe.p)
	paused=false
	map_open=false
	map_return_paused=false
	hud.settings_open=false
	hud.streets_open=false
	refresh_pause()
	last_area=str(a.name)
	district_changed.emit(last_area)
	hud.notify("Bezoek: "+str(a.name))

func focus_position() -> Vector3:
	return current_car.position if is_instance_valid(current_car) else player.position

func focus_heading() -> float:
	return current_car.rotation.y if is_instance_valid(current_car) else player.model.rotation.y

func area_name() -> String:
	return last_area if last_area!="" else "Grote Markt"

func quality_label() -> String:
	return ["Prestaties","Hoog","Ultra"][quality]

func apply_graphics() -> void:
	# User-defined options persist instead of being overwritten by automatic presets.
	apply_settings()

func apply_preset()->void:
	var s:Dictionary=settings.values
	s["resolution"]=[0,1,3][quality]
	s["fps"]=[0,2,2][quality]
	s["shadow"]=[0,2,3][quality]
	s["aa"]=[0,1,2][quality]
	s["texture"]=[0,1,3][quality]
	s["detail"]=quality
	s["distance"]=[0,1,3][quality]
	apply_settings()

func _process(delta: float) -> void:
	if not is_instance_valid(hud) or not ready_to_play:return
	if paused or map_open: return
	var look: Vector2 = hud.consume_look()
	if look.length()>0.0:
		var sens:float=[.65,1.0,1.45,1.9][cfg("sensitivity")]
		yaw-=look.x*0.005*sens
		pitch=clampf(pitch+look.y*0.0035*sens*(1 if cfg("invert")==0 else -1),-0.05,0.85)
		camera_offset_timer=2.8
	camera_offset_timer=maxf(0,camera_offset_timer-delta)
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_RIGHT):
		if not is_instance_valid(current_car):
			yaw+=delta*(1 if Input.is_physical_key_pressed(KEY_LEFT) else -1)*1.5
	if is_instance_valid(current_car) and camera_offset_timer<=0.0 and cfg("follow")==1:
		yaw=lerp_angle(yaw,current_car.rotation.y,minf(delta*3.1,1.0))
	update_camera(delta)
	var near_car = nearest_car()
	hud.hint="Tik IN om in te stappen" if near_car!=null and current_car==null else ""
	street_update-=delta
	if street_update<=0:
		street_update=0.45
		var area:String=city.street_name(focus_position())
		if area!=last_area:
			last_area=area
			district_changed.emit(area)
	if not focus_position().is_finite() or focus_position().y < -8.0 or not city.contains(focus_position()):
		if is_instance_valid(current_car):
			current_car.position=current_car.home_position
			current_car.rotation.y=current_car.home_yaw
		reset_spawn()
		hud.notify("Veilig terug op de Grote Markt")
	auto_save+=delta
	if auto_save>12.0 and not smoke_test and cfg("autostore")==1:
		auto_save=0
		save_progress()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(hud) or not ready_to_play or paused or map_open:return
	var v: Vector2 = hud.movement
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if keyboard.length()>0: v=keyboard.limit_length()
	if current_car!=null:
		current_car.steer=v.x
		current_car.throttle=1.0 if hud.button_held("accelerate") or Input.is_physical_key_pressed(KEY_W) else maxf(0,-v.y)*0.75
		current_car.brake=1.0 if hud.button_held("brake") or Input.is_physical_key_pressed(KEY_S) else maxf(0,v.y)*0.75
		current_car.handbrake=hud.button_held("handbrake") or Input.is_physical_key_pressed(KEY_SPACE)
	else:
		player.move_input=v
		player.camera_yaw=yaw
		player.sprint=hud.button_held("sprint") or Input.is_physical_key_pressed(KEY_SHIFT)

func update_camera(delta: float) -> void:
	var in_car := current_car!=null
	var distance:float = ((6.7 if in_car else 3.3) if camera_mode==0 else (10.4 if in_car else 6.0))*[.82,1.,1.2][cfg("camdistance")]
	var height := (1.2 if in_car else 1.35)
	if camera_mode==2:
		var forward:=-Vector3(sin(yaw),0,cos(yaw))
		var pos:=focus_position()+Vector3.UP*(1.55 if in_car else 1.63)
		if in_car:pos+=forward*.25
		camera.position=pos
		camera.look_at(pos+forward*8-Vector3.UP*pitch*3,Vector3.UP)
		if not in_car:player.model.visible=false
		return
	if not in_car:player.model.visible=player.active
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
	# Smoothing must not reintroduce a wall between the character and the camera.
	var follow_hit:=collision.intersect_ray(PhysicsRayQueryParameters3D.create(focus,camera.position,1))
	if not follow_hit.is_empty():camera.position=follow_hit.position+(focus-follow_hit.position).normalized()*.32
	camera.look_at(focus+Vector3.UP*0.48,Vector3.UP)

func nearest_car():
	if current_car!=null or not is_instance_valid(player): return null
	var found = null
	var dist := 4.2
	for car in cars:
		if not car.available or absf(car.speed)>0.5: continue
		var d: float = car.position.distance_to(player.position)
		if d<dist:
			var ray:=PhysicsRayQueryParameters3D.create(player.position+Vector3.UP*.9,car.position+Vector3.UP*.8,1)
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
			dist=d
			found=car
	return found

func enter_vehicle(car) -> void:
	if car==null or current_car!=null or not car.available: return
	clear_controls()
	current_car=car
	last_vehicle=car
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
	last_vehicle=car
	var candidate:Dictionary={}
	for local in [Vector3(-2,0,0),Vector3(2,0,0),Vector3(0,0,3.0),Vector3(0,0,-3.0),Vector3(-2.8,0,1.4),Vector3(2.8,0,-1.4),Vector3(-3.2,0,-1.4),Vector3(3.2,0,1.4)]:
		var p:Vector3=car.position+local.rotated(Vector3.UP,car.rotation.y)
		candidate=city.clear_walk_position(p,[player.get_rid()])
		if not candidate.is_empty():break
	if candidate.is_empty():
		hud.notify("Geen vrije ruimte naast de auto")
		return false
	leave_current_vehicle()
	place_player(candidate.p)
	player.model.rotation.y=car.rotation.y
	vehicle_exited.emit(car)
	if not smoke_test: save_progress()
	return true

func action(key: String) -> void:
	if key.begins_with("setting:"):
		var bits:=key.split(":")
		if bits.size()==3:
			settings.change(bits[1],int(bits[2]))
			apply_settings()
		return
	if key.begins_with("tab:"):
		hud.settings_section=clampi(int(key.split(":")[1]),0,Settings.SECTIONS.size()-1)
		hud.settings_page=0
		return
	if key.begins_with("visit:"):
		visit_street(int(key.split(":")[1]))
		return
	match key:
		"settings":
			if not paused or map_open:return
			hud.button_regions.clear()
			hud.settings_open=true
			hud.streets_open=false
		"streets":
			if not paused or map_open:return
			hud.button_regions.clear()
			hud.streets_open=true
			hud.settings_open=false
		"backmenu":
			hud.button_regions.clear()
			hud.settings_open=false
			hud.streets_open=false
		"street_next":
			hud.street_page=mini(hud.street_page+1,maxi(0,ceili(city.public_anchors.size()/10.0)-1))
		"street_prev":
			hud.street_page=maxi(0,hud.street_page-1)
		"defaults":
			settings.reset()
			apply_settings()
		"save":
			if save_progress():hud.notify("Voortgang opgeslagen")
			else:hud.notify("Opslaan mislukt • probeer opnieuw")
		"time_next":
			atmosphere.advance_time(1.0)
		"time_prev":
			atmosphere.advance_time(-1.0)
		"pause":
			if map_open:
				map_open=false
				paused=map_return_paused
				map_return_paused=false
			else:paused=not paused
			hud.settings_open=false
			hud.streets_open=false
			refresh_pause()
		"map":
			if map_open:
				map_open=false
				paused=map_return_paused
				map_return_paused=false
			else:
				map_return_paused=paused
				map_open=true
				paused=false
			hud.settings_open=false
			hud.streets_open=false
			refresh_pause()
		"interact":
			if paused or map_open: return
			if current_car!=null: exit_vehicle()
			else:
				var car=nearest_car()
				if car!=null: enter_vehicle(car)
				else: hud.notify("Benader een beschikbaar voertuig")
		"jump":
			if current_car==null and not paused and not map_open: player.jump_requested=true
		"camera":
			camera_mode=(camera_mode+1)%3
			camera_ready=false
		"day":
			atmosphere.clock=13.0 if atmosphere.is_dark() else 22.0
			atmosphere.apply()
			save_progress()
		"weather":
			atmosphere.cycle_weather()
			hud.notify("Weer: "+str(atmosphere.weather_names[atmosphere.weather]))
		"horn":
			if current_car!=null:current_car.horn()
		"lights":
			if current_car!=null:
				current_car.lights_manual=0 if current_car.lights_on else 1
				current_car.set_lights(bool(current_car.lights_manual))
		"indicator":
			if current_car!=null:current_car.indicator=([-1,0,1].find(current_car.indicator)+1)%3-1
		"quality":
			quality=(quality+1)%3
			apply_preset()
			save_progress()
		"reset":
			reset_spawn()
			paused=false
			map_open=false
			map_return_paused=false
			hud.settings_open=false
			hud.streets_open=false
			refresh_pause()
			hud.notify("Terug op de Grote Markt")

func refresh_pause() -> void:
	get_tree().paused=paused or map_open
	if DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if (paused or map_open) else Input.MOUSE_MODE_CAPTURED
	hud.paused=paused
	hud.map_open=map_open
	clear_controls()
	hud.button_regions.clear()
	if not smoke_test: save_progress()

func reset_spawn() -> void:
	leave_current_vehicle()
	var safe:Dictionary=city.safe_walk_position(city.spawn,[],[player.get_rid()])
	if safe.is_empty():
		for a in city.public_anchors:
			safe=city.safe_walk_position(a.p,a.get("alternatives",[]),[player.get_rid()])
			if not safe.is_empty():break
	place_player(safe.get("p",city.spawn))
	player.model.rotation.y=START_YAW
	yaw=START_YAW
	pitch=0.10
	last_area="Grote Markt"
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
			KEY_H: action("horn")
			KEY_L: action("lights")
			KEY_T: action("weather")
			KEY_F11: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)

func numeric(value:Variant,default:float)->float:
	if value is float or value is int:
		var x:=float(value)
		return x if is_finite(x) else default
	return default

func save_progress() -> bool:
	if not is_instance_valid(player) or smoke_test or not ready_to_play:return false
	var p:Vector3=focus_position()
	if not p.is_finite() or not city.contains(p) or p.y < -2 or p.y>50:return false
	var data := {"version":10,"position":[p.x,p.y,p.z],"yaw":yaw,"heading":focus_heading(),"quality":quality,"vehicle":cars.find(current_car) if current_car!=null else -1,"clock":atmosphere.clock,"weather":atmosphere.weather,"vehicle_stats":vehicle_stats()}
	var f := FileAccess.open(SAVE_PATH+".tmp",FileAccess.WRITE)
	if f==null:return false
	f.store_string(JSON.stringify(data))
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	return ok and DirAccess.rename_absolute(SAVE_PATH+".tmp",SAVE_PATH)==OK

func load_progress() -> void:
	var path:=SAVE_PATH if FileAccess.file_exists(SAVE_PATH) else LEGACY_SAVE_PATH
	if not FileAccess.file_exists(path):return
	var data=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not int(numeric(data.get("version",0),0)) in [10]:return
	var pos=data.get("position",[])
	if not pos is Array or pos.size()!=3:return
	var p:=Vector3(numeric(pos[0],INF),numeric(pos[1],INF),numeric(pos[2],INF))
	if not p.is_finite() or not city.contains(p) or p.y < -2 or p.y>50:return
	quality=clampi(int(numeric(data.get("quality",2),2)),0,2)
	atmosphere.clock=fposmod(numeric(data.get("clock",13.5),13.5),24.0)
	atmosphere.weather=clampi(int(numeric(data.get("weather",0),0)),0,2)
	var stats=data.get("vehicle_stats",[])
	if stats is Array:
		for i in mini(stats.size(),cars.size()):
			var h=stats[i][0] if stats[i] is Array and not stats[i].is_empty() else stats[i]
			cars[i].health=clampf(numeric(h,100),12,100)
	yaw=wrapf(numeric(data.get("yaw",START_YAW),START_YAW),-PI,PI)
	var heading:=wrapf(numeric(data.get("heading",START_YAW),START_YAW),-PI,PI)
	var index:=int(numeric(data.get("vehicle",-1),-1))
	# Restore a vehicle only when its actual collision shape fits on the ground.
	if index>=0 and index<cars.size() and cars[index].available:
		var car:Node3D=cars[index]
		var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*2.5,1))
		if not hit.is_empty() and hit.normal.y>.65:
			var base:Vector3=hit.position+Vector3.UP*.1
			var collider:CollisionShape3D=null
			for c in car.get_children():
				if c is CollisionShape3D:collider=c;break
			if collider!=null:
				var q:=PhysicsShapeQueryParameters3D.new()
				q.shape=collider.shape
				q.transform=Transform3D(Basis(Vector3.UP,heading),base)*collider.transform
				q.collision_mask=1|4|8
				q.exclude=[car.get_rid(),player.get_rid()]
				if get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
					car.position=base;car.rotation.y=heading;current_car=car;last_vehicle=car
					player.set_active(false);car.set_control(true);return
	var safe:Dictionary=city.safe_walk_position(p,[],[player.get_rid()])
	if safe.is_empty():safe=city.safe_walk_position(city.spawn,[],[player.get_rid()])
	if not safe.is_empty():place_player(safe.p)
	player.model.rotation.y=heading

func vehicle_stats()->Array:
	var stats:Array=[]
	for car in cars:stats.append(car.health)
	return stats

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_WM_CLOSE_REQUEST or what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_controls()
		save_progress()

func run_smoke_test() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert(city.chunk_count==784,"real geographic tiles")
	assert(city.collision_count>=774,"geographic collisions")
	assert(city.building_count>7000 and city.playable_area==7840000)
	assert(city.map_texture!=null)
	assert(city.public_anchors.size()>=70,"most geographic streets have a tested physical anchor")
	assert(city.hd_surfaces.size()>70,"street-specific material bindings")
	assert(street_hd.data_bytes>=1000000000,"1 GB useful material data")
	var set_id:int=city.street_id(city.spawn)
	var texture_test:Dictionary=street_hd.load_set(set_id,512)
	assert(not texture_test.is_empty(),"exportable streaming images")
	street_hd.requested_id=set_id
	street_hd.apply_set(texture_test)
	assert(street_hd.active_id==set_id and street_hd.materials.size()>0)
	street_hd.clear_active()
	action("setting:fps:1")
	assert(Engine.max_fps==90)
	settings.reset()
	apply_settings()
	print("V8 PASS ",city.public_anchors.size()," street anchors; ",city.connected_area," connected m2; ",street_hd.data_bytes," bytes unique materials")
	assert(cars.size()>40 and pedestrians.size()>50)
	assert(traffic.junctions.size()>=4,"working traffic signals")
	assert(player.animation_player.has_animation("Phone") and player.animation_player.has_animation("Sit") and player.animation_player.has_animation("Jump"))
	assert(player.animation_player!=null)
	assert(player.animation_player.has_animation("Idle") and player.animation_player.has_animation("Walk") and player.animation_player.has_animation("Run"))
	assert(city.contains(player.position))
	print("GEO & RIG PASS",player.animation_player.get_animation_list())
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
	# A real footprint wall near the Grote Markt must be ray-collidable.
	var origin:Vector3=city.spawn+Vector3.UP*0.8
	var wall_target:=Vector3(-50,origin.y,-23)
	var wall_query:=PhysicsRayQueryParameters3D.create(origin,wall_target,1)
	var wall:=get_world_3d().direct_space_state.intersect_ray(wall_query)
	assert(not wall.is_empty(),"real building wall collision")
	var selected = null
	for car in cars:
		if not car.available or car.vehicle_kind==5: continue
		var candidate:Vector3=car.position+Vector3(-2,0,0).rotated(Vector3.UP,car.rotation.y)
		candidate.y=city.ground_at(candidate)
		var query:=PhysicsRayQueryParameters3D.create(car.position+Vector3.UP*0.7,car.position+Vector3.UP*0.7-car.transform.basis.z*5,1|4,[car.get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			selected=car
			player.position=candidate
			break
	assert(selected!=null,"vehicle on playable roadway")
	await get_tree().physics_frame
	enter_vehicle(selected)
	assert(current_car!=null,"enter vehicle")
	var start:Vector3=current_car.position
	hud.pressed["accelerate"]=true
	for i in range(40): await get_tree().physics_frame
	hud.pressed["accelerate"]=false
	assert(start.distance_to(current_car.position)>0.5,"driving must move vehicle")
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
	atmosphere.weather=2
	atmosphere.apply()
	assert(atmosphere.rain.visible,"rain effect")
	atmosphere.clock=22.0
	atmosphere.apply()
	assert(atmosphere.is_dark())
	assert(player.get("stamina")==null,"no energy restriction")
	assert(cars[0].get("fuel")==null,"no fuel restriction")
	assert(not has_node("Interiors"),"no interiors")
	print("V9 PASS: unrestricted walking and driving, outdoor-only free roam")
	print("V7 INVENTORY: ",cars.size()," vehicles; ",pedestrians.size()," people; ",traffic.junctions.size()," signals; ",city.window_materials.size()," window materials; ",city.wet_materials.size()," ground materials")
	print("SMOKE PASS: geographic city, skeletal pedestrians, multitouch logic, walking, building collision, vehicle entry, driving, exit, pause, map, graphics, reset")
	get_tree().quit(0)

