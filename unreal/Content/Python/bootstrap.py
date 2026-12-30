"""Run once in UE editor commandlet to generate cookable map/material (no binary assets copied)."""
import unreal, pathlib, json, runpy
assets=unreal.AssetToolsHelpers.get_asset_tools()
root=pathlib.Path(unreal.Paths.project_dir()).resolve()
marker=root/'Saved'/'aalst-bootstrap-success.json'
marker.parent.mkdir(parents=True,exist_ok=True)
marker.unlink(missing_ok=True)
def import_files(folder,destination):
    for file in sorted(folder.glob('*')):
        if file.suffix.lower() not in ('.png','.wav'):continue
        task=unreal.AssetImportTask()
        for key,value in dict(filename=str(file),destination_path=destination,automated=True,replace_existing=True,save=True).items():task.set_editor_property(key,value)
        assets.import_asset_tasks([task])
        paths=list(task.get_editor_property('imported_object_paths'))
        if not paths:
            existing=destination+'/'+file.stem
            if not unreal.EditorAssetLibrary.does_asset_exist(existing): raise RuntimeError('Asset import failed: '+str(file))
            paths=[existing]
        for p in paths:
            asset=unreal.EditorAssetLibrary.load_asset(p)
            if isinstance(asset,unreal.SoundWave) and file.stem in ('engine','wind','rain','music_day'):
                asset.set_editor_property('looping',True);unreal.EditorAssetLibrary.save_loaded_asset(asset)
            if isinstance(asset,unreal.Texture2D) and ('normal' in file.stem):
                asset.set_editor_property('compression_settings',unreal.TextureCompressionSettings.TC_NORMALMAP)
                asset.set_editor_property('srgb',False);unreal.EditorAssetLibrary.save_loaded_asset(asset)
import_files(root/'Data'/'Surfaces','/Game/Surfaces')
import_files(root/'Data'/'Audio','/Game/Audio')
for name in ('asphalt','sidewalk_slab','curbstone','parking_setts','cobbles'):
    for suffix in ('','_normal'):
        if not unreal.EditorAssetLibrary.does_asset_exist('/Game/Surfaces/'+name+suffix):raise RuntimeError('Required distinct street texture missing: '+name+suffix)
if not unreal.EditorAssetLibrary.does_asset_exist('/Game/Audio/music_day'): raise RuntimeError('Soundtrack import failed')
path='/Game/Materials/M_Surface'
m=unreal.EditorAssetLibrary.load_asset(path)
if not m:m=assets.create_asset('M_Surface','/Game/Materials',unreal.Material,unreal.MaterialFactoryNew())
if not m:raise RuntimeError('Material creation failed')
lib=unreal.MaterialEditingLibrary
m.set_editor_property('two_sided',True) # original V11 material meshes were double sided
lib.delete_all_material_expressions(m)
c=lib.create_material_expression(m,unreal.MaterialExpressionVectorParameter,-500,0)
c.set_editor_property('parameter_name','Color');c.set_editor_property('default_value',unreal.LinearColor(.5,.5,.5,1))
r=lib.create_material_expression(m,unreal.MaterialExpressionScalarParameter,-500,180)
r.set_editor_property('parameter_name','Roughness');r.set_editor_property('default_value',.85)
e=lib.create_material_expression(m,unreal.MaterialExpressionScalarParameter,-500,350)
e.set_editor_property('parameter_name','Emissive');e.set_editor_property('default_value',0.0)
t=lib.create_material_expression(m,unreal.MaterialExpressionTextureSampleParameter2D,-500,-200)
t.set_editor_property('parameter_name','Albedo');t.set_editor_property('texture',unreal.EditorAssetLibrary.load_asset('/Game/Surfaces/white'))
n=lib.create_material_expression(m,unreal.MaterialExpressionTextureSampleParameter2D,-500,520)
n.set_editor_property('parameter_name','NormalMap');n.set_editor_property('texture',unreal.EditorAssetLibrary.load_asset('/Game/Surfaces/flat_normal'));n.set_editor_property('sampler_type',unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
mul=lib.create_material_expression(m,unreal.MaterialExpressionMultiply,-200,0)
lib.connect_material_expressions(c,'',mul,'A');lib.connect_material_expressions(t,'RGB',mul,'B');lib.connect_material_property(mul,'',unreal.MaterialProperty.MP_BASE_COLOR)
em=lib.create_material_expression(m,unreal.MaterialExpressionMultiply,-200,300)
lib.connect_material_expressions(c,'',em,'A');lib.connect_material_expressions(e,'',em,'B');lib.connect_material_property(em,'',unreal.MaterialProperty.MP_EMISSIVE_COLOR)
lib.connect_material_property(r,'',unreal.MaterialProperty.MP_ROUGHNESS);lib.connect_material_property(n,'RGB',unreal.MaterialProperty.MP_NORMAL)
lib.recompile_material(m);unreal.EditorAssetLibrary.save_loaded_asset(m)
if (root/'Data'/'People').exists():runpy.run_path(str(root/'Content'/'Python'/'import_people.py'))
if not unreal.EditorAssetLibrary.does_asset_exist('/Game/Maps/Aalst'):
    unreal.EditorAssetLibrary.make_directory('/Game/Maps')
    level=unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    if not level.new_level('/Game/Maps/Aalst'): raise RuntimeError('Map generation failed')
    level.save_current_level()

if not (root/'Content'/'Maps'/'Aalst.umap').is_file(): raise RuntimeError('Saved map missing')
catalog=json.loads((root/'Content'/'WorldData'/'people-catalog.json').read_text())
if len(catalog.get('citizens',[]))!=6: raise RuntimeError('Six complete citizens required')
for name in ('music_day','engine','rain','wind'):
    obj=unreal.EditorAssetLibrary.load_asset('/Game/Audio/'+name)
    if not isinstance(obj,unreal.SoundWave):raise RuntimeError('Missing audio asset '+name)
marker.write_text(json.dumps({'status':'PASS','citizens':6,'map':'/Game/Maps/Aalst'}))
unreal.log('AALST BOOTSTRAP PASS')
