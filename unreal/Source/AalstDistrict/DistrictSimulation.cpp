#include "DistrictSimulation.h"
#include "DistrictGameMode.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/AudioComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Engine/SkeletalMesh.h"
#include "Animation/AnimSequence.h"
#include "Sound/SoundWave.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Dom/JsonObject.h"
namespace {
TArray<FVector> ReadPath(const TArray<TSharedPtr<FJsonValue>>& Array){
 TArray<FVector> Path;
 for(const auto& P:Array){const auto& A=P->AsArray();if(A.Num()>=3)Path.Add(FVector(A[0]->AsNumber(),A[1]->AsNumber(),A[2]->AsNumber())*100);}
 return Path;
}
bool ReadJson(const FString& Name,TSharedPtr<FJsonObject>& Out){
 FString Path=FPaths::ProjectContentDir()/Name;FString T;
 if(!FFileHelper::LoadFileToString(T,*Path)){UE_LOG(LogTemp,Error,TEXT("Aalst missing runtime file: %s"),*Path);return false;}
 if(!FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(T),Out)||!Out.IsValid()){UE_LOG(LogTemp,Error,TEXT("Aalst invalid JSON: %s"),*Path);return false;}
 return true;
}
USoundWave* LoadDistrictSound(const TCHAR* N){return LoadObject<USoundWave>(nullptr,*FString::Printf(TEXT("/Game/Audio/%s.%s"),N,N));}
}
ADistrictSimulation::ADistrictSimulation(){
 PrimaryActorTick.bCanEverTick=true;
 Rain=CreateDefaultSubobject<UInstancedStaticMeshComponent>("Precipitation");SetRootComponent(Rain);
 Rain->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder")));
 Rain->SetCollisionEnabled(ECollisionEnabled::NoCollision);Rain->SetCastShadow(false);
 Wind=CreateDefaultSubobject<UAudioComponent>("Wind");Wind->SetupAttachment(Rain);Wind->SetAutoActivate(false);
 RainAudio=CreateDefaultSubobject<UAudioComponent>("RainAudio");RainAudio->SetupAttachment(Rain);RainAudio->SetAutoActivate(false);
}
void ADistrictSimulation::BeginPlay(){
 Super::BeginPlay();TSharedPtr<FJsonObject> Root;
 if(ReadJson(TEXT("WorldData/simulation.json"),Root)){
  auto Paths=[&](const TCHAR* Key,TArray<TArray<FVector>>& Target){const TArray<TSharedPtr<FJsonValue>>* Rows=nullptr;if(Root->TryGetArrayField(Key,Rows))for(auto& R:*Rows){auto P=ReadPath(R->AsArray());if(P.Num()>1)Target.Add(MoveTemp(P));}};
  Paths(TEXT("vehicles"),VehiclePaths);Paths(TEXT("pedestrians"),WalkPaths);Paths(TEXT("bicycles"),BikePaths);
  Nodes=ReadPath(Root->GetArrayField(TEXT("nodes")));
  const TArray<TSharedPtr<FJsonValue>>* Temp=nullptr;if(Root->TryGetArrayField(TEXT("signals"),Temp))SignalPoints=ReadPath(*Temp);if(Root->TryGetArrayField(TEXT("lamps"),Temp))LampPoints=ReadPath(*Temp);if(Root->TryGetArrayField(TEXT("spawn"),Temp)&&Temp->Num()==3)SpawnPoint=FVector((*Temp)[0]->AsNumber(),(*Temp)[1]->AsNumber(),(*Temp)[2]->AsNumber())*100;
  for(auto& R:Root->GetArrayField(TEXT("edges"))){auto O=R->AsObject();FEdge E;E.A=O->GetIntegerField(TEXT("a"));E.B=O->GetIntegerField(TEXT("b"));E.P=ReadPath(O->GetArrayField(TEXT("points")));Edges.Add(MoveTemp(E));}
  for(auto& R:Root->GetArrayField(TEXT("destinations"))){auto O=R->AsObject();FDestination D;D.Name=O->GetStringField(TEXT("name"));D.Node=O->GetIntegerField(TEXT("node"));for(auto& V:O->GetArrayField(TEXT("next")))D.Next.Add(int32(V->AsNumber()));Destinations.Add(MoveTemp(D));}
  RouteReady=true;
 }
 if(ReadJson(TEXT("WorldData/people-catalog.json"),Root)){
  for(auto& R:Root->GetArrayField(TEXT("citizens"))){
   auto O=R->AsObject();FDistrictCitizen C;FString P;
   if(O->TryGetStringField(TEXT("mesh"),P))C.Mesh=LoadObject<USkeletalMesh>(nullptr,*P);
   if(O->TryGetStringField(TEXT("idle"),P))C.Idle=LoadObject<UAnimSequence>(nullptr,*P);
   if(O->TryGetStringField(TEXT("walk"),P))C.Walk=LoadObject<UAnimSequence>(nullptr,*P);
   if(O->TryGetStringField(TEXT("run"),P))C.Run=LoadObject<UAnimSequence>(nullptr,*P);
   if(O->TryGetStringField(TEXT("pedal"),P))C.Pedal=LoadObject<UAnimSequence>(nullptr,*P);
   if(O->TryGetStringField(TEXT("jump"),P))C.Jump=LoadObject<UAnimSequence>(nullptr,*P);
   double WalkRate=0,RunRate=0;if(O->TryGetNumberField(TEXT("walk_speed_cm"),WalkRate)&&WalkRate>=60&&WalkRate<=200)C.WalkSpeedCm=float(WalkRate);if(O->TryGetNumberField(TEXT("run_speed_cm"),RunRate)&&RunRate>=150&&RunRate<=420)C.RunSpeedCm=float(RunRate);
   if(C.Mesh&&C.Idle&&C.Walk&&C.Run&&C.Jump)Citizens.Add(C);
  }
 }
 UE_LOG(LogTemp,Display,TEXT("AALST WORLD INPUT: routes=%d citizens=%d vehiclePaths=%d"),int32(RouteReady),Citizens.Num(),VehiclePaths.Num());
 if(auto* S=LoadDistrictSound(TEXT("wind"))){Wind->SetSound(S);Wind->SetVolumeMultiplier(.14f);Wind->Play();}
 if(auto* S=LoadDistrictSound(TEXT("rain"))){RainAudio->SetSound(S);RainAudio->SetVolumeMultiplier(0);RainAudio->Play();}
 // Persistent precipitation instances; no collision or gameplay effect.
 for(int i=0;i<240;i++)Rain->AddInstance(FTransform(FRotator::ZeroRotator,FVector(0,0,-100000),FVector(.008,.008,.28)));
}
void ADistrictSimulation::CycleDestination(){
 DestinationIndex++;if(DestinationIndex>=Destinations.Num())DestinationIndex=-1;
 Navigation.Reset();NavigationDistance=0;NavigationName=DestinationIndex<0?TEXT(""):Destinations[DestinationIndex].Name;
 if(auto* P=UGameplayStatics::GetPlayerPawn(this,0))UpdateNavigation(P->GetActorLocation());
}
void ADistrictSimulation::UpdateNavigation(FVector Center){
 Navigation.Reset();NavigationDistance=0;if(!Destinations.IsValidIndex(DestinationIndex))return;
 auto& D=Destinations[DestinationIndex];int32 Node=INDEX_NONE;double Best=1.e30;
 for(int32 i=0;i<Nodes.Num();i++){if(!D.Next.IsValidIndex(i)||(D.Next[i]<0&&i!=D.Node))continue;double Dist=FVector::DistSquared2D(Center,Nodes[i]);if(Dist<Best){Node=i;Best=Dist;}}
 if(Node==INDEX_NONE)return;
 TSet<int32> Seen;while(Node!=D.Node&&D.Next.IsValidIndex(Node)&&!Seen.Contains(Node)){
  Seen.Add(Node);int32 K=D.Next[Node];if(!Edges.IsValidIndex(K))break;auto& E=Edges[K];
  if(E.A==Node){for(auto P:E.P)Navigation.Add(P);Node=E.B;}else{for(int j=E.P.Num()-1;j>=0;j--)Navigation.Add(E.P[j]);Node=E.A;}
 }
 for(int32 i=1;i<Navigation.Num();i++)NavigationDistance+=FVector::Dist2D(Navigation[i-1],Navigation[i])/100;
}
void ADistrictSimulation::UpdatePopulation(FVector Center){
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(!GM||!RouteReady)return;
 for(int i=Cars.Num()-1;i>=0;i--){auto* A=Cars[i];if(!IsValid(A)){Cars.RemoveAtSwap(i);continue;}if(A->IsPlayerControlled()||A->Walker)continue;if(FVector::Dist2D(A->GetActorLocation(),Center)>21500||A->RouteFinished){A->Destroy();Cars.RemoveAtSwap(i);}}
 for(int i=People.Num()-1;i>=0;i--){auto* A=People[i];if(!IsValid(A)){People.RemoveAtSwap(i);continue;}if(FVector::Dist2D(A->GetActorLocation(),Center)>15000||A->RouteFinished){A->Destroy();People.RemoveAtSwap(i);}}
 const float Activity=(GM->Hour>=7&&GM->Hour<=20)?1.f:.35f;
 int32 CarGoal=FMath::RoundToInt(GM->TrafficDensity*6*Activity),PersonGoal=FMath::RoundToInt(GM->PeopleDensity*8*Activity);
 // Spawn only on sampled paths inside loaded tiles; never snap a moving player vehicle to a road.
 auto FindStart=[&](const TArray<TArray<FVector>>& Paths,TArray<FVector>& Tail){
  if(Paths.IsEmpty())return false;
  int32 Start=FMath::RandRange(0,Paths.Num()-1);
  for(int32 k=0;k<Paths.Num();k++){
   const auto& P=Paths[(Start+k)%Paths.Num()];
   for(int32 j=0;j+5<P.Num();j+=2){
    double D=FVector::Dist2D(Center,P[j]);if(D<3500||D>12500)continue;
    bool Occupied=false;for(auto* A:Cars)if(IsValid(A)&&FVector::Dist2D(A->GetActorLocation(),P[j])<650){Occupied=true;break;}
    if(Occupied)continue;for(int32 i=j;i<P.Num();i++){if(FVector::Dist2D(Center,P[i])>20000)break;Tail.Add(P[i]);}
    if(Tail.Num()>5)return true;Tail.Reset();
   }
  }return false;
 };
 if(Cars.Num()<CarGoal){
  TArray<FVector> P;if(FindStart(VehiclePaths,P)){
   FVector A=P[0]+FVector(0,0,85);FRotator R=(P[1]-P[0]).Rotation();R.Pitch=0;
   FTransform T(R,A);auto* C=GetWorld()->SpawnActorDeferred<ADistrictCar>(ADistrictCar::StaticClass(),T,nullptr,nullptr,ESpawnActorCollisionHandlingMethod::AdjustIfPossibleButDontSpawnIfColliding);
   if(C){C->VehicleKind=FMath::RandRange(0,3);C->Autonomous=true;C->Route=P;UGameplayStatics::FinishSpawningActor(C,T);Cars.Add(C);}
  }
 }
 if(People.Num()<PersonGoal){
  bool Bike=People.Num()%5==4;TArray<FVector> P;if(FindStart(Bike?BikePaths:WalkPaths,P)){
   FTransform T((P[1]-P[0]).Rotation(),P[0]+FVector(0,0,95));auto* A=GetWorld()->SpawnActorDeferred<ADistrictWalker>(ADistrictWalker::StaticClass(),T,nullptr,nullptr,ESpawnActorCollisionHandlingMethod::AdjustIfPossibleButDontSpawnIfColliding);
   if(A){A->Ambient=true;A->Cyclist=Bike;A->Route=P;UGameplayStatics::FinishSpawningActor(A,T);People.Add(A);}
  }
 }
}
void ADistrictSimulation::UpdateWeather(FVector Center,float Dt){
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(!GM)return;WeatherTime+=Dt;
 bool Precip=GM->WeatherMode==2||GM->WeatherMode==4;
 Rain->SetVisibility(Precip);RainAudio->SetVolumeMultiplier(GM->WeatherMode==2?.27f:0);Wind->SetVolumeMultiplier(GM->WeatherMode==3?.22f:.11f);
 if(Precip){
  const float Speed=GM->WeatherMode==4?90:880;
  for(int i=0;i<240;i++){
   float X=FMath::Fmod(i*173.f,1900.f)-950,Y=FMath::Fmod(i*271.f,1900.f)-950,Z=FMath::Fmod(i*97.f+1000000.f-WeatherTime*Speed,1300.f);if(Z<0)Z+=1300;
   Rain->UpdateInstanceTransform(i,FTransform(FRotator(12,0,0),Center+FVector(X,Y,Z-250),GM->WeatherMode==4?FVector(.025,.025,.025):FVector(.008,.008,.27)),true,i==239,true);
  }
 }
}
void ADistrictSimulation::Tick(float Dt){
 Super::Tick(Dt);auto* P=UGameplayStatics::GetPlayerPawn(this,0);if(!P)return;FVector Center=P->GetActorLocation();
 UpdateTime+=Dt;NavTime+=Dt;if(UpdateTime>.65f){UpdateTime=0;UpdatePopulation(Center);UpdateLights(Center);}if(NavTime>1.5f){NavTime=0;UpdateNavigation(Center);}WeatherUpdate+=Dt;if(WeatherUpdate>=1.f/30.f){UpdateWeather(Center,WeatherUpdate);WeatherUpdate=0.f;}
}

