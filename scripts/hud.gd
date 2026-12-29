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
			if key not in ["sprint","accelerate","brake"]:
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

func map_draw(rect: Rect2,large: bool) -> void:
	panel(rect,Color("#263b3d"),12)
	var inner := rect.grow(-8)
	var size_ := inner.size
	var pixels := minf(size_.x,size_.y)
	var scale_ := pixels/410.0
	var o := inner.get_center()
	draw_rect(Rect2(o-Vector2.ONE*pixels/2,Vector2.ONE*pixels),Color("#536354"))
	draw_rect(Rect2(o+Vector2(168,-205)*scale_,Vector2(26,410)*scale_),Color("#3f808f"))
	for road in game.city.ROADS:
		draw_line(o+Vector2(road,-173)*scale_,o+Vector2(road,173)*scale_,Color("#a3a495"),maxf(2,12*scale_))
		draw_line(o+Vector2(-173,road)*scale_,o+Vector2(173,road)*scale_,Color("#a3a495"),maxf(2,12*scale_))
	for z in [-72,72]:
		draw_line(o+Vector2(145,z)*scale_,o+Vector2(202,z)*scale_,Color("#a3a495"),maxf(2,12*scale_))
	draw_rect(Rect2(o+Vector2(-62,-62)*scale_,Vector2(124,124)*scale_),Color("#baa991"))
	for block in game.city.map_blocks:
		draw_rect(Rect2(o+block.position*scale_,block.size*scale_),Color("#77756b"))
	for car in game.cars:
		if car.available and car!=game.current_car:
			draw_circle(o+Vector2(car.position.x,car.position.z)*scale_,2.0 if large else 1.7,Color("#e7ba77"))
	var p: Vector3 = game.focus_position()
	var dir: float = game.focus_heading()
	var pt := o+Vector2(p.x,p.z)*scale_
	var arrow := PackedVector2Array([Vector2(0,-10),Vector2(-6,6),Vector2(0,3),Vector2(6,6)])
	for i in arrow.size(): arrow[i]=pt+arrow[i].rotated(-dir)
	draw_colored_polygon(arrow,TEAL)
	draw_arc(pt,12,0,TAU,32,Color(0.6,1,0.95,0.42),1.0,true)
	if large:
		label(o+Vector2(-18,-31)*scale_,"Belfort",15,Color("#fff0d3"))
		label(o+Vector2(28,-26)*scale_,"Sint-Martinus",15,Color("#fff0d3"))
		label(o+Vector2(-50,16)*scale_,"Grote Markt",16,Color("#fff0d3"))
		label(o+Vector2(181,-115)*scale_,"Dender",14,Color("#d7f0f3"))
	label(inner.position+Vector2(4,17),"N",14,INK)

func circle_clip(poly:PackedVector2Array,o:Vector2,radius:float)->PackedVector2Array:
	var out:=poly
	# Clip to a 36-edge circle. Keeps every street and footprint within its bezel.
	for i in range(36):
		if out.is_empty(): break
		var n:=Vector2.RIGHT.rotated(TAU*(i+0.5)/36)
		var prev:=out[out.size()-1]
		var prev_dist:float=(prev-o).dot(n)-radius*0.994
		var new_poly:=PackedVector2Array()
		for q in out:
			var dist:float=(q-o).dot(n)-radius*0.994
			if (dist<=0.0)!=(prev_dist<=0.0):
				new_poly.append(prev.lerp(q,prev_dist/(prev_dist-dist)))
			if dist<=0.0: new_poly.append(q)
			prev=q
			prev_dist=dist
		out=new_poly
	return out

func map_patch(pos:Vector2,extent:Vector2,o:Vector2,r:float,c:Color)->void:
	if Rect2(pos,extent).get_center().distance_to(o)>r+extent.length()*0.5: return
	var poly:=PackedVector2Array([pos,pos+Vector2(extent.x,0),pos+extent,pos+Vector2(0,extent.y)])
	var clipped:=circle_clip(poly,o,r)
	if clipped.size()>=3 and Geometry2D.triangulate_polygon(clipped).size()>0: draw_colored_polygon(clipped,c)

