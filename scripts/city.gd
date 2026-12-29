extends Node3D
## Deterministic handcrafted/procedural city; no external map or asset dependencies.
const G = preload("res://scripts/geometry.gd")
const M = preload("res://scripts/materials.gd")
const ROADS = [-144.0,-72.0,0.0,72.0,144.0]
const ROAD_HALF = 6.0
const EDGE = 205.0
const BRICK = Color("#985f48")
const STONE = Color("#c8b698")
const DARK = Color("#293d42")
const ROOF = Color("#744538")
const GLASS = Color("#42616b")
const ROAD = Color("#55545a")
const WALK = Color("#c7b9aa")
const MAP_GROUND = Color("#838c77")
var rng := RandomNumberGenerator.new()
var batches: Dictionary = {}
var primitives: Dictionary = {}
var collision_root: Node3D
var batch_root: Node3D
var map_blocks: Array[Rect2] = []
var car_spawns: Array[Dictionary] = []
var traffic_routes: Array = []
var pedestrian_routes: Array = []
var instance_count := 0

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
	make_ground()
	make_streets()
	make_blocks()
	make_square()
	make_river()
	make_boundaries()
	make_streetscape()
	make_routes()
	flush()
	print("CITY: %d scenery instances, %d map footprints, %d parked cars" % [instance_count,map_blocks.size(),car_spawns.size()])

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
	for node in batch_root.get_children():
		var lod:=int(node.get_meta("lod_level",0))
		if lod==2: node.visibility_range_end=[60.0,90.0,130.0][level]
		elif lod==1: node.visibility_range_end=[100.0,135.0,190.0][level]

func make_ground() -> void:
	box(Vector3(0,-0.56,0),Vector3(400,1,410),Color("#7f8768"),0,"ground")
	solid(Vector3(0,-0.55,0),Vector3(410,1,420))
	# Flat world with seamless terrain; roads are slightly raised visually.
	for x in ROADS:
		for z in ROADS:
			box(Vector3(x,-0.028,z),Vector3(14,0.04,14),ROAD,0,"asphalt")

func in_square(x: float,z: float) -> bool:
	return absf(x)<34.0 and absf(z)<34.0

func make_streets() -> void:
	for x in ROADS:
		box(Vector3(x,-0.035,0),Vector3(12,0.05,342),ROAD,0,"asphalt")
		for edge in [-1,1]:
			box(Vector3(x+edge*6.9,0.045,0),Vector3(1.8,0.15,342),WALK,0,"flagstone")
			box(Vector3(x+edge*6.02,0.045,0),Vector3(0.16,0.13,342),Color("#d4c5af"))
		for i in range(-166,167,8):
			if not in_square(x,float(i)) and not near_cross(float(i)):
				box(Vector3(x,0.004,i),Vector3(0.13,0.012,3.8),Color("#d9d4b8"))
	for z in ROADS:
		box(Vector3(0,-0.033,z),Vector3(342,0.05,12),ROAD,0,"asphalt")
		for edge in [-1,1]:
			box(Vector3(0,0.043,z+edge*6.9),Vector3(342,0.15,1.8),WALK,0,"flagstone")
			box(Vector3(0,0.045,z+edge*6.02),Vector3(342,0.13,0.16),Color("#d4c5af"))
		for i in range(-166,167,8):
			if not in_square(float(i),z) and not near_cross(float(i)):
				box(Vector3(i,0.006,z),Vector3(3.8,0.012,0.13),Color("#d9d4b8"))
	# Marked crossings at all non-square junctions.
	for x in ROADS:
		for z in ROADS:
			# Restore asphalt at intersections above sidewalks.
			box(Vector3(x,0.125,z),Vector3(15.6,0.03,15.6),ROAD,0,"asphalt")
			if not in_square(x,z):
				for d in [-1,1]:
					for k in range(-4,5):
						box(Vector3(x+k*0.94,0.149,z+d*5.2),Vector3(0.53,0.009,2.1),Color("#d8d5c6"))
						box(Vector3(x+d*5.2,0.149,z+k*0.94),Vector3(2.1,0.009,0.53),Color("#d8d5c6"))

func near_cross(v: float) -> bool:
	for r in ROADS:
		if absf(r-v)<9.0:
			return true
	return false

