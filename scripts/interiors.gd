extends Node3D
## Interior instances are separate spaces, reached from a marked real building facade.
const G=preload("res://scripts/geometry.gd")
const M=preload("res://scripts/materials.gd")
var game:Node
var locations:Array[Dictionary]=[]
var active_index:=-1
var visited:Array[String]=[]
var actions_done:=0
var outfit:=0
var transition:=0.0
const WOOD=Color("#855c3e")
const DARK=Color("#333b3d")
const STONE=Color("#c6bba8")
const DATA=[
	{"id":"cafe","name":"Café De Klok","type":"Café","color":"#b77a48","route":0,"action":"Koffie drinken"},
	{"id":"shop","name":"Buurtwinkel","type":"Winkel","color":"#53836e","route":18,"action":"Neem een snack"},
	{"id":"wardrobe","name":"Atelier 9300","type":"Kledingwinkel","color":"#687a9e","route":19,"action":"Andere outfit"},
	{"id":"garage","name":"Garage Centrum","type":"Werkplaats","color":"#a65c44","route":26,"action":"Voertuig herstellen"},
	{"id":"home","name":"Appartement Centrum","type":"Appartement","color":"#a08b65","route":6,"action":"Rusten • 4 uur"},
	{"id":"station","name":"Stationslounge","type":"Wachtruimte","color":"#57839a","route":9,"action":"Wacht 30 minuten"}
]
func setup(g:Node)->void:
	game=g
	for i in DATA.size():
		var entry:Dictionary=DATA[i].duplicate()
		var result:=find_door(int(entry.route),i)
		if result.is_empty():continue
		entry.merge(result)
		entry["room_origin"]=Vector3(1100+i*45,15,0)
		var room:=build_room(entry)
		entry["room"]=room
		room.visible=false
		entry["spawn"]=entry.room_origin+Vector3(0,.1,4.0)
		entry["exit"]=entry.room_origin+Vector3(0,.1,5.25)
		entry["counter"]=entry.room_origin+Vector3(0,.1,-3.0)
		locations.append(entry)
		build_entrance(entry)
	print("V7 INTERIORS: ",locations.size()," facade-matched rooms")

