"""Import original self-contained GLBs; discover actual skeletal mesh/animation paths."""
import json,pathlib,unreal
root=pathlib.Path(unreal.Paths.project_dir()).resolve();source=root/'Data'/'People';rows=[];citizens=[]
metrics={row['file']:row for row in json.loads((source/'report.json').read_text())}
for file in sorted(source.glob('citizen*.glb')):
    dest='/Game/People/V22/'+file.stem
    task=unreal.AssetImportTask()
    for k,v in dict(filename=str(file),destination_path=dest,automated=True,replace_existing=False,save=True).items():task.set_editor_property(k,v)
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
    paths=list(set(task.get_editor_property('imported_object_paths'))|set(unreal.EditorAssetLibrary.list_assets(dest,recursive=True,include_folder=False)))
    classes=[];citizen={}
    for p in paths:
        obj=unreal.EditorAssetLibrary.load_asset(p)
        if not obj:continue
        name=obj.get_name().lower();cls=str(obj.get_class().get_name());classes.append(cls)
        if isinstance(obj,unreal.SkeletalMesh):citizen['mesh']=obj.get_path_name()
        elif isinstance(obj,unreal.AnimSequence):
            for clip in ('idle','walk','run','pedal','jump'):
                if clip in name:citizen[clip]=obj.get_path_name()
    rows.append(dict(file=file.name,paths=paths,classes=classes,catalog=citizen))
    if all(k in citizen for k in ('mesh','idle','walk','run','jump')):
        citizen.update({k:metrics[file.name][k] for k in ('walk_speed_cm','run_speed_cm')});citizens.append(citizen)
    else:unreal.log_warning('Rig/animation import incomplete for '+file.name)
if not rows:raise RuntimeError('No CC0 GLBs found.')
(root/'Saved').mkdir(exist_ok=True)
(root/'Saved'/'people-import-report.json').write_text(json.dumps(rows,indent=2))
(root/'Content'/'WorldData'/'people-catalog.json').write_text(json.dumps(dict(citizens=citizens),indent=2))
if len(citizens)!=len(rows):raise RuntimeError('Interchange did not import all expected skeletal assets and Idle/Walk/Run clips.')