func make_blocks() -> void:
	var palette := [Color("#b87a5e"),Color("#cb9c74"),Color("#e2d4b8"),Color("#aa624b"),Color("#ccb8a5"),Color("#b9c3be"),Color("#d8b584")]
	for xi in range(4):
		for zi in range(4):
			var x: float = ROADS[xi]+36.0
			var z: float = ROADS[zi]+36.0
			var central := absf(x)<40.0 and absf(z)<40.0
			if central:
				continue
			box(Vector3(x,0.045,z),Vector3(56,0.17,56),Color("#b2a292"),0,"flagstone")
			box(Vector3(x,0.14,z),Vector3(27,0.035,27),Color("#8a966b"),0,"ground")
			# Four perimeter rows of attached Belgian townhouses; leave corner gaps.
			for side in range(4):
				var angle := side*PI/2.0
				var facing := Vector3(0,0,-1).rotated(Vector3.UP,angle)
				var along := Vector3(1,0,0).rotated(Vector3.UP,angle)
				for k in range(5):
					var p := Vector3(x,0,z)+facing*21.0+along*(-18.0+k*9.0)
					var h := rng.randf_range(7.5,13.8)
					var c: Color = palette[rng.randi_range(0,palette.size()-1)]
					house(p,8.65,11.0,h,angle,c,k==2 or rng.randf()<0.26)
			for k in range(3):
				tree(Vector3(x-9+k*9,0.18,z+rng.randf_range(-6,6)),rng.randf_range(4.0,5.8))
			# Parking and street furniture in every district.
			for sx in [-1,1]:
				for sz in [-1,1]:
					streetlamp(Vector3(x+sx*29.0,0.13,z+sz*25.0))
					tree(Vector3(x+sx*27,0.13,z+sz*17),4.3)
			if (xi+zi)%2==0:
				car_spawns.append({"p":Vector3(x-17,0.06,z-30.8),"yaw":PI/2.0})
				car_spawns.append({"p":Vector3(x+11,0.06,z+30.8),"yaw":-PI/2.0})
	# Outer rows as solid street fronts.
	for k in range(15):
		var p := -157.5+k*22.5
		house(Vector3(p,0,-158.0),14,12,10+rng.randf_range(0,5),PI, palette[k%palette.size()],k%2==0)
		house(Vector3(p,0,158.0),14,12,9+rng.randf_range(0,5),0, palette[(k+3)%palette.size()],k%2==1)
		house(Vector3(-158.0,0,p),14,12,9+rng.randf_range(0,5),-PI/2, palette[(k+1)%palette.size()],false)
	
func house(p: Vector3,w: float,d: float,h: float,yaw: float,c: Color,shop: bool) -> void:
	var f := Vector3(0,0,-1).rotated(Vector3.UP,yaw)
	var r := Vector3(1,0,0).rotated(Vector3.UP,yaw)
	var origin := p + Vector3.UP*0.13
	box(origin+Vector3.UP*h/2,Vector3(w,h,d),c,yaw,"brick" if c.r>c.g*1.12 else "limestone")
	box(origin+Vector3.UP*0.52,Vector3(w+0.07,1.04,d+0.09),c.darkened(0.13),yaw,"limestone")
	solid(origin+Vector3.UP*h/2,Vector3(w,h,d),yaw)
	map_blocks.append(Rect2(Vector2(p.x- (w if absf(r.x)>0.5 else d)/2,p.z- (d if absf(r.x)>0.5 else w)/2),Vector2(w,d) if absf(r.x)>0.5 else Vector2(d,w)))
	var roof_c: Color = [ROOF,Color("#5a5352"),Color("#8c5744")][rng.randi_range(0,2)]
	piece("roof",origin+Vector3.UP*(h+1.35),Vector3(w+0.3,2.7,d+0.4),roof_c,yaw)
	box(origin+Vector3.UP*(h-0.15),Vector3(w+0.35,0.21,d+0.35),c.lightened(0.2),yaw)
	box(origin+Vector3.UP*(h+2.25)+r*w*0.23,Vector3(0.72,1.8,0.76),BRICK,yaw,"brick")
	box(origin+Vector3.UP*(h+3.1)+r*w*0.23,Vector3(0.91,0.19,0.92),DARK,yaw)
	var face := origin+f*(d/2+0.025)
	var floors := maxi(2,floori(h/2.55))
	var rows := maxi(2,floori(w/2.6))
	for floor_ in range(1,floors):
		var yy := 1.35+floor_*2.2
		if yy+0.8>h-0.45: break
		box(face+Vector3.UP*(yy-1.11),Vector3(w,0.17,0.24),c.lightened(0.25),yaw,"limestone")
		for j in rows:
			var offset := -w/2 + (j+0.5)*w/rows
			window(face+r*offset+Vector3.UP*yy,yaw,1.18,1.55)
	# Distinct stepped gables on selected facades.
	if rng.randf()<0.44:
		for i in range(4):
			box(face+Vector3.UP*(h+0.24+i*0.45),Vector3(w*(1.0-i*0.21),0.50,0.48),c,yaw,"brick")
			box(face+Vector3.UP*(h+0.48+i*0.45),Vector3(w*(1.0-i*0.21)+0.13,0.10,0.64),c.lightened(0.25),yaw,"limestone")
		window(face+Vector3.UP*(h+0.8),yaw,0.57,0.74)
	if shop:
		box(face+Vector3.UP*1.50,Vector3(w-0.60,2.55,0.24),c.darkened(0.4),yaw)
		for j in range(3):
			window(face + f*0.14 + r*((j-1)*w*0.28)+Vector3.UP*1.46,yaw,w*0.23,1.88)
		box(face+Vector3.UP*2.83,Vector3(w-0.48,0.58,0.3),Color("#303c3c"),yaw)
		var awning_color: Color = [Color("#854c45"),Color("#416f69"),Color("#cfad73")][rng.randi_range(0,2)]
		for j in range(10):
			box(face+f*0.66+r*(-w*0.45+j*w*0.10)+Vector3.UP*2.52,Vector3(w*0.10,0.18,1.4),awning_color if j%2==0 else Color("#e6d7bd"),yaw,"fabric")
	else:
		box(face+Vector3.UP*1.13,Vector3(1.18,2.26,0.20),DARK,yaw)
		box(face+f*0.13+Vector3.UP*0.83,Vector3(0.94,1.48,0.10),c.darkened(0.40),yaw,"wood")
		for s in [-1,1]:
			window(face+r*s*w*0.31+Vector3.UP*1.6,yaw,1.18,1.42)

	# Layered stone borders, vertical masonry and gutters.
	for side in [-1,1]:
		box(face+r*(side*(w/2-0.18))+Vector3.UP*h/2,Vector3(0.20,h,0.21),c.lightened(0.32),yaw,"limestone")
		for y in range(1,int(h),2):
			box(face+r*(side*(w/2-0.24))+f*0.06+Vector3.UP*y,Vector3(0.42,0.28,0.25),c.lightened(0.22),yaw,"limestone")
		box(face+r*(side*(w/2-0.37))+f*0.20+Vector3.UP*h/2,Vector3(0.08,h,0.08),Color("#4c4a43"),yaw,"metal")
	box(face+f*0.19+Vector3.UP*(h-0.05),Vector3(w+0.25,0.16,0.36),Color("#6b6458"),yaw,"metal")
	if w>7.5:
		for j in range(2):
			var rear := origin-f*(d/2+0.04)+r*((j-0.5)*w*0.54)
			for floor_ in range(1,floors):
				var y := 1.35+floor_*2.2
				if y<h-0.95: window(rear+Vector3.UP*y,yaw+PI,1.13,1.48)
	if shop and absf(p.x)<65 and absf(p.z)<65:
		var names := ["KOFFIEHUIS","DE MARKT","BAKKERIJ","BIJ DE BUREN","BRASSERIE","ATELIER","BOEKEN"]
		sign3d(names[posmod(roundi(p.x+p.z),names.size())],face+f*0.25+Vector3.UP*2.85,yaw+PI,25)

