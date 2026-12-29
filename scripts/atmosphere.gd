extends Node3D
## Bounded local weather, true clock and pooled street lights. No full-screen shaders needed.
var game: Node
var clock := 13.5
var weather := 0
var weather_names := ["Helder","Bewolkt","Regen"]
var wetness := 0.0
var light_pool: Array[OmniLight3D] = []
var rain: MultiMeshInstance3D
var rain_positions: Array[Vector3] = []
var light_timer := 0.0
var weather_timer := 0.0
var light_points: Array = []
var audio_rain: AudioStreamPlayer
var interior := false
var local_light: OmniLight3D

func setup(g:Node)->void:
	game=g
	for p in game.city.lamp_positions: light_points.append(p+Vector3.UP*3.55)
	for i in range(8):
		var l:=OmniLight3D.new()
		l.light_color=Color("#ffd6a4")
		l.light_energy=1.8
		l.omni_range=10.5
		l.omni_attenuation=1.45
		l.shadow_enabled=false
		add_child(l)
		l.visible=false
		light_pool.append(l)
	var drop:=BoxMesh.new()
	drop.size=Vector3(0.012,0.42,0.012)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(0.66,0.8,0.92,0.42)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material=mat
	rain=MultiMeshInstance3D.new()
	rain.multimesh=MultiMesh.new()
	rain.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	rain.multimesh.mesh=drop
	rain.multimesh.instance_count=420
	rain.multimesh.custom_aabb=AABB(Vector3(-13,-3,-13),Vector3(26,20,26))
	rain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)
	for i in range(420):
		rain_positions.append(Vector3(randf_range(-12,12),randf_range(-2,15),randf_range(-12,12)))
	rain.visible=false
	audio_rain=AudioStreamPlayer.new()
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=22050
	var bytes:=PackedByteArray()
	bytes.resize(44100*2)
	var prev:=0.0
	for i in range(44100):
		var noise:=randf_range(-1,1)
		prev=lerpf(prev,noise,.18)
		bytes.encode_s16(i*2,int((noise-prev)*4500+prev*2600))
	wav.data=bytes
	wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
	wav.loop_end=44100
	audio_rain.stream=wav
	audio_rain.volume_db=-27
	add_child(audio_rain)
	local_light=OmniLight3D.new()
	local_light.light_color=Color("#ffe3c3")
	local_light.light_energy=0.45
	local_light.omni_range=7
	add_child(local_light)
	local_light.visible=false
	apply()

func time_label()->String:
	var minutes:=floori(clock*60)
	return "%02d:%02d"%[(minutes/60)%24,minutes%60]

func is_dark()->bool:
	return clock<6.5 or clock>20.0

func cycle_weather()->void:
	weather=(weather+1)%weather_names.size()
	apply()

func advance_time(hours:float)->void:
	clock=fposmod(clock+hours,24.0)
	apply()

func set_indoor(on:bool)->void:
	interior=on
	apply()

func apply()->void:
	if not is_instance_valid(game):return
	var sun_height:=sin((clock-6.0)/24.0*TAU)
	var daylight:=clampf(sun_height*1.35,0.0,1.0)
	var twilight:=clampf(1.0-absf(sun_height)*4,0,1)
	var cloud:=0.50 if weather==1 else (0.77 if weather==2 else 0.0)
	game.sun.rotation_degrees=Vector3(-maxf(5,absf(sun_height)*62),clock/24.0*360.0-180.0,0)
	game.sun.light_energy=lerpf(0.08,1.55,daylight)*(1.0-cloud*0.68)
	game.sun.light_color=Color("#b9c9ed").lerp(Color("#fff1d2"),daylight).lerp(Color("#ffc68e"),twilight*0.65)
	game.sky_material.sky_top_color=Color("#121d36").lerp(Color("#477eb7"),daylight).lerp(Color("#727c89"),cloud*0.75)
	game.sky_material.sky_horizon_color=Color("#2d3953").lerp(Color("#dbe3eb"),daylight).lerp(Color("#b18a79"),twilight*0.52)
	game.sky_material.sky_cover_modulate=Color(0.75,0.80,0.87,0.58+cloud*.35)
	game.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	game.environment.ambient_light_color=Color("#8194b8").lerp(Color("#d0dbe0"),daylight)
	game.environment.ambient_light_energy=lerpf(.43,.88,daylight)*(1-cloud*.22)
	game.city.set_night(1.0-daylight)
	game.environment.fog_density=.0010+cloud*.004
	game.environment.fog_light_color=Color("#33425b").lerp(Color("#b4c4cb"),daylight)
	game.environment.fog_enabled=not interior and game.cfg("fog")==1
	game.environment.tonemap_exposure=1.08 if daylight>.35 else 1.20
	game.environment.tonemap_exposure*=[.85,1.,1.15,1.30][game.cfg("brightness")]
	if interior:
		game.environment.ambient_light_color=Color("#ded5c7")
		game.environment.ambient_light_energy=.68
		game.sun.light_energy=0.0
		game.environment.tonemap_exposure=1.0
	rain.visible=weather==2 and not interior
	rain.multimesh.visible_instance_count=[100,240,420][game.cfg("rain")]
	audio_rain.volume_db=-27+[-70.,-10.,0.,5.][game.cfg("weatheraudio")]
	if rain.visible and not audio_rain.playing and DisplayServer.get_name()!="headless":audio_rain.play()
	elif not rain.visible:audio_rain.stop()

func _process(delta:float)->void:
	if not is_instance_valid(game) or game.paused or game.map_open:return
	if game.cfg("clockrun")==1:clock=fposmod(clock+delta/[210.,105.,45.][game.cfg("timespeed")],24)
	weather_timer+=delta
	if weather_timer>105.0:
		weather_timer=0
		if game.cfg("autoweather")==1 and randf()<.28: cycle_weather()
	wetness=move_toward(wetness,1.0 if weather==2 else 0.0,delta*.11)
	light_timer-=delta
	if light_timer<=0:
		light_timer=.5
		apply()
		game.city.set_wetness(wetness)
		var focus:Vector3=game.focus_position()
		var sorted:=light_points.duplicate()
		sorted.sort_custom(func(a,b):return a.distance_squared_to(focus)<b.distance_squared_to(focus))
		for i in light_pool.size():
			var l:=light_pool[i]
			l.visible=game.cfg("lights")==1 and is_dark() and not interior and i<[2,5,8][game.quality] and i<sorted.size() and sorted[i].distance_to(focus)<75
			if l.visible:l.global_position=sorted[i]
		local_light.visible=interior
		if interior:local_light.global_position=game.player.position+Vector3.UP*2.7
	if rain.visible:
		rain.global_position=game.focus_position()+Vector3.UP*1.2
		for i in rain.multimesh.visible_instance_count:
			var p:=rain_positions[i]
			p+=Vector3(.9,-13.5,1.1)*delta
			if p.y< -2:p=Vector3(randf_range(-12,12),randf_range(12,15),randf_range(-12,12))
			rain_positions[i]=p
			rain.multimesh.set_instance_transform(i,Transform3D(Basis(Vector3.FORWARD,-.06),p))
