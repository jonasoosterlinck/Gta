extends Node3D
const G = preload("res://scripts/geometry.gd")
const M = preload("res://scripts/materials.gd")
const DARK = Color("#293d42")
var rng := RandomNumberGenerator.new()
var batches: Dictionary = {}
var primitives: Dictionary = {}
var collision_root: Node3D
var batch_root: Node3D
var car_spawns: Array[Dictionary] = []
var traffic_routes: Array = []
var pedestrian_routes: Array = []
var instance_count := 0
var chunk_count := 0
var collision_count := 0
var building_count := 0
var playable_area := 0
var map_origin:=Vector2(-400,-550)
var map_size:=1000.0
var spawn := Vector3.ZERO
var map_texture: Texture2D
var boundary := PackedVector2Array()
var landmarks: Array = []
var streets: Array = []
var detail_nodes: Array[GeometryInstance3D] = []
var lamp_positions: Array[Vector3] = []
var wet_materials: Dictionary = {}
var window_materials: Dictionary = {}
var hd_surfaces:Dictionary={}
var street_profiles:Array=[]
var profile_by_name:Dictionary={}
var public_anchors:Array=[]
var v8_routes:Array=[]
var heritage:Array=[]
var connected_area:=0
var last_night := -1.0
var terrace_positions: Array[Vector3] = []
var last_wetness := -1.0