func window(p: Vector3,yaw: float,w: float,h: float) -> void:
	var f := Vector3(0,0,-1).rotated(Vector3.UP,yaw)
	var r := Vector3(1,0,0).rotated(Vector3.UP,yaw)
	box(p,Vector3(w+0.26,h+0.27,0.19),Color("#b8a991"),yaw,"limestone")
	box(p+f*0.11,Vector3(w,h,0.09),Color("#29343b"),yaw,"glass")
	for x in [-0.5,0.0,0.5]:
		box(p+f*0.17+r*w*x,Vector3(0.065,h+0.02,0.08),Color("#9c8061"),yaw,"wood")
	for y in [-0.5,0.05,0.5]:
		box(p+f*0.17+Vector3.UP*h*y,Vector3(w+0.06,0.065,0.085),Color("#9b8166"),yaw,"wood")
	box(p+f*0.18-Vector3.UP*h/2,Vector3(w+0.38,0.15,0.34),Color("#d0c0ab"),yaw,"limestone")
	box(p+f*0.18+Vector3.UP*h/2,Vector3(w+0.26,0.16,0.27),Color("#d4c3a9"),yaw,"limestone")

func arch_window(p: Vector3,yaw: float,w: float,h: float) -> void:
	var f := Vector3(0,0,-1).rotated(Vector3.UP,yaw)
	var r := Vector3(1,0,0).rotated(Vector3.UP,yaw)
	var bottom := p-Vector3.UP*h/2
	var straight := h-w/2
	box(bottom+Vector3.UP*straight/2,Vector3(w,straight,0.18),Color("#303c40"),yaw,"glass")
	piece_basis("disk",bottom+Vector3.UP*straight,Vector3(w,0.16,w),Color("#303c40"),Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,PI/2),"glass")
	for side in [-1,1]:
		box(bottom+r*(side*(w/2+0.13))+Vector3.UP*straight/2,Vector3(0.23,straight,0.30),STONE,yaw,"limestone")
	for j in range(12):
		var t := PI*j/12.0+PI/24.0
		var point := bottom+Vector3.UP*straight+r*cos(t)*(w/2+0.12)+Vector3.UP*sin(t)*(w/2+0.12)+f*0.07
		piece_basis("box",point,Vector3(0.25,0.30,0.35),STONE,Basis(Vector3.UP,yaw)*Basis(Vector3.FORWARD,t-PI/2),"limestone")
	box(bottom+Vector3.UP*straight/2+f*0.16,Vector3(0.095,straight,0.12),Color("#b29e82"),yaw,"metal")
	box(bottom+Vector3.UP*(straight*0.55)+f*0.15,Vector3(w,0.10,0.12),Color("#b29e82"),yaw,"metal")
	box(bottom+f*0.14,Vector3(w+0.36,0.20,0.38),STONE,yaw,"limestone")

func tree(p: Vector3,h: float) -> void:
	piece("cylinder",p+Vector3.UP*h*0.31,Vector3(0.32,h*0.62,0.32),Color("#6c5744"),0,"bark")
	for i in range(5):
		var angle := TAU*i/5.0
		var end := Vector3(cos(angle)*h*0.22,h*0.63,sin(angle)*h*0.22)
		var start := Vector3(0,h*0.35,0)
		var axis := end-start
		piece_basis("cylinder",p+(start+end)*0.5,Vector3(0.12,axis.length(),0.12),Color("#66543b"),Basis(Quaternion(Vector3.UP,axis.normalized())),"bark")
	# Layered crown with small irregular lobes instead of a pair of solid spheres.
	for i in range(13):
		var angle := TAU*i/13.0
		var ring := 0.19 if i<9 else 0.11
		var off := Vector3(cos(angle)*h*ring,h*(0.70 if i<9 else 0.87),sin(angle)*h*ring)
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