func find_door(route_id:int,index:int)->Dictionary:
	# Raycast away from validated pedestrian routes, never place a portal in a road/wall.
	var routes:Array=game.city.pedestrian_routes
	var state:=get_world_3d().direct_space_state
	var order:Array=[route_id]
	if route_id<7:
		for n in range(7):
			if n!=route_id:order.append(n)
	for n in range(7,routes.size()):
		if n!=route_id:order.append(n)
	for rid in order:
		if rid>=routes.size():continue
		var route:Array=routes[rid]
		var step:=maxi(1,floori(route.size()/18.0))
		for q_i in range(0,route.size(),step):
			var q:Vector3=route[q_i]
			for a in range(16):
				var angle:=TAU*float(a)/16+float(index)*.11
				var direction:=Vector3(sin(angle),0,cos(angle))
				var from:=q+Vector3.UP*.95
				var ray:=PhysicsRayQueryParameters3D.create(from,from+direction*(42.0 if rid<7 else 17.0),1)
				var hit:=state.intersect_ray(ray)
				if hit.is_empty() or absf(hit.normal.y)>.25 or hit.position.distance_to(from)<1.9:continue
				# Reject lamps, garden walls, terrace obstacles and railings: only imported
				# geographic geometry with continuous wall at door-head height may host an entry.
				if not "Tile_" in str(hit.collider.get_path()):continue
				var high:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*1.65,hit.position+direction*.60+Vector3.UP*1.65,1)
				var high_hit:=state.intersect_ray(high)
				if high_hit.is_empty() or not "Tile_" in str(high_hit.collider.get_path()) or high_hit.position.distance_to(hit.position+Vector3.UP*1.65)>1.2:continue
				if rid<7 and hit.position.distance_to(Vector3(-50,8.8,-23))<11:continue
				var normal:=Vector3(hit.normal.x,0,hit.normal.z).normalized()
				var marker:Vector3=hit.position+normal*1.35
				marker.y=game.city.ground_at(Vector3(marker.x,q.y,marker.z))
				if not game.city.contains(marker) or absf(marker.y-q.y)>1.2:continue
				if rid<7 and marker.distance_to(game.city.spawn)>85:continue
				var facade_top:=Vector3(hit.position.x,marker.y+2.55,hit.position.z)
				var top_ray:=PhysicsRayQueryParameters3D.create(marker+Vector3.UP*2.55,facade_top-normal*.4,1)
				var top_hit:=state.intersect_ray(top_ray)
				if top_hit.is_empty() or not "Tile_" in str(top_hit.collider.get_path()):continue
				var tangent:=Vector3(normal.z,0,-normal.x)
				var wide:=true
				for sign_ in [-1,1]:
					var side:Vector3=tangent*.65*float(sign_)
					var side_ray:=PhysicsRayQueryParameters3D.create(marker+side+Vector3.UP*1.55,Vector3(hit.position.x,marker.y+1.55,hit.position.z)+side-normal*.45,1)
					var side_hit:=state.intersect_ray(side_ray)
					if side_hit.is_empty() or not "Tile_" in str(side_hit.collider.get_path()):wide=false
				if not wide:continue
				var close:=false
				for e in locations:
					if e.outside.distance_to(marker)<12:close=true
				if close:continue
				var shape:=CapsuleShape3D.new()
				shape.radius=.36
				shape.height=1.8
				var test:=PhysicsShapeQueryParameters3D.new()
				test.shape=shape
				test.transform=Transform3D(Basis.IDENTITY,marker+Vector3.UP*.94)
				test.collision_mask=1|4
				if not state.intersect_shape(test,1).is_empty():continue
				var facade:Vector3=hit.position+normal*.055
				facade.y=marker.y
				return {"outside":marker,"facade":facade,"yaw":atan2(normal.x,normal.z),"street":game.city.street_name(marker)}
	return {}

func place_sign(parent:Node3D,p:Vector3,s:String,color:Color=Color.WHITE,large:float=.008)->Label3D:
	var l:=Label3D.new()
	l.text=s
	l.font_size=42
	l.pixel_size=large
	l.modulate=color
	l.outline_size=5
	l.no_depth_test=false
	l.position=p
	parent.add_child(l)
	return l

func build_entrance(e:Dictionary)->void:
	var door:=Node3D.new()
	add_child(door)
	door.position=e.facade
	door.rotation.y=e.yaw
	var color:=Color(e.color)
	G.mesh_box(door,Vector3(0,1.14,.04),Vector3(1.34,2.28,.075),DARK)
	G.mesh_box(door,Vector3(0,1.15,.095),Vector3(1.15,2.1,.04),color.darkened(.25))
	G.mesh_box(door,Vector3(0,1.57,.125),Vector3(.88,.96,.035),Color("#49626a")).material_override=M.surface("glass",Color("#58747b"),false)
	for xx in [-.67,.67]:G.mesh_box(door,Vector3(xx,1.15,.11),Vector3(.10,2.37,.13),STONE)
	G.mesh_box(door,Vector3(0,2.34,.1),Vector3(1.54,.18,.18),STONE)
	G.mesh_box(door,Vector3(.43,1.03,.18),Vector3(.055,.18,.065),Color("#d3ba85"))
	G.mesh_box(door,Vector3(0,2.68,.23),Vector3(2.4,.42,.23),color)
	place_sign(door,Vector3(0,2.68,.37),e.name,Color("#fff6e4"),.0055)
	if e.id in ["cafe","shop","wardrobe"]:
		# Canvas awning, narrow horizontal frame and metal struts.
		var awning:=G.mesh_box(door,Vector3(0,2.38,.68),Vector3(2.42,.12,1.12),color,Vector3(-.14,0,0))
		awning.material_override=M.surface("fabric",color,false)
		G.mesh_box(door,Vector3(0,2.20,1.18),Vector3(2.42,.23,.05),color.darkened(.13))
		for sx in [-1,1]:
			G.mesh_box(door,Vector3(sx*1.12,2.26,.62),Vector3(.06,.06,1.09),DARK)
	var marker:=Node3D.new()
	add_child(marker)
	marker.position=e.outside+Vector3.UP*.025
	var disk:=G.mesh_cylinder(marker,Vector3.ZERO,.71,.025,color,Vector3.ZERO,32)
	disk.material_override=M.surface("light",color,false)
	var l:=place_sign(marker,Vector3(0,.25,0),"IN",Color("#faf1d5"),.006)
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED

func block(room:Node3D,p:Vector3,s:Vector3,c:Color,kind:String="plain",collision:=false)->MeshInstance3D:
	var mesh:=G.mesh_box(room,p,s,c)
	mesh.material_override=M.surface(kind,c,false)
	if collision:
		var b:=StaticBody3D.new()
		b.collision_layer=1
		b.collision_mask=0
		var cs:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=s
		cs.shape=shape
		b.add_child(cs)
		room.add_child(b)
		b.position=p
	return mesh

func table(room:Node3D,p:Vector3,s:=Vector2(1.2,.9))->void:
	block(room,p+Vector3.UP*.76,Vector3(s.x,.12,s.y),WOOD,"wood",true)
	for x in [-1,1]:
		for z in [-1,1]:
			block(room,p+Vector3(x*(s.x*.38),.36,z*(s.y*.36)),Vector3(.08,.72,.08),DARK,"metal")
func seat(room:Node3D,p:Vector3,c:Color)->void:
	block(room,p+Vector3.UP*.45,Vector3(.68,.16,.68),c,"fabric",true)
	block(room,p+Vector3(0,.8,-.27),Vector3(.68,.58,.14),c,"fabric")
	for x in [-1,1]:
		block(room,p+Vector3(x*.25,.2,0),Vector3(.08,.4,.45),DARK)
func shelf(room:Node3D,p:Vector3,w:float,c:Color)->void:
	block(room,p+Vector3.UP*1.15,Vector3(w,2.3,.12),DARK,"wood",true)
	for i in range(4):
		block(room,p+Vector3(0,.23+i*.51,.25),Vector3(w,.055,.55),WOOD,"wood")
		for j in range(7):
			var xx:float=(float(j)-3.0)*w/8.0
			block(room,p+Vector3(xx,.37+i*.51,.28),Vector3(w/10,.24,.22),c.lightened(float((j+i)%4)*.11))
