extends Node3D
## Deterministic handcrafted/procedural city; no external map or asset dependencies.
const G = preload("res://scripts/geometry.gd")
const ROADS = [-144.0,-72.0,0.0,72.0,144.0]
const ROAD_HALF = 6.0
const EDGE = 205.0
const BRICK = Color("#985f48")
const STONE = Color("#c8b698")
const DARK = Color("#293d42")
const ROOF = Color("#744538")
const GLASS = Color("#42616b")
const ROAD = Color("#55575b")
const WALK = Color("#b8aca0")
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
	cylinder.radial_segments = 10
	primitives["cylinder"] = cylinder
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 6
	primitives["cone"] = cone
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 7
	sphere.rings = 4
	primitives["tree"] = sphere
	primitives["roof"] = G.roof_mesh()
	make_ground()
	make_streets()
	make_blocks()
	make_square()
	make_river()
	make_boundaries()
	make_routes()
	flush()
	print("CITY: %d scenery instances, %d map footprints, %d parked cars" % [instance_count,map_blocks.size(),car_spawns.size()])

func piece(kind: String, p: Vector3, s: Vector3, color: Color, yaw: float = 0.0) -> void:
	var cell := Vector2i(floori(p.x / 96.0), floori(p.z / 96.0))
	var key := "%s:%d:%d" % [kind,cell.x,cell.y]
	if not batches.has(key):
		batches[key] = {"kind":kind,"transforms":[],"colors":[]}
	var b: Dictionary = batches[key]
	b.transforms.append(Transform3D(Basis(Vector3.UP,yaw) * Basis.from_scale(s),p))
	b.colors.append(color)
	instance_count += 1

func box(p: Vector3, s: Vector3, c: Color, yaw: float = 0.0) -> void:
	piece("box",p,s,c,yaw)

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
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	for key in batches:
		var b: Dictionary = batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = primitives[b.kind]
		mm.instance_count = b.transforms.size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,b.transforms[i])
			mm.set_instance_color(i,b.colors[i])
		var node := MultiMeshInstance3D.new()
		node.name = key.replace(":","_")
		node.multimesh = mm
		node.material_override = mat
		# Large ground planes should never cast shadows onto the city.
		if b.transforms.size() == 1 and b.transforms[0].basis.get_scale().length() > 200.0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch_root.add_child(node)
	if not "--preview-data" in OS.get_cmdline_user_args(): batches.clear()

func make_ground() -> void:
	box(Vector3(0,-0.56,0),Vector3(400,1,410),Color("#8b8b68"))
	solid(Vector3(0,-0.55,0),Vector3(410,1,420))
	# Flat world with seamless terrain; roads are slightly raised visually.
	for x in ROADS:
		for z in ROADS:
			box(Vector3(x,-0.028,z),Vector3(14,0.04,14),ROAD)

func in_square(x: float,z: float) -> bool:
	return absf(x)<34.0 and absf(z)<34.0