func sign3d(text: String,p: Vector3,yaw: float, size_: int = 36) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size_
	l.pixel_size = 0.015
	l.modulate = Color("#f9e9c9")
	l.outline_size = 5
	l.outline_modulate = Color("#273638")
	l.position = p
	l.rotation.y = yaw
	l.no_depth_test = false
	add_child(l)

func make_square() -> void:
	# Original compressed interpretation of Grote Markt and surrounding landmarks.
	box(Vector3(0,0.17,0),Vector3(124,0.12,124),Color("#b5aa9a"),0,"cobble")
	solid(Vector3(0,0.08,0),Vector3(124,0.30,124))
	# Seamlessly tiled cobblestones and a contrasting historic square inset.
	box(Vector3(0,0.243,10),Vector3(43,0.025,43),Color("#bfb5a5"),0,"cobble")
	for j in [-1,1]:
		box(Vector3(j*21.5,0.26,10),Vector3(0.35,0.025,43),Color("#847e73"))
		box(Vector3(0,0.26,10+j*21.5),Vector3(43,0.025,0.35),Color("#847e73"))
	for i in range(5):
		for sx in [-1,1]:
			var p := Vector3(sx*33,0.25,-2+i*11)
			piece("cylinder",p+Vector3.UP*0.23,Vector3(2.1,0.46,2.1),STONE)
			tree(p+Vector3.UP*0.45,4.7)
			bench(p+Vector3(sx*3,0,0),PI/2.0)
			streetlamp(Vector3(sx*25,0.25,-2+i*11))
	# Low planters and original city street furniture along the pedestrian zone.
	for side in [-1,1]:
		for z in [-22.0,2.0,26.0,50.0]:
			var p := Vector3(side*31.5,0.25,z)
			box(p+Vector3.UP*0.29,Vector3(2.4,0.58,1.08),Color("#7f695a"))
			box(p+Vector3.UP*0.60,Vector3(2.24,0.09,0.94),Color("#5e734a"))
			for k in range(5):
				piece("tree",p+Vector3(-0.88+k*0.44,0.75,0),Vector3(0.35,0.33,0.35),Color("#b66f53") if k%2==0 else Color("#c4ad68"))
			bench(p+Vector3(0,0,2.0),0)
	for p in [Vector3(-23,0.25,48),Vector3(23,0.25,48),Vector3(-24,0.25,-14),Vector3(20,0.25,-10)]:
		for i in range(4):
			piece("cylinder",p+Vector3(i*1.35,0.44,0),Vector3(0.20,0.88,0.20),DARK)
	# South and west/east rows of cafes with space to pass through.
	for i in range(5):
		house(Vector3(-43+i*9,0.23,55),8.65,9,10.4+rng.randf_range(-1,2),0,Color("#c7af8e"),true)
		house(Vector3(57,0.23,2+i*9),8.65,8,11+rng.randf_range(-2,2),PI/2,Color("#a97759"),true)
		house(Vector3(-57,0.23,2+i*9),8.65,8,10+rng.randf_range(-1,2),-PI/2,Color("#d0bfa5"),true)
	for i in range(4):
		var p := Vector3(-29,0.25,18+i*6)
		piece("cylinder",p+Vector3.UP*0.68,Vector3(1.35,0.09,1.35),Color("#8e6950"))
		piece("cylinder",p+Vector3.UP*0.36,Vector3(0.13,0.72,0.13),DARK)
		piece("cylinder",p+Vector3.UP*1.5,Vector3(0.065,3.0,0.065),DARK)
		piece("cone",p+Vector3.UP*2.85,Vector3(3.55,0.76,3.55),Color("#b45f4c") if i%2==0 else Color("#e0c79b"))
	# Parked starter vehicle near player.
	car_spawns.push_front({"p":Vector3(4.8,0.25,20.0),"yaw":0.0})
	car_spawns.push_front({"p":Vector3(-6.0,0.25,36.0),"yaw":PI})
	car_spawns.append({"p":Vector3(12,0.25,45),"yaw":PI/2})
	car_spawns.append({"p":Vector3(-19.0,0.25,25),"yaw":0.0})
	belfry(Vector3(-19,0.23,-42))
	church(Vector3(31,0.23,-38))
	# Market monument.
	var q := Vector3(-5,0.25,-8)
	piece("cylinder",q+Vector3.UP*0.2,Vector3(4.3,0.4,4.3),STONE)
	box(q+Vector3.UP*0.72,Vector3(1.65,1.04,1.65),Color("#a69d88"))
	box(q+Vector3.UP*1.32,Vector3(1.89,0.24,1.89),STONE)
	piece("cylinder",q+Vector3.UP*2.15,Vector3(0.9,1.5,0.9),Color("#596a62"))
	piece("tree",q+Vector3.UP*3.1,Vector3(0.67,0.74,0.67),Color("#596a62"))
	solid(q+Vector3.UP*1.6,Vector3(1.7,3.2,1.7))
	sign3d("GROTE MARKT",Vector3(0,0.23,55),PI,45)