func v3(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

func build() -> void:
	rng.seed = 20261229
	batch_root = Node3D.new()
	batch_root.name = "InstancedScenery"
	add_child(batch_root)
	collision_root = Node3D.new()
	collision_root.name = "Collision"
	add_child(collision_root)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	primitives["box"] = box
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 20
	primitives["cylinder"] = cylinder
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 12
	primitives["cone"] = cone
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 8
	primitives["tree"] = sphere
	primitives["roof"] = G.roof_mesh()
	var disk := CylinderMesh.new()
	disk.top_radius=0.5
	disk.bottom_radius=0.5
	disk.height=1.0
	disk.radial_segments=40
	primitives["disk"]=disk

	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world.json"))
	spawn=v3(data.spawn)
	street_profiles=data.get("v8_profiles",[])
	heritage=data.get("v8_heritage",[])
	connected_area=int(data.get("v8_connected_m2",0))
	for e in street_profiles:profile_by_name[e.name]=int(e.id)
	for e in data.get("v8_routes",[]):
		var points:Array=[]
		for q in e.points:points.append(v3(q))
		if points.size()>3:v8_routes.append(points)
	building_count=int(data.building_count)
	playable_area=int(data.playable_area)
	var mo:Array=data.get("map_origin",[-400,-550])
	map_origin=Vector2(mo[0],mo[1])
	map_size=float(data.get("map_size",1000))
	map_texture=load("res://assets/world/map.png")
	for a in data.boundary: boundary.append(Vector2(a[0],a[1]))
	for a in data.landmarks: landmarks.append({"name":a.name,"p":v3(a.p)})
	for a in data.streets:
		var points:=PackedVector2Array()
		for q in a.p: points.append(Vector2(q[0],q[1]))
		streets.append({"name":a.name,"p":points})
	for a in data.parking:
		car_spawns.append({"p":v3(a.p)+Vector3.UP*0.16,"yaw":float(a.yaw),"street":a.street})
	for key in ["traffic_routes","pedestrian_routes"]:
		for a in data[key]:
			var points:Array=[]
			for q in a.points: points.append(v3(q)+Vector3.UP*0.15)
			if points.size()>1:
				if key=="traffic_routes": traffic_routes.append(points)
				else: pedestrian_routes.append(points)
	var min_x:=roundi((map_origin.x+400.0)/100.0)
	var min_z:=roundi((450.0-map_origin.y-map_size)/100.0)
	var tiles:=roundi(map_size/100.0)
	for x in range(min_x,min_x+tiles):
		for z in range(min_z,min_z+tiles):
			var path:="res://assets/world/chunk_%02d_%02d.glb"%[x,z]
			if not ResourceLoader.exists(path): continue
			var tile:Node3D=load(path).instantiate()
			tile.position=Vector3(x*100-400,0,450-z*100)
			tile.name="Tile_%d_%d"%[x,z]
			add_child(tile)
			chunk_count+=1
			inspect_tile(tile)
	for spec in [["res://assets/world/v11_park.glb","StadsparkV11"],["res://assets/world/v11_market.glb","GroteMarktV11"]]:
		if ResourceLoader.exists(spec[0]):
			var addition:Node3D=load(spec[0]).instantiate()
			addition.name=spec[1]
			add_child(addition)
			inspect_tile(addition)
	if data.has("v11_park"):
		build_park(data)
	for a in data.trees:
		var pos:=v3(a)
		if contains(pos): tree(pos,float(a[3]))
		else: tree_background(pos,float(a[3]))
	for a in data.lamps:
		var pos:=v3(a)
		if contains(pos):
			lamp_positions.append(pos)
			streetlamp(pos)
	for a in data.get("pc_lamps",[]):
		var pos:=v3(a)
		if contains(pos):
			lamp_positions.append(pos)
			streetlamp(pos)
	for a in data.get("pc_props",[]):
		var pos:=v3(a)
		if contains(pos):
			piece("cylinder",pos+Vector3.UP*.48,Vector3(.09,.96,.09),Color("#343c40"),0,"metal")
			piece("cylinder",pos+Vector3.UP*.94,Vector3(.13,.08,.13),Color("#69757b"),0,"metal")
	for a in data.terraces:
		terrrace_detail(v3(a),int(a[3]))
	for a in data.banks:
		var p:=v3(a[0])
		var q:=v3(a[1])
		if contains(p): railing(p,q)
	for i in boundary.size():
		var a:=boundary[i]
		var b:=boundary[(i+1)%boundary.size()]
		var mid:=(a+b)*0.5
		solid(Vector3(mid.x,17,mid.y),Vector3(a.distance_to(b)+0.4,44,0.42),atan2(-(b-a).y,(b-a).x))
	flush()
	print("V11 GEO: %d tiles, %d collision bodies, %d building outlines, %d prop instances, %d m2"%[chunk_count,collision_count,building_count,instance_count,playable_area])

func build_park(data:Dictionary)->void:
	for a in data.get("park_trees",[]):
		var pos:=v3(a)
		tree(pos,float(a[3]))
	for a in data.get("park_reeds",[]):
		var pos:=v3(a)
		for i in range(5):
			var off:=Vector3(cos(i*1.3)*.22,0,sin(i*1.3)*.22)
			piece("cone",pos+off+Vector3.UP*float(a[3])*.5,Vector3(.09,float(a[3]),.10),Color("#65733c"),i*1.3,"foliage")
	for a in data.get("park_benches",[]):
		bench(v3(a),float(a[3]))
		solid(v3(a)+Vector3.UP*.43,Vector3(2.25,.84,.55),float(a[3]))
	for a in data.get("park_lamps",[]):
		var pos:=v3(a)
		lamp_positions.append(pos)
		streetlamp(pos)
	# Prevent walking directly over deep water; physics follows the real shoreline.
	for ring in data.get("park_water_boundaries",[]):
		for i in range(ring.size()):
			var a:=v3(ring[i])
			var b:=v3(ring[(i+1)%ring.size()])
			var d:=b-a
			var length_:=Vector2(d.x,d.z).length()
			if length_>.12:
				solid((a+b)*.5+Vector3.UP*.50,Vector3(length_+.18,1.30,.16),atan2(-d.z,d.x))
	var play:=v3(data.park_playground)
	var steel:=Color("#758a8a")
	var wood:=Color("#9a5c35")
	# Original playground equipment: swing, climbing tower and slide.
	for x in [-3.5,3.5]:
		for z in [-1.25,1.25]:
			var bottom:=play+Vector3(x,0,z)
			var top:=play+Vector3(x,3.10,0)
			var d:=top-bottom
			piece_basis("cylinder",(bottom+top)*.5,Vector3(.13,d.length(),.13),steel,Basis(Quaternion(Vector3.UP,d.normalized())),"metal")
	box(play+Vector3.UP*3.1,Vector3(7.2,.15,.15),steel,0,"metal")
	for x in [-1.5,1.5]:
		for side in [-.28,.28]:
			piece("cylinder",play+Vector3(x+side,1.90,0),Vector3(.035,2.38,.035),steel,0,"metal")
		box(play+Vector3(x,.69,0),Vector3(.68,.11,.44),wood,0,"wood")
	var tower:=play+Vector3(6,0,4)
	for x in [-.85,.85]:
		for z in [-.85,.85]:
			box(tower+Vector3(x,1.55,z),Vector3(.15,3.1,.15),wood,0,"wood")
	box(tower+Vector3.UP*1.5,Vector3(1.95,.18,1.95),wood,0,"wood")
	piece("roof",tower+Vector3.UP*3.18,Vector3(2.2,.85,2.2),Color("#46745b"),0,"wood")
	var slide_start:=tower+Vector3(0,1.49,.95)
	var slide_end:=tower+Vector3(0,.15,3.8)
	var axis:=slide_end-slide_start
	piece_basis("box",(slide_start+slide_end)*.5,Vector3(.78,axis.length(),.12),Color("#b7c3ca"),Basis(Quaternion(Vector3.UP,axis.normalized())),"metal")
	solid(tower+Vector3.UP*.8,Vector3(1.95,1.6,1.95))

func inspect_tile(n:Node) -> void:
	if n is StaticBody3D:
		n.collision_layer=1
		n.collision_mask=0
		collision_count+=1
	elif n is MeshInstance3D:
		if n.mesh!=null:
			for i in n.mesh.get_surface_count():
				var mat:Material=n.mesh.surface_get_material(i)
				if mat is StandardMaterial3D:
					var ident:=str(mat.resource_name)
					if ident.begins_with("street_") and "__" in ident:
						var parts:=ident.split("__")
						var id:=int(parts[0].trim_prefix("street_"))
						var key:=str(parts[1])
						var slots:Dictionary=preload("res://scripts/street_hd.gd").SLOTS
						if slots.has(key):
							if not hd_surfaces.has(id):hd_surfaces[id]=[]
							hd_surfaces[id].append({"node":n,"surface":i,"base":mat,"label":key,"slot":slots[key]})
				if mat is StandardMaterial3D and ("window_dark" in str(mat.resource_name).to_lower() or "shop_glass" in str(mat.resource_name).to_lower()):
					window_materials[mat]=true
				if mat is StandardMaterial3D and (("cobble" in str(mat.resource_name).to_lower()) or ("asphalt" in str(mat.resource_name).to_lower()) or ("terrain" in str(mat.resource_name).to_lower()) or ("sidewalk" in str(mat.resource_name).to_lower()) or ("plaza" in str(mat.resource_name).to_lower()) or ("shared" in str(mat.resource_name).to_lower())):
					wet_materials[mat]=mat.roughness
		if "ollision" in str(n.name):
			n.create_trimesh_collision()
			n.visible=false
		elif "etails" in str(n.name):
			detail_nodes.append(n)
			n.visibility_range_end=310
			n.visibility_range_end_margin=15
	for c in n.get_children(): inspect_tile(c)

func contains(p:Vector3)->bool:
	return Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),boundary)