bool ADistrictSimulation::ShouldYield(FVector Location,FVector Forward) const {
 const double Now=GetWorld()->GetTimeSeconds();
 for(int32 i=0;i<SignalPoints.Num();i++){FVector D=SignalPoints[i]-Location;D.Z=0;double Dist=D.Size();if(Dist<280||Dist>950||FVector::DotProduct(D.GetSafeNormal(),Forward)<.82)continue;
  // Simulated alternating phase at measured road-graph junctions, not official signal programs.
  bool Axis=FMath::Abs(Forward.X)>FMath::Abs(Forward.Y);bool Phase=FMath::Fmod(Now+i*3.7,30.)<15.;
  if(Axis!=Phase)return true;
 }return false;
}
void ADistrictSimulation::UpdateLights(FVector Center){
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(!GM)return;
 if(GM->Hour>=7&&GM->Hour<=20){for(auto* L:Lights)if(IsValid(L))L->SetVisibility(false);return;}
 TArray<FVector> Nearby;for(auto P:LampPoints)if(FVector::Dist2D(P,Center)<9000)Nearby.Add(P);
 Nearby.Sort([&](const FVector& A,const FVector& B){return FVector::DistSquared2D(A,Center)<FVector::DistSquared2D(B,Center);});
 const int32 VisibleLights=FMath::Min(GM->Preset<=1?12:24,Nearby.Num());
 for(int32 i=0;i<VisibleLights;i++){UPointLightComponent* L=nullptr;if(Lights.IsValidIndex(i))L=Lights[i];else{L=NewObject<UPointLightComponent>(this);AddInstanceComponent(L);L->SetupAttachment(RootComponent);L->RegisterComponent();L->SetLightColor(FLinearColor(1.f,.74f,.46f));L->SetIntensity(2200);L->SetAttenuationRadius(1050);L->SetCastShadows(false);Lights.Add(L);}L->SetVisibility(true);L->SetWorldLocation(Nearby[i]+FVector(0,0,500));}for(int i=VisibleLights;i<Lights.Num();i++)Lights[i]->SetVisibility(false);
}