func belfry(p: Vector3) -> void:
	var facade := Color("#b7a487")
	map_blocks.append(Rect2(Vector2(p.x-11,p.z-6),Vector2(22,12)))
	var trim := Color("#dfcdb0")
	box(p+Vector3.UP*5.0,Vector3(22,10,12),facade,0,"limestone")
	solid(p+Vector3.UP*5.0,Vector3(22,10,12))
	piece("roof",p+Vector3.UP*12,Vector3(22.6,4,12.5),Color("#645250"),PI/2)
	for x in [-8.0,-4.0,4.0,8.0]:
		for y in [2.4,6.6]:
			arch_window(p+Vector3(x,y,6.12),PI,1.65,2.5)
	for i in range(5):
		box(p+Vector3(-8.8+i*4.4,9.78,6.04),Vector3(0.72,1.9,0.55),trim)
	# Belfry tower with recessed clock, pilasters, crenellated parapet and spire.
	var t := p+Vector3(0,0,0.6)
	box(t+Vector3.UP*13.8,Vector3(6.6,27.6,6.6),trim,0,"limestone")
	solid(t+Vector3.UP*14,Vector3(6.6,28,6.6))
	for sx in [-1,1]:
		for sz in [-1,1]:
			box(t+Vector3(sx*3.0,14,sz*3.0),Vector3(0.68,28,0.68),facade)
	for y in [10.4,17.4,22.0,27.6]:
		box(t+Vector3.UP*y,Vector3(7.15,0.42,7.15),facade)
	for side in range(4):
		var angle := side*PI/2
		var forward := Vector3(0,0,-1).rotated(Vector3.UP,angle)
		for y in [13.5,19.5]:
			arch_window(t+forward*3.34+Vector3.UP*y,angle,1.2,2.8)
		var disk_center := t+forward*3.55+Vector3.UP*24.8
		# Deep clock face, gold bezel, bold hands and hour studs.
		piece_basis("disk",disk_center,Vector3(2.65,0.16,2.65),Color("#b29139"),Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,PI/2),"metal")
		piece_basis("disk",disk_center+forward*0.11,Vector3(2.36,0.12,2.36),Color("#252825"),Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,PI/2),"metal")
		for k in range(12):
			var r := Vector3(1,0,0).rotated(Vector3.UP,angle)
			var theta := k*TAU/12
			box(disk_center+forward*0.19+r*sin(theta)*1.01+Vector3.UP*cos(theta)*1.01,Vector3(0.085,0.17,0.08),Color("#d5b966"),angle,"metal")
		box(disk_center+forward*0.22+Vector3.UP*0.37,Vector3(0.085,0.75,0.10),Color("#e1c66c"),angle,"metal")
		box(disk_center+forward*0.22+Vector3(0.36,0,0).rotated(Vector3.UP,angle),Vector3(0.72,0.085,0.10),Color("#e1c66c"),angle,"metal")
	for sx in [-1,1]:
		for sz in [-1,1]:
			box(t+Vector3(sx*2.7,29,sz*2.7),Vector3(1.0,2.4,1.0),trim)
			piece("cone",t+Vector3(sx*2.7,30.7,sz*2.7),Vector3(1.44,1.5,1.44),Color("#5b5550"))
	piece("cone",t+Vector3.UP*32.0,Vector3(4.7,7.4,4.7),Color("#55564d"))
	piece("cylinder",t+Vector3.UP*36.5,Vector3(0.11,2.6,0.11),DARK)
	for x in [-9.7,-6.0,-2.1,2.1,6.0,9.7]:
		box(p+Vector3(x,4.8,6.28),Vector3(0.38,9.6,0.48),trim)
	for y in [4.3,9.6]:
		box(p+Vector3(0,y,6.32),Vector3(22.5,0.25,0.38),trim)
	box(p+Vector3(0,1.65,6.26),Vector3(1.65,3.3,0.31),DARK)
	sign3d("BELFORT",p+Vector3(0,3.8,6.48),0,42)

func church(p: Vector3) -> void:
	var stone := Color("#b9b2a1")
	map_blocks.append(Rect2(Vector2(p.x-13.5,p.z-12),Vector2(27,24)))
	var trim := Color("#d5cbb5")
	box(p+Vector3.UP*8.0,Vector3(19,16,24),stone,0,"limestone")
	solid(p+Vector3.UP*8,Vector3(19,16,24))
	piece("roof",p+Vector3.UP*20,Vector3(20,8,25),Color("#555c5c"))
	# Side aisles, buttresses and high narrow Gothic windows.
	for sx in [-1,1]:
		box(p+Vector3(sx*11.2,5.1,0),Vector3(4.5,10.2,22),stone.darkened(0.08),0,"limestone")
		solid(p+Vector3(sx*11.2,5.1,0),Vector3(4.5,10.2,22))
		for z in [-9.0,-3.0,3.0,9.0]:
			box(p+Vector3(sx*13.1,6,z),Vector3(1.55,12,1.25),trim)
			arch_window(p+Vector3(sx*9.6,13,z), -sx*PI/2,1.45,3.9)
	# Broad gabled entrance visible from square; no invented tall spire.
	for i in range(7):
		box(p+Vector3(0,16.3+i*0.78,12.2),Vector3(19-i*2.4,0.88,0.45),stone)
	for sx in [-1,1]:
		box(p+Vector3(sx*8.7,11,12.1),Vector3(1.35,22,1.4),trim)
		piece("cone",p+Vector3(sx*8.7,23.1,12.1),Vector3(1.75,3,1.75),stone)
	box(p+Vector3(0,3.2,12.3),Vector3(3.4,6.4,0.5),DARK)
	arch_window(p+Vector3(0,12.7,12.3),PI,3.1,5.2)
	box(p+Vector3(0,12.7,12.55),Vector3(0.22,5.2,0.13),trim)
	# Layered pointed entrance and ornamental facade strips.
	for sx in [-1,1]:
		box(p+Vector3(sx*1.93,3.8,12.58),Vector3(0.53,7.6,0.55),trim)
		box(p+Vector3(sx*2.35,3.8,12.44),Vector3(0.26,7.6,0.63),stone.darkened(0.12))
		for y in [4.1,8.4,14.7]:
			box(p+Vector3(sx*6.2,y,12.45),Vector3(0.68,0.35,0.45),trim)
		arch_window(p+Vector3(sx*5.5,11.4,12.38),PI,1.45,3.8)
	for k in range(5):
		box(p+Vector3(0,6.6+k*0.36,12.58),Vector3(4.0-k*0.68,0.40,0.55),trim)
	for yy in [5.0,9.0,15.8]:
		box(p+Vector3(0,yy,12.24),Vector3(18.1,0.16,0.30),trim)
	sign3d("SINT-MARTINUS",p+Vector3(0,7.2,12.90),0,38)

