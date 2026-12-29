extends RefCounted
## Shared original geometry primitives. World geometry is instanced by cell.
const M = preload("res://scripts/materials.gd")
static var smooth_meshes: Dictionary = {}
static func material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	return M.surface("light" if emissive else "plain",color,false)

static func cloth(color:Color) -> StandardMaterial3D:
	return M.surface("fabric",color,false)

static func rounded_mesh() -> ArrayMesh:
	if smooth_meshes.has("rounded"): return smooth_meshes["rounded"]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps:=8
	var inset:=0.39
	var bevel:=0.11
	# Smooth bevelled box, six consistently clockwise face grids.
	var axes:Array[Vector3]=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
	for normal in axes:
		var u:=Vector3.UP.cross(normal).normalized()
		if u.length()<0.1: u=Vector3.RIGHT
		var v:=normal.cross(u).normalized()
		for i in range(steps):
			for j in range(steps):
				for index in [Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j),Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1)]:
					var uu:=float(index.x)/steps-0.5
					var vv:=float(index.y)/steps-0.5
					var p:=normal*0.5+u*uu+v*vv
					var center:=Vector3(clampf(p.x,-inset,inset),clampf(p.y,-inset,inset),clampf(p.z,-inset,inset))
					var n:Vector3=(p-center).normalized()
					st.set_normal(n)
					st.set_uv(Vector2(uu+0.5,vv+0.5))
					st.add_vertex(center+n*bevel)
	var result:=st.commit()
	smooth_meshes["rounded"]=result
	return result

static func mesh_rounded(parent:Node3D,p:Vector3,s:Vector3,c:Color,kind:String="plain",rot:Vector3=Vector3.ZERO)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=rounded_mesh()
	n.scale=s
	n.position=p
	n.rotation=rot
	n.material_override=M.surface(kind,c,false)
	n.visibility_range_end=130.0
	parent.add_child(n)
	return n