func make_streets() -> void:
	for x in ROADS:
		box(Vector3(x,-0.035,0),Vector3(12,0.05,342),ROAD)
		for edge in [-1,1]:
			box(Vector3(x+edge*6.9,0.045,0),Vector3(1.8,0.15,342),WALK)
			box(Vector3(x+edge*6.02,0.045,0),Vector3(0.16,0.13,342),Color("#d4c5af"))
		for i in range(-166,167,8):
			if not in_square(x,float(i)) and not near_cross(float(i)):
				box(Vector3(x,0.004,i),Vector3(0.13,0.012,3.8),Color("#d9d4b8"))
	for z in ROADS:
		box(Vector3(0,-0.033,z),Vector3(342,0.05,12),ROAD)
		for edge in [-1,1]:
			box(Vector3(0,0.043,z+edge*6.9),Vector3(342,0.15,1.8),WALK)
			box(Vector3(0,0.045,z+edge*6.02),Vector3(342,0.13,0.16),Color("#d4c5af"))
		for i in range(-166,167,8):
			if not in_square(float(i),z) and not near_cross(float(i)):
				box(Vector3(i,0.006,z),Vector3(3.8,0.012,0.13),Color("#d9d4b8"))
	# Marked crossings at all non-square junctions.
	for x in ROADS:
		for z in ROADS:
			# Restore asphalt at intersections above sidewalks.
			box(Vector3(x,0.125,z),Vector3(15.6,0.03,15.6),ROAD)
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
	var palette := [Color("#ac7157"),Color("#bd986f"),Color("#d7c9a8"),Color("#a56d56"),Color("#ceb6a1"),Color("#aeb6af"),Color("#d9bb8f")]
	for xi in range(4):
		for zi in range(4):
			var x: float = ROADS[xi]+36.0
			var z: float = ROADS[zi]+36.0
			var central := absf(x)<40.0 and absf(z)<40.0
			if central:
				continue
			box(Vector3(x,0.045,z),Vector3(56,0.17,56),Color("#a99d8b"))
			box(Vector3(x,0.14,z),Vector3(27,0.035,27),Color("#758769"))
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
	box(origin+Vector3.UP*h/2,Vector3(w,h,d),c,yaw)
	solid(origin+Vector3.UP*h/2,Vector3(w,h,d),yaw)
	map_blocks.append(Rect2(Vector2(p.x- (w if absf(r.x)>0.5 else d)/2,p.z- (d if absf(r.x)>0.5 else w)/2),Vector2(w,d) if absf(r.x)>0.5 else Vector2(d,w)))
	var roof_c: Color = [ROOF,Color("#5a5352"),Color("#8c5744")][rng.randi_range(0,2)]
	piece("roof",origin+Vector3.UP*(h+1.35),Vector3(w+0.3,2.7,d+0.4),roof_c,yaw)
	box(origin+Vector3.UP*(h-0.15),Vector3(w+0.35,0.21,d+0.35),c.lightened(0.2),yaw)
	box(origin+Vector3.UP*(h+2.25)+r*w*0.23,Vector3(0.72,1.8,0.76),BRICK,yaw)
	box(origin+Vector3.UP*(h+3.1)+r*w*0.23,Vector3(0.91,0.19,0.92),DARK,yaw)
	var face := origin+f*(d/2+0.025)
	var floors := maxi(2,floori(h/2.55))
	var rows := maxi(2,floori(w/2.6))
	for floor_ in range(1,floors):
		var yy := 1.35+floor_*2.2
		if yy+0.8>h-0.45: break
		box(face+Vector3.UP*(yy-1.11),Vector3(w,0.12,0.21),c.lightened(0.18),yaw)
		for j in rows:
			var offset := -w/2 + (j+0.5)*w/rows
			window(face+r*offset+Vector3.UP*yy,yaw,1.18,1.55)
	# Distinct stepped gables on selected facades.
	if rng.randf()<0.44:
		for i in range(4):
			box(face+Vector3.UP*(h+0.24+i*0.45),Vector3(w*(1.0-i*0.21),0.50,0.48),c,yaw)
		window(face+Vector3.UP*(h+0.8),yaw,0.57,0.74)
	if shop:
		box(face+Vector3.UP*1.50,Vector3(w-0.60,2.55,0.24),c.darkened(0.4),yaw)
		for j in range(3):
			window(face + f*0.14 + r*((j-1)*w*0.28)+Vector3.UP*1.46,yaw,w*0.23,1.88)
		box(face+Vector3.UP*2.83,Vector3(w-0.48,0.58,0.3),Color("#303c3c"),yaw)
		var awning_color: Color = [Color("#854c45"),Color("#416f69"),Color("#cfad73")][rng.randi_range(0,2)]
		for j in range(10):
			box(face+f*0.66+r*(-w*0.45+j*w*0.10)+Vector3.UP*2.52,Vector3(w*0.10,0.18,1.4),awning_color if j%2==0 else Color("#e6d7bd"),yaw)
	else:
		box(face+Vector3.UP*1.13,Vector3(1.18,2.26,0.20),DARK,yaw)
		box(face+f*0.13+Vector3.UP*0.83,Vector3(0.94,1.48,0.10),c.darkened(0.40),yaw)
		for s in [-1,1]:
			window(face+r*s*w*0.31+Vector3.UP*1.6,yaw,1.18,1.42)