func make_river() -> void:
	# Dender-inspired waterfront uses a blue canal inset on eastern edge.
	box(Vector3(181,-0.02,0),Vector3(25,0.06,371),Color("#416f78"),0,"water")
	for i in range(-177,179,6):
		box(Vector3(181+rng.randf_range(-8,8),0.017,i),Vector3(rng.randf_range(2,7),0.01,0.10),Color("#6c9b9e"))
	for s in [-1,1]:
		var x: float = 181+s*13.6
		box(Vector3(x,0.11,0),Vector3(2.2,0.23,371),STONE)
		for z in range(-175,176,6):
			if absf(z-72)<8 or absf(z+72)<8: continue
			box(Vector3(x,0.76,z),Vector3(0.18,1.05,0.18),DARK)
			box(Vector3(x,1.1,z+2.9),Vector3(0.11,0.11,5.9),DARK)
		for z in [-136.0,-24.0,24.0,136.0]:
			streetlamp(Vector3(x,0.18,z))
	# Physical barrier except at crossings, allowing bridge passage.
	for z in [-139.0,0.0,139.0]:
		var length := 118.0 if z==0.0 else 116.0
		solid(Vector3(167.4,0.62,z),Vector3(0.35,1.24,length))
		solid(Vector3(194.6,0.62,z),Vector3(0.35,1.24,length))
		solid(Vector3(181,1.1,z),Vector3(24,2.2,length))
	for end in [-201.0,201.0]: solid(Vector3(181,1.0,end),Vector3(24,2,8))
	for z in [-72.0,72.0]:
		box(Vector3(180,0.17,z),Vector3(53,0.31,12),ROAD,0,"asphalt")
		solid(Vector3(180,0.01,z),Vector3(53,0.15,12))
		for s in [-1,1]:
			box(Vector3(180,0.76,z+s*6.1),Vector3(53,1.2,0.35),STONE)
			solid(Vector3(180,0.76,z+s*6.1),Vector3(53,1.2,0.35))
	# Park and quay on east bank.
	box(Vector3(201,0.05,0),Vector3(12,0.18,371),Color("#77896b"))
	for z in range(-168,169,14):
		if abs(z-72)>10 and abs(z+72)>10: tree(Vector3(201,0.15,z),5.5)

func make_boundaries() -> void:
	for s in [-1,1]:
		solid(Vector3(s*EDGE,3,0),Vector3(1,6,410))
		solid(Vector3(0,3,s*EDGE),Vector3(410,6,1))
		for i in range(-192,193,10):
			tree(Vector3(i,0,s*192),rng.randf_range(4.8,7.3))
			if s==-1: tree(Vector3(-191,0,i),rng.randf_range(4.8,7.3))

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

func bollard(p: Vector3) -> void:
	piece("cylinder",p+Vector3.UP*0.44,Vector3(0.16,0.86,0.16),Color("#333b3d"),0,"metal")
	piece("tree",p+Vector3.UP*0.88,Vector3(0.18,0.17,0.18),Color("#535b57"),0,"metal")
	piece("cylinder",p+Vector3.UP*0.71,Vector3(0.18,0.037,0.18),Color("#cbccbf"),0,"metal")

func bollard_row(p: Vector3,count:int,spacing:float,yaw:float) -> void:
	for i in range(count):
		bollard(p+Vector3(i*spacing,0,0).rotated(Vector3.UP,yaw))

func street_sign(p: Vector3,yaw: float,caption: String) -> void:
	piece("cylinder",p+Vector3.UP*1.2,Vector3(0.07,2.4,0.07),Color("#6b7474"),0,"metal")
	box(p+Vector3.UP*2.26,Vector3(0.76,0.34,0.045),Color("#305a85"),yaw,"metal")
	sign3d(caption,p+Vector3.UP*2.26+Vector3(0,0,0.034).rotated(Vector3.UP,yaw),yaw,13)

func flag(p:Vector3,yaw: float,colors:Array[Color]) -> void:
	var r:=Vector3.RIGHT.rotated(Vector3.UP,yaw)
	piece("cylinder",p+Vector3.UP*0.82,Vector3(0.06,1.64,0.06),Color("#6a6153"),0,"metal")
	for j in range(3):
		box(p+r*(0.28+j*0.48)+Vector3.UP*0.60,Vector3(0.48,1.0,0.045),colors[j],yaw,"fabric")

