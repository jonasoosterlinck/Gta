extends Control
## Canvas-drawn original multi-touch HUD. Logical positions scale to landscape viewport.
var game: Node
var movement := Vector2.ZERO
var joy_id := -99
var look_id := -99
var action_ids: Dictionary = {}
var pressed: Dictionary = {}
var look_delta := Vector2.ZERO
var center := Vector2.ZERO
var joy_pos := Vector2.ZERO
var button_regions: Dictionary = {}
var paused := false
var map_open := false
var font: Font = ThemeDB.fallback_font
const INK = Color("#ecf1ed")
const TEAL = Color("#e8cb74")
const PANEL = Color(0.075,0.08,0.09,0.66)
var hint := ""
var message := ""
var message_time := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if message_time>0: message_time -= delta
	queue_redraw()

func button_held(key: String) -> bool:
	return pressed.get(key,false)

func notify(text_: String) -> void:
	message=text_
	message_time=3.0

func reset_inputs() -> void:
	joy_id=-99
	look_id=-99
	movement=Vector2.ZERO
	action_ids.clear()
	pressed.clear()
	look_delta=Vector2.ZERO

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_inputs()

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: start_touch(e.index,e.position)
		else: end_touch(e.index)
	elif e is InputEventScreenDrag:
		drag_touch(e.index,e.position,e.relative)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed: start_touch(-1,e.position)
		else: end_touch(-1)
	elif e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		drag_touch(-1,e.position,e.relative)

func start_touch(id: int,p: Vector2) -> void:
	for key in button_regions:
		if button_regions[key].has_point(p):
			action_ids[id]=key
			pressed[key]=true
			if key not in ["sprint","accelerate","brake","handbrake"]:
				game.action(key)
			return
	if paused or map_open: return
	if p.distance_to(center)<112 and joy_id==-99:
		joy_id=id
		update_joy(p)
	elif p.x>get_viewport_rect().size.x*0.40 and look_id==-99:
		look_id=id

func end_touch(id: int) -> void:
	if id==joy_id:
		joy_id=-99
		movement=Vector2.ZERO
	if id==look_id: look_id=-99
	if action_ids.has(id):
		var key: String = action_ids[id]
		action_ids.erase(id)
		pressed[key]=key in action_ids.values()

func drag_touch(id: int,p: Vector2,rel: Vector2) -> void:
	if id==joy_id: update_joy(p)
	if id==look_id:
		look_delta+=rel

func update_joy(p: Vector2) -> void:
	movement=((p-center)/56.0).limit_length()
	if movement.length()<0.09: movement=Vector2.ZERO

func consume_look() -> Vector2:
	var v := look_delta
	look_delta=Vector2.ZERO
	return v

func label(p: Vector2,s: String,sz: int=20,c: Color=INK) -> void:
	draw_string(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func centered(p: Vector2,s: String,sz: int=20,c: Color=INK) -> void:
	var w := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	label(p-Vector2(w/2,-sz*0.34),s,sz,c)

func panel(rect: Rect2,c: Color=PANEL,r: int=14) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color=c
	st.set_corner_radius_all(r)
	st.set_border_width_all(1)
	st.border_color=Color(1,1,1,0.12)
	draw_style_box(st,rect)

func action_button(key: String,p: Vector2,r: float,s: String,sub: String="",accent: bool=false) -> void:
	button_regions[key]=Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2)
	var down := button_held(key)
	draw_circle(p,r,Color(0.16,0.17,0.19,0.49) if not down else Color(0.57,0.43,0.22,0.78))
	draw_arc(p,r-1,0,TAU,48,TEAL if accent or down else Color(1,1,1,0.49),2.1,true)
	centered(p-Vector2(0,4 if sub!="" else 0),s,20 if s.length()<5 else 16,INK)
	if sub!="": centered(p+Vector2(0,18),sub,11,Color("#bcd0cc"))

func menu_button(key: String,rect: Rect2,s: String,active: bool=false) -> void:
	button_regions[key]=rect
	panel(rect,Color("#2b605f") if active else Color("#263941"),9)
	centered(rect.get_center(),s,21)

func map_uv(p:Vector2)->Vector2:
	return (p+Vector2(400,550))/1000.0

