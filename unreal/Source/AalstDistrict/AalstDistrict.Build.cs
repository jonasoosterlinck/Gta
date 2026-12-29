using UnrealBuildTool;
public class AalstDistrict : ModuleRules {
 public AalstDistrict(ReadOnlyTargetRules Target):base(Target){PCHUsage=PCHUsageMode.UseExplicitOrSharedPCHs;PublicDependencyModuleNames.AddRange(new[]{"Core","CoreUObject","Engine","InputCore","ProceduralMeshComponent","Json","JsonUtilities","Slate","SlateCore","RHI"});}
}
