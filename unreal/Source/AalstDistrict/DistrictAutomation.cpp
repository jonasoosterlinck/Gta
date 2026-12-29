#if WITH_DEV_AUTOMATION_TESTS
#include "Misc/AutomationTest.h"
#include "DistrictFacadePalette.h"
#include "Sound/SoundWave.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "HAL/FileManager.h"
#include "Serialization/MemoryReader.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Dom/JsonObject.h"
IMPLEMENT_SIMPLE_AUTOMATION_TEST(FDistrictWorldDataTest,"Aalst.Data.TileAndRouteIntegrity",EAutomationTestFlags::EditorContext|EAutomationTestFlags::EngineFilter)
bool FDistrictWorldDataTest::RunTest(const FString& Parameters){
 FString Folder=FPaths::ProjectContentDir()/TEXT("WorldData");
 TArray<FString> Tiles;IFileManager::Get().FindFiles(Tiles,*(Folder/TEXT("??_??.adw")),true,false);
 TestEqual(TEXT("1444 measured tiles"),Tiles.Num(),1444);
 int32 Meshes=0;
 for(const auto& Tile:Tiles){
  TArray<uint8> B;if(!FFileHelper::LoadFileToArray(B,*(Folder/Tile))||B.Num()<8){AddError(Tile);continue;}
  FMemoryReader R(B);uint32 Magic=0,N=0;R<<Magic<<N;
  if(Magic!=0x31574441||N==0||N>AALST_TOTAL_MATERIAL_COUNT){AddError(Tile);continue;}
  bool Valid=true;
  for(uint32 i=0;i<N;i++){uint32 Mat=0,V=0,I=0;R<<Mat<<V<<I;int64 Bytes=int64(V)*12+int64(I)*4;if(Mat>=AALST_TOTAL_MATERIAL_COUNT||V==0||I%3||Bytes>R.TotalSize()-R.Tell()){Valid=false;break;}R.Seek(R.Tell()+Bytes);}
  if(Valid&&R.AtEnd())Meshes++;else AddError(TEXT("Invalid mesh: ")+Tile);
 }
 TestEqual(TEXT("Valid binary mesh files"),Meshes,1444);
 FString T;TSharedPtr<FJsonObject> Root;
 if(TestTrue(TEXT("Simulation graph readable"),FFileHelper::LoadFileToString(T,*(Folder/TEXT("simulation.json")))&&FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(T),Root)&&Root.IsValid())){
  for(auto K:{TEXT("vehicles"),TEXT("pedestrians"),TEXT("bicycles"),TEXT("destinations")})TestTrue(K,Root->GetArrayField(K).Num()>0);
 }
 auto* Music=LoadObject<USoundWave>(nullptr,TEXT("/Game/Audio/music_day.music_day"));
 TestNotNull(TEXT("Soundtrack imported"),Music);
 if(Music)TestTrue(TEXT("Soundtrack duration and looping"),Music->Duration>80.f&&Music->bLooping);
 return !HasAnyErrors();
}
#endif