func window(p: Vector3,yaw: float,w: float,h: float) -> void:
	var f := Vector3(0,0,-1).rotated(Vector3.UP,yaw)
	box(p,Vector3(w+0.20,h+0.19,0.14),Color("#cabda7"),yaw)
	box(p+f*0.085,Vector3(w,h,0.09),GLASS,yaw)
	box(p+f*0.15,Vector3(0.065,h,0.065),Color("#c1b6a4"),yaw)
	box(p+f*0.15+Vector3.UP*0.15,Vector3(w,0.065,0.065),Color("#c1b6a4"),yaw)
	box(p+f*0.14-Vector3.UP*h/2,Vector3(w+0.32,0.15,0.27),STONE,yaw)

func tree(p: Vector3,h: float) -> void:
	piece("cylinder",p+Vector3.UP*h*0.32,Vector3(0.3,h*0.64,0.3),Color("#6b5140"))
	piece("tree",p+Vector3.UP*h*0.74,Vector3(h*0.76,h*0.73,h*0.76),Color("#627f53"))
	piece("tree",p+Vector3(0.55,h*0.83,-0.2),Vector3(h*0.55,h*0.58,h*0.55),Color("#7e965b"))
	solid(p+Vector3.UP*0.95,Vector3(0.45,1.9,0.45))

func streetlamp(p: Vector3) -> void:
	piece("cylinder",p+Vector3.UP*1.9,Vector3(0.13,3.8,0.13),Color("#303b3c"))
	box(p+Vector3.UP*0.17,Vector3(0.36,0.34,0.36),DARK)
	box(p+Vector3(0,3.77,-0.32),Vector3(0.11,0.12,0.72),DARK)
	box(p+Vector3(0,3.68,-0.66),Vector3(0.35,0.18,0.47),Color("#ded4ae"))
	box(p+Vector3(0,3.81,-0.66),Vector3(0.43,0.12,0.55),DARK)