func make_streetscape() -> void:
	# Hand-built pedestrian-scale landmark details and outdoor commercial frontage.
	for side in [-1,1]:
		for z in [4.0,12.0,20.0,28.0,36.0,44.0]:
			terrace_table(Vector3(side*36.0,0.25,z),(int(z)+side)%5)
			if side==-1:
				flower_box(Vector3(-39.25,0.62,z),1.25,PI/2)
		for z in [0.0,18.0,40.0]:
			flower_box(Vector3(side*25.0,0.75,z),1.2,PI/2)
			var planter:=Vector3(side*35.0,0.25,z)
			piece("cylinder",planter+Vector3.UP*0.28,Vector3(0.65,0.57,0.65),Color("#857266"),0,"limestone")
			for k in range(9):
				var t:=TAU*k/9.0
				piece("tree",planter+Vector3(cos(t)*0.21,0.72,sin(t)*0.21),Vector3(0.28,0.38,0.28),Color("#52713a"),0,"foliage")
				piece("tree",planter+Vector3(cos(t)*0.22,0.94,sin(t)*0.22),Vector3(0.19,0.16,0.19),Color("#d26365") if k%2==0 else Color("#f0c2ae"))
		bollard_row(Vector3(side*23,0.25,49.5),6,1.55,PI/2)
		# Narrow central walking routes stay unobstructed.
		for x in [-13.0,-6.0,7.0,15.0]:
			var q := Vector3(x,0.26,side*52.5)
			bollard(q)
	for z in [-64.0,64.0]:
		street_sign(Vector3(-7.3,0.12,z),0,"CENTRUM")
		street_sign(Vector3(7.3,0.12,z),PI,"GROTE MARKT")
	for x in [-144.0,-72.0,72.0,144.0]:
		for z in [-144.0,-72.0,72.0,144.0]:
			var p := Vector3(x+7.0,0.13,z+11.0)
			street_sign(p,0,"ZONE 30")
			# Storm drain grilles at side of road (flat, non-obstructive).
			box(Vector3(x+5.73,0.016,z+12),Vector3(0.34,0.025,0.50),Color("#343635"),0,"metal")
			for k in range(6):
				box(Vector3(x+5.73,0.032,z+11.8+k*0.08),Vector3(0.28,0.016,0.025),Color("#676a64"),0,"metal")
	# Closer historic frontages define more intimate pedestrian streets around the square.
	for side in [-1,1]:
		for i in range(5):
			var z:=8.0+i*10.0
			var h:=12.5+float((i*3+side+6)%5)*0.95
			var yaw_:=PI/2 if side==1 else -PI/2
			var palette:Array[Color]=[Color("#b77958"),Color("#c59b80"),Color("#d4c7b0"),Color("#aa6d52"),Color("#c8b296")]
			house(Vector3(side*45.5,0.23,z),9.78,8.5,h,yaw_,palette[(i+2+side)%5],true)
			var face_x: float=side*41.11
			for floor_ in range(2):
				for off in [-2.4,2.4]:
					flower_box(Vector3(face_x,3.8+floor_*2.2,z+off),1.42,PI/2)
			# Visible steep roof dormer and ironwork.
			for off in [-2.4,2.4]:
				box(Vector3(side*43.2,h+0.93,z+off),Vector3(1.25,1.65,1.32),palette[(i+2+side)%5],yaw_,"brick")
				piece("roof",Vector3(side*43.2,h+2.01,z+off),Vector3(1.6,0.68,1.6),Color("#635d57"),yaw_)
	# Ornate hall joining the Belfort square with the church district.
	make_historical_hall(Vector3(5,0.23,-43))
	# Flagpoles and carved stone finials at the Belfort.
	var t:=Vector3(-19,0.23,-42)
	for side in [-1,1]:
		for x in [4.7,8.7]:
			box(t+Vector3(side*x,10.4,6.1),Vector3(0.64,1.3,0.64),STONE,0,"limestone")
			piece("cone",t+Vector3(side*x,11.45,6.1),Vector3(0.95,1.6,0.95),STONE,0,"limestone")
			piece("tree",t+Vector3(side*x,12.29,6.1),Vector3(0.19,0.23,0.19),Color("#b99e73"),0,"metal")
	flag(t+Vector3(-5.4,4.2,6.55),0,[Color("#202223"),Color("#ebc237"),Color("#b93933")])
	flag(t+Vector3(4.0,4.2,6.55),0,[Color("#deb332"),Color("#363234"),Color("#deb332")])
	for x in [-6.0,6.0]:
		flower_box(t+Vector3(x,5.25,6.63),2.75,0)
	# Additional decorative pilasters, reliefs and stone arches on the church front.
	var church_p:=Vector3(31,0.23,-38)
	for x in [-7.3,7.3]:
		for y in [4.8,9.3,14.4,18.8]:
			box(church_p+Vector3(x,y,12.48),Vector3(0.68,0.34,0.62),STONE,0,"limestone")
		for off in [-0.28,0.28]:
			box(church_p+Vector3(x+off,8.5,12.65),Vector3(0.14,16.9,0.31),STONE,0,"limestone")
	for x in [-4.6,4.6]:
		piece("cone",church_p+Vector3(x,20.2,12.48),Vector3(0.80,2.3,0.80),STONE,0,"limestone")
	# Church central door, actual semicircular masonry arch.
	arch_window(church_p+Vector3(0,3.55,12.91),PI,2.55,5.62)