func mini_map(o:Vector2,r:float)->void:
	draw_circle(o,r+3.0,Color(0.05,0.05,0.06,0.80))
	draw_circle(o,r,Color("#626863"))
	var pos:Vector3=game.focus_position()
	var zoom:=r/74.0
	var offset:=o-Vector2(pos.x,pos.z)*zoom
	var rr:=r-1.6
	map_patch(offset+Vector2(168,-205)*zoom,Vector2(26,410)*zoom,o,rr,Color("#547985"))
	for road in game.city.ROADS:
		map_patch(offset+Vector2(road-6,-173)*zoom,Vector2(12,346)*zoom,o,rr,Color("#c1c2bc"))
		map_patch(offset+Vector2(-173,road-6)*zoom,Vector2(346,12)*zoom,o,rr,Color("#c1c2bc"))
	for z in [-72,72]:
		map_patch(offset+Vector2(145,z-6)*zoom,Vector2(58,12)*zoom,o,rr,Color("#c1c2bc"))
	map_patch(offset+Vector2(-62,-62)*zoom,Vector2(124,124)*zoom,o,rr,Color("#b7ad9c"))
	for block in game.city.map_blocks:
		map_patch(offset+block.position*zoom,block.size*zoom,o,rr,Color("#737773"))
	for car in game.cars:
		var p2:=offset+Vector2(car.position.x,car.position.z)*zoom
		if car.available and p2.distance_to(o)<rr-5.0:
			draw_circle(p2,2.4,Color("#f5e1b5"))
	var dir:float=game.focus_heading()
	var arrow:=PackedVector2Array([Vector2(0,-12),Vector2(-8,8),Vector2(0,4),Vector2(8,8)])
	for i in arrow.size(): arrow[i]=o+arrow[i].rotated(-dir)
	draw_colored_polygon(arrow,Color("#f1c95d"))
	draw_arc(o,r,0,TAU,90,Color(0.96,0.96,0.94,0.88),2.4,true)
	label(o+Vector2(-5,-r+15),"N",12,Color("#f2f0e5"))

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.city): return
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
			var x := w/2-175
			var y := h/2-214
			panel(Rect2(x-22,y-20,394,430),Color("#172a32"),17)
			centered(Vector2(w/2,y+15),"AALST DISTRICT",34)
			centered(Vector2(w/2,y+48),"GEPAUZEERD",15,TEAL)
			menu_button("pause",Rect2(x,y+78,350,48),"Verder spelen",true)
			menu_button("map",Rect2(x,y+138,350,48),"Stadsplan")
			menu_button("day",Rect2(x,y+198,350,48),"Wissel dag / avond")
			menu_button("quality",Rect2(x,y+258,350,48),"Grafisch: "+game.quality_label())
			menu_button("reset",Rect2(x,y+318,350,48),"Terug naar Grote Markt")
			centered(Vector2(w/2,y+389),"Voortgang lokaal opgeslagen",13,Color("#9eb6b4"))
		return
	mini_map(Vector2(102,102),83.0)
	button_regions["map"]=Rect2(16,16,172,172)
	var area: String = game.area_name()
	label(Vector2(200,40),area,19,Color("#f6efe0"))
	label(Vector2(200,61),"AALST DISTRICT",12,TEAL)
	action_button("pause",Vector2(w-40,42),24,"II")
	action_button("camera",Vector2(w-106,42),24,"CAM")
	# Current local play state / vehicle speed.
	if game.current_car!=null:
		panel(Rect2(w-237,82,219,65))
		label(Vector2(w-224,106),game.current_car.car_name,15,TEAL)
		label(Vector2(w-224,136),"%03d km/u" % roundi(absf(game.current_car.speed)*3.6),28)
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
	else:
		action_button("sprint",Vector2(w-73,h-83),54,"RUN","RENNEN",true)
		action_button("jump",Vector2(w-198,h-83),45,"↑","SPRING")
		action_button("interact",Vector2(w-90,h-211),43,"AUTO","INSTAPPEN",hint!="")
	if hint!="" or message_time>0:
		var s := message if message_time>0 else hint
		var ww := minf(550,font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+42)
		panel(Rect2(w/2-ww/2,h-75,ww,45))
		centered(Vector2(w/2,h-53),s,18)
	if game.current_car==null:
		centered(Vector2(w*0.61,h-22),"Veeg rechts om rond te kijken",12,Color(1,1,1,0.58))