func build_room(e:Dictionary)->Node3D:
	var root:=Node3D.new()
	add_child(root)
	root.position=e.room_origin
	var c:=Color(e.color)
	var floor_kind:="wood" if e.id in ["cafe","home","wardrobe"] else "flagstone"
	block(root,Vector3(0,-.15,0),Vector3(12,.3,12),Color("#a69c88"),floor_kind,true)
	block(root,Vector3(0,3.8,0),Vector3(12,.30,12),Color("#c5c2b9"),"plain",true)
	block(root,Vector3(-6,1.8,0),Vector3(.25,3.6,12),STONE,"limestone",true)
	block(root,Vector3(6,1.8,0),Vector3(.25,3.6,12),STONE,"limestone",true)
	block(root,Vector3(0,1.8,-6),Vector3(12,3.6,.25),c.darkened(.15),"plain",true)
	block(root,Vector3(0,1.8,6),Vector3(12,3.6,.25),STONE,"plain",true)
	# Wall rails, window-like inset panels and interior sign.
	for x in [-4.3,0.,4.3]:
		block(root,Vector3(x,2,-5.84),Vector3(3.0,1.75,.10),Color("#36454e"),"glass")
		for i in [-1,0,1]:block(root,Vector3(x+float(i),2,-5.76),Vector3(.045,1.75,.08),WOOD,"wood")
	for x in [-5.0,0.,5.0]:
		var light_mesh:=block(root,Vector3(x,3.58,-.8),Vector3(1.3,.08,.28),Color("#fff0c8"),"light")
		light_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-3.6,3.6]:
		var l:=OmniLight3D.new()
		l.position=Vector3(x,3.35,0)
		l.light_color=Color("#ffe1bc")
		l.light_energy=.95
		l.omni_range=9
		l.shadow_enabled=false
		root.add_child(l)
	var header:=place_sign(root,Vector3(0,3.1,-5.69),e.name,Color("#fff1d2"),.009)
	block(root,Vector3(0,1.15,5.83),Vector3(1.5,2.3,.06),DARK)
	var exit_sign:=place_sign(root,Vector3(0,2.6,5.75),"UITGANG",Color("#ffe5a0"),.008)
	exit_sign.rotation.y=PI
	match e.id:
		"cafe":
			for x in [-3.7,3.7]:
				for z in [-.8,2.4]:
					table(root,Vector3(x,0,z))
					seat(root,Vector3(x,0,z+1.05),c)
					seat(root,Vector3(x,0,z-1.05),c)
					G.mesh_cylinder(root,Vector3(x-.25,.91,z),.075,.11,Color("#e9d9c2"))
			block(root,Vector3(0,.56,-4.25),Vector3(7,1.12,1.0),WOOD,"wood",true)
			block(root,Vector3(0,1.17,-4.25),Vector3(7.2,.10,1.18),Color("#313b3d"),"plain")
			shelf(root,Vector3(-.2,0,-5.5),6.5,c)
			block(root,Vector3(-2,1.5,-4.25),Vector3(.92,.6,.6),DARK,"metal")
		"shop":
			for x in [-3.6,3.6]:
				for z in [-1.4,1.8]:
					shelf(root,Vector3(x,0,z),2.1,c)
			block(root,Vector3(0,.55,-4.3),Vector3(4,1.1,1.1),WOOD,"wood",true)
			block(root,Vector3(.7,1.3,-4.1),Vector3(.45,.32,.14),DARK)
		"wardrobe":
			for x in [-3.8,3.8]:
				for z in [-1.8,1.6]:
					block(root,Vector3(x,1.55,z),Vector3(2.6,.065,.065),DARK,"metal")
					for i in range(7):
						block(root,Vector3(x-1.05+i*.35,1.13,z),Vector3(.24,.75,.22),c.lightened(float(i%4)*.12),"fabric")
					for s in [-1,1]:block(root,Vector3(x+s*1.2,.8,z),Vector3(.06,1.6,.06),DARK,"metal")
			block(root,Vector3(-4.65,1.65,-4.7),Vector3(1.5,2.5,.1),Color("#93a8ac"),"glass")
			table(root,Vector3(0,0,-4.2),Vector2(3.1,1.1))
		"garage":
			for x in [-3.8,3.8]:
				block(root,Vector3(x,1.4,-1.7),Vector3(.3,2.8,.4),c,"metal",true)
				block(root,Vector3(x,.3,-1.7),Vector3(2.1,.15,4.6),DARK,"metal",true)
				table(root,Vector3(x,0,2.7),Vector2(2.8,1.1))
			shelf(root,Vector3(0,0,-5.4),7.2,Color("#a3a9a4"))
			for j in range(4):G.mesh_cylinder(root,Vector3(-4.6,.19+j*.25,4.4),.48,.24,DARK)
			block(root,Vector3(0,.52,-4.0),Vector3(2.8,1.0,1.0),c,"metal",true)
		"home":
			block(root,Vector3(-3.7,.34,-2.8),Vector3(2.0,.65,2.5),WOOD,"wood",true)
			block(root,Vector3(-3.7,.75,-2.8),Vector3(1.96,.28,2.4),Color("#f0e2d2"),"fabric")
			block(root,Vector3(-3.7,.98,-3.65),Vector3(1.8,.18,.55),Color("#dad1c0"),"fabric")
			for x in [2.4,3.2,4.0]:seat(root,Vector3(x,0,-1.0),c)
			table(root,Vector3(3.1,0,.7),Vector2(1.7,.9))
			block(root,Vector3(0,.5,-4.3),Vector3(2.6,1,1.1),WOOD,"wood",true)
			shelf(root,Vector3(4,0,-5.5),2.2,c)
		"station":
			for x in [-3.2,3.2]:
				for z in [-.9,2.2]:
					for i in [-1,0,1]:seat(root,Vector3(x+i*.7,0,z),c)
			block(root,Vector3(0,.95,-4.4),Vector3(4.0,1.8,.8),DARK,"metal",true)
			place_sign(root,Vector3(0,1.55,-3.94),"AALST  |  VERTREK",Color("#f2d785"),.008)
	var marker:=G.mesh_cylinder(root,Vector3(0,.025,-3),.65,.025,c,Vector3.ZERO,32)
	marker.material_override=M.surface("light",c,false)
	place_sign(root,Vector3(0,1.25,-3.1),e.action,Color("#fff4d5"),.007).billboard=BaseMaterial3D.BILLBOARD_ENABLED
	return root

