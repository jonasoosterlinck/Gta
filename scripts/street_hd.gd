extends Node
## Only the current street's atlas is decoded at a time; ordinary geometry remains loaded.
## Custom file extensions avoid loading every giant texture into GPU memory during import.
const SHADER_CODE = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D col_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D nor_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 slot = vec2(0.0);
uniform float wetness = 0.0;
uniform float bump = 0.42;
void fragment() {
	vec2 cell_uv = (fract(UV) * 0.246 + vec2(0.002)) + slot * 0.25;
	vec4 c = texture(col_tex, cell_uv);
	vec3 m = texture(mask_tex, cell_uv).rgb;
	ALBEDO = c.rgb * tint * (1.0-wetness*0.15);
	NORMAL_MAP = texture(nor_tex, cell_uv).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = clamp(m.r - wetness*0.48, 0.18, 0.96);
	AO = m.g;
	SPECULAR = 0.30 + wetness * 0.25;
}
"""
const SLOTS={"limestone":0,"brick_red":1,"brick_brown":2,"brick_buff":3,"plaster_cream":4,"plaster_white":5,"plaster_sand":6,"roof_red":7,"roof_slate":8,"roof_brown":9,"roof_gray":10,"sidewalk":11,"asphalt":12,"plaza":13,"shared":14,"trim":15}
var game:Node
var shader:Shader
var level:=2
var active_id:=0
var requested_id:=0
var active_level:=0
var timer:=0.0
var worker:Thread
var materials:Array[ShaderMaterial]=[]
var catalog:Dictionary={}
var data_bytes:=0
var max_dimension:=4096
var variant:="full"
var loaded_count:=0
var loaded_dimension:=0
var magnitudes:=[0,1536,2560,4096]

func setup(g:Node)->void:
	game=g
	shader=Shader.new()
	shader.code=SHADER_CODE
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/streets/catalog.json"))
	if data is Dictionary:
		data_bytes=int(data.get("bytes",0))
		variant=str(data.get("variant","full"))
		max_dimension=0
		for p in data.get("sets",[]):
			catalog[int(p.id)]=p
			max_dimension=maxi(max_dimension,int(p.dimension))

func load_set(id:int,limit:int)->Dictionary:
	var images:Array[Image]=[]
	for suffix in ["color8","normal8","rough8"]:
		var path:="res://assets/streets/street_%03d.%s"%[id,suffix]
		var bytes:=FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():return {}
		var img:=Image.new()
		if img.load_jpg_from_buffer(bytes)!=OK:return {}
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width()>limit:img.resize(limit,limit,Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps(suffix=="normal8")
		images.append(img)
	return {"id":id,"limit":limit,"images":images}

func clear_active()->void:
	if active_id>0:
		for e in game.city.hd_surfaces.get(active_id,[]):
			if is_instance_valid(e.node):e.node.set_surface_override_material(e.surface,null)
	active_id=0
	materials.clear()
	loaded_dimension=0

func apply_set(result:Dictionary)->void:
	if result.is_empty():return
	if int(result.id)!=requested_id or level==0:return
	clear_active()
	var ims:Array=result.images
	var color:=ImageTexture.create_from_image(ims[0])
	var normal:=ImageTexture.create_from_image(ims[1])
	var rough:=ImageTexture.create_from_image(ims[2])
	var shared:Dictionary={}
	active_id=int(result.id)
	active_level=level
	loaded_dimension=ims[0].get_width()
	for e in game.city.hd_surfaces.get(active_id,[]):
		var base:StandardMaterial3D=e.base
		var key:String=str(e.label)+str(base.albedo_color)
		if not shared.has(key):
			var mat:=ShaderMaterial.new()
			mat.shader=shader
			mat.set_shader_parameter("col_tex",color)
			mat.set_shader_parameter("nor_tex",normal)
			mat.set_shader_parameter("mask_tex",rough)
			mat.set_shader_parameter("tint",Vector3(base.albedo_color.r,base.albedo_color.g,base.albedo_color.b))
			mat.set_shader_parameter("slot",Vector2(int(e.slot)%4,floori(float(e.slot)/4.0)))
			mat.set_shader_parameter("bump",.6 if int(e.slot) in [0,1,2,3,7,8,9,10,11,13,14] else .34)
			var ground:bool=int(e.slot) in [11,12,13,14]
			mat.set_meta("wet_ground",ground)
			mat.set_shader_parameter("wetness",game.atmosphere.wetness if ground else 0.0)
			shared[key]=mat
			materials.append(mat)
		e.node.set_surface_override_material(e.surface,shared[key])
	loaded_count+=1

func _process(delta:float)->void:
	if not is_instance_valid(game) or not game.ready_to_play:return
	if worker!=null and not worker.is_alive():
		var result:Dictionary=worker.wait_to_finish()
		worker=null
		if not result.is_empty() and level>0 and int(result.limit)==magnitudes[level] and int(result.id)==game.city.street_id(game.focus_position()):apply_set(result)
	if DisplayServer.get_name()=="headless":return
	if level==0:
		if active_id>0:clear_active()
		return
	timer-=delta
	if timer>0:return
	timer=.65
	var p:Vector3=game.focus_position()
	var id:int=game.city.street_id(p)
	if id!=active_id or active_level!=level:
		if worker==null and catalog.has(id) and game.city.hd_surfaces.has(id):
			requested_id=id
			worker=Thread.new()
			worker.start(load_set.bind(id,magnitudes[level]))
	if active_id>0:
		for mat in materials:
			if mat.get_meta("wet_ground",false):mat.set_shader_parameter("wetness",game.atmosphere.wetness*.5)

func _exit_tree()->void:
	if worker!=null:worker.wait_to_finish()
