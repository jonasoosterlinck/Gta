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
	assert(city.chunk_count==400 and city.playable_area==4000000)
	assert(city.building_count>=10000)
	assert(city.map_size==2000)
	assert(city.contains(Vector3(-899,0,-1049)))
	assert(not city.contains(Vector3(-901,0,-1051)))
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
	quit(0)
