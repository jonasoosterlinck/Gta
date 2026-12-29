extends SceneTree
## Isolated test data only. This test never runs on a player's device.
func _initialize()->void:call_deferred("run")
func ticks(n:int)->void:
	for _i in range(n):await physics_frame
func has_property(obj:Object,name:String)->bool:
	for p in obj.get_property_list():
		if p.name==name:return true
	return false
func run()->void:
	var game:Node=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while not game.ready_to_play:await process_frame
	game.smoke_test=true
	Engine.max_fps=0
	game.settings.values["autostore"]=0
	for npc in game.pedestrians:npc.set_density(false);npc.set_physics_process(false)
	for car in game.cars:car.set_physics_process(false)
	assert(not has_property(game.player,"stamina"))
	assert(not has_property(game.cars[0],"fuel"))
	assert(not ResourceLoader.exists("res://scripts/interiors.gd"))
	assert(game.city.public_anchors.size()==73)
	# Explicitly verify camera/map hierarchy and control release.
	game.action("map");assert(game.map_open and paused)
	game.action("map");assert(not game.map_open and not paused)
	game.action("pause");game.action("settings");game.action("map");game.action("map")
	assert(game.paused and paused and not game.hud.settings_open)
	game.action("pause");assert(not game.paused and not paused)
	game.hud.pressed["sprint"]=true;game.player.sprint=true;game.player.move_input=Vector2(0,-1)
	game.clear_controls();assert(not game.player.sprint and game.player.move_input==Vector2.ZERO and not game.hud.button_held("sprint"))
	# V8 progress migration: obsolete values must be ignored, health and world state retained.
	var p:Vector3=game.city.spawn
	var legacy:Dictionary={"version":8,"position":[p.x,p.y,p.z],"yaw":1.3,"heading":1.3,"clock":18.3,"weather":1,"quality":1,"vehicle":-1,"stamina":0,"visited":["cafe"],"vehicle_stats":[[67,0]]}
	DirAccess.remove_absolute(game.SAVE_PATH)
	var f:=FileAccess.open(game.LEGACY_SAVE_PATH,FileAccess.WRITE);f.store_string(JSON.stringify(legacy));f.close()
	game.load_progress()
	assert(is_equal_approx(game.cars[0].health,67.0))
	assert(is_equal_approx(game.atmosphere.clock,18.3))
	assert(game.atmosphere.weather==1 and game.quality==1)
	assert(game.city.contains(game.player.position))
	assert(game.player.position.distance_to(p)<2.0)
	game.smoke_test=false
	assert(game.save_progress())
	var data=JSON.parse_string(FileAccess.get_file_as_string(game.SAVE_PATH))
	assert(data.version==9 and not data.has("stamina") and not data.has("visited") and not data.has("actions_done"))
	assert(data.vehicle_stats[0]==67)
	# Damaged progress must not crash or teleport the player to impossible coordinates.
	f=FileAccess.open(game.SAVE_PATH,FileAccess.WRITE);f.store_string('{"version":9,"position":["invalid",null,{}],"vehicle_stats":{}}');f.close()
	var before:Vector3=game.player.position
	game.load_progress();assert(game.player.position==before)
	game.smoke_test=true
	# Occupied arrival target must resolve to another safe spot, not overlap a blocking body.
	var a:Dictionary=game.city.public_anchors[0]
	var blocker:=StaticBody3D.new();blocker.collision_layer=4
	var col:=CollisionShape3D.new();var sh:=BoxShape3D.new();sh.size=Vector3(1.2,2.0,1.2);col.shape=sh;col.position.y=1.0;blocker.add_child(col)
	game.add_child(blocker);blocker.position=a.p
	await ticks(2)
	var alternative:Dictionary=game.city.safe_walk_position(a.p,a.alternatives,[game.player.get_rid()])
	assert(not alternative.is_empty() and alternative.p.distance_to(a.p)>.65)
	game.visit_street(0);assert(game.player.position.distance_to(a.p)>.65)
	blocker.queue_free()
	await ticks(2)
	DirAccess.remove_absolute(game.SAVE_PATH);DirAccess.remove_absolute(game.LEGACY_SAVE_PATH)
	print("V9 REGRESSION PASS: outdoor-only, unrestricted sprint/drive, menu hierarchy, touch release, V8 migration, malformed save, occupied location fallback")
	quit()
