using UnrealBuildTool;
public class AalstDistrictEditorTarget : TargetRules {
 public AalstDistrictEditorTarget(TargetInfo Target):base(Target){Type=TargetType.Editor;DefaultBuildSettings=BuildSettingsVersion.Latest;IncludeOrderVersion=EngineIncludeOrderVersion.Unreal5_5;ExtraModuleNames.Add("AalstDistrict");}
}