func map_draw(rect:Rect2,large:bool)->void:
	panel(rect,Color("#263b3d"),12)
	var inner:=rect.grow(-8)
	var pixels:=minf(inner.size.x,inner.size.y)
	var map_rect:=Rect2(inner.get_center()-Vector2.ONE*pixels/2,Vector2.ONE*pixels)
	draw_texture_rect(game.city.map_texture,map_rect,false)
	for car in game.cars:
		if car.available and car!=game.current_car:
			var dot:=map_rect.position+map_uv(Vector2(car.position.x,car.position.z))*pixels
			draw_circle(dot,2.1,Color("#f3b56c"))
	var p:Vector3=game.interiors.map_position() if is_instance_valid(game.interiors) else game.focus_position()
	var pt:=map_rect.position+map_uv(Vector2(p.x,p.z))*pixels
	var arrow:=PackedVector2Array([Vector2(0,-10),Vector2(-6,6),Vector2(0,3),Vector2(6,6)])
	for i in arrow.size(): arrow[i]=pt+arrow[i].rotated(-game.focus_heading())
	draw_colored_polygon(arrow,TEAL)
	draw_arc(pt,13,0,TAU,32,Color(0.6,1,0.95,0.65),1.5,true)
	if is_instance_valid(game.interiors):
		for e in game.interiors.locations:
			var dot:=map_rect.position+map_uv(Vector2(e.outside.x,e.outside.z))*pixels
			draw_circle(dot,4,Color(e.color))
			if large:label(dot+Vector2(6,12),e.type,13,Color("#ffffff"))
	if large:
		for a in game.city.landmarks:
			if a.name=="Belfort": continue
			var dot:=map_rect.position+map_uv(Vector2(a.p.x,a.p.z))*pixels
			draw_circle(dot,3,Color("#f6de93"))
			label(dot+Vector2(5,-5),a.name,13,Color("#fff7dd"))
	label(map_rect.position+Vector2(7,18),"N",14,INK)

