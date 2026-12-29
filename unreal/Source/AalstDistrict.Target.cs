using UnrealBuildTool;
public class AalstDistrictTarget : TargetRules {
 public AalstDistrictTarget(TargetInfo Target):base(Target){Type=TargetType.Game;DefaultBuildSettings=BuildSettingsVersion.Latest;IncludeOrderVersion=EngineIncludeOrderVersion.Unreal5_5;ExtraModuleNames.Add("AalstDistrict");}
}
