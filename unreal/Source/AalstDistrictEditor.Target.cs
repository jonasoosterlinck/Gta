using UnrealBuildTool;
public class AalstDistrictEditorTarget : TargetRules {
 public AalstDistrictEditorTarget(TargetInfo Target):base(Target){Type=TargetType.Editor;DefaultBuildSettings=BuildSettingsVersion.V5;IncludeOrderVersion=EngineIncludeOrderVersion.Unreal5_5;ExtraModuleNames.Add("AalstDistrict");}
}