func bench(p: Vector3,yaw: float) -> void:
	box(p+Vector3.UP*0.48,Vector3(2.25,0.12,0.55),Color("#806243"),yaw)
	var z := Vector3(0,0,0.25).rotated(Vector3.UP,yaw)
	box(p+z+Vector3.UP*0.86,Vector3(2.25,0.34,0.12),Color("#806243"),yaw)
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
	box(Vector3(0,0.17,0),Vector3(124,0.12,124),Color("#b9ab98"))
	solid(Vector3(0,0.08,0),Vector3(124,0.30,124))
	for i in range(-60,61,3):
		box(Vector3(i,0.237,0),Vector3(0.035,0.01,123),Color("#978d80"))
		box(Vector3(0,0.238,i),Vector3(123,0.01,0.035),Color("#978d80"))
	# Market paving inset, orientation markings, benches and planters.
	box(Vector3(0,0.243,10),Vector3(43,0.025,43),Color("#c8bba3"))
	for i in range(-20,21,2):
		box(Vector3(i,0.263,10),Vector3(0.055,0.012,42.6),Color("#a69d8e"))
		box(Vector3(0,0.264,10+i),Vector3(42.6,0.012,0.055),Color("#a69d8e"))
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
			var p := Vector3(side*39.0,0.25,z)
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
		house(Vector3(-43+i*9,0.23,55),8.65,9,10.4+rng.randf_range(-1,2),0,Color("#c2a787"),true)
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
	box(p+Vector3.UP*5.0,Vector3(22,10,12),facade)
	solid(p+Vector3.UP*5.0,Vector3(22,10,12))
	piece("roof",p+Vector3.UP*12,Vector3(22.6,4,12.5),Color("#645250"),PI/2)
	for x in [-8.0,-4.0,4.0,8.0]:
		for y in [2.4,6.6]:
			window(p+Vector3(x,y,6.06),PI,1.65,2.35)
	for i in range(5):
		box(p+Vector3(-8.8+i*4.4,9.78,6.04),Vector3(0.72,1.9,0.55),trim)
	# Belfry tower with recessed clock, pilasters, crenellated parapet and spire.
	var t := p+Vector3(0,0,0.6)
	box(t+Vector3.UP*13.8,Vector3(6.6,27.6,6.6),trim)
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
			window(t+forward*3.34+Vector3.UP*y,angle,1.2,2.8)
		var disk_center := t+forward*3.55+Vector3.UP*24.8
		# Clock represented by inset circular polygon and twelve hour studs.
		for k in range(12):
			var r := Vector3(1,0,0).rotated(Vector3.UP,angle)
			var theta := k*TAU/12
			box(disk_center+r*sin(theta)*1.12+Vector3.UP*cos(theta)*1.12,Vector3(0.11,0.15,0.2),DARK,angle)
		box(disk_center+Vector3.UP*0.37,Vector3(0.13,0.75,0.17),DARK,angle)
		box(disk_center+Vector3(0.36,0,0).rotated(Vector3.UP,angle),Vector3(0.72,0.13,0.17),DARK,angle)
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
	box(p+Vector3.UP*8.0,Vector3(19,16,24),stone)
	solid(p+Vector3.UP*8,Vector3(19,16,24))
	piece("roof",p+Vector3.UP*20,Vector3(20,8,25),Color("#555c5c"))
	# Side aisles, buttresses and high narrow Gothic windows.
	for sx in [-1,1]:
		box(p+Vector3(sx*11.2,5.1,0),Vector3(4.5,10.2,22),stone.darkened(0.08))
		solid(p+Vector3(sx*11.2,5.1,0),Vector3(4.5,10.2,22))
		for z in [-9.0,-3.0,3.0,9.0]:
			box(p+Vector3(sx*13.1,6,z),Vector3(1.55,12,1.25),trim)
			window(p+Vector3(sx*9.6,13,z), -sx*PI/2,1.45,3.9)
	# Broad gabled entrance visible from square; no invented tall spire.
	for i in range(7):
		box(p+Vector3(0,16.3+i*0.78,12.2),Vector3(19-i*2.4,0.88,0.45),stone)
	for sx in [-1,1]:
		box(p+Vector3(sx*8.7,11,12.1),Vector3(1.35,22,1.4),trim)
		piece("cone",p+Vector3(sx*8.7,23.1,12.1),Vector3(1.75,3,1.75),stone)
	box(p+Vector3(0,3.2,12.3),Vector3(3.4,6.4,0.5),DARK)
	window(p+Vector3(0,12.7,12.3),PI,3.1,5.2)
	box(p+Vector3(0,12.7,12.55),Vector3(0.22,5.2,0.13),trim)
	# Layered pointed entrance and ornamental facade strips.
	for sx in [-1,1]:
		box(p+Vector3(sx*1.93,3.8,12.58),Vector3(0.53,7.6,0.55),trim)
		box(p+Vector3(sx*2.35,3.8,12.44),Vector3(0.26,7.6,0.63),stone.darkened(0.12))
		for y in [4.1,8.4,14.7]:
			box(p+Vector3(sx*6.2,y,12.45),Vector3(0.68,0.35,0.45),trim)
		window(p+Vector3(sx*5.5,11.4,12.38),PI,1.45,3.8)
	for k in range(5):
		box(p+Vector3(0,6.6+k*0.36,12.58),Vector3(4.0-k*0.68,0.40,0.55),trim)
	for yy in [5.0,9.0,15.8]:
		box(p+Vector3(0,yy,12.24),Vector3(18.1,0.16,0.30),trim)
	sign3d("SINT-MARTINUS",p+Vector3(0,7.2,12.90),0,38)

func make_river() -> void:
	# Dender-inspired waterfront uses a blue canal inset on eastern edge.
	box(Vector3(181,-0.02,0),Vector3(25,0.06,371),Color("#487e86"))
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
		box(Vector3(180,0.17,z),Vector3(53,0.31,12),ROAD)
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
