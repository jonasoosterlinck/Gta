extends Node3D
## Simplified alternating junction phases, vehicle spacing, yield rules and signed crossings.
const G=preload("res://scripts/geometry.gd")
const M=preload("res://scripts/materials.gd")
var game:Node
var junctions:Array[Dictionary]=[]
var elapsed:=0.0
var refresh:=0.0
var red_stops:=0

func setup(g:Node)->void:
	game=g
	var routes:Array=game.city.traffic_routes
	for a in range(routes.size()):
		for b in range(a+1,routes.size()):
			var r1:Array=routes[a]
			var r2:Array=routes[b]
			var found:=false
			for i in range(2,r1.size()-2,3):
				if found:break
				var p:Vector3=r1[i]
				var d1:Vector3=(r1[i+1]-r1[i-1]).normalized()
				for j in range(2,r2.size()-2,3):
					var q:Vector3=r2[j]
					if p.distance_to(q)>5.5:continue
					var d2:Vector3=(r2[j+1]-r2[j-1]).normalized()
					if absf(d1.dot(d2))>.42:continue
					var center:Vector3=(p+q)*.5
					if not game.city.contains(center):continue
					var near:=false
					for e in junctions:
						if e.p.distance_to(center)<32:near=true
					if near:continue
					var e:Dictionary={"p":center,"axis":d1,"phase":float(junctions.size()%3)*7.0,"heads":[]}
					junctions.append(e)
					build_signal(e,d1,0)
					build_signal(e,d2,1)
					found=true
					break
			if junctions.size()>=10:break
		if junctions.size()>=10:break
	# Some actual roads do not intersect in our validated route samples; add crossings to
	# straight, sufficiently wide road segments. These are game signals, not surveyed assets.
	for rid in [2,3,7,9]:
		if junctions.size()>=8:break
		var r:Array=routes[rid]
		var i:=floori(r.size()*.32)
		var p:Vector3=r[i]
		var d:Vector3=(r[i+1]-r[i-1]).normalized()
		var near:=false
		for e in junctions:
			if e.p.distance_to(p)<32:near=true
		if near:continue
		var e:Dictionary={"p":p,"axis":d,"phase":float(junctions.size()%3)*7.0,"heads":[]}
		junctions.append(e)
		build_signal(e,d,0)
		build_signal(e,-d,0)
	print("V5 SIGNALS: ",junctions.size())

func build_signal(e:Dictionary,d:Vector3,axis:int)->void:
	d.y=0
	d=d.normalized()
	var side:=Vector3(-d.z,0,d.x)
	var pos:Vector3=e.p-d*5.0+side*3.35
	pos.y=game.city.ground_at(pos)
	var root:=Node3D.new()
	add_child(root)
	root.position=pos
	root.rotation.y=atan2(d.x,d.z)
	var dark:=Color("#343e42")
	G.mesh_cylinder(root,Vector3(0,1.52,0),.075,3.04,dark)
	G.mesh_box(root,Vector3(0,2.77,0),Vector3(.32,.85,.25),dark)
	var lamps:Array[MeshInstance3D]=[]
	for i in range(3):
		var node:=G.mesh_cylinder(root,Vector3(0,3.04-i*.26,.16),.10,.055,Color("#343738"),Vector3(PI/2,0,0),16)
		lamps.append(node)
	e.heads.append({"axis":axis,"lamps":lamps})
	# Painted stripes across the road, near the stop line.
	for i in range(5):
		var p:Vector3=e.p-d*2.7+side*(float(i-2)*.79)
		var y:float=game.city.ground_at(p)
		if absf(y-p.y)<.8:
			p.y=y-.035
			var line:=G.mesh_box(self,p,Vector3(.40,.018,2.65),Color("#e2dfcd"),Vector3(0,atan2(d.x,d.z),0))
			line.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func phase(e:Dictionary)->int:
	var t:=fposmod(elapsed+float(e.phase),32.0)
	if t<13:return 0
	if t<16:return 2
	if t<29:return 1
	return 3

func is_red(e:Dictionary,d:Vector3)->bool:
	var axis:int=0 if absf(d.normalized().dot(Vector3(e.axis)))>.68 else 1
	return phase(e)!=axis

func should_stop(car:Node3D)->bool:
	var direction:Vector3=-car.global_transform.basis.z
	for e in junctions:
		var offset:Vector3=e.p-car.position
		offset.y=0
		var along:=offset.dot(direction)
		var cross:=absf(offset.cross(direction).y)
		if along>2.7 and along<maxf(10.0,absf(car.speed)*1.5+5) and cross<4.2 and is_red(e,direction):
			red_stops+=1
			return true
	return false

func _process(delta:float)->void:
	elapsed+=delta
	refresh-=delta
	if refresh>0:return
	refresh=.3
	for e in junctions:
		var p:=phase(e)
		for h in e.heads:
			var active:=2 if p==h.axis else (1 if p==2+h.axis else 0)
			for i in range(3):
				var color:Color=[Color("#e04b42"),Color("#e7ad45"),Color("#53d27c")][i]
				h.lamps[i].material_override=M.surface("light" if i==active else "plain",color if i==active else color.darkened(.87),false)
