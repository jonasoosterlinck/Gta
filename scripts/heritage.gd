extends Node3D
## Fitted original architectural accents, not a reconstruction from copyrighted photographs.
const G=preload("res://scripts/geometry.gd")
const M=preload("res://scripts/materials.gd")
var built:=0
func box(root:Node3D,p:Vector3,size_:Vector3,color:Color,rot:Vector3,material:String)->void:
	var obj:=G.mesh_box(root,p,size_,color,rot)
	obj.material_override=M.surface(material,color,false)

func setup(g:Node)->void:
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/heritage_facades.json"))
	if not data is Array:return
	for e in data:
		if str(e.name)=="Beurs van Amsterdam" and ResourceLoader.exists("res://assets/world/v11_market.glb"):continue
		var p:=Vector3(float(e.wall[0]),float(e.wall[1]),float(e.wall[2]))
		var n:=Vector3(float(e.normal[0]),0,float(e.normal[2])).normalized()
		var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+n*1.5+Vector3.UP*1.2,p-n*.9+Vector3.UP*1.2,1))
		if hit.is_empty() or absf(hit.normal.y)>.3:continue
		if hit.position.distance_to(p+Vector3.UP*1.2)>1.3:continue
		p.x=hit.position.x
		p.z=hit.position.z
		var root:=Node3D.new()
		add_child(root)
		root.position=p+n*.035
		root.rotation.y=atan2(n.x,n.z)
		var w:float=float(e.width)
		var h:float=float(e.height)
		var stone:=Color("#cdbfa9")
		var brick:=Color("#a05d46")
		match str(e.name):
			"Beurs van Amsterdam":
				# Four distinctive decorative Baroque top gables and a horizontal stone belt.
				box(root,Vector3(0,h*.53,.06),Vector3(w,.20,.16),stone,Vector3.ZERO,"limestone")
				box(root,Vector3(0,h-.23,.06),Vector3(w,.24,.20),stone,Vector3.ZERO,"limestone")
				for i in range(4):
					var cx:float=(float(i)-1.5)*w/4.0
					var gw:float=w/4.0*.78
					for j in range(6):
						var z:float=float(j)/6.0
						var taper:float=1.0-z*.84
						box(root,Vector3(cx,h+.20+j*.31,.04),Vector3(gw*taper,.34,.25),brick,Vector3.ZERO,"brick")
						box(root,Vector3(cx,h+.35+j*.31,.19),Vector3(gw*taper+.09,.08,.20),stone,Vector3.ZERO,"limestone")
					box(root,Vector3(cx,h+2.10,.10),Vector3(.32,.33,.32),stone,Vector3.ZERO,"limestone")
				for j in range(12):
					var xx:float=(float(j)/11-.5)*w
					box(root,Vector3(xx,h*.27,.10),Vector3(.17,h*.49,.14),stone,Vector3.ZERO,"limestone")
			"Utopia":
				# Modern brick piers and high recessed dark window bands on existing facade.
				var bays:=maxi(5,int(w/3.2))
				for i in range(bays+1):
					var xx:float=(float(i)/bays-.5)*w
					box(root,Vector3(xx,h*.49,.13),Vector3(.58,h*.98,.22),Color("#8d513e"),Vector3.ZERO,"brick")
				for j in [0.26,.62,.94]:
					box(root,Vector3(0,h*j,.14),Vector3(w,.26,.23),Color("#9a5c43"),Vector3.ZERO,"brick")
				box(root,Vector3(0,2.4,.15),Vector3(w*.42,.16,.28),Color("#6b5247"),Vector3.ZERO,"brick")
			"Hotel van Langenhove":
				var white:=Color("#ded5c6")
				for i in range(6):
					var xx:float=(float(i)/5-.5)*w*.95
					box(root,Vector3(xx,h*.51,.09),Vector3(.32,h*.87,.17),white,Vector3.ZERO,"limestone")
					box(root,Vector3(xx,h*.925,.12),Vector3(.52,.21,.23),stone,Vector3.ZERO,"limestone")
				for j in [.11,.43,.70,.97]:
					box(root,Vector3(0,h*j,.12),Vector3(w,.16,.18),stone,Vector3.ZERO,"limestone")
			"'t Gasthuys":
				# Brick-and-stone historical facade, belt and arched entrance surround.
				box(root,Vector3(0,.35,.08),Vector3(w,.48,.12),stone,Vector3.ZERO,"limestone")
				for i in [-1,1]:
					box(root,Vector3(float(i)*.78,1.22,.13),Vector3(.18,2.45,.18),stone,Vector3.ZERO,"limestone")
					for j in range(5):
						var t:=float(j)/5
						box(root,Vector3(float(i)*.78*(1-t),2.44+t*.86,.14),Vector3(.22,.24,.22),stone,Vector3(0,0,float(i)*-.5), "limestone")
				box(root,Vector3(0,h*.54,.07),Vector3(w,.13,.14),stone,Vector3.ZERO,"limestone")
		var sign:=Label3D.new()
		sign.text=str(e.name)
		sign.font_size=42
		sign.pixel_size=.007
		sign.modulate=Color("#f5eede")
		sign.outline_size=5
		sign.position=Vector3(0,2.78,.24)
		root.add_child(sign)
		built+=1
	print("V8 FITTED HERITAGE FACADES ",built)
