"""Optional editor-only import step. Requires the CC0 people artifact extracted into Data/People.
Import result paths are recorded; no assumptions about Interchange-generated asset names.
"""
import json,pathlib,unreal
root=pathlib.Path(unreal.Paths.project_dir()).resolve()
source=root/'Data'/'People'
rows=[]
for file in sorted(source.glob('citizen*.glb')):
    task=unreal.AssetImportTask()
    for k,v in dict(filename=str(file),destination_path='/Game/People/'+file.stem,automated=True,replace_existing=False,save=True).items():task.set_editor_property(k,v)
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
    paths=list(task.get_editor_property('imported_object_paths'))
    classes=[str(unreal.EditorAssetLibrary.load_asset(p).get_class().get_name()) for p in paths if unreal.EditorAssetLibrary.does_asset_exist(p)]
    rows.append(dict(file=file.name,paths=paths,classes=classes))
    if 'SkeletalMesh' not in classes:unreal.log_warning('Skeletal mesh not found for '+file.name+'; inspect Interchange import settings.')
if not rows:raise RuntimeError('No CC0 GLBs found.')
(root/'Saved').mkdir(exist_ok=True)
(root/'Saved'/'people-import-report.json').write_text(json.dumps(rows,indent=2))
