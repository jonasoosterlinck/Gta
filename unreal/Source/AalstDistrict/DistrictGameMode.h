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

UCLASS()
class ADistrictWalker : public ACharacter {
 GENERATED_BODY()
 public:
 ADistrictWalker();
 virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
 virtual void Tick(float Dt) override;
 void Drive(); void CameraMode(); void SprintOn(); void SprintOff(); void Forward(float V); void Right(float V);
 UPROPERTY() USpringArmComponent* Boom;
 UPROPERTY() UCameraComponent* Camera;
 UPROPERTY() TArray<UStaticMeshComponent*> Body;
 float Phase=0; bool bClose=false;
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
 UPROPERTY() TMap<FIntPoint,AActor*> Tiles;
 UPROPERTY() ADistrictCar* Car;
 UPROPERTY() ADirectionalLight* Sun;
 UPROPERTY() ASkyLight* Sky;
 UPROPERTY() TArray<UMaterialInterface*> Materials;
 void UpdateTiles(FVector Center,int Radius);
 bool LoadTile(FIntPoint Key);
 void CyclePreset();void CycleWeather();void CycleTime();
 float Hour=14; int32 Preset=2; bool Wet=false;
};
