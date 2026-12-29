extends SceneTree
# Automated collision/relocation tests on real compiled outer-city terrain.
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	# ready flag only after engine collision objects were inserted.
	var frames:=0
	while not game.ready_to_play and frames<120:
		await physics_frame
		frames+=1
	assert(game.ready_to_play,"Game initialized")
	var city=game.city
	assert(city.chunk_count==784 and city.playable_area==7840000)
	assert(city.building_count>=10000)
	assert(city.map_size==2800)
	assert(city.contains(Vector3(-899,0,-1049)))
	assert(city.contains(Vector3(-901,0,-1051)))
	assert(not city.contains(Vector3(-1301,0,-1451)))
	var outer:=0
	var tested:=0
	var failures:=0
	var names:Array=[]
	for a in city.public_anchors:
		var p:Vector3=a.p
		if p.x>=-400 and p.x<=600 and p.z>=-550 and p.z<=450:continue
		outer+=1
		if tested>=40:continue
		var safe:Dictionary=city.safe_walk_position(p,a.get("alternatives",[]),[game.player.get_rid()])
		if safe.is_empty():
			failures+=1
			continue
		game.place_player(safe.p)
		await physics_frame
		await physics_frame
		assert(game.player.position.is_finite())
		assert(city.contains(game.player.position))
		names.append(a.name);tested+=1
	print("PC WORLD TEST: outer anchors=",outer,"; tested=",tested,"; failures=",failures,"; names=",names)
	assert(outer>=50 and tested>=30 and failures==0)
	assert(game.player.animation_player.has_animation("Walk"))
	assert(game.player.animation_player.has_animation("Run"))
	assert(city.has_node("StadsparkV11") and city.has_node("GroteMarktV11"))
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world.json"))
	assert(data.park_trees.size()==818 and data.v11_market.facade_buildings==26)
	var park_good:=0
	var park_total:=0
	for route in data.park_routes:
		for idx in range(0,route.size(),maxi(1,int(route.size()/4))):
			park_total+=1
			if not city.safe_walk_position(city.v3(route[idx]),[],[game.player.get_rid()]).is_empty():park_good+=1
	print("V11 PARK ROUTE PROBES: ",park_good,"/",park_total)
	assert(park_good>=park_total*.8)
	var audit:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/v11_edge_audit.json"))
	var edge_good:=0
	var edge_total:=0
	for row in audit.rows:
		if row["return"]==null:continue
		var route_points:Array=row.coordinates
		var probes:Array=[row.exit,route_points[int(route_points.size()*.25)],route_points[int(route_points.size()*.50)],route_points[int(route_points.size()*.75)],row["return"]]
		for pt in probes:
			var p:=Vector3(float(pt[0])-126840.0,6.0,180950.0-float(pt[1]))
			var ground:Dictionary=city.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*30,p-Vector3.UP*25,1))
			edge_total+=1
			if not ground.is_empty() and ground.normal.y>.65 and absf(ground.position.y-p.y)<5.0:
				p.y=ground.position.y+.09
				if not city.safe_walk_position(p,[],[game.player.get_rid()]).is_empty():edge_good+=1
	print("V11 EDGE ROAD PROBES: ",edge_good,"/",edge_total)
	assert(edge_good>=edge_total*.8)
	quit(0)
