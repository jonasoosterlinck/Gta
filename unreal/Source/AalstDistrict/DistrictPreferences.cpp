#include "DistrictGameMode.h"
#include "DistrictMenu.h"
#include "DistrictSimulation.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "GameFramework/GameUserSettings.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Misc/ConfigCacheIni.h"
#include "HAL/PlatformMemory.h"
#include "RHI.h"
#if __has_include("RHIGlobals.h")
#include "RHIGlobals.h"
#endif
#include "Widgets/DeclarativeSyntaxSupport.h"

namespace {
const TCHAR* PrefSection=TEXT("Aalst.Preferences");
int32 Wrap(int32 Value,int32 Count){return (Value%Count+Count)%Count;}
template<int32 N> int32 StepChoice(const int32 (&Choices)[N],int32 Value,int32 Direction){
 int32 Nearest=0;for(int32 I=1;I<N;++I)if(FMath::Abs(Choices[I]-Value)<FMath::Abs(Choices[Nearest]-Value))Nearest=I;
 return Choices[Wrap(Nearest+Direction,N)];
}
float ScaleValue(UGameUserSettings* S){float Normalized=0,Value=85,Min=0,Max=100;if(S)S->GetResolutionScaleInformationEx(Normalized,Value,Min,Max);return Value;}
}
void ADistrictGameMode::LoadPreferences(){
 if(PreferencesReady)return;PreferencesReady=true;
 int32 SettingsVersion=0;
 if(GConfig){
  GConfig->GetInt(PrefSection,TEXT("SettingsVersion"),SettingsVersion,GGameUserSettingsIni);
  GConfig->GetInt(PrefSection,TEXT("Preset"),Preset,GGameUserSettingsIni);
  GConfig->GetInt(PrefSection,TEXT("MusicLevel"),MusicLevel,GGameUserSettingsIni);
  GConfig->GetInt(PrefSection,TEXT("TrafficDensity"),TrafficDensity,GGameUserSettingsIni);
  GConfig->GetInt(PrefSection,TEXT("PeopleDensity"),PeopleDensity,GGameUserSettingsIni);
  GConfig->GetFloat(PrefSection,TEXT("Fov"),Fov,GGameUserSettingsIni);
  GConfig->GetInt(PrefSection,TEXT("WorldRadius"),WorldRadius,GGameUserSettingsIni);
  GConfig->GetBool(PrefSection,TEXT("MotionBlur"),MotionBlur,GGameUserSettingsIni);
  GConfig->GetBool(PrefSection,TEXT("ShowFPS"),ShowFPS,GGameUserSettingsIni);
  GConfig->GetBool(PrefSection,TEXT("ShowMinimap"),ShowMinimap,GGameUserSettingsIni);
 }
 Preset=FMath::Clamp(Preset,0,3);MusicLevel=FMath::Clamp(MusicLevel,0,5);
 TrafficDensity=FMath::Clamp(TrafficDensity,0,3);PeopleDensity=FMath::Clamp(PeopleDensity,0,3);
 Fov=FMath::Clamp(Fov,65.f,115.f);WorldRadius=FMath::Clamp(WorldRadius,2,3);
 if(auto* S=GEngine?GEngine->GetGameUserSettings():nullptr){
  if(SettingsVersion<1){
   Preset=1;S->SetOverallScalabilityLevel(1);S->SetTextureQuality(2);S->SetAntiAliasingQuality(2);S->SetResolutionScaleValueEx(85.f);S->SetFrameRateLimit(60.f);S->SetVSyncEnabled(false);
   S->SetFullscreenMode(EWindowMode::WindowedFullscreen);
   if(GetWorld()->WorldType!=EWorldType::PIE){S->ApplySettings(false);S->ConfirmVideoMode();}
  }
  S->ApplyNonResolutionSettings();
 }
 if(auto* PC=UGameplayStatics::GetPlayerController(this,0))PC->ConsoleCommand(MotionBlur?TEXT("r.MotionBlurQuality 3"):TEXT("r.MotionBlurQuality 0"));
 UE_LOG(LogTemp,Display,TEXT("Aalst video adapter: %s"),*GRHIAdapterName);if(SettingsVersion<1)SavePreferences();
}
void ADistrictGameMode::SavePreferences(){
 if(!PreferencesReady||!GConfig)return;
 GConfig->SetInt(PrefSection,TEXT("SettingsVersion"),1,GGameUserSettingsIni);
 GConfig->SetInt(PrefSection,TEXT("Preset"),Preset,GGameUserSettingsIni);
 GConfig->SetInt(PrefSection,TEXT("MusicLevel"),MusicLevel,GGameUserSettingsIni);
 GConfig->SetInt(PrefSection,TEXT("TrafficDensity"),TrafficDensity,GGameUserSettingsIni);
 GConfig->SetInt(PrefSection,TEXT("PeopleDensity"),PeopleDensity,GGameUserSettingsIni);
 GConfig->SetFloat(PrefSection,TEXT("Fov"),Fov,GGameUserSettingsIni);
 GConfig->SetInt(PrefSection,TEXT("WorldRadius"),WorldRadius,GGameUserSettingsIni);
 GConfig->SetBool(PrefSection,TEXT("MotionBlur"),MotionBlur,GGameUserSettingsIni);
 GConfig->SetBool(PrefSection,TEXT("ShowFPS"),ShowFPS,GGameUserSettingsIni);
 GConfig->SetBool(PrefSection,TEXT("ShowMinimap"),ShowMinimap,GGameUserSettingsIni);
 if(auto* S=GEngine?GEngine->GetGameUserSettings():nullptr)S->SaveSettings();
 GConfig->Flush(false,GGameUserSettingsIni);
}
void ADistrictGameMode::ApplyVideoSettings(){
 if(auto* S=GEngine?GEngine->GetGameUserSettings():nullptr){S->ApplyNonResolutionSettings();S->SaveSettings();}
 if(auto* PC=UGameplayStatics::GetPlayerController(this,0))PC->ConsoleCommand(MotionBlur?TEXT("r.MotionBlurQuality 3"):TEXT("r.MotionBlurQuality 0"));
}
FString ADistrictGameMode::MenuValue(FName Key) const{
 auto* S=GEngine?GEngine->GetGameUserSettings():nullptr;
 const TCHAR* Quality[]={TEXT("Performance"),TEXT("Balanced"),TEXT("High"),TEXT("Ultra")};
 const TCHAR* Weather[]={TEXT("Zonnig"),TEXT("Bewolkt"),TEXT("Regen"),TEXT("Mist"),TEXT("Sneeuw")};
 if(Key==TEXT("quality"))return Quality[FMath::Clamp(Preset,0,3)];
 if(Key==TEXT("weather"))return Weather[FMath::Clamp(WeatherMode,0,4)];
 if(Key==TEXT("time"))return FString::Printf(TEXT("%02d:00"),int32(Hour));
 if(Key==TEXT("traffic"))return FString::Printf(TEXT("%d%%"),TrafficDensity*100/3);
 if(Key==TEXT("people"))return FString::Printf(TEXT("%d%%"),PeopleDensity*100/3);
 if(Key==TEXT("music"))return FString::Printf(TEXT("%d%%"),MusicLevel*20);
 if(Key==TEXT("fov"))return FString::Printf(TEXT("%.0f graden"),Fov);
 if(Key==TEXT("motion"))return MotionBlur?TEXT("Aan"):TEXT("Uit");
 if(Key==TEXT("showfps"))return ShowFPS?TEXT("Aan"):TEXT("Uit");
 if(Key==TEXT("minimap"))return ShowMinimap?TEXT("Aan"):TEXT("Uit");
 if(Key==TEXT("distance"))return WorldRadius==2?TEXT("Normaal (5 x 5)"):TEXT("Ver (7 x 7)");
 if(Key==TEXT("gpu"))return FString::Printf(TEXT("Actieve adapter: %s"),GRHIAdapterName.IsEmpty()?TEXT("Onbekend"):*GRHIAdapterName);
 if(Key==TEXT("stats"))return FString::Printf(TEXT("Laatste gameplay: %.1f FPS | %.1f ms | %d geladen tegels"),FrameMs>0.f?1000.f/FrameMs:0.f,FrameMs,Tiles.Num());
 if(Key==TEXT("ram")){auto Stats=FPlatformMemory::GetStats();return FString::Printf(TEXT("Systeem-RAM in gebruik: %.1f GB (niet alleen dit spel)"),double(Stats.UsedPhysical)/(1024.*1024.*1024.));}
 if(!S)return TEXT("Niet beschikbaar");
 if(Key==TEXT("mode"))return S->GetFullscreenMode()==EWindowMode::Windowed?TEXT("Venster"):TEXT("Randloos");
 if(Key==TEXT("resolution")){const FIntPoint R=S->GetScreenResolution();return FString::Printf(TEXT("%d x %d"),R.X,R.Y);}
 if(Key==TEXT("scale"))return FString::Printf(TEXT("%.0f%%"),ScaleValue(S));
 if(Key==TEXT("fpslimit"))return S->GetFrameRateLimit()>0?FString::Printf(TEXT("%.0f FPS"),S->GetFrameRateLimit()):FString(TEXT("Onbegrensd"));
 if(Key==TEXT("vsync"))return S->IsVSyncEnabled()?TEXT("Aan"):TEXT("Uit");
 return TEXT("-");
}
void ADistrictGameMode::ChangeMenuSetting(FName Key,int32 Direction){
 Direction=Direction<0?-1:1;auto* S=GEngine?GEngine->GetGameUserSettings():nullptr;bool Video=false,Resolution=false;
 MenuStatus=TEXT("Instelling toegepast.");
 if(Key==TEXT("quality")&&S){
  const int32 Scales[]={75,85,90,100};
  Preset=Wrap(Preset+Direction,4);S->SetOverallScalabilityLevel(Preset);S->SetResolutionScaleValueEx(Scales[Preset]);
  if(Preset==1){S->SetTextureQuality(2);S->SetAntiAliasingQuality(2);}
  Video=true;
 }else if(Key==TEXT("mode")&&S){S->SetFullscreenMode(S->GetFullscreenMode()==EWindowMode::Windowed?EWindowMode::WindowedFullscreen:EWindowMode::Windowed);Resolution=true;}
 else if(Key==TEXT("resolution")&&S){
  const int32 Width[]={1280,1600,1920,2560};const int32 Height[]={720,900,1080,1440};
  int32 W=StepChoice(Width,S->GetScreenResolution().X,Direction),I=0;while(I<3&&Width[I]!=W)++I;
  S->SetScreenResolution(FIntPoint(Width[I],Height[I]));S->SetFullscreenMode(EWindowMode::Windowed);Resolution=true;
 }else if(Key==TEXT("scale")&&S){const int32 Values[]={60,70,75,80,85,90,100};S->SetResolutionScaleValueEx(StepChoice(Values,FMath::RoundToInt(ScaleValue(S)),Direction));Video=true;}
 else if(Key==TEXT("fpslimit")&&S){const int32 Values[]={30,45,60,90,120,0};S->SetFrameRateLimit(StepChoice(Values,FMath::RoundToInt(S->GetFrameRateLimit()),Direction));Video=true;}
 else if(Key==TEXT("vsync")&&S){S->SetVSyncEnabled(!S->IsVSyncEnabled());Video=true;}
 else if(Key==TEXT("motion")){MotionBlur=!MotionBlur;Video=true;}
 else if(Key==TEXT("fov")){const int32 Values[]={65,75,85,90,95,105,115};Fov=StepChoice(Values,FMath::RoundToInt(Fov),Direction);}
 else if(Key==TEXT("music")){MusicLevel=Wrap(MusicLevel+Direction,6);ApplyMusic();}
 else if(Key==TEXT("traffic"))TrafficDensity=Wrap(TrafficDensity+Direction,4);
 else if(Key==TEXT("people"))PeopleDensity=Wrap(PeopleDensity+Direction,4);
 else if(Key==TEXT("weather")){WeatherMode=Wrap(WeatherMode+Direction,5);Wet=WeatherMode==2||WeatherMode==4;ApplyEnvironment();MenuStatus=TEXT("Weer aangepast.");}
 else if(Key==TEXT("time")){Hour=FMath::Fmod(Hour+24.f+Direction*2.f,24.f);ApplyEnvironment();MenuStatus=TEXT("Tijd aangepast.");}
 else if(Key==TEXT("distance")){WorldRadius=WorldRadius==2?3:2;StreamRadius=-1;MenuStatus=TEXT("Zichtafstand wordt bijgewerkt bij hervatten.");}
 else if(Key==TEXT("showfps"))ShowFPS=!ShowFPS;
 else if(Key==TEXT("minimap"))ShowMinimap=!ShowMinimap;
 if(Resolution&&S){
  if(GetWorld()->WorldType==EWorldType::PIE){MenuStatus=TEXT("Schermmodus opgeslagen. Test resolutie in de Windows EXE.");}
  else {S->ApplySettings(false);S->ConfirmVideoMode();}
 }
 if(Video)ApplyVideoSettings();
 SavePreferences();
}
void ADistrictGameMode::MenuAction(FName Key){
 if(Key==TEXT("resume"))ToggleMenu();
 else if(Key==TEXT("save"))SaveGame();
 else if(Key==TEXT("restore"))RestoreGame();
 else if(Key==TEXT("gps")){CycleDestination();MenuStatus=Simulation&&!Simulation->NavigationName.IsEmpty()?FString::Printf(TEXT("GPS: %s"),*Simulation->NavigationName):FString(TEXT("GPS-bestemming gewijzigd."));}
 else if(Key==TEXT("photo")){ToggleMenu();TogglePhoto();}
 else if(Key==TEXT("quit")){if(GetWorld()->WorldType==EWorldType::PIE){MenuStatus=TEXT("Gebruik Stop in de Unreal Editor om de testsessie af te sluiten.");return;}SavePreferences();UKismetSystemLibrary::QuitGame(this,UGameplayStatics::GetPlayerController(this,0),EQuitPreference::Quit,false);}
 else if(Key==TEXT("resetvideo")){
  if(auto* S=GEngine?GEngine->GetGameUserSettings():nullptr){
   Preset=1;S->SetOverallScalabilityLevel(1);S->SetTextureQuality(2);S->SetAntiAliasingQuality(2);
   S->SetResolutionScaleValueEx(85.f);S->SetFrameRateLimit(60.f);S->SetVSyncEnabled(false);
   S->SetScreenResolution(FIntPoint(1920,1080));S->SetFullscreenMode(EWindowMode::WindowedFullscreen);
   if(GetWorld()->WorldType!=EWorldType::PIE){S->ApplySettings(false);S->ConfirmVideoMode();}
   MotionBlur=false;WorldRadius=2;TrafficDensity=PeopleDensity=1;StreamRadius=-1;ApplyVideoSettings();SavePreferences();
   MenuStatus=TEXT("Balanced laptopprofiel actief.");
  }
 }
}
void ADistrictGameMode::ToggleMenu(){
 auto* PC=UGameplayStatics::GetPlayerController(this,0);if(!PC||!GEngine||!GEngine->GameViewport)return;
 if(MenuOpen){
  if(MenuWidget.IsValid())GEngine->GameViewport->RemoveViewportWidgetContent(MenuWidget.ToSharedRef());
  MenuWidget.Reset();MenuOpen=false;PC->bShowMouseCursor=false;
  PC->SetIgnoreMoveInput(false);PC->SetIgnoreLookInput(false);
  PC->SetInputMode(FInputModeGameOnly());
  if(auto* V=Cast<ADistrictCar>(PC->GetPawn())){V->Gas=V->Steer=0;V->bBrake=false;}
  UGameplayStatics::SetGamePaused(this,false);SavePreferences();return;
 }
 MenuStatus.Reset();MenuOpen=true;PC->bShowMouseCursor=true;PC->SetIgnoreMoveInput(true);PC->SetIgnoreLookInput(true);
 if(auto* V=Cast<ADistrictCar>(PC->GetPawn())){V->Gas=V->Steer=0;V->bBrake=true;}
 MenuWidget=SNew(SDistrictMenu).Owner(this);
 GEngine->GameViewport->AddViewportWidgetContent(MenuWidget.ToSharedRef(),100);
 FInputModeGameAndUI Mode;Mode.SetWidgetToFocus(MenuWidget);Mode.SetHideCursorDuringCapture(false);Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);PC->SetInputMode(Mode);
 if(!UGameplayStatics::SetGamePaused(this,true))MenuStatus=TEXT("Menu geopend; pauzeren is in deze spelmodus niet beschikbaar.");
}
void ADistrictGameMode::EndPlay(const EEndPlayReason::Type EndPlayReason){
 if(MenuWidget.IsValid()&&GEngine&&GEngine->GameViewport)GEngine->GameViewport->RemoveViewportWidgetContent(MenuWidget.ToSharedRef());
 MenuWidget.Reset();MenuOpen=false;Super::EndPlay(EndPlayReason);
}

