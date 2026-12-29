extends RefCounted
## Original physically-based material library, shared across world batches.
static var cache: Dictionary = {}
static func surface(kind: String, color: Color = Color.WHITE, instanced: bool = true) -> Material:
	var key := "%s|%s|%s" % [kind,color.to_html(),str(instanced)]
	if cache.has(key): return cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color=color
	m.vertex_color_use_as_albedo=instanced
	m.roughness=0.86
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var scales := {"brick":0.50,"limestone":0.42,"flagstone":0.48,"cobble":0.52,"slate":0.38,"asphalt":0.30,"wood":0.5,"bark":0.8,"foliage":0.7,"fabric":1.5,"ground":0.24}
	if scales.has(kind):
		var path := "res://assets/materials/%s.jpg" % kind
		var np := "res://assets/materials/%s_n.jpg" % kind
		if ResourceLoader.exists(path):
			m.albedo_texture=load(path)
			m.uv1_triplanar=true
			m.uv1_world_triplanar=instanced
			m.uv1_scale=Vector3.ONE*float(scales[kind])
			m.uv1_triplanar_sharpness=5.0
			if ResourceLoader.exists(np):
				m.normal_enabled=true
				m.normal_texture=load(np)
				m.normal_scale=0.65 if kind in ["cobble","brick","limestone","slate","bark"] else 0.35
	elif kind=="glass":
		m.roughness=0.19
		m.metallic=0.27
		m.metallic_specular=0.72
	elif kind=="metal":
		m.roughness=0.38
		m.metallic=0.46
	elif kind=="paint":
		m.roughness=0.27
		m.metallic=0.16
		m.clearcoat_enabled=true
		m.clearcoat=0.65
		m.clearcoat_roughness=0.22
	elif kind=="light":
		m.roughness=0.28
		m.emission_enabled=true
		m.emission=Color("#ffe3a2")
		m.emission_energy_multiplier=0.65
	elif kind=="water":
		m.roughness=0.15
		m.metallic=0.20
		m.metallic_specular=0.85
	cache[key]=m
	return m
