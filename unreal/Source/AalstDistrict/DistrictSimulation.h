#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "GameFramework/SaveGame.h"
#include "DistrictSimulation.generated.h"
class ADistrictCar;
class ADistrictWalker;
class UInstancedStaticMeshComponent;
class UAudioComponent;
class UPointLightComponent;
class USkeletalMesh;
class UAnimSequence;
USTRUCT()
struct FDistrictCitizen {
 GENERATED_BODY()
 UPROPERTY() USkeletalMesh* Mesh=nullptr;
 UPROPERTY() UAnimSequence* Idle=nullptr;
 UPROPERTY() UAnimSequence* Walk=nullptr;
 UPROPERTY() UAnimSequence* Run=nullptr;
 UPROPERTY() UAnimSequence* Pedal=nullptr;
 UPROPERTY() UAnimSequence* Jump=nullptr;
 float WalkSpeedCm=107.3f,RunSpeedCm=268.6f;
};
UCLASS()
class UDistrictSave : public USaveGame {
 GENERATED_BODY()
 public:
 UPROPERTY() FVector Location=FVector::ZeroVector;
 UPROPERTY() FRotator Rotation=FRotator::ZeroRotator;
 UPROPERTY() bool Driving=false;
 UPROPERTY() float Hour=14;
 UPROPERTY() int32 Weather=0;
 UPROPERTY() int32 Quality=2;
 UPROPERTY() int32 Traffic=2;
 UPROPERTY() int32 People=2;
 UPROPERTY() int32 MusicLevel=2;
};
UCLASS()
class ADistrictSimulation : public AActor {
 GENERATED_BODY()
 public:
 ADistrictSimulation();
 virtual void BeginPlay() override;
 virtual void Tick(float Dt) override;
 UPROPERTY() TArray<FDistrictCitizen> Citizens;
 UPROPERTY() TArray<ADistrictCar*> Cars;
 UPROPERTY() TArray<ADistrictWalker*> People;
 UPROPERTY() UInstancedStaticMeshComponent* Rain;
 UPROPERTY() UAudioComponent* Wind;
 UPROPERTY() UAudioComponent* RainAudio;
 UPROPERTY() TArray<UPointLightComponent*> Lights;
 TArray<TArray<FVector>> VehiclePaths,WalkPaths,BikePaths;
 struct FEdge {int32 A=0,B=0;TArray<FVector> P;};
 struct FDestination {FString Name;int32 Node=0;TArray<int32> Next;};
 TArray<FVector> Nodes,SignalPoints,LampPoints;
 FVector SpawnPoint=FVector(-13000,4000,0);
 TArray<FEdge> Edges;
 TArray<FDestination> Destinations;
 TArray<FVector> Navigation;
 FString NavigationName;
 float NavigationDistance=0;
 int32 DestinationIndex=-1;
 float UpdateTime=0,NavTime=0,WeatherTime=0,WeatherUpdate=0;
 bool RouteReady=false;
 void CycleDestination();
 void UpdateNavigation(FVector Center);
 void UpdatePopulation(FVector Center);
 void UpdateWeather(FVector Center,float Dt);
 bool ShouldYield(FVector Location,FVector Forward) const;
 void UpdateLights(FVector Center);
};

