extends SceneTree
## Deterministic short, real-physics walkthroughs. Starts at a street anchor; no teleport during each leg.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/walkthrough.gd -- --count=1000 --output=/tmp/walkthrough.json
var game:Node
var rng:=RandomNumberGenerator.new()
var rows:Array=[]
var counts:Dictionary={}
var samples:Dictionary={}
var anchors:Dictionary={}
var version_name:="V8"
var count:=1000
var output:="/tmp/walkthrough.json"
var dynamic_checks:=0
var distance_sum:=0.0
var physics_frames:=0
var camera_hit_checks:=0
var car_checks:=0
var menu_checks:=0
var settings_checks:=0
func _initialize()->void:
	call_deferred("run")
func tick(n:int=1)->void:
	for _i in range(n):
		await physics_frame
		physics_frames+=1
func record(row:Dictionary,code:String,detail:="")->void:
	if not row.issues.has(code):
		row.issues.append(code)
		counts[code]=int(counts.get(code,0))+1
		if not samples.has(code):samples[code]=[]
		if samples[code].size()<8:samples[code].append({"case":row.id,"street":row.street,"detail":detail})
func clear(pos:Vector3, mask:int=1, exclusions:Array[RID]=[])->bool:
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.26
	capsule.height=1.72
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=capsule
	q.transform=Transform3D(Basis.IDENTITY,pos+Vector3.UP*.94)
	q.collision_mask=mask
	q.exclude=exclusions
	return game.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
func ground(p:Vector3)->Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.35,p-Vector3.UP*1.5,1))
func direction_at(p:Vector3, dist:float)->Vector3:
	var start:=rng.randf_range(-PI,PI)
	for j in range(12):
		var a:=start+TAU*j/12.0
		var d:=Vector3(sin(a),0,cos(a))
		var ok:=true
		for k in range(1,5):
			var q:=p+d*(dist*k/4.0)
			var h:=ground(q)
			if h.is_empty() or h.normal.y<.65 or absf(h.position.y-p.y)>.49 or not game.city.contains(q):ok=false;break
			q.y=h.position.y+.09
			if not clear(q):ok=false;break
		if ok:return d
	return Vector3.ZERO
