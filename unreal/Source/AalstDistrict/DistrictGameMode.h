#pragma once
#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/Character.h"
#include "GameFramework/Pawn.h"
#include "DistrictGameMode.generated.h"
class UProceduralMeshComponent;
class UCameraComponent;
class USpringArmComponent;
class UStaticMeshComponent;
class UMaterialInterface;
class ADirectionalLight;
class ASkyLight;
class AExponentialHeightFog;
class ADistrictSimulation;
class UAudioComponent;
class UAnimSequence;
class SWidget;
struct FDistrictCitizen;

UCLASS()
class ADistrictWalker : public ACharacter {
 GENERATED_BODY()
 public:
 ADistrictWalker();
 virtual void BeginPlay() override;
 virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
 virtual void Tick(float Dt) override;
 void Drive(); void CameraMode(); void SprintOn(); void SprintOff(); void Forward(float V); void Right(float V);
 UPROPERTY() USpringArmComponent* Boom;
 UPROPERTY() UCameraComponent* Camera;
 UPROPERTY() TArray<UStaticMeshComponent*> Body;
 UPROPERTY() UAnimSequence* IdleAnim=nullptr;
 UPROPERTY() UAnimSequence* WalkAnim=nullptr;
 UPROPERTY() UAnimSequence* RunAnim=nullptr;
 UPROPERTY() UAnimSequence* PedalAnim=nullptr;
 UPROPERTY() UAnimSequence* JumpAnim=nullptr;
 UPROPERTY() UAnimSequence* ActiveAnim=nullptr;
 UPROPERTY() TArray<UStaticMeshComponent*> BicycleParts;
 void ApplyCitizen(const FDistrictCitizen& C);
 TArray<FVector> Route; int32 RouteIndex=0;
 bool Ambient=false,Cyclist=false,RouteFinished=false;
 float Phase=0,StepClock=0,CurrentAnimRate=1.f,WalkClipSpeed=107.3f,RunClipSpeed=268.6f; bool bClose=false,bFacingCalibrated=false;
};

UCLASS()
class ADistrictCar : public APawn {
 GENERATED_BODY()
 public:
 ADistrictCar();
 virtual void BeginPlay() override;
 virtual void Tick(float Dt) override;
 virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
 void Throttle(float V){Gas=V;} void Steering(float V){Steer=V;}
 void BrakeOn(){bBrake=true;} void BrakeOff(){bBrake=false;} void Leave();
 void CameraMode();
 UPROPERTY() UStaticMeshComponent* Chassis;
 UPROPERTY() UProceduralMeshComponent* Shell;
 UPROPERTY() USpringArmComponent* Boom;
 UPROPERTY() UCameraComponent* Camera;
 UPROPERTY() TArray<UStaticMeshComponent*> Wheels;
 UPROPERTY() TArray<UStaticMeshComponent*> Rims;
 UPROPERTY() UAudioComponent* MotorAudio;
 UPROPERTY() UMaterialInterface* TailMaterial;
 UPROPERTY() UMaterialInterface* HeadMaterial;
 TArray<FVector> Route; int32 RouteIndex=0,VehicleKind=0;
 bool Autonomous=false,RouteFinished=false,Headlamps=false;
 float WheelSpin=0.f;int32 WheelContacts=0;
 float CosmeticDamage=0;
 UFUNCTION() void OnImpact(UPrimitiveComponent* HitComponent,AActor* OtherActor,UPrimitiveComponent* OtherComp,FVector NormalImpulse,const FHitResult& Hit);
 void ToggleLights();
 UPROPERTY() ADistrictWalker* Walker;
 float Gas=0,Steer=0; bool bBrake=false,bClose=false;
};

UCLASS()
class ADistrictGameMode : public AGameModeBase {
 GENERATED_BODY()
 public:
 ADistrictGameMode();
 virtual void BeginPlay() override;
 virtual void Tick(float Dt) override;
 virtual void StartPlay() override;
 virtual void EndPlay(const EEndPlayReason::Type EndPlayReason) override;
 UPROPERTY() TMap<FIntPoint,AActor*> Tiles;
 UPROPERTY() ADistrictCar* Car;
 UPROPERTY() ADirectionalLight* Sun;
 UPROPERTY() ASkyLight* Sky;
 UPROPERTY() AExponentialHeightFog* Fog;
 UPROPERTY() ADistrictSimulation* Simulation;
 UPROPERTY() APawn* PhotoPawn;
 UPROPERTY() APawn* PreviousPawn;
 UPROPERTY() TArray<UMaterialInterface*> Materials;
 void UpdateTiles(FVector Center,int Radius);
 void StreamTiles(FVector Center,int Radius);
 void TrimTiles(FIntPoint Center,int Radius);
 FIntPoint StreamCenter=FIntPoint(-999,-999);int32 StreamRadius=-1;
 TArray<FIntPoint> PendingTiles;
 float EnvironmentClock=0.f;
 bool LoadTile(FIntPoint Key);
 void CyclePreset();void CycleWeather();void CycleTime();
 void LoadPreferences();void SavePreferences();void ApplyVideoSettings();
 void ChangeMenuSetting(FName Key,int32 Direction);FString MenuValue(FName Key) const;
 void MenuAction(FName Key);FString MenuStatus;
 TSharedPtr<SWidget> MenuWidget;
 int32 WorldRadius=2;bool ShowFPS=false;bool ShowMinimap=true;
 float FrameMs=0.f;bool PreferencesReady=false;
 void CycleMusic();void ApplyMusic();
 UPROPERTY() UAudioComponent* Music=nullptr;
 int32 MusicLevel=2;
 void CycleTraffic();void CyclePeople();void CycleDestination();void CycleFov();void ToggleMotionBlur();
 void SaveGame();void RestoreGame();void TogglePhoto();void Screenshot();void ToggleMenu();
 void ApplyEnvironment();void RunSmoke(float Dt);
 void ProfileFrame(float Dt);float ProfileSeconds=0,ProfileWorstMs=0;int32 ProfileFrames=0;bool ProfileEnabled=false;
 bool SmokeActive=false;int32 SmokeStage=0;float SmokeClock=0;FVector SmokeOrigin=FVector::ZeroVector;
 struct FDriveCase {FString Kind,Id;FVector Start,End;float Speed=0,Length=0;bool Wet=false;};
 TArray<FDriveCase> DriveCases;
 UPROPERTY() ADistrictCar* QACar;
 bool DriveQAActive=false;
 int32 QAIndex=-1,QAFailed=0,QAFrames=0,QAContactFrames=0;
 float QAElapsed=0,QAMaxTilt=0;
 void StartDriveQA();void RunDriveQA(float Dt);void NextDriveCase();
 float Hour=14,Fov=90; int32 Preset=1,WeatherMode=0,TrafficDensity=1,PeopleDensity=1; bool Wet=false,MenuOpen=false,MotionBlur=false;
};

UCLASS()
class ADistrictPhotoPawn : public APawn {
 GENERATED_BODY()
 public:
 ADistrictPhotoPawn();
 virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
 UPROPERTY() UCameraComponent* Camera;
 void Forward(float V);void Right(float V);void Up(float V);
};