func make_historical_hall(p:Vector3)->void:
	var stone:=Color("#cdbcaa")
	var pale:=Color("#e0d1b8")
	var roof_c:=Color("#595c61")
	var width:=23.0
	map_blocks.append(Rect2(Vector2(p.x-width/2,p.z-7.5),Vector2(width,15)))
	box(p+Vector3.UP*7.5,Vector3(width,15,15),stone,0,"limestone")
	solid(p+Vector3.UP*7.5,Vector3(width,15,15))
	piece("roof",p+Vector3.UP*18.0,Vector3(width+0.5,6.1,15.7),roof_c)
	var front:=p+Vector3(0,0,7.65)
	for y in [0.7,5.2,10.2,14.9]:
		box(front+Vector3.UP*y,Vector3(width+0.26,0.26,0.48),pale,0,"limestone")
	for x in [-10.8,-7.2,-3.6,0.0,3.6,7.2,10.8]:
		box(front+Vector3(x,7.35,0.12),Vector3(0.35,14.7,0.52),pale,0,"limestone")
		for y in [2.4,5.7,10.7,13.7]:
			box(front+Vector3(x,y,0.23),Vector3(0.71,0.28,0.70),pale,0,"limestone")
		if absf(x)>0.1:
			piece("cone",front+Vector3(x,16.0,0.15),Vector3(0.72,2.0,0.72),pale,0,"limestone")
			piece("tree",front+Vector3(x,17.1,0.15),Vector3(0.19,0.29,0.19),Color("#968a6d"),0,"metal")
	for x in [-9.0,-5.4,-1.8,1.8,5.4,9.0]:
		arch_window(front+Vector3(x,8.0,0.20),PI,2.35,3.9)
		arch_window(front+Vector3(x,12.2,0.18),PI,1.75,2.8)
		if absf(x)>2.0: arch_window(front+Vector3(x,2.55,0.17),PI,1.6,3.15)
		flower_box(front+Vector3(x,5.52,0.55),2.52,0)
		# Decorative stone gable with a rising roofline and tracery.
		for j in range(5):
			box(front+Vector3(x,15.28+j*0.46,0.04),Vector3(3.20-j*0.60,0.50,0.64),stone,0,"limestone")
			box(front+Vector3(x,15.51+j*0.46,0.12),Vector3(3.35-j*0.60,0.12,0.75),pale,0,"limestone")
	# Entry set behind a semicircular arch, steps and stone balustrades.
	arch_window(front+Vector3(0,2.4,0.40),PI,3.0,5.0)
	for step in range(5):
		box(front+Vector3(0,0.14+step*0.17,0.6+(4-step)*0.28),Vector3(5.2,0.22,0.44),stone,0,"limestone")
	for side in [-1,1]:
		box(front+Vector3(side*2.7,0.67,1.4),Vector3(0.4,0.84,2.3),pale,0,"limestone")
		for q in range(5):
			piece("cylinder",front+Vector3(side*2.7,0.98,0.7+q*0.43),Vector3(0.16,0.65,0.16),pale,0,"limestone")
		box(front+Vector3(side*2.7,1.34,1.53),Vector3(0.32,0.18,2.4),pale,0,"limestone")
	# Sculptural relief discs and subtle civic signage.
	for x in [-7.2,0.0,7.2]:
		piece_basis("disk",front+Vector3(x,11.0,0.49),Vector3(0.55,0.12,0.55),pale,Basis(Vector3.RIGHT,PI/2),"limestone")
	flag(front+Vector3(-2.2,4.1,0.65),0,[Color("#202223"),Color("#ebc237"),Color("#b93933")])
	flag(front+Vector3(3.6,4.1,0.65),0,[Color("#e7c13e"),Color("#444039"),Color("#e7c13e")])

func make_routes() -> void:
	# Loops on outer road grid; clockwise one-way demo traffic.
	traffic_routes = [
		[Vector3(-141,0.05,-141),Vector3(-141,0.05,141),Vector3(141,0.05,141),Vector3(141,0.05,-141)],
		[Vector3(-69,0.05,-69),Vector3(69,0.05,-69),Vector3(69,0.05,69),Vector3(-69,0.05,69)],
		[Vector3(-141,0.05,-75),Vector3(-75,0.05,-75),Vector3(-75,0.05,-141),Vector3(-141,0.05,-141)],
		[Vector3(75,0.05,75),Vector3(141,0.05,75),Vector3(141,0.05,141),Vector3(75,0.05,141)]
	]
	pedestrian_routes = [
		[Vector3(-27,0.25,8),Vector3(-27,0.25,46),Vector3(24,0.25,46),Vector3(24,0.25,8)],
		[Vector3(-27,0.25,-20),Vector3(-27,0.25,7),Vector3(17,0.25,7),Vector3(17,0.25,-20)],
		[Vector3(-56,0.25,-10),Vector3(-56,0.25,-53),Vector3(2,0.25,-53),Vector3(2,0.25,-10)],
		[Vector3(-79,0.12,9),Vector3(-79,0.12,63),Vector3(-130,0.12,63),Vector3(-130,0.12,9)],
		[Vector3(79,0.12,9),Vector3(79,0.12,63),Vector3(130,0.12,63),Vector3(130,0.12,9)]
	]
