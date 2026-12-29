"""Run once in UE editor commandlet to generate cookable map/material (no binary assets copied)."""
import unreal
assets=unreal.AssetToolsHelpers.get_asset_tools()
path='/Game/Materials/M_Surface'
if not unreal.EditorAssetLibrary.does_asset_exist(path):
    m=assets.create_asset('M_Surface','/Game/Materials',unreal.Material,unreal.MaterialFactoryNew())
    c=unreal.MaterialEditingLibrary.create_material_expression(m,unreal.MaterialExpressionVectorParameter,-400,0)
    c.set_editor_property('parameter_name','Color');c.set_editor_property('default_value',unreal.LinearColor(.5,.5,.5,1))
    r=unreal.MaterialEditingLibrary.create_material_expression(m,unreal.MaterialExpressionScalarParameter,-400,180)
    r.set_editor_property('parameter_name','Roughness');r.set_editor_property('default_value',.85)
    unreal.MaterialEditingLibrary.connect_material_property(c,'',unreal.MaterialProperty.MP_BASE_COLOR)
    unreal.MaterialEditingLibrary.connect_material_property(r,'',unreal.MaterialProperty.MP_ROUGHNESS)
    unreal.MaterialEditingLibrary.recompile_material(m);unreal.EditorAssetLibrary.save_loaded_asset(m)
if not unreal.EditorAssetLibrary.does_asset_exist('/Game/Maps/Aalst'):
    level=unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    if not level.new_level('/Game/Maps/Aalst'): raise RuntimeError('Map generation failed')
    level.save_current_level()