func mini_map(o:Vector2,r:float)->void:
	draw_circle(o,r+3.0,Color(0.05,0.05,0.06,0.80))
	draw_circle(o,r,Color("#626863"))
	var pos:Vector3=game.interiors.map_position() if is_instance_valid(game.interiors) else game.focus_position()
	var zoom:=r/85.0
	var center:=Vector2(pos.x,pos.z)
	var points:=PackedVector2Array()
	var uvs:=PackedVector2Array()
	var colors:=PackedColorArray()
	for i in range(64):
		var d:=Vector2.RIGHT.rotated(TAU*i/64.0)*(r-1.6)
		points.append(o+d)
		uvs.append(map_uv(center+d/zoom))
		colors.append(Color.WHITE)
	draw_polygon(points,colors,uvs,game.city.map_texture)
	for car in game.cars:
		var dot:=o+(Vector2(car.position.x,car.position.z)-center)*zoom
		if car.available and dot.distance_to(o)<r-5.0: draw_circle(dot,2.4,Color("#f5e1b5"))
	if is_instance_valid(game.interiors):
		for e in game.interiors.locations:
			var dot:=o+(Vector2(e.outside.x,e.outside.z)-center)*zoom
			if dot.distance_to(o)<r-5.0:draw_circle(dot,3.8,Color(e.color))
	var arrow:=PackedVector2Array([Vector2(0,-12),Vector2(-8,8),Vector2(0,4),Vector2(8,8)])
	for i in arrow.size(): arrow[i]=o+arrow[i].rotated(-game.focus_heading())
	draw_colored_polygon(arrow,Color("#f1c95d"))
	draw_arc(o,r,0,TAU,90,Color(0.96,0.96,0.94,0.88),2.4,true)
	label(o+Vector2(-5,-r+15),"N",12,Color("#f2f0e5"))

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.city):return
	if not game.ready_to_play:return
	var sz := get_viewport_rect().size
	var w := sz.x
	var h := sz.y
	button_regions.clear()
	center=Vector2(117,h-118)
	if paused or map_open:
		draw_rect(Rect2(Vector2.ZERO,sz),Color(0.025,0.055,0.07,0.72))
		if map_open:
			var side := minf(h-112,w-250)
			map_draw(Rect2(Vector2((w-side)/2,62),Vector2(side,side)),true)
			label(Vector2(30,40),"STADSPLAN",26)
			menu_button("map",Rect2(w-140,18,112,42),"Sluiten",true)
		else:
			var x:=w/2-220
			var y:=h/2-230
			panel(Rect2(x-18,y-18,476,462),Color("#14242e"),17)
			centered(Vector2(w/2,y+12),"AALST DISTRICT  |  V7",30)
			centered(Vector2(w/2,y+46),"GEPAUZEERD",15,TEAL)
			menu_button("pause",Rect2(x,y+72,440,48),"Verder spelen",true)
			menu_button("map",Rect2(x,y+128,215,48),"Stadsplan")
			menu_button("day",Rect2(x+225,y+128,215,48),"Dag / nacht")
			menu_button("weather",Rect2(x,y+184,440,48),"Weer: "+str(game.atmosphere.weather_names[game.atmosphere.weather]))
			menu_button("quality",Rect2(x,y+240,440,48),"Grafisch: "+game.quality_label())
			menu_button("reset",Rect2(x,y+296,440,48),"Terug naar Grote Markt")
			centered(Vector2(w/2,y+373),"Bezochte gebouwen: %d / %d"%[game.interiors.visited.size(),game.interiors.locations.size()],18,Color("#e7e4c9"))
			centered(Vector2(w/2,y+415),"Voortgang lokaal opgeslagen",13,Color("#9eb6b4"))
		return
	mini_map(Vector2(102,102),83.0)
	button_regions["map"]=Rect2(16,16,172,172)
	var area: String = game.area_name()
	label(Vector2(200,40),area,19,Color("#f6efe0"))
	label(Vector2(200,62),game.atmosphere.time_label()+"  |  "+str(game.atmosphere.weather_names[game.atmosphere.weather]),15,TEAL)
	if game.current_car==null:
		panel(Rect2(198,78,156,32),Color(0.06,0.10,0.13,.68),7)
		draw_rect(Rect2(206,99,140,4),Color("#465158"))
		draw_rect(Rect2(206,99,140*game.player.stamina/100,4),Color("#a3d09d"))
		label(Vector2(206,95),"ENERGIE",12,INK)
		if is_instance_valid(game.interiors) and game.interiors.active_index>=0:label(Vector2(200,132),"BINNEN",15,TEAL)
	action_button("pause",Vector2(w-40,42),24,"II")
	action_button("camera",Vector2(w-106,42),24,"CAM")
	# Current local play state / vehicle speed.
	if game.current_car!=null:
		var car=game.current_car
		panel(Rect2(w-265,82,247,120),Color(0.04,0.07,0.10,.81),13)
		label(Vector2(w-249,105),car.car_name,15,TEAL)
		label(Vector2(w-249,137),"%03d km/u"%roundi(absf(car.speed)*3.6),28)
		label(Vector2(w-90,137),("R" if car.gear<0 else ("N" if car.gear==0 else str(car.gear))),26,TEAL)
		label(Vector2(w-249,161),"Staat",12)
		draw_rect(Rect2(w-197,151,154,7),Color("#45515b"))
		draw_rect(Rect2(w-197,151,154*car.health/100,7),Color("#83b98b") if car.health>45 else Color("#dc8457"))
		label(Vector2(w-249,184),"Tank" if car.vehicle_kind!=5 else "Fiets",12)
		draw_rect(Rect2(w-197,175,154,7),Color("#45515b"))
		draw_rect(Rect2(w-197,175,154*car.fuel/100,7),TEAL)
	# Left virtual analog joystick.
	draw_circle(center,83,Color(0.16,0.16,0.17,0.34))
	draw_arc(center,82,0,TAU,64,Color(1,1,1,0.38),2,true)
	for a in [0.0,PI/2,PI,PI*1.5]:
		var d := Vector2.RIGHT.rotated(a)
		draw_line(center+d*68,center+d*78,Color(1,1,1,0.44),2,true)
	joy_pos=center+movement*56
	draw_circle(joy_pos,32,Color(0.68,0.68,0.68,0.42))
	draw_arc(joy_pos,31,0,TAU,48,Color(0.94,0.94,0.94,0.80),2,true)
	centered(center+Vector2(0,103),"STUREN" if game.current_car!=null else "BEWEGEN",13,Color(1,1,1,0.65))
	if game.current_car!=null:
		action_button("accelerate",Vector2(w-75,h-80),55,"▲","GAS",true)
		action_button("brake",Vector2(w-202,h-80),48,"▼","REM / R")
		action_button("interact",Vector2(w-90,h-213),42,"UIT","STAPPEN")
		action_button("handbrake",Vector2(w-200,h-204),36,"P","HANDREM")
		action_button("horn",Vector2(w-305,h-79),36,"TOET")
		action_button("indicator",Vector2(w-305,h-168),30,"↔")
		action_button("lights",Vector2(w-200,h-293),29,"LICHT")
	else:
		action_button("sprint",Vector2(w-73,h-83),54,"RUN","RENNEN",true)
		action_button("jump",Vector2(w-198,h-83),45,"↑","SPRING")
		action_button("interact",Vector2(w-90,h-211),43,"ACTIE","INTERACTIE",hint!="")
	if game.interiors.transition>0:
		draw_rect(Rect2(Vector2.ZERO,sz),Color(0.03,.04,.05,clampf(game.interiors.transition/.42,0,1)*.86))
	if hint!="" or message_time>0:
		var s := message if message_time>0 else hint
		var ww := minf(550,font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+42)
		panel(Rect2(w/2-ww/2,h-75,ww,45))
		centered(Vector2(w/2,h-53),s,18)
	if game.current_car==null:
		centered(Vector2(w*0.61,h-22),"Veeg rechts om rond te kijken",12,Color(1,1,1,0.58))