func ground_at(p:Vector3)->float:
	var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,p.y+2.5,p.z),Vector3(p.x,p.y-8,p.z),1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y+0.07 if not hit.is_empty() else p.y

func street_name(p:Vector3)->String:
	var q:=Vector2(p.x,p.z)
	for a in landmarks:
		if a.name=="Grote Markt" and q.distance_to(Vector2(a.p.x,a.p.z))<40: return a.name
	var best:="Aalst Centrum"
	var dist:=INF
	for a in streets:
		var points:PackedVector2Array=a.p
		for i in range(points.size()-1):
			var d:=q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q,points[i],points[i+1]))
			if d<dist:
				dist=d
				best=a.name
	return best

func street_id(p:Vector3)->int:
	return int(profile_by_name.get(street_name(p),0))

func validate_public_anchors()->void:
	public_anchors.clear()
	var state:=get_world_3d().direct_space_state
	var shape:=CapsuleShape3D.new()
	shape.radius=.29
	shape.height=1.72
	for row in street_profiles:
		if row.status!="connected":continue
		var candidates:Array=[row.anchor]+row.alternatives
		for a in candidates:
			if not a is Array:continue
			var pos:=v3(a)
			var ground:=state.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*2.7,pos-Vector3.UP*3.0,1))
			if ground.is_empty() or ground.normal.y<.65 or absf(ground.position.y-pos.y)>1.65:continue
			pos.y=ground.position.y+.09
			var query:=PhysicsShapeQueryParameters3D.new()
			query.shape=shape
			query.transform=Transform3D(Basis.IDENTITY,pos+Vector3.UP*.94)
			query.collision_mask=1|4
			if not state.intersect_shape(query,1).is_empty():continue
			public_anchors.append({"name":row.name,"p":pos,"id":int(row.id),"buildings":int(row.building_parts),"alternatives":row.alternatives})
			print("V8 REACH ",row.name," ",pos)
			break
	print("V8 RUNTIME ANCHORS ",public_anchors.size(),"/",street_profiles.filter(func(e):return e.status=="connected").size(),"; HD groups ",hd_surfaces.size())
	