static func mesh_box(parent: Node3D, position_: Vector3, size_: Vector3, color: Color, rotation_: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size_
	n.mesh = m
	n.material_override = material(color)
	n.visibility_range_end = 115.0
	n.position = position_
	n.rotation = rotation_
	parent.add_child(n)
	return n

static func mesh_cylinder(parent: Node3D, position_: Vector3, radius: float, height: float, color: Color, rotation_: Vector3 = Vector3.ZERO, sides: int = 12) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = sides
	n.mesh = m
	n.material_override = material(color)
	n.visibility_range_end = 115.0
	n.position = position_
	n.rotation = rotation_
	parent.add_child(n)
	return n

static func roof_mesh() -> ArrayMesh:
	# Unit triangular prism, ridge runs along local Z.
	var a := Vector3(-0.5,-0.5,-0.5)
	var b := Vector3(0.5,-0.5,-0.5)
	var c := Vector3(0,0.5,-0.5)
	var d := Vector3(-0.5,-0.5,0.5)
	var e := Vector3(0.5,-0.5,0.5)
	var f := Vector3(0,0.5,0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [a,c,b,d,e,f,a,d,f,a,f,c,b,c,f,b,f,e,a,b,e,a,e,d]:
		st.add_vertex(p)
	st.generate_normals()
	return st.commit()

static func cabin_mesh() -> ArrayMesh:
	# Trapezoidal passenger cabin (positive Z rear).
	var points := [
		Vector3(-0.5,-0.5,-0.5),Vector3(0.5,-0.5,-0.5),Vector3(0.5,-0.5,0.5),Vector3(-0.5,-0.5,0.5),
		Vector3(-0.42,0.5,-0.29),Vector3(0.42,0.5,-0.29),Vector3(0.42,0.5,0.31),Vector3(-0.42,0.5,0.31)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0,4,5,0,5,1,1,5,6,1,6,2,2,6,7,2,7,3,3,7,4,3,4,0,4,7,6,4,6,5,0,1,2,0,2,3]:
		st.add_vertex(points[i])
	st.generate_normals()
	return st.commit()

static func car_shell_mesh() -> ArrayMesh:
	if smooth_meshes.has("car_shell"): return smooth_meshes["car_shell"]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zs:Array[float]=[-0.50,-0.47,-0.40,-0.30,-0.18,0.0,0.18,0.32,0.43,0.48,0.50]
	var ws:Array[float]=[0.36,0.43,0.48,0.5,0.495,0.48,0.49,0.5,0.47,0.42,0.35]
	var hi:Array[float]=[0.22,0.32,0.42,0.47,0.5,0.5,0.48,0.43,0.37,0.30,0.21]
	var ring:=PackedVector2Array([Vector2(-0.74,-0.5),Vector2(-0.96,-0.30),Vector2(-1,0.07),Vector2(-0.94,0.29),Vector2(-0.75,0.45),Vector2(-0.44,0.50),Vector2(0.44,0.50),Vector2(0.75,0.45),Vector2(0.94,0.29),Vector2(1,0.07),Vector2(0.96,-0.30),Vector2(0.74,-0.5)])
	for i in range(zs.size()-1):
		for j in range(ring.size()):
			var j2:=(j+1)%ring.size()
			for q in [Vector2i(i,j),Vector2i(i+1,j+1 if j2!=0 else 0),Vector2i(i+1,j),Vector2i(i,j),Vector2i(i,j2),Vector2i(i+1,j2)]:
				var x:float=ring[q.y].x*ws[q.x]
				var y:float=ring[q.y].y if ring[q.y].y<0 else ring[q.y].y*hi[q.x]*2.0
				st.set_uv(Vector2(float(q.y)/ring.size(),float(q.x)/(zs.size()-1)))
				st.add_vertex(Vector3(x,y,zs[q.x]))
	for ri in [0,zs.size()-1]:
		for j in range(ring.size()):
			var k:=(j+1)%ring.size()
			var a:=Vector3(ring[j].x*ws[ri],ring[j].y if ring[j].y<0 else ring[j].y*hi[ri]*2.0,zs[ri])
			var b:=Vector3(ring[k].x*ws[ri],ring[k].y if ring[k].y<0 else ring[k].y*hi[ri]*2.0,zs[ri])
			for q in ([Vector3(0,-0.03,zs[ri]),a,b] if ri==0 else [Vector3(0,-0.03,zs[ri]),b,a]):
				st.set_uv(Vector2(q.x+0.5,q.y+0.5))
				st.add_vertex(q)
	st.index()
	st.generate_normals()
	var result:=st.commit()
	smooth_meshes["car_shell"]=result
	return result

static func profile_mesh(taper:float) -> ArrayMesh:
	var key:="profile_"+str(taper)
	if smooth_meshes.has(key): return smooth_meshes[key]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps:=20
	var ring_y:Array[float]=[-0.50,-0.43,-0.22,0.12,0.36,0.47,0.50]
	var ring_r:Array[float]=[0.24,0.43,0.49,0.49*taper,0.46*taper,0.37*taper,0.21*taper]
	for i in range(ring_y.size()-1):
		for j in range(steps):
			var indices: Array[Vector2i]=[Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j),Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1)]
			for q in indices:
				var t:=TAU*q.y/steps
				st.set_uv(Vector2(float(q.y)/steps,float(q.x)/(ring_y.size()-1)))
				st.add_vertex(Vector3(cos(t)*ring_r[q.x],ring_y[q.x],sin(t)*ring_r[q.x]))
	for ri in [0,ring_y.size()-1]:
		for j in range(steps):
			var t0:=TAU*j/steps
			var t1:=TAU*(j+1)/steps
			var a:=Vector3(cos(t0)*ring_r[ri],ring_y[ri],sin(t0)*ring_r[ri])
			var b:=Vector3(cos(t1)*ring_r[ri],ring_y[ri],sin(t1)*ring_r[ri])
			var c:=Vector3(0,ring_y[ri],0)
			for q in ([c,b,a] if ri==0 else [c,a,b]):
				st.set_uv(Vector2(0.5+q.x,0.5+q.z))
				st.add_vertex(q)
	st.index()
	st.generate_normals()
	var result:=st.commit()
	smooth_meshes[key]=result
	return result

static func mesh_profile(parent: Node3D, position_: Vector3, size_: Vector3, color: Color, taper: float = 0.88, rotation_: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=profile_mesh(taper)
	n.scale=size_
	n.material_override=cloth(color)
	n.position=position_
	n.rotation=rotation_
	n.visibility_range_end=100.0
	parent.add_child(n)
	return n

static func mesh_faceted_sphere(parent: Node3D,position_:Vector3,size_:Vector3,color:Color) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	var m:=SphereMesh.new()
	m.radius=0.5
	m.height=1.0
	m.radial_segments=24
	m.rings=14
	n.mesh=m
	n.scale=size_
	n.material_override=material(color)
	n.position=position_
	n.visibility_range_end=100.0
	parent.add_child(n)
	return n
