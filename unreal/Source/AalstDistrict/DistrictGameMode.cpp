#include "DistrictGameMode.h"
#include "DistrictHUD.h"
#include "ProceduralMeshComponent.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/SkyLight.h"
#include "Engine/SkyAtmosphere.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Engine/Engine.h"
#include "Engine/GameUserSettings.h"
#include "EngineUtils.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/MemoryReader.h"
#include "UObject/ConstructorHelpers.h"

namespace {
FLinearColor Colors[]={ {0.19f,0.28f,0.12f},{0.13f,0.14f,0.15f},{.48f,.45f,.40f},{.035f,.15f,.20f},{.25f,.22f,.19f},{.36f,.15f,.09f},{.67f,.60f,.47f},{.19f,.17f,.17f},{.08f,.18f,.22f},{.60f,.58f,.52f},{.10f,.25f,.08f},{.23f,.13f,.06f},{.50f,.43f,.31f},{.29f,.27f,.25f} };
UStaticMesh* Shape(const TCHAR* Name){return LoadObject<UStaticMesh>(nullptr,*FString::Printf(TEXT("/Engine/BasicShapes/%s.%s"),Name,Name));}
UMaterialInterface* Material(UObject* Outer,FLinearColor Color){
 auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Materials/M_Surface.M_Surface"));
 if(!Base)Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
 if(!Base)return nullptr;auto* M=UMaterialInstanceDynamic::Create(Base,Outer);M->SetVectorParameterValue(TEXT("Color"),Color);return M;
}
bool ReadMesh(UProceduralMeshComponent* Mesh,const FString& File,const TArray<UMaterialInterface*>& Materials,bool Collision){
 TArray<uint8> Data;if(!FFileHelper::LoadFileToArray(Data,*File)||Data.Num()<8)return false;
 FMemoryReader R(Data);uint32 Magic=0,Sections=0;R<<Magic<<Sections;
 if(Magic!=0x31574441||Sections>32)return false;
 for(uint32 Section=0;Section<Sections;Section++){
  uint32 Mat=0,N=0,I=0;R<<Mat<<N<<I;
  if(Mat>=14||N>10000000||I>30000000||I%3||R.TotalSize()-R.Tell()<int64(N)*12+int64(I)*4)return false;
  TArray<FVector> V,Normals;TArray<int32> IDX;TArray<FVector2D> UV;TArray<FColor> C;TArray<FProcMeshTangent> T;
  V.Reserve(N);Normals.Init(FVector::ZeroVector,N);UV.Reserve(N);IDX.Reserve(I);
  for(uint32 k=0;k<N;k++){float x,y,z;R<<x<<y<<z;V.Add(FVector(x,y,z));UV.Add(FVector2D(x/200,y/200));}
  for(uint32 k=0;k<I;k++){uint32 a;R<<a;if(a>=N)return false;IDX.Add(int32(a));}
  for(int32 k=0;k<IDX.Num();k+=3){int a=IDX[k],b=IDX[k+1],c=IDX[k+2];FVector Normal=FVector::CrossProduct(V[c]-V[a],V[b]-V[a]).GetSafeNormal();Normals[a]+=Normal;Normals[b]+=Normal;Normals[c]+=Normal;}
  for(FVector& Normal:Normals)Normal.Normalize();
  bool Solid=Collision&&Mat!=3&&Mat!=8&&Mat!=9&&Mat!=10;
  Mesh->CreateMeshSection(Section,V,IDX,Normals,UV,C,T,Solid);
  if(Materials.IsValidIndex(Mat)&&Materials[Mat])Mesh->SetMaterial(Section,Materials[Mat]);
 }
 return !R.IsError()&&R.AtEnd();
}
void BindOptions(UInputComponent* Input,ADistrictGameMode* GM){
 if(!GM)return;Input->BindAction("Preset",IE_Pressed,GM,&ADistrictGameMode::CyclePreset);Input->BindAction("Weather",IE_Pressed,GM,&ADistrictGameMode::CycleWeather);Input->BindAction("Time",IE_Pressed,GM,&ADistrictGameMode::CycleTime);
}
}
ADistrictWalker::ADistrictWalker(){
 PrimaryActorTick.bCanEverTick=true;GetCapsuleComponent()->InitCapsuleSize(34,90);
 GetCharacterMovement()->MaxWalkSpeed=155;GetCharacterMovement()->MaxStepHeight=35;GetCharacterMovement()->SetWalkableFloorAngle(48);GetCharacterMovement()->bOrientRotationToMovement=true;bUseControllerRotationYaw=false;
 Boom=CreateDefaultSubobject<USpringArmComponent>("Boom");Boom->SetupAttachment(RootComponent);Boom->TargetArmLength=340;Boom->SocketOffset=FVector(0,45,65);Boom->bUsePawnControlRotation=true;
 Camera=CreateDefaultSubobject<UCameraComponent>("Camera");Camera->SetupAttachment(Boom);
 const FVector Pos[]={ {0,0,22},{0,0,67},{0,-24,18},{0,24,18},{0,-12,-45},{0,12,-45},{0,-12,-76},{0,12,-76} };
 const FVector Size[]={ {.35,.49,.59},{.22,.22,.26},{.15,.15,.48},{.15,.15,.48},{.19,.20,.53},{.19,.20,.53},{.29,.21,.13},{.29,.21,.13} };
 for(int i=0;i<8;i++){auto* Part=CreateDefaultSubobject<UStaticMeshComponent>(*FString::Printf(TEXT("Body%d"),i));Part->SetupAttachment(RootComponent);Part->SetStaticMesh(Shape(i==1?TEXT("Sphere"):TEXT("Cube")));Part->SetRelativeLocation(Pos[i]);Part->SetRelativeScale3D(Size[i]);Part->SetCollisionEnabled(ECollisionEnabled::NoCollision);Body.Add(Part);}
}
void ADistrictWalker::SetupPlayerInputComponent(UInputComponent* I){
 Super::SetupPlayerInputComponent(I);I->BindAxis("Forward",this,&ADistrictWalker::Forward);I->BindAxis("Right",this,&ADistrictWalker::Right);I->BindAxis("Turn",this,&APawn::AddControllerYawInput);I->BindAxis("Look",this,&APawn::AddControllerPitchInput);
 I->BindAction("Sprint",IE_Pressed,this,&ADistrictWalker::SprintOn);I->BindAction("Sprint",IE_Released,this,&ADistrictWalker::SprintOff);I->BindAction("Jump",IE_Pressed,this,&ACharacter::Jump);I->BindAction("Interact",IE_Pressed,this,&ADistrictWalker::Drive);I->BindAction("Camera",IE_Pressed,this,&ADistrictWalker::CameraMode);BindOptions(I,GetWorld()->GetAuthGameMode<ADistrictGameMode>());
}
void ADistrictWalker::Forward(float V){if(Controller)AddMovementInput(FRotationMatrix(FRotator(0,Controller->GetControlRotation().Yaw,0)).GetUnitAxis(EAxis::X),V);}
void ADistrictWalker::Right(float V){if(Controller)AddMovementInput(FRotationMatrix(FRotator(0,Controller->GetControlRotation().Yaw,0)).GetUnitAxis(EAxis::Y),V);}
void ADistrictWalker::SprintOn(){GetCharacterMovement()->MaxWalkSpeed=420;}
void ADistrictWalker::SprintOff(){GetCharacterMovement()->MaxWalkSpeed=155;}
void ADistrictWalker::CameraMode(){bClose=!bClose;Boom->TargetArmLength=bClose?0:340;Boom->SocketOffset=bClose?FVector(0,0,65):FVector(0,45,65);for(auto* P:Body)P->SetVisibility(!bClose);}
void ADistrictWalker::Tick(float Dt){
 Super::Tick(Dt);float Speed=GetVelocity().Size2D();float Amp=FMath::Clamp(Speed/155.f,0.f,1.f);Phase+=Dt*Speed/55.f;
 for(int i=2;i<6;i++)Body[i]->SetRelativeRotation(FRotator(FMath::Sin(Phase+(i%2?PI:0)+(i<4?PI:0))*30*Amp,0,0));
}
void ADistrictWalker::Drive(){
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(!GM||!GM->Car||FVector::Dist(GetActorLocation(),GM->Car->GetActorLocation())>450||!Controller)return;
 AController* PC=Controller;GM->Car->Walker=this;SetActorHiddenInGame(true);SetActorEnableCollision(false);PC->Possess(GM->Car);
}
ADistrictCar::ADistrictCar(){
 PrimaryActorTick.bCanEverTick=true;
 Chassis=CreateDefaultSubobject<UStaticMeshComponent>("Chassis");SetRootComponent(Chassis);Chassis->SetStaticMesh(Shape(TEXT("Cube")));Chassis->SetWorldScale3D(FVector(4.0,1.8,.65));Chassis->SetHiddenInGame(true);Chassis->SetCollisionProfileName("PhysicsActor");Chassis->SetSimulatePhysics(true);Chassis->SetMassOverrideInKg(NAME_None,1350);Chassis->SetLinearDamping(.12);Chassis->SetAngularDamping(.7);
 Shell=CreateDefaultSubobject<UProceduralMeshComponent>("Shell");Shell->SetupAttachment(Chassis);Shell->SetAbsolute(false,false,true);Shell->SetWorldScale3D(FVector::OneVector);Shell->SetCollisionEnabled(ECollisionEnabled::NoCollision);
 for(int i=0;i<4;i++){auto* W=CreateDefaultSubobject<UStaticMeshComponent>(*FString::Printf(TEXT("Wheel%d"),i));W->SetupAttachment(Chassis);W->SetAbsolute(false,false,true);W->SetStaticMesh(Shape(TEXT("Cylinder")));W->SetCollisionEnabled(ECollisionEnabled::NoCollision);W->SetWorldScale3D(FVector(.66,.66,.23));Wheels.Add(W);}
 Boom=CreateDefaultSubobject<USpringArmComponent>("Boom");Boom->SetupAttachment(Chassis);Boom->SetAbsolute(false,true,true);Boom->TargetArmLength=570;Boom->SetRelativeLocation(FVector(0,0,1));Boom->bUsePawnControlRotation=false;
 Camera=CreateDefaultSubobject<UCameraComponent>("Camera");Camera->SetupAttachment(Boom);
}
void ADistrictCar::BeginPlay(){Super::BeginPlay();TArray<UMaterialInterface*> M;for(auto C:Colors)M.Add(Material(this,C));M[5]=Material(this,FLinearColor(.07,.22,.38));M[6]=Material(this,FLinearColor(.04,.04,.05));ReadMesh(Shell,FPaths::ProjectContentDir()/TEXT("WorldData/car.adw"),M,false);for(auto W:Wheels)W->SetMaterial(0,Material(this,FLinearColor(.035,.035,.035)));}
void ADistrictCar::SetupPlayerInputComponent(UInputComponent* I){
 Super::SetupPlayerInputComponent(I);I->BindAxis("Forward",this,&ADistrictCar::Throttle);I->BindAxis("Right",this,&ADistrictCar::Steering);I->BindAction("Brake",IE_Pressed,this,&ADistrictCar::BrakeOn);I->BindAction("Brake",IE_Released,this,&ADistrictCar::BrakeOff);I->BindAction("Interact",IE_Pressed,this,&ADistrictCar::Leave);I->BindAction("Camera",IE_Pressed,this,&ADistrictCar::CameraMode);BindOptions(I,GetWorld()->GetAuthGameMode<ADistrictGameMode>());
}
void ADistrictCar::CameraMode(){bClose=!bClose;Boom->TargetArmLength=bClose?30:570;}
void ADistrictCar::Tick(float Dt){
 Super::Tick(Dt);FVector F=GetActorForwardVector(),R=GetActorRightVector(),U=GetActorUpVector();Boom->SetWorldRotation(FRotator(-12,GetActorRotation().Yaw,0));
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();float Grip=GM&&GM->Wet?.68f:1.f;
 for(int i=0;i<4;i++){
  const float X=i<2?135:-135,Y=i%2?76:-76;FVector Mount=GetActorLocation()+F*X+R*Y-U*12;
  FHitResult Hit;FCollisionQueryParams Q(SCENE_QUERY_STAT(Suspension),true,this);Q.bReturnFaceIndex=true;
  bool bHit=GetWorld()->LineTraceSingleByChannel(Hit,Mount+U*30,Mount-U*90,ECC_Visibility,Q);
  FVector Wheel=Mount-U*35;
  if(bHit){
   float Distance=FVector::DotProduct(Mount-Hit.ImpactPoint,U);float Compression=FMath::Clamp(62.f-Distance,0.f,65.f);
   FVector V=Chassis->GetPhysicsLinearVelocityAtPoint(Mount);float Spring=FMath::Clamp(Compression*23000.f-FVector::DotProduct(V,U)*2100.f,0.f,1050000.f);
   Chassis->AddForceAtLocation(U*Spring,Mount);
   FVector Dir=i<2?F.RotateAngleAxis(Steer*31.f,U):F;Dir=FVector::VectorPlaneProject(Dir,Hit.ImpactNormal).GetSafeNormal();FVector Side=FVector::CrossProduct(Hit.ImpactNormal,Dir).GetSafeNormal();
   float SurfaceGrip=Grip;int32 SectionIndex=INDEX_NONE;
   if(GM&&Hit.GetComponent()){
    UMaterialInterface* Surface=Hit.GetComponent()->GetMaterialFromCollisionFaceIndex(Hit.FaceIndex,SectionIndex);
    if(GM->Materials.IsValidIndex(0)&&Surface==GM->Materials[0])SurfaceGrip*=.55f;
    if(GM->Materials.IsValidIndex(12)&&Surface==GM->Materials[12])SurfaceGrip*=.72f;
    if(GM->Materials.IsValidIndex(13)&&Surface==GM->Materials[13])SurfaceGrip*=.80f;
   }
   float Lateral=FMath::Clamp(-FVector::DotProduct(V,Side)*7200.f,-Spring*SurfaceGrip,Spring*SurfaceGrip);
   float Speed=FVector::DotProduct(V,Dir);float Drive=IsPlayerControlled()?Gas*170000.f:0.f;
   float Long=bBrake||!IsPlayerControlled()?FMath::Clamp(-Speed*8500.f,-Spring*SurfaceGrip,Spring*SurfaceGrip):FMath::Clamp(Drive-Speed*110.f,-Spring*SurfaceGrip,Spring*SurfaceGrip);
   Chassis->AddForceAtLocation(Side*Lateral+Dir*Long,Hit.ImpactPoint);Wheel=Hit.ImpactPoint+U*33;
  }
  Wheels[i]->SetWorldLocation(Wheel);Wheels[i]->SetWorldRotation(FRotator(0,GetActorRotation().Yaw+(i<2?Steer*31:0),90));
 }
}
void ADistrictCar::Leave(){
 if(!Controller||!Walker||GetVelocity().Size()>350)return;FVector Location=GetActorLocation()+GetActorRightVector()*210+FVector(0,0,30);
 FHitResult Hit;FCollisionQueryParams Q(SCENE_QUERY_STAT(Exit),false,this);if(!GetWorld()->LineTraceSingleByChannel(Hit,Location+FVector(0,0,100),Location-FVector(0,0,250),ECC_Visibility,Q))return;
 Location=Hit.ImpactPoint+FVector(0,0,94);if(GetWorld()->OverlapBlockingTestByChannel(Location,FQuat::Identity,ECC_Pawn,FCollisionShape::MakeCapsule(34,90),Q))return;if(!Walker->TeleportTo(Location,GetActorRotation(),false,false))return;
 Walker->SetActorHiddenInGame(false);Walker->SetActorEnableCollision(true);Controller->Possess(Walker);Gas=Steer=0;bBrake=false;
}
ADistrictGameMode::ADistrictGameMode(){DefaultPawnClass=ADistrictWalker::StaticClass();HUDClass=ADistrictHUD::StaticClass();PrimaryActorTick.bCanEverTick=true;}
void ADistrictGameMode::BeginPlay(){Super::BeginPlay();for(auto C:Colors)Materials.Add(Material(this,C));}
void ADistrictGameMode::StartPlay(){
 Super::StartPlay();if(Materials.IsEmpty())for(auto C:Colors)Materials.Add(Material(this,C));
 FVector Center(-13000,4000,0);UpdateTiles(Center,2);
 auto* PC=UGameplayStatics::GetPlayerController(this,0);if(PC&&PC->GetPawn()){
  FHitResult H;if(GetWorld()->LineTraceSingleByChannel(H,Center+FVector(0,0,6000),Center-FVector(0,0,1000),ECC_Visibility))PC->GetPawn()->SetActorLocation(H.ImpactPoint+FVector(0,0,95),false);
  FVector Spot=Center+FVector(450,0,0);if(GetWorld()->LineTraceSingleByChannel(H,Spot+FVector(0,0,6000),Spot-FVector(0,0,1000),ECC_Visibility))Car=GetWorld()->SpawnActor<ADistrictCar>(H.ImpactPoint+FVector(0,0,105),FRotator::ZeroRotator);
 }
 Sun=GetWorld()->SpawnActor<ADirectionalLight>();Sun->GetLightComponent()->SetIntensity(8.f);Sun->SetActorRotation(FRotator(-50,-45,0));Sky=GetWorld()->SpawnActor<ASkyLight>();GetWorld()->SpawnActor<ASkyAtmosphere>();GetWorld()->SpawnActor<AExponentialHeightFog>();
}
bool ADistrictGameMode::LoadTile(FIntPoint K){
 if(Tiles.Contains(K))return true;if(K.X<0||K.Y<0||K.X>=38||K.Y>=38)return false;
 FString Path=FPaths::ProjectContentDir()/TEXT("WorldData")/FString::Printf(TEXT("%02d_%02d.adw"),K.X,K.Y);
 AActor* A=GetWorld()->SpawnActor<AActor>();if(!A)return false;
 auto* Mesh=NewObject<UProceduralMeshComponent>(A);A->SetRootComponent(Mesh);A->AddInstanceComponent(Mesh);Mesh->RegisterComponent();Mesh->bUseAsyncCooking=false;Mesh->SetCollisionProfileName("BlockAll");Mesh->bUseComplexAsSimpleCollision=true;
 A->SetActorLocation(FVector((K.X*100-1900)*100,(1900-K.Y*100)*100,0));
 if(!ReadMesh(Mesh,Path,Materials,true)){A->Destroy();UE_LOG(LogTemp,Error,TEXT("Tile missing or invalid: %s"),*Path);return false;}Tiles.Add(K,A);return true;
}
void ADistrictGameMode::UpdateTiles(FVector Center,int Radius){
 FIntPoint C(FMath::FloorToInt((Center.X/100+1900)/100),FMath::FloorToInt((1900-Center.Y/100)/100));
 for(int i=-Radius;i<=Radius;i++)for(int j=-Radius;j<=Radius;j++)LoadTile(C+FIntPoint(i,j));
 for(auto It=Tiles.CreateIterator();It;++It){FIntPoint D=It.Key()-C;if(FMath::Abs(D.X)>Radius+1||FMath::Abs(D.Y)>Radius+1){It.Value()->Destroy();It.RemoveCurrent();}}
}
void ADistrictGameMode::Tick(float Dt){Super::Tick(Dt);if(auto* P=UGameplayStatics::GetPlayerPawn(this,0))UpdateTiles(P->GetActorLocation(),2);}
void ADistrictGameMode::CyclePreset(){Preset=(Preset+1)%4;auto* S=GEngine->GetGameUserSettings();S->SetOverallScalabilityLevel(Preset);S->ApplySettings(false);S->SaveSettings();}
void ADistrictGameMode::CycleWeather(){Wet=!Wet;if(Sun)Sun->GetLightComponent()->SetIntensity(Wet?2.5f:8.f);if(Materials.IsValidIndex(1))if(auto* M=Cast<UMaterialInstanceDynamic>(Materials[1]))M->SetScalarParameterValue(TEXT("Roughness"),Wet?.29f:.85f);}
void ADistrictGameMode::CycleTime(){Hour=FMath::Fmod(Hour+4,24);if(Sun){Sun->SetActorRotation(FRotator(-FMath::Sin((Hour-6)*PI/12)*65,Hour*15,0));Sun->GetLightComponent()->SetIntensity(Hour>6&&Hour<20?8.f:.1f);}}