## Validate ground AND dynamic capsule clearance immediately before a relocation.
func clear_walk_position(origin:Vector3,excluded:Array=[])->Dictionary:
	if not origin.is_finite() or not contains(origin):return {}
	var state:=get_world_3d().direct_space_state
	var h:=state.intersect_ray(PhysicsRayQueryParameters3D.create(origin+Vector3.UP*2.0,origin-Vector3.UP*2.5,1))
	if h.is_empty() or h.normal.y<.67 or absf(h.position.y-origin.y)>1.65:return {}
	var p:Vector3=h.position+Vector3.UP*.085
	var shape:=CapsuleShape3D.new()
	shape.radius=.30
	shape.height=1.74
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=shape
	q.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.92)
	q.collision_mask=1|4|8
	var ignore:Array[RID]=[]
	ignore.assign(excluded)
	q.exclude=ignore
	if not state.intersect_shape(q,1).is_empty():return {}
	return {"p":p}

func safe_walk_position(origin:Vector3,alternatives:Array=[],excluded:Array=[])->Dictionary:
	var result:=clear_walk_position(origin,excluded)
	if not result.is_empty():return result
	for v in alternatives:
		if not v is Array or v.size()!=3:continue
		result=clear_walk_position(v3(v),excluded)
		if not result.is_empty():return result
	for radius in [1.0,2.0,3.0,4.0,5.5]:
		for i in range(8):
			var a:=TAU*i/8.0
			result=clear_walk_position(origin+Vector3(cos(a)*radius,0,sin(a)*radius),excluded)
			if not result.is_empty():return result
	return {}

func tree_background(p:Vector3,h:float)->void:
	piece("cylinder",p+Vector3.UP*h*0.30,Vector3(0.25,h*0.6,0.25),Color("#6c5744"),0,"bark")
	for i in range(4):
		var angle:=TAU*i/4.0
		piece("tree",p+Vector3(cos(angle)*h*0.13,h*0.76,sin(angle)*h*0.13),Vector3(h*0.42,h*0.45,h*0.42),Color("#668344"),angle,"foliage")

func railing(p:Vector3,q:Vector3)->void:
	var d:=q-p
	if d.length()<0.35 or absf(d.y)>0.8: return
	var yaw_:=atan2(-d.z,d.x)
	var mid:=(p+q)*0.5
	var length_:=Vector2(d.x,d.z).length()
	var iron:=Color("#484c48")
	for y in [0.20,0.62,1.08]:
		box(mid+Vector3.UP*y,Vector3(length_,0.065,0.07),iron,yaw_,"metal")
	for j in range(ceili(length_/1.4)):
		var pos:=p.lerp(q,float(j)/maxf(1,ceili(length_/1.4)))
		box(pos+Vector3.UP*0.55,Vector3(0.07,1.12,0.07),iron,0,"metal")
	solid(mid+Vector3.UP*0.5,Vector3(length_,1.09,0.12),yaw_)

func piece(kind: String, p: Vector3, s: Vector3, color: Color, yaw: float = 0.0, surface_: String = "") -> void:
	piece_basis(kind,p,s,color,Basis(Vector3.UP,yaw),surface_)

func piece_basis(kind: String,p: Vector3,s: Vector3,color: Color,rotation_: Basis,surface_: String = "") -> void:
	var surface := surface_ if surface_!="" else ("slate" if kind=="roof" else "plain")
	var cell := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	var lod := 2 if maxf(s.x,maxf(s.y,s.z))<0.85 else (1 if maxf(s.x,maxf(s.y,s.z))<3.6 else 0)
	var key := "%s:%s:%d:%d:%d" % [kind,surface,cell.x,cell.y,lod]
	if not batches.has(key):
		batches[key] = {"kind":kind,"surface":surface,"origin":Vector3((cell.x+0.5)*64,0,(cell.y+0.5)*64),"lod":lod,"transforms":[],"colors":[]}
	var b: Dictionary = batches[key]
	b.transforms.append(Transform3D(rotation_ * Basis.from_scale(s),p))
	b.colors.append(color)
	instance_count += 1

func box(p: Vector3, s: Vector3, c: Color, yaw: float = 0.0, surface_: String = "") -> void:
	piece("box",p,s,c,yaw,surface_)

