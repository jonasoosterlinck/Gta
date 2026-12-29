extends RefCounted
## Shared original geometry primitives. World geometry is instanced by cell.
static func material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.86
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.35
	return m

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

static func mesh_profile(parent: Node3D, position_: Vector3, size_: Vector3, color: Color, taper: float = 0.88, rotation_: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	# Octagonal, chamfered silhouette gives character limbs rounded low-poly edges.
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.5*taper
	m.bottom_radius = 0.5
	m.height = 1.0
	m.radial_segments = 8
	n.mesh=m
	n.scale=size_
	n.material_override=material(color)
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
	m.radial_segments=10
	m.rings=5
	n.mesh=m
	n.scale=size_
	n.material_override=material(color)
	n.position=position_
	n.visibility_range_end=100.0
	parent.add_child(n)
	return n
