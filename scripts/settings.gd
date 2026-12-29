extends RefCounted
const FILE="user://aalst_settings_pc_v10.json"
const SECTIONS=["Beeld","Besturing","Wereld","Geluid","Kaart"]
# key, Dutch label, value choices, default index. All rows have concrete effects.
const ITEMS=[
	[
		["resolution","3D-resolutie",["60%","75%","90%","100%"],3],
		["fps","Max. FPS",["30","45","60","90","120"],2],
		["shadow","Schaduwen",["Uit","85 m","180 m","320 m"],3],
		["aa","Anti-aliasing",["Uit","2x MSAA","4x MSAA"],2],
		["texture","Straattexturen",["Basis","1.5K","2.5K","Max 4K"],3],
		["distance","Zichtafstand",["450 m","850 m","1300 m","1800 m"],3],
		["detail","Gevel- en decor-LOD",["Laag","Middel","Ultra"],2],
		["fog","Afstandsmist",["Uit","Aan"],1],
		["brightness","Helderheid",["85%","100%","115%","130%"],1]
	],
	[
		["sensitivity","Cameragevoeligheid",["Laag","Normaal","Hoog","Zeer hoog"],1],
		["invert","Verticale camera",["Normaal","Omgekeerd"],0],
		["camera","Camerahoek (FOV)",["55°","63°","72°","82°"],1],
		["camdistance","Afstand camera",["Dicht","Normaal","Ver"],1],
		["follow","Automatisch volgen in auto",["Uit","Aan"],1],
		["walk","Wandelsnelheid",["Rustig","Normaal","Vlot"],1],
		["sprint","Rensnelheid",["Rustig","Normaal","Snel"],1],
		["joystick","Joystickgrootte",["Klein","Normaal","Groot"],1],
		["opacity","Knoptransparantie",["Laag","Normaal","Hoog"],1]
	],
	[
		["people","Voetgangers",["Uit","Rustig","Normaal","Druk"],3],
		["traffic","Rijdend verkeer",["Uit","Rustig","Normaal","Druk"],3],
		["clockrun","Dag/nacht-cyclus",["Stilzetten","Aan"],1],
		["timespeed","Tijdsverloop",["Langzaam","Normaal","Snel"],1],
		["autoweather","Automatisch weer",["Uit","Aan"],1],
		["rain","Regendichtheid",["Laag","Normaal","Hoog"],2],
		["autostore","Automatisch opslaan",["Uit","Aan"],1],
		["lights","Straatlampen",["Uit","Aan"],1]
	],
	[
		["master","Algemeen volume",["Uit","25%","50%","75%","100%"],4],
		["engine","Motorgeluid",["Uit","Laag","Normaal","Hoog"],2],
		["steps","Voetstappen",["Uit","Laag","Normaal","Hoog"],2],
		["weatheraudio","Weergeluid",["Uit","Laag","Normaal","Hoog"],2]
	],
	[
		["minimap","Minimap",["Uit","Klein","Normaal","Groot"],2],
		["markers","Gebouwmarkeringen",["Uit","Aan"],1],
		["maplabels","Straat- en pleinnamen",["Uit","Aan"],1],
		["fpsdisplay","FPS en textuurinfo",["Uit","Aan"],1],
		["streetnames","Straatnaam in HUD",["Uit","Aan"],1]
	]
]
var values:Dictionary={}
func _init()->void:
	reset()
func reset()->void:
	values.clear()
	for section in ITEMS:
		for row in section:values[row[0]]=row[3]
func getv(key:String)->int:
	return int(values.get(key,0))
func row_for(key:String)->Array:
	for section in ITEMS:
		for row in section:
			if row[0]==key:return row
	return []
func change(key:String,delta:int)->void:
	var row:=row_for(key)
	if not row.is_empty():values[key]=clampi(getv(key)+delta,0,row[2].size()-1)
func text_for(key:String)->String:
	var row:=row_for(key)
	return str(row[2][getv(key)]) if not row.is_empty() else ""
func load_settings()->void:
	if not FileAccess.file_exists(FILE):return
	var data=JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not data is Dictionary:return
	for key in values:
		var row:=row_for(key)
		var v=data.get(key,values[key])
		if (v is float or v is int) and is_finite(float(v)):values[key]=clampi(int(v),0,row[2].size()-1)
func save()->void:
	var f:=FileAccess.open(FILE+".tmp",FileAccess.WRITE)
	if not f:return
	f.store_string(JSON.stringify(values))
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if ok:DirAccess.rename_absolute(FILE+".tmp",FILE)