func solid(p: Vector3,s: Vector3,yaw: float = 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cube := BoxShape3D.new()
	cube.size = s
	shape.shape = cube
	b.add_child(shape)
	collision_root.add_child(b)
	b.position = p
	b.rotation.y = yaw

func flush() -> void:
	for key in batches:
		var b: Dictionary = batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = primitives[b.kind]
		mm.instance_count = b.transforms.size()
		for i in mm.instance_count:
			var local: Transform3D = b.transforms[i]
			local.origin-=Vector3(b.origin)
			mm.set_instance_transform(i,local)
			mm.set_instance_color(i,b.colors[i])
		var node := MultiMeshInstance3D.new()
		node.name = key.replace(":","_")
		node.multimesh = mm
		node.material_override = M.surface(b.surface)
		node.position=b.origin
		node.set_meta("lod_level",b.lod)
		node.visibility_range_end=120.0 if b.lod==2 else (170.0 if b.lod==1 else 0.0)
		if b.lod==2:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end_margin=12.0 if b.lod>0 else 0.0
		# Large ground planes should never cast shadows onto the city.
		if b.surface in ["cobble","flagstone","ground","water","asphalt"] or (b.transforms.size() == 1 and b.transforms[0].basis.get_scale().length() > 200.0):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch_root.add_child(node)
	if not "--preview-data" in OS.get_cmdline_user_args(): batches.clear()

func set_quality(level:int) -> void:
	for n in detail_nodes: n.visibility_range_end=[100.0,220.0,360.0][level]
	for node in batch_root.get_children():
		var lod:=int(node.get_meta("lod_level",0))
		if lod==2: node.visibility_range_end=[60.0,90.0,130.0][level]
		elif lod==1: node.visibility_range_end=[100.0,135.0,190.0][level]

func tree(p: Vector3,h: float) -> void:
	piece("cylinder",p+Vector3.UP*h*0.31,Vector3(0.32,h*0.62,0.32),Color("#6c5744"),0,"bark")
	for i in range(5):
		var angle := TAU*i/5.0
		var end := Vector3(cos(angle)*h*0.22,h*0.63,sin(angle)*h*0.22)
		var start := Vector3(0,h*0.35,0)
		var axis := end-start
		piece_basis("cylinder",p+(start+end)*0.5,Vector3(0.12,axis.length(),0.12),Color("#66543b"),Basis(Quaternion(Vector3.UP,axis.normalized())),"bark")
	# Layered crown with small irregular lobes instead of a pair of solid spheres.
	for i in range(8):
		var angle := TAU*i/8.0
		var ring := 0.19 if i<5 else 0.11
		var off := Vector3(cos(angle)*h*ring,h*(0.70 if i<5 else 0.87),sin(angle)*h*ring)
		var leaf: Color = [Color("#607e38"),Color("#809b46"),Color("#648344"),Color("#496f35")][i%4]
		piece("tree",p+off,Vector3(h*0.34,h*0.38,h*0.34),leaf,i*0.6,"foliage")
	solid(p+Vector3.UP*0.95,Vector3(0.45,1.9,0.45))

func streetlamp(p: Vector3) -> void:
	var iron := Color("#343d39")
	piece("cylinder",p+Vector3.UP*1.83,Vector3(0.115,3.55,0.115),iron,0,"metal")
	for y in [0.12,0.30,0.51,2.7,3.40]:
		piece("cylinder",p+Vector3.UP*y,Vector3(0.25 if y<0.7 else 0.19,0.13,0.25 if y<0.7 else 0.19),iron,0,"metal")
	piece("cylinder",p+Vector3.UP*0.37,Vector3(0.21,0.60,0.21),iron,0,"metal")
	piece("cone",p+Vector3.UP*3.92,Vector3(0.57,0.36,0.57),iron,0,"metal")
	box(p+Vector3.UP*3.60,Vector3(0.35,0.47,0.35),Color("#ffe7c0"),0,"light")
	for x in [-1,1]:
		for z in [-1,1]:
			box(p+Vector3(x*0.19,3.60,z*0.19),Vector3(0.035,0.53,0.035),iron,0,"metal")
	box(p+Vector3.UP*3.34,Vector3(0.43,0.10,0.43),iron,0,"metal")

func bench(p: Vector3,yaw: float) -> void:
	box(p+Vector3.UP*0.48,Vector3(2.25,0.12,0.55),Color("#806243"),yaw,"wood")
	var z := Vector3(0,0,0.25).rotated(Vector3.UP,yaw)
	box(p+z+Vector3.UP*0.86,Vector3(2.25,0.34,0.12),Color("#806243"),yaw,"wood")
	for s in [-1,1]:
		box(p+Vector3(s*0.81,0.25,0).rotated(Vector3.UP,yaw),Vector3(0.11,0.5,0.47),DARK,yaw)

func flower_box(p: Vector3,w: float,yaw: float) -> void:
	var r := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	box(p,Vector3(w,0.28,0.44),Color("#8b634c"),yaw,"wood")
	box(p+Vector3.UP*0.14,Vector3(w-0.09,0.09,0.35),Color("#423d28"),yaw)
	for k in range(7):
		var q := p+r*((float(k)/6.0-0.5)*(w-0.14))+Vector3.UP*0.28
		piece("tree",q,Vector3(0.27,0.28,0.31),Color("#527636"),0,"foliage")
		piece("tree",q+Vector3(0,0.14,0),Vector3(0.16,0.16,0.17),[Color("#d04e4e"),Color("#e6bc94"),Color("#f2d5cf")][k%3])

func terrace_chair(p: Vector3,yaw: float) -> void:
	var dark := Color("#4c3b2c")
	var wicker := Color("#b38a59")
	for x in [-1,1]:
		for z in [-1,1]:
			box(p+Vector3(x*0.20,0.22,z*0.20).rotated(Vector3.UP,yaw),Vector3(0.045,0.45,0.045),dark,yaw,"wood")
	box(p+Vector3.UP*0.47,Vector3(0.48,0.06,0.47),wicker,yaw,"wood")
	for i in range(5):
		box(p+Vector3(-0.19+i*0.095,0.69,0.21).rotated(Vector3.UP,yaw),Vector3(0.047,0.43,0.07),wicker,yaw,"wood")
	box(p+Vector3(0,0.91,0.21).rotated(Vector3.UP,yaw),Vector3(0.49,0.055,0.08),dark,yaw,"wood")

func terrace_table(p: Vector3,variant: int) -> void:
	var iron := Color("#45423c")
	piece("cylinder",p+Vector3.UP*0.38,Vector3(0.14,0.76,0.14),iron,0,"metal")
	piece("cylinder",p+Vector3.UP*0.05,Vector3(0.57,0.09,0.57),iron,0,"metal")
	piece("cylinder",p+Vector3.UP*0.77,Vector3(1.02,0.09,1.02),Color("#b18d68"),0,"wood")
	for side in range(4):
		var yaw_ := side*PI/2.0
		terrace_chair(p+Vector3(0,0,0.84).rotated(Vector3.UP,yaw_),yaw_)
	# Cups and a little menu on the table.
	for off in [-0.26,0.26]:
		piece("cylinder",p+Vector3(off,0.87,0.13),Vector3(0.12,0.13,0.12),Color("#e4d7bd"))
	box(p+Vector3(0.11,0.88,-0.23),Vector3(0.19,0.13,0.025),Color("#3b3e39"),0,"wood")
	if variant%2==0:
		piece("cylinder",p+Vector3.UP*1.65,Vector3(0.07,3.3,0.07),iron,0,"metal")
		piece("cone",p+Vector3.UP*2.83,Vector3(3.35,0.59,3.35),Color("#e2d5ba") if variant%4==0 else Color("#a65c44"),0,"fabric")
		piece("cylinder",p+Vector3.UP*2.55,Vector3(3.18,0.11,3.18),Color("#d9c6a9") if variant%4==0 else Color("#914d36"),0,"fabric")
	solid(p+Vector3.UP*0.43,Vector3(0.84,0.86,0.84))


func terrrace_detail(p:Vector3,variant:int)->void:
	terrace_positions.append(p)
	terrace_table(p,variant)
	# Small tabletop details, planters and a menu board.
	box(p+Vector3(-0.2,.87,-.13),Vector3(.18,.026,.13),Color("#c9bb9e"),0,"wood")
	box(p+Vector3(0.1,.88,.20),Vector3(.1,.13,.1),Color("#dce8df"),0,"glass")

func set_wetness(value:float)->void:
	if absf(value-last_wetness)<.045:return
	last_wetness=value
	for m in wet_materials:
		if is_instance_valid(m):
			m.roughness=lerpf(float(wet_materials[m]),.20,value*.76)
			m.metallic_specular=lerpf(.5,.8,value)

func set_night(value:float)->void:
	if absf(value-last_night)<.07:return
	last_night=value
	for m in window_materials:
		if is_instance_valid(m):
			m.emission_enabled=value>.04
			m.emission_energy_multiplier=value*.92