func nearest(p:Vector3)->int:
	if active_index>=0:return active_index
	var found:=-1
	var dist:=3.1
	for i in locations.size():
		var d:=p.distance_to(locations[i].outside)
		if d<dist:
			dist=d
			found=i
	return found

func hint(p:Vector3)->String:
	if active_index>=0:
		var e:Dictionary=locations[active_index]
		if p.distance_to(e.exit)<2.1:return "Buiten gaan"
		if p.distance_to(e.counter)<2.1:return e.action
		return "Loop naar de gemarkeerde plek"
	var i:=nearest(p)
	return "Binnen: "+str(locations[i].name) if i>=0 else ""

func use(p:Vector3)->bool:
	if active_index>=0:
		var e:Dictionary=locations[active_index]
		if p.distance_to(e.exit)<2.1:
			leave()
			return true
		if p.distance_to(e.counter)<2.1:
			perform_action(e)
			return true
		game.hud.notify("Loop naar de balie of de uitgang")
		return true
	var i:=nearest(p)
	if i<0:return false
	enter(i)
	return true

func enter(i:int)->void:
	if i<0 or i>=locations.size() or game.current_car!=null:return
	active_index=i
	var e:Dictionary=locations[i]
	e.room.visible=true
	game.player.position=e.spawn
	game.player.velocity=Vector3.ZERO
	game.player.model.rotation.y=0
	game.yaw=0
	game.camera_ready=false
	game.atmosphere.set_indoor(true)
	if e.id not in visited:visited.append(e.id)
	transition=.42
	game.hud.notify(e.name+" • "+e.action)

func leave()->void:
	if active_index<0:return
	var e:Dictionary=locations[active_index]
	e.room.visible=false
	active_index=-1
	game.player.position=e.outside
	game.player.velocity=Vector3.ZERO
	game.yaw=e.yaw+PI
	game.camera_ready=false
	game.atmosphere.set_indoor(false)
	transition=.42
	game.hud.notify("Terug op straat")

func perform_action(e:Dictionary)->void:
	actions_done+=1
	match e.id:
		"cafe","shop":
			game.player.stamina=100.0
			game.hud.notify("Energie volledig hersteld")
		"wardrobe":
			outfit=(outfit+1)%5
			game.player.change_outfit(outfit)
			game.hud.notify("Nieuwe outfit actief")
		"garage":
			if is_instance_valid(game.last_vehicle):
				game.last_vehicle.health=100.0
				game.last_vehicle.fuel=100.0
				game.hud.notify("Laatste voertuig hersteld en getankt")
			else:game.hud.notify("Bestuur eerst een voertuig")
		"home":
			game.player.stamina=100.0
			game.atmosphere.advance_time(4)
			game.hud.notify("Uitgerust • vier uur later")
		"station":
			game.atmosphere.advance_time(.5)
			game.hud.notify("Dertig minuten later")
	game.save_progress()

func map_position()->Vector3:
	return locations[active_index].outside if active_index>=0 else game.focus_position()