func run()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):count=int(a.trim_prefix("--count="))
		if a.begins_with("--output="):output=a.trim_prefix("--output=")
		if a.begins_with("--version="):version_name=a.trim_prefix("--version=")
	rng.seed=20261229
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while not game.ready_to_play:await process_frame
	game.smoke_test=true
	Engine.max_fps=0
	# Full world and collisions remain. Freeze distant AI/animations for isolated movement cases.
	# Re-enable a representative local crowd on every tenth case.
	game.settings.values["clockrun"]=0
	game.settings.values["autoweather"]=0
	game.settings.values["autostore"]=0
	game.settings.values["people"]=3
	game.settings.values["traffic"]=3
	game.apply_settings()
	Engine.max_fps=0
	game.atmosphere.set_process(false)
	game.hud.set_process(false)
	game.traffic.set_process(false)
	for p in game.pedestrians:p.set_physics_process(false);p.set_density(false)
	for c in game.cars:c.set_physics_process(false)
	await tick(3)
	var car_list:Array=[]
	for c in game.cars:
		if c.parked and c.available:car_list.append({"car":c,"p":c.position,"yaw":c.rotation.y})
	for i in range(count):
		var ai:int=i%game.city.public_anchors.size()
		var a:Dictionary=game.city.public_anchors[ai]
		var row:Dictionary={"id":i+1,"street":a.name,"issues":[],"distance_m":0.0,"expected_m":0.0,"mode":"walk","crowd":i%10==0}
		anchors[a.name]=int(anchors.get(a.name,0))+1
		game.visit_street(ai)
		game.hud.message_time=0
		game.player.sprint=false
		game.player.jump_requested=false
		if version_name=="V8":game.player.set("stamina",100.0);game.player.set("exhausted",false)
		game.player.velocity=Vector3.ZERO
		game.player.move_input=Vector2.ZERO
		var p:Vector3=game.player.position
		if not game.city.contains(p):record(row,"anchor_outside")
		if not clear(p,1|4|8,[game.player.get_rid()]):record(row,"anchor_occupied")
		# Regional active NPC sample, including collision and evasion, versus isolated street tests.
		var local:Array=[]
		if row.crowd:
			dynamic_checks+=1
			for npc in game.pedestrians:
				if not npc.seated and npc.position.distance_squared_to(p)<35.0*35.0 and local.size()<6:
					npc.set_density(true);npc.set_physics_process(true);local.append(npc)
		var running:bool=i%4==0
		row.mode="run" if running else "walk"
		var expected:=1.15 if running else .65
		row.expected_m=expected
		var d:=direction_at(p,3.8 if running else 2.0)
		if d==Vector3.ZERO:
			record(row,"no_clear_exit","No sampled capsule-clear direction of required length")
			d=direction_at(p,.8)
		if d!=Vector3.ZERO:
			game.yaw=atan2(-d.x,-d.z)
			game.hud.movement=Vector2(0,-1)
			game.hud.pressed["sprint"]=running
			await tick(47)
			game.hud.movement=Vector2.ZERO
			game.hud.pressed.clear()
			var end:Vector3=game.player.position
			var planar:=Vector2(end.x-p.x,end.z-p.z).length()
			row.distance_m=snappedf(planar,.001)
			distance_sum+=planar
			if planar<expected:record(row,"movement_short","%.2f m < %.2f m"%[planar,expected])
			if not end.is_finite() or not game.city.contains(end) or end.y < -2:record(row,"invalid_position",str(end))
			var g:=ground(end)
			if g.is_empty() or end.y-g.position.y>1.0 or end.y-g.position.y<-.3:record(row,"ground_contact",str(end))
			if not clear(end,1,[game.player.get_rid()]):record(row,"solid_overlap",str(end))
			# Actual third-person camera occlusion after turning at the end of each leg.
			game.camera_mode=0
			game.camera_ready=false
			game.update_camera(1)
			game.yaw+=PI*.9
			game.update_camera(.016)
			var focus:Vector3=game.focus_position()+Vector3.UP*1.35
			var ray:=PhysicsRayQueryParameters3D.create(focus,game.camera.position,1)
			camera_hit_checks+=1
			if not game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():record(row,"camera_occlusion")
		for npc in local:npc.set_density(false);npc.set_physics_process(false)
		# Menu/input regression coverage. Pause/resume and map transitions tested across the city.
		if i%5==0:
			menu_checks+=1
			game.hud.movement=Vector2(0,-1)
			game.player.move_input=Vector2(0,-1)
			game.player.sprint=true
			game.action("pause")
			if not paused or not game.paused:record(row,"pause_state")
			if game.player.move_input!=Vector2.ZERO or game.player.sprint:record(row,"stale_player_input","Player command retained while paused")
			game.action("settings")
			game.action("tab:%d"%(i/5%5))
			game.action("map")
			game.action("map")
			if game.hud.settings_open or game.hud.streets_open:record(row,"stale_menu","Submenu survives closing map")
			if game.map_open:record(row,"map_state")
			if version_name=="V9":
				if not paused or not game.paused:record(row,"map_return_context")
				game.action("pause")
			elif paused:record(row,"map_state")
		# Multitouch and duplicate action hold, using game HUD functions rather than mocking the state.
		if i%8==0:
			game.hud.center=Vector2(120,600)
			game.hud.button_regions={"sprint":Rect2(1090,530,110,110)}
			game.hud.start_touch(10,Vector2(120,544));game.hud.start_touch(11,Vector2(1150,585));game.hud.start_touch(12,Vector2(1150,585))
			game.hud.end_touch(11)
			if not game.hud.button_held("sprint") or game.hud.movement.length()<.8:record(row,"multitouch")
			game.hud.end_touch(12);game.hud.end_touch(10)
			if game.hud.button_held("sprint") or game.hud.movement!=Vector2.ZERO:record(row,"touch_release")
		if i%25==0:
			settings_checks+=1
			var old:int=game.cfg("traffic")
			game.action("setting:traffic:-9")
			var moving:=0
			for c in game.cars:
				if not c.parked and c.visible:moving+=1
			if moving!=0:record(row,"traffic_setting",str(moving))
			game.settings.values["traffic"]=old
			game.apply_settings()
			Engine.max_fps=0
			for npc in game.pedestrians:npc.set_density(false)
		# Check car enter, pause while throttle held, stop/exit, and state reset using parked car instances.
		if i%20==0 and not car_list.is_empty():
			car_checks+=1
			var entry:Dictionary=car_list[(i/20)%car_list.size()]
			var car:Node=entry.car
			car.position=entry.p;car.rotation.y=entry.yaw;car.speed=0;car.velocity=Vector3.ZERO;car.lateral=Vector3.ZERO
			game.player.position=car.position+Vector3(2.0,0,0).rotated(Vector3.UP,car.rotation.y)
			await tick(1)
			game.enter_vehicle(car)
			if game.current_car!=car:record(row,"vehicle_enter")
			else:
				car.set_physics_process(true)
				game.hud.pressed["accelerate"]=true
				await tick(18)
				game.action("pause")
				if car.throttle>.01 or car.brake>.01 or absf(car.steer)>.01:record(row,"stale_car_input","Vehicle control remains pressed while paused")
				game.action("pause")
				car.speed=0;car.velocity=Vector3.ZERO
				car.set_physics_process(false)
				await tick(2)
				if not game.exit_vehicle():record(row,"vehicle_exit_blocked")
				else:
					if not clear(game.player.position,1|4|8,[game.player.get_rid()]):record(row,"vehicle_exit_overlap")
					if car.lateral.length()>.05:record(row,"vehicle_exit_drift",str(car.lateral.length()))
			game.visit_street(ai)
			car.position=entry.p;car.rotation.y=entry.yaw;car.velocity=Vector3.ZERO;car.lateral=Vector3.ZERO;car.speed=0
		rows.append(row)
		if (i+1)%100==0:print("WALKTHROUGH ",version_name," ",i+1,"/",count," issues=",counts," m=",roundi(distance_sum))
	var result:Dictionary={"version":version_name,"seed":rng.seed,"cases":rows.size(),"unique_streets":anchors.size(),"street_counts":anchors,"issues":counts,"examples":samples,"rows":rows,"physics_frames":physics_frames,"distance_m":snappedf(distance_sum,.1),"dynamic_cases":dynamic_checks,"camera_checks":camera_hit_checks,"vehicle_checks":car_checks,"menu_checks":menu_checks,"settings_checks":settings_checks,"failed_cases":rows.filter(func(r):return not r.issues.is_empty()).size()}
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "));file.close()
	print("WALKTHROUGH DONE ",rows.size()," cases ",counts," distance ",distance_sum," physics frames ",physics_frames)
	quit()