#if WITH_DEV_AUTOMATION_TESTS
#include "Misc/AutomationTest.h"
IMPLEMENT_SIMPLE_AUTOMATION_TEST(FDistrictMenuRangeTest,"Aalst.Data.MenuSettingRanges",EAutomationTestFlags::EditorContext|EAutomationTestFlags::EngineFilter)
bool FDistrictMenuRangeTest::RunTest(const FString& Parameters){
 TestEqual(TEXT("Previous quality wraps to Ultra"),Wrap(-1,4),3);
 TestEqual(TEXT("Next quality wraps to Performance"),Wrap(4,4),0);
 const int32 FPS[]={30,45,60,90,120,0},Scale[]={60,70,75,80,85,90,100};
 TestEqual(TEXT("60 FPS -> 90 FPS"),StepChoice(FPS,60,1),90);
 TestEqual(TEXT("Unlimited -> 30 FPS"),StepChoice(FPS,0,1),30);
 TestEqual(TEXT("30 FPS -> Unlimited"),StepChoice(FPS,30,-1),0);
 TestEqual(TEXT("85% -> 80%"),StepChoice(Scale,85,-1),80);
 TestEqual(TEXT("100% -> 60%"),StepChoice(Scale,100,1),60);
 return !HasAnyErrors();
}
#endif
