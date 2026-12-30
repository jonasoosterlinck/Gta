#include "DistrictGameMode.h"
#include "DistrictFacadePalette.h"
#include "DistrictHUD.h"
#include "DistrictSimulation.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Animation/AnimSequence.h"
#include "Animation/AnimSingleNodeInstance.h"
#include "Components/AudioComponent.h"
#include "Components/InputComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Sound/SoundWave.h"
#include "GameFramework/FloatingPawnMovement.h"
#include "GameFramework/PlayerController.h"
#include "Engine/GameViewportClient.h"
#include "ProceduralMeshComponent.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/SkyLight.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "Engine/Engine.h"
#include "GameFramework/GameUserSettings.h"
#include "EngineUtils.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformMemory.h"
#include "HAL/FileManager.h"
#include "Serialization/MemoryReader.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Dom/JsonObject.h"
#include "UObject/ConstructorHelpers.h"

namespace {
FLinearColor Colors[]={ {0.19f,0.28f,0.12f},{0.13f,0.14f,0.15f},{.48f,.45f,.40f},{.035f,.15f,.20f},{.25f,.22f,.19f},{.36f,.15f,.09f},{.67f,.60f,.47f},{.19f,.17f,.17f},{.08f,.18f,.22f},{.60f,.58f,.52f},{.10f,.25f,.08f},{.23f,.13f,.06f},{.50f,.43f,.31f},{.29f,.27f,.25f},{.48f,.47f,.44f},{.8f,.015f,.018f},{.93f,.92f,.77f},{.027f,.027f,.028f},{.42f,.44f,.47f}, AALST_FACADE_COLORS };
static_assert(UE_ARRAY_COUNT(Colors)==AALST_TOTAL_MATERIAL_COUNT,"ADW palette mismatch");
UStaticMesh* Shape(const TCHAR* Name){return LoadObject<UStaticMesh>(nullptr,*FString::Printf(TEXT("/Engine/BasicShapes/%s.%s"),Name,Name));}
UMaterialInterface* Material(UObject* Outer,FLinearColor Color,int32 Index=-1){
 auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Materials/M_Surface.M_Surface"));
 if(!Base)Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
 if(!Base)return nullptr;auto* M=UMaterialInstanceDynamic::Create(Base,Outer);M->SetVectorParameterValue(TEXT("Color"),Color);
 if(Index==8||Index==30||Index==32){M->SetScalarParameterValue(TEXT("Roughness"),.23f);}
 const TCHAR* Tex[]={TEXT("grass"),TEXT("asphalt"),TEXT("paving"),TEXT("white"),TEXT("metal"),TEXT("brick"),TEXT("plaster"),TEXT("roof"),TEXT("white"),TEXT("plaster"),TEXT("grass"),TEXT("brick"),TEXT("gravel"),TEXT("cobbles"),TEXT("plaster"),TEXT("white"),TEXT("white"),TEXT("white"),TEXT("metal"), AALST_FACADE_TEXTURES};
 if(Index>=0&&Index<UE_ARRAY_COUNT(Tex)){FString Name=Tex[Index];if(auto* T=LoadObject<UTexture2D>(nullptr,*FString::Printf(TEXT("/Game/Surfaces/%s.%s"),*Name,*Name)))M->SetTextureParameterValue(TEXT("Albedo"),T);else UE_LOG(LogTemp,Error,TEXT("Aalst surface texture missing: %s"),*Name);FString N=Name+TEXT("_normal");if(auto* T=LoadObject<UTexture2D>(nullptr,*FString::Printf(TEXT("/Game/Surfaces/%s.%s"),*N,*N)))M->SetTextureParameterValue(TEXT("NormalMap"),T);}
 return M;
}
bool ReadMesh(UProceduralMeshComponent* Mesh,const FString& File,const TArray<UMaterialInterface*>& Materials,bool Collision){
 TArray<uint8> Data;if(!FFileHelper::LoadFileToArray(Data,*File)||Data.Num()<8)return false;
 FMemoryReader R(Data);uint32 Magic=0,Sections=0;R<<Magic<<Sections;
 if(Magic!=0x31574441||Sections>UE_ARRAY_COUNT(Colors))return false;
 for(uint32 Section=0;Section<Sections;Section++){
  uint32 Mat=0,N=0,I=0;R<<Mat<<N<<I;
  if(Mat>=UE_ARRAY_COUNT(Colors)||N>10000000||I>30000000||I%3||R.TotalSize()-R.Tell()<int64(N)*12+int64(I)*4)return false;
  TArray<FVector> V,Normals;TArray<int32> IDX;TArray<FVector2D> UV;TArray<FColor> C;TArray<FProcMeshTangent> T;
  V.Reserve(N);Normals.Init(FVector::ZeroVector,N);UV.Reserve(N);IDX.Reserve(I);
  for(uint32 k=0;k<N;k++){float x,y,z;R<<x<<y<<z;V.Add(FVector(x,y,z));UV.Add(FVector2D(x/200,y/200));}
  for(uint32 k=0;k<I;k++){uint32 a;R<<a;if(a>=N)return false;IDX.Add(int32(a));}
  for(int32 k=0;k<IDX.Num();k+=3){int a=IDX[k],b=IDX[k+1],c=IDX[k+2];FVector Normal=FVector::CrossProduct(V[c]-V[a],V[b]-V[a]).GetSafeNormal();Normals[a]+=Normal;Normals[b]+=Normal;Normals[c]+=Normal;}
  for(int32 k=0;k<Normals.Num();k++){Normals[k].Normalize();if(FMath::Abs(Normals[k].Z)<.5)UV[k]=FVector2D((FMath::Abs(Normals[k].X)>FMath::Abs(Normals[k].Y)?V[k].Y:V[k].X)/200,V[k].Z/200);}
  bool Solid=Collision&&Mat!=3&&Mat!=8&&Mat!=9&&Mat!=10&&(Mat<19+AALST_FACADE_SOLID_COUNT||(Mat>=AALST_STREET_SOLID_FIRST&&Mat<AALST_STREET_SOLID_FIRST+AALST_STREET_SOLID_COUNT));
  Mesh->CreateMeshSection(Section,V,IDX,Normals,UV,C,T,Solid);
  if(Materials.IsValidIndex(Mat)&&Materials[Mat])Mesh->SetMaterial(Section,Materials[Mat]);
 }
 return !R.IsError()&&R.AtEnd();
}
void BindOptions(UInputComponent* Input,ADistrictGameMode* GM){
 if(!GM)return;Input->BindAction("Preset",IE_Pressed,GM,&ADistrictGameMode::CyclePreset);Input->BindAction("Weather",IE_Pressed,GM,&ADistrictGameMode::CycleWeather);Input->BindAction("Time",IE_Pressed,GM,&ADistrictGameMode::CycleTime);
 Input->BindAction("Traffic",IE_Pressed,GM,&ADistrictGameMode::CycleTraffic);Input->BindAction("People",IE_Pressed,GM,&ADistrictGameMode::CyclePeople);
 Input->BindAction("GPS",IE_Pressed,GM,&ADistrictGameMode::CycleDestination);Input->BindAction("Save",IE_Pressed,GM,&ADistrictGameMode::SaveGame);
 Input->BindAction("Restore",IE_Pressed,GM,&ADistrictGameMode::RestoreGame);Input->BindAction("Photo",IE_Pressed,GM,&ADistrictGameMode::TogglePhoto);
 Input->BindAction("Screenshot",IE_Pressed,GM,&ADistrictGameMode::Screenshot);Input->BindAction("Menu",IE_Pressed,GM,&ADistrictGameMode::ToggleMenu).bExecuteWhenPaused=true;Input->BindAction("Music",IE_Pressed,GM,&ADistrictGameMode::CycleMusic);
}
}
ADistrictWalker::ADistrictWalker(){
 PrimaryActorTick.bCanEverTick=true;GetCapsuleComponent()->InitCapsuleSize(34,90);
 GetCharacterMovement()->MaxWalkSpeed=135;GetCharacterMovement()->MaxAcceleration=850;GetCharacterMovement()->BrakingDecelerationWalking=900;GetCharacterMovement()->RotationRate=FRotator(0,540,0);GetCharacterMovement()->bRunPhysicsWithNoController=true;GetCharacterMovement()->MaxStepHeight=35;GetCharacterMovement()->SetWalkableFloorAngle(48);GetCharacterMovement()->bOrientRotationToMovement=true;bUseControllerRotationYaw=false;
 Boom=CreateDefaultSubobject<USpringArmComponent>("Boom");Boom->SetupAttachment(RootComponent);Boom->TargetArmLength=340;Boom->SocketOffset=FVector(0,45,65);Boom->bUsePawnControlRotation=true;
 Camera=CreateDefaultSubobject<UCameraComponent>("Camera");Camera->SetupAttachment(Boom);
 const FVector Pos[]={ {0,0,22},{0,0,67},{0,-24,18},{0,24,18},{0,-12,-45},{0,12,-45},{0,-12,-76},{0,12,-76} };
 const FVector Size[]={ {.35,.49,.59},{.22,.22,.26},{.15,.15,.48},{.15,.15,.48},{.19,.20,.53},{.19,.20,.53},{.29,.21,.13},{.29,.21,.13} };
 for(int i=0;i<8;i++){auto* Part=CreateDefaultSubobject<UStaticMeshComponent>(*FString::Printf(TEXT("Body%d"),i));Part->SetupAttachment(RootComponent);Part->SetStaticMesh(Shape(i==1?TEXT("Sphere"):TEXT("Cube")));Part->SetRelativeLocation(Pos[i]);Part->SetRelativeScale3D(Size[i]);Part->SetCollisionEnabled(ECollisionEnabled::NoCollision);Body.Add(Part);}
}
void ADistrictWalker::ApplyCitizen(const FDistrictCitizen& C){
 if(!C.Mesh||!C.Walk||!C.Run||!C.Idle)return;
 GetMesh()->SetSkeletalMeshAsset(C.Mesh);
 // Determine actual imported forward from a reference bone, independent of UE's glTF axis conversion.
 const auto& Ref=C.Mesh->GetRefSkeleton();const int32 Marker=Ref.FindBoneIndex(FName(TEXT("AalstForward")));
 auto RefComponent=[&](int32 Bone){FTransform Pose=Ref.GetRefBonePose()[Bone];for(int32 Parent=Ref.GetParentIndex(Bone);Parent!=INDEX_NONE;Parent=Ref.GetParentIndex(Parent))Pose=Pose*Ref.GetRefBonePose()[Parent];return Pose;};
 float MeshYaw=90.f;bFacingCalibrated=false;
 if(Marker!=INDEX_NONE&&Ref.GetParentIndex(Marker)!=INDEX_NONE){
  const FVector D=RefComponent(Marker).GetLocation()-RefComponent(Ref.GetParentIndex(Marker)).GetLocation();
  if(D.Size2D()>1.f){MeshYaw=-D.Rotation().Yaw;bFacingCalibrated=true;}
 }
 if(!bFacingCalibrated)UE_LOG(LogTemp,Error,TEXT("Aalst forward marker missing from imported citizen mesh"));
 const FBoxSphereBounds Bounds=C.Mesh->GetBounds();const float FootZ=FMath::Clamp(float(Bounds.Origin.Z-Bounds.BoxExtent.Z),-12.f,12.f);
 GetMesh()->SetRelativeLocation(FVector(0,0,-90-FootZ));GetMesh()->SetRelativeRotation(FRotator(0,MeshYaw,0));
 GetMesh()->SetAnimationMode(EAnimationMode::AnimationSingleNode);IdleAnim=C.Idle;WalkAnim=C.Walk;RunAnim=C.Run;PedalAnim=C.Pedal;JumpAnim=C.Jump;ActiveAnim=nullptr;CurrentAnimRate=1.f;WalkClipSpeed=C.WalkSpeedCm;RunClipSpeed=C.RunSpeedCm;
 for(auto* P:Body)P->SetVisibility(false);GetMesh()->SetVisibility(!bClose);
}
void ADistrictWalker::BeginPlay(){
 Super::BeginPlay();auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();
 if(GM&&GM->Simulation&&!GM->Simulation->Citizens.IsEmpty())ApplyCitizen(GM->Simulation->Citizens[FMath::RandRange(0,GM->Simulation->Citizens.Num()-1)]);
 if(Cyclist){
  GetCharacterMovement()->MaxWalkSpeed=430;GetCharacterMovement()->MaxStepHeight=12;
  const FVector Locations[]={FVector(65,0,-56),FVector(-65,0,-56),FVector(0,0,-33)};
  for(int i=0;i<3;i++){auto* Part=NewObject<UStaticMeshComponent>(this);AddInstanceComponent(Part);Part->SetupAttachment(RootComponent);Part->RegisterComponent();Part->SetStaticMesh(Shape(i<2?TEXT("Cylinder"):TEXT("Cube")));Part->SetRelativeLocation(Locations[i]);Part->SetRelativeScale3D(i<2?FVector(.65,.65,.045):FVector(1.05,.08,.08));if(i<2)Part->SetRelativeRotation(FRotator(0,0,90));Part->SetCollisionEnabled(ECollisionEnabled::NoCollision);Part->SetMaterial(0,Material(this,FLinearColor(.07f,.08f,.09f)));BicycleParts.Add(Part);}
  if(PedalAnim)GetMesh()->SetRelativeLocation(FVector(0,0,-55));
 }
}
void ADistrictWalker::SetupPlayerInputComponent(UInputComponent* I){
 Super::SetupPlayerInputComponent(I);I->BindAxis("Forward",this,&ADistrictWalker::Forward);I->BindAxis("Right",this,&ADistrictWalker::Right);I->BindAxis("Turn",this,&APawn::AddControllerYawInput);I->BindAxis("Look",this,&APawn::AddControllerPitchInput);
 I->BindAction("Sprint",IE_Pressed,this,&ADistrictWalker::SprintOn);I->BindAction("Sprint",IE_Released,this,&ADistrictWalker::SprintOff);I->BindAction("Jump",IE_Pressed,this,&ACharacter::Jump);I->BindAction("Interact",IE_Pressed,this,&ADistrictWalker::Drive);I->BindAction("Camera",IE_Pressed,this,&ADistrictWalker::CameraMode);BindOptions(I,GetWorld()->GetAuthGameMode<ADistrictGameMode>());
}
void ADistrictWalker::Forward(float V){if(Controller)AddMovementInput(FRotationMatrix(FRotator(0,Controller->GetControlRotation().Yaw,0)).GetUnitAxis(EAxis::X),V);}
void ADistrictWalker::Right(float V){if(Controller)AddMovementInput(FRotationMatrix(FRotator(0,Controller->GetControlRotation().Yaw,0)).GetUnitAxis(EAxis::Y),V);}
void ADistrictWalker::SprintOn(){GetCharacterMovement()->MaxWalkSpeed=320;}
void ADistrictWalker::SprintOff(){GetCharacterMovement()->MaxWalkSpeed=135;}
void ADistrictWalker::CameraMode(){bClose=!bClose;Boom->TargetArmLength=bClose?0:340;Boom->SocketOffset=bClose?FVector(0,0,65):FVector(0,45,65);for(auto* P:Body)P->SetVisibility(!bClose&&!GetMesh()->GetSkeletalMeshAsset());GetMesh()->SetVisibility(!bClose);}
void ADistrictWalker::Tick(float Dt){
 Super::Tick(Dt);
 if(Ambient&&!RouteFinished&&Route.IsValidIndex(RouteIndex)){
  FVector Delta=Route[RouteIndex]-GetActorLocation();Delta.Z=0;
  if(Delta.Size()<160){RouteIndex++;if(!Route.IsValidIndex(RouteIndex))RouteFinished=true;}
  else{FHitResult H;FCollisionQueryParams Q(SCENE_QUERY_STAT(PedAvoid),false,this);bool Block=GetWorld()->LineTraceSingleByChannel(H,GetActorLocation(),GetActorLocation()+Delta.GetSafeNormal()*110,ECC_Pawn,Q);if(!Block)AddMovementInput(Delta.GetSafeNormal(),1,true);}
 }
 float Speed=GetVelocity().Size2D();float Amp=FMath::Clamp(Speed/135.f,0.f,1.f);Phase+=Dt*Speed/55.f;
 if(GetMesh()->GetSkeletalMeshAsset()){
  const bool bMoving=Speed>(ActiveAnim==IdleAnim?18.f:9.f);
  const bool bRunning=Speed>(ActiveAnim==RunAnim?185.f:220.f);
  UAnimSequence* Target=Cyclist&&PedalAnim?PedalAnim:(GetCharacterMovement()->IsFalling()&&JumpAnim?JumpAnim:(!bMoving?IdleAnim:(bRunning?RunAnim:WalkAnim)));
  const float Desired=Target==WalkAnim?FMath::Clamp(Speed/WalkClipSpeed,.12f,2.1f):Target==RunAnim?FMath::Clamp(Speed/RunClipSpeed,.55f,1.65f):1.f;
  if(Target&&Target!=ActiveAnim){
   float Phase01=0;
   if((ActiveAnim==WalkAnim||ActiveAnim==RunAnim)&&(Target==WalkAnim||Target==RunAnim))
    if(auto* Prev=GetMesh()->GetSingleNodeInstance())Phase01=Prev->GetCurrentTime()/FMath::Max(.01f,ActiveAnim->GetPlayLength());
   GetMesh()->PlayAnimation(Target,Target!=JumpAnim);ActiveAnim=Target;CurrentAnimRate=Desired;
   if(auto* Inst=GetMesh()->GetSingleNodeInstance())Inst->SetPosition(Phase01*Target->GetPlayLength(),false);
  }
  CurrentAnimRate=FMath::FInterpTo(CurrentAnimRate,Desired,Dt,12.f);
  if(auto* Inst=GetMesh()->GetSingleNodeInstance())Inst->SetPlayRate(CurrentAnimRate);
 }else for(int i=2;i<6;i++)Body[i]->SetRelativeRotation(FRotator(FMath::Sin(Phase+(i%2?PI:0)+(i<4?PI:0))*30*Amp,0,0));
 if(IsPlayerControlled()&&GetCharacterMovement()->IsMovingOnGround()&&Speed>30){StepClock+=Dt*Speed;if(StepClock>68){StepClock=0;FHitResult H;FCollisionQueryParams Q(SCENE_QUERY_STAT(StepSound),true,this);Q.bReturnFaceIndex=true;const TCHAR* Name=TEXT("step_asphalt");auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(GM&&GetWorld()->LineTraceSingleByChannel(H,GetActorLocation(),GetActorLocation()-FVector(0,0,140),ECC_Visibility,Q)&&H.GetComponent()){int32 S=0;auto* M=H.GetComponent()->GetMaterialFromCollisionFaceIndex(H.FaceIndex,S);if(GM->Materials.IsValidIndex(0)&&M==GM->Materials[0])Name=TEXT("step_grass");else if(GM->Materials.IsValidIndex(12)&&M==GM->Materials[12])Name=TEXT("step_gravel");else if(GM->Materials.IsValidIndex(13)&&M==GM->Materials[13])Name=TEXT("step_cobbles");}if(auto* W=LoadObject<USoundWave>(nullptr,*FString::Printf(TEXT("/Game/Audio/%s.%s"),Name,Name)))UGameplayStatics::PlaySoundAtLocation(this,W,GetActorLocation(),.35f,FMath::FRandRange(.92f,1.08f));}}

}
void ADistrictWalker::Drive(){
 if(!Controller)return;ADistrictCar* Best=nullptr;float D=450;
 for(TActorIterator<ADistrictCar> It(GetWorld());It;++It){float X=FVector::Dist(GetActorLocation(),It->GetActorLocation());if(X<D&&!It->IsPlayerControlled()&&It->GetVelocity().Size()<180){Best=*It;D=X;}}
 if(!Best)return;AController* PC=Controller;Best->Autonomous=false;Best->Walker=this;SetActorHiddenInGame(true);SetActorEnableCollision(false);PC->Possess(Best);
}
ADistrictCar::ADistrictCar(){
 PrimaryActorTick.bCanEverTick=true;
 Chassis=CreateDefaultSubobject<UStaticMeshComponent>("Chassis");SetRootComponent(Chassis);Chassis->SetStaticMesh(Shape(TEXT("Cube")));Chassis->SetWorldScale3D(FVector(4.0,1.8,.65));Chassis->SetHiddenInGame(true);Chassis->SetCollisionProfileName("PhysicsActor");Chassis->SetMobility(EComponentMobility::Movable);
 Shell=CreateDefaultSubobject<UProceduralMeshComponent>("Shell");Shell->SetupAttachment(Chassis);Shell->SetAbsolute(false,false,true);Shell->SetWorldScale3D(FVector::OneVector);Shell->SetCollisionEnabled(ECollisionEnabled::NoCollision);
 for(int i=0;i<4;i++){auto* W=CreateDefaultSubobject<UStaticMeshComponent>(*FString::Printf(TEXT("Wheel%d"),i));W->SetupAttachment(Chassis);W->SetAbsolute(false,false,true);W->SetStaticMesh(Shape(TEXT("Cylinder")));W->SetCollisionEnabled(ECollisionEnabled::NoCollision);W->SetWorldScale3D(FVector(.66,.66,.23));Wheels.Add(W);
 auto* Rim=CreateDefaultSubobject<UStaticMeshComponent>(*FString::Printf(TEXT("Rim%d"),i));Rim->SetupAttachment(Chassis);Rim->SetAbsolute(false,false,true);Rim->SetStaticMesh(Shape(TEXT("Cylinder")));Rim->SetCollisionEnabled(ECollisionEnabled::NoCollision);Rim->SetWorldScale3D(FVector(.43,.43,.24));Rims.Add(Rim);}
 MotorAudio=CreateDefaultSubobject<UAudioComponent>("Motor");MotorAudio->SetupAttachment(Chassis);MotorAudio->SetAutoActivate(false);
 Boom=CreateDefaultSubobject<USpringArmComponent>("Boom");Boom->SetupAttachment(Chassis);Boom->SetAbsolute(false,true,true);Boom->TargetArmLength=570;Boom->SetRelativeLocation(FVector(0,0,1));Boom->bUsePawnControlRotation=false;
 Camera=CreateDefaultSubobject<UCameraComponent>("Camera");Camera->SetupAttachment(Boom);
}
void ADistrictCar::BeginPlay(){
 Super::BeginPlay();Chassis->OnComponentHit.AddDynamic(this,&ADistrictCar::OnImpact);TArray<UMaterialInterface*> M;for(int32 i=0;i<19;++i)M.Add(Material(this,Colors[i]));
 const FLinearColor Paints[]={FLinearColor(.06f,.22f,.38f),FLinearColor(.44f,.07f,.07f),FLinearColor(.20f,.24f,.25f),FLinearColor(.68f,.68f,.64f)};
 M[5]=Material(this,Paints[FMath::Clamp(VehicleKind,0,3)]);M[6]=Material(this,FLinearColor(.025f,.028f,.03f));if(auto* Paint=Cast<UMaterialInstanceDynamic>(M[5])){Paint->SetScalarParameterValue(TEXT("Roughness"),.28f);Paint->SetScalarParameterValue(TEXT("Metallic"),.55f);}if(auto* Glass=Cast<UMaterialInstanceDynamic>(M[8]))Glass->SetScalarParameterValue(TEXT("Roughness"),.12f);TailMaterial=M[15];HeadMaterial=M[16];
 const TCHAR* Models[]={TEXT("car.adw"),TEXT("sedan.adw"),TEXT("suv.adw"),TEXT("van.adw")};
 ReadMesh(Shell,FPaths::ProjectContentDir()/TEXT("WorldData")/Models[FMath::Clamp(VehicleKind,0,3)],M,false);
 // Physics-body operations require a live world and initialized engine; never perform these in the native CDO.
 Chassis->SetSimulatePhysics(true);
 Chassis->SetMassOverrideInKg(NAME_None,VehicleKind==2?1770:VehicleKind==3?2050:VehicleKind==1?1480:1350);
 Chassis->SetNotifyRigidBodyCollision(true);
 Chassis->SetLinearDamping(.12f);
 Chassis->SetAngularDamping(.7f);
 for(auto W:Wheels)W->SetMaterial(0,Material(this,FLinearColor(.035f,.035f,.035f)));for(auto W:Rims)W->SetMaterial(0,Material(this,FLinearColor(.37f,.40f,.42f)));
 if(auto* S=LoadObject<USoundWave>(nullptr,TEXT("/Game/Audio/engine.engine"))){MotorAudio->SetSound(S);MotorAudio->SetVolumeMultiplier(Autonomous?.04f:.2f);MotorAudio->Play();}
}
void ADistrictCar::ToggleLights(){Headlamps=!Headlamps;}
void ADistrictCar::OnImpact(UPrimitiveComponent* HitComponent,AActor* OtherActor,UPrimitiveComponent* OtherComp,FVector Impulse,const FHitResult& Hit){
 if(!OtherActor||Impulse.Size()<125000||FVector::Dist2D(Hit.ImpactPoint,GetActorLocation())<40)return;
 if(FMath::Abs(Hit.ImpactNormal.Z)>.75)return; // ordinary tire/ground and curb contacts are not cosmetic crashes
 CosmeticDamage=FMath::Clamp(CosmeticDamage+float(Impulse.Size()/2000000),0.f,1.f);
 const FVector Local=Shell->GetComponentTransform().InverseTransformPosition(Hit.ImpactPoint);
 for(int i=0;i<Shell->GetNumSections();i++){
  const auto* Sec=Shell->GetProcMeshSection(i);if(!Sec)continue;
  TArray<FVector> V,N;TArray<FVector2D> UV;TArray<FColor> C;TArray<FProcMeshTangent> T;
  for(const auto& P:Sec->ProcVertexBuffer){float D=FVector::Dist(Local,P.Position);FVector Pos=P.Position;if(D<85)Pos-=P.Normal*FMath::Clamp((85-D)*CosmeticDamage*.18f,0.f,12.f);V.Add(Pos);N.Add(P.Normal);UV.Add(P.UV0);C.Add(P.Color);T.Add(P.Tangent);}
  Shell->UpdateMeshSection(i,V,N,UV,C,T);
 }
}

void ADistrictCar::SetupPlayerInputComponent(UInputComponent* I){
 Super::SetupPlayerInputComponent(I);I->BindAxis("Forward",this,&ADistrictCar::Throttle);I->BindAxis("Right",this,&ADistrictCar::Steering);I->BindAction("Brake",IE_Pressed,this,&ADistrictCar::BrakeOn);I->BindAction("Brake",IE_Released,this,&ADistrictCar::BrakeOff);I->BindAction("Interact",IE_Pressed,this,&ADistrictCar::Leave);I->BindAction("Camera",IE_Pressed,this,&ADistrictCar::CameraMode);I->BindAction("Lights",IE_Pressed,this,&ADistrictCar::ToggleLights);BindOptions(I,GetWorld()->GetAuthGameMode<ADistrictGameMode>());
}
void ADistrictCar::CameraMode(){bClose=!bClose;Boom->TargetArmLength=bClose?30:570;}
void ADistrictCar::Tick(float Dt){
 Super::Tick(Dt);if(!Chassis->IsSimulatingPhysics())return;FVector F=GetActorForwardVector(),R=GetActorRightVector(),U=GetActorUpVector();Boom->SetWorldRotation(FRotator(-12,GetActorRotation().Yaw,0));
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();float Grip=GM&&GM->Wet?.68f:1.f;if(GM&&GM->MenuOpen&&IsPlayerControlled()){Gas=0;bBrake=true;}
 if(Autonomous&&!IsPlayerControlled()){
  if(Route.IsValidIndex(RouteIndex)){
   FVector D=Route[RouteIndex]-GetActorLocation();D.Z=0;
   if(D.Size()<350){RouteIndex++;if(!Route.IsValidIndex(RouteIndex))RouteFinished=true;}
   else{FVector Aim=D.GetSafeNormal();Steer=FMath::Clamp(float(FVector::DotProduct(R,Aim))*2.1f,-1.f,1.f);float Desired=FMath::Clamp(850.f*(1-.65f*FMath::Abs(Steer)),270.f,850.f);Gas=FMath::Clamp((Desired-float(GetVelocity().Size2D()))/400.f,0.f,1.f);
    FHitResult H;FCollisionQueryParams Q(SCENE_QUERY_STAT(TrafficYield),false,this);bBrake=GetWorld()->SweepSingleByChannel(H,GetActorLocation()+F*185,GetActorLocation()+F*700,FQuat::Identity,ECC_Pawn,FCollisionShape::MakeSphere(55),Q);
    if(GM&&GM->Simulation&&GM->Simulation->ShouldYield(GetActorLocation(),F))bBrake=true;if(bBrake)Gas=0;}
  }else{Gas=0;bBrake=true;RouteFinished=true;}
 }
 if(GM&&GM->SmokeActive&&IsPlayerControlled()&&GM->SmokeStage==2){Gas=.35f;Steer=0;bBrake=false;}
 if(GM&&GM->DriveQAActive&&GM->QACar==this&&GM->DriveCases.IsValidIndex(GM->QAIndex)){
  auto& C=GM->DriveCases[GM->QAIndex];FVector D=C.End-GetActorLocation();D.Z=0;Steer=FMath::Clamp(float(FVector::DotProduct(R,D.GetSafeNormal()))*2.f,-.8f,.8f);
  float V=float(GetVelocity().Size2D()),Target=C.Speed/3.6f*100;Gas=GM->QAElapsed<.8f?0:FMath::Clamp((Target-V)/180.f,0.f,.65f);bBrake=GM->QAElapsed<.8f||V>Target+100;
 }
 WheelContacts=0;
 MotorAudio->SetPitchMultiplier(FMath::Clamp(.7f+float(GetVelocity().Size2D())/1300.f+FMath::Abs(Gas)*.4f,.7f,2.1f));
 MotorAudio->SetVolumeMultiplier(IsPlayerControlled()?.28f:.07f);
 if(auto* M=Cast<UMaterialInstanceDynamic>(TailMaterial))M->SetScalarParameterValue(TEXT("Emissive"),bBrake?3.f:.05f);
 if(auto* M=Cast<UMaterialInstanceDynamic>(HeadMaterial))M->SetScalarParameterValue(TEXT("Emissive"),Headlamps||(GM&&(GM->Hour<7||GM->Hour>20))?4.f:0.f);
 WheelSpin+=Dt*GetVelocity().Size2D()/33.f*180.f/PI;
 for(int i=0;i<4;i++){
  const float X=i<2?135:-135,Y=i%2?76:-76;FVector Mount=GetActorLocation()+F*X+R*Y-U*12;
  FHitResult Hit;FCollisionQueryParams Q(SCENE_QUERY_STAT(Suspension),true,this);Q.bReturnFaceIndex=true;
  bool bHit=GetWorld()->SweepSingleByChannel(Hit,Mount+U*42,Mount-U*85,FQuat::Identity,ECC_Visibility,FCollisionShape::MakeSphere(24),Q);
  FVector Wheel=Mount-U*35;
  if(bHit){
   WheelContacts++;float Distance=FVector::DotProduct(Mount-Hit.ImpactPoint,U);float Compression=FMath::Clamp(62.f-Distance,0.f,65.f);
   FVector V=Chassis->GetPhysicsLinearVelocityAtPoint(Mount);float Spring=FMath::Clamp(Compression*23000.f-float(FVector::DotProduct(V,U))*2100.f,0.f,1050000.f);
   Chassis->AddForceAtLocation(U*Spring,Mount);
   FVector Dir=i<2?F.RotateAngleAxis(Steer*31.f,U):F;Dir=FVector::VectorPlaneProject(Dir,Hit.ImpactNormal).GetSafeNormal();FVector Side=FVector::CrossProduct(Hit.ImpactNormal,Dir).GetSafeNormal();
   float SurfaceGrip=Grip;int32 SectionIndex=INDEX_NONE;
   if(GM&&Hit.GetComponent()){
    UMaterialInterface* Surface=Hit.GetComponent()->GetMaterialFromCollisionFaceIndex(Hit.FaceIndex,SectionIndex);
    if(GM->Materials.IsValidIndex(0)&&Surface==GM->Materials[0])SurfaceGrip*=.55f;
    if(GM->Materials.IsValidIndex(12)&&Surface==GM->Materials[12])SurfaceGrip*=.72f;
    if(GM->Materials.IsValidIndex(13)&&Surface==GM->Materials[13])SurfaceGrip*=.80f;
    if(GM->Materials.IsValidIndex(AALST_STREET_SOLID_FIRST+2)&&Surface==GM->Materials[AALST_STREET_SOLID_FIRST+2])SurfaceGrip*=.82f;
   }
   float Lateral=FMath::Clamp(-float(FVector::DotProduct(V,Side))*7200.f,-Spring*SurfaceGrip,Spring*SurfaceGrip);
   float Speed=FVector::DotProduct(V,Dir);float Drive=(IsPlayerControlled()||Autonomous)?Gas*170000.f:0.f;
   float Long=bBrake||(!IsPlayerControlled()&&!Autonomous)?FMath::Clamp(-Speed*8500.f,-Spring*SurfaceGrip,Spring*SurfaceGrip):FMath::Clamp(Drive-Speed*110.f,-Spring*SurfaceGrip,Spring*SurfaceGrip);
   FVector Force=(Side*Lateral+Dir*Long).GetClampedToMaxSize(Spring*SurfaceGrip);Chassis->AddForceAtLocation(Force,Hit.ImpactPoint);Wheel=Hit.ImpactPoint+U*33;
  }
  Wheels[i]->SetWorldLocation(Wheel);FRotator WheelRot(0,GetActorRotation().Yaw+(i<2?Steer*31:0),90);Wheels[i]->SetWorldRotation(WheelRot);Wheels[i]->AddLocalRotation(FRotator(0,WheelSpin,0));Rims[i]->SetWorldLocation(Wheel+R*(i%2?12:-12));Rims[i]->SetWorldRotation(Wheels[i]->GetComponentRotation());
 }
}
void ADistrictCar::Leave(){
 if(!Controller||!Walker||GetVelocity().Size()>350)return;FVector Location=GetActorLocation()+GetActorRightVector()*210+FVector(0,0,30);
 FHitResult Hit;FCollisionQueryParams Q(SCENE_QUERY_STAT(Exit),false,this);if(!GetWorld()->LineTraceSingleByChannel(Hit,Location+FVector(0,0,100),Location-FVector(0,0,250),ECC_Visibility,Q))return;
 Location=Hit.ImpactPoint+FVector(0,0,94);if(GetWorld()->OverlapBlockingTestByChannel(Location,FQuat::Identity,ECC_Pawn,FCollisionShape::MakeCapsule(34,90),Q))return;if(!Walker->TeleportTo(Location,GetActorRotation(),false,false))return;
 Walker->SetActorHiddenInGame(false);Walker->SetActorEnableCollision(true);Controller->Possess(Walker);Walker=nullptr;Gas=Steer=0;bBrake=true;
}
ADistrictGameMode::ADistrictGameMode(){DefaultPawnClass=ADistrictWalker::StaticClass();HUDClass=ADistrictHUD::StaticClass();bPauseable=true;PrimaryActorTick.bCanEverTick=true;}
void ADistrictGameMode::BeginPlay(){Super::BeginPlay();for(int i=0;i<UE_ARRAY_COUNT(Colors);i++)Materials.Add(Material(this,Colors[i],i));}
void ADistrictGameMode::StartPlay(){
 Super::StartPlay();ProfileEnabled=FParse::Param(FCommandLine::Get(),TEXT("AalstProfile"));if(ProfileEnabled){IFileManager::Get().MakeDirectory(*(FPaths::ProjectSavedDir()/TEXT("Profiling")),true);FFileHelper::SaveStringToFile(TEXT("fps_avg,worst_frame_ms,system_ram_used_mib,loaded_tiles,quality\n"),*(FPaths::ProjectSavedDir()/TEXT("Profiling/aalst.csv")));}SmokeActive=FParse::Param(FCommandLine::Get(),TEXT("AalstSmoke"));if(Materials.IsEmpty())for(int i=0;i<UE_ARRAY_COUNT(Colors);i++)Materials.Add(Material(this,Colors[i],i));
 if(!SmokeActive&&!FParse::Param(FCommandLine::Get(),TEXT("AalstDriveQA"))){LoadPreferences();if(auto* Track=LoadObject<USoundWave>(nullptr,TEXT("/Game/Audio/music_day.music_day"))){Music=UGameplayStatics::SpawnSound2D(this,Track,MusicLevel*.10f,1.f,0.f,nullptr,false,false);ApplyMusic();}else UE_LOG(LogTemp,Error,TEXT("Aalst soundtrack missing"));}
 UE_LOG(LogTemp,Display,TEXT("AALST CONTENT DIRECTORY: %s"),*FPaths::ConvertRelativePathToFull(FPaths::ProjectContentDir()));
 Simulation=GetWorld()->SpawnActor<ADistrictSimulation>();FVector Center=Simulation?Simulation->SpawnPoint:FVector(-13000,4000,0);UpdateTiles(Center,2);
 UE_LOG(LogTemp,Display,TEXT("AALST STARTUP: tiles=%d routes=%d citizens=%d"),Tiles.Num(),Simulation?int32(Simulation->RouteReady):0,Simulation?Simulation->Citizens.Num():0);
 if(Tiles.Num()<9||!Simulation||!Simulation->RouteReady||Simulation->Citizens.Num()!=6){
  UE_LOG(LogTemp,Error,TEXT("AALST WORLD INCOMPLETE - check packaged Content/WorldData and cooked /Game/People assets"));
 }
 auto* PC=UGameplayStatics::GetPlayerController(this,0);if(PC&&PC->GetPawn()){
  FHitResult H;if(GetWorld()->LineTraceSingleByChannel(H,Center+FVector(0,0,6000),Center-FVector(0,0,1000),ECC_Visibility))PC->GetPawn()->SetActorLocation(H.ImpactPoint+FVector(0,0,95),false);
  FVector Spot=Center+FVector(450,0,0);if(GetWorld()->LineTraceSingleByChannel(H,Spot+FVector(0,0,6000),Spot-FVector(0,0,1000),ECC_Visibility))Car=GetWorld()->SpawnActor<ADistrictCar>(H.ImpactPoint+FVector(0,0,105),FRotator::ZeroRotator);
 }
 Sun=GetWorld()->SpawnActor<ADirectionalLight>();if(Sun){Sun->GetLightComponent()->SetMobility(EComponentMobility::Movable);Sun->GetLightComponent()->SetIntensity(8.f);Sun->SetActorRotation(FRotator(-50,-45,0));}Sky=GetWorld()->SpawnActor<ASkyLight>();if(Sky&&Sky->GetRootComponent())Sky->GetRootComponent()->SetMobility(EComponentMobility::Movable);GetWorld()->SpawnActor<ASkyAtmosphere>();Fog=GetWorld()->SpawnActor<AExponentialHeightFog>();ApplyEnvironment();if(PC&&Simulation&&!Simulation->Citizens.IsEmpty())if(auto* W=Cast<ADistrictWalker>(PC->GetPawn()))W->ApplyCitizen(Simulation->Citizens[0]);if(FParse::Param(FCommandLine::Get(),TEXT("AalstDriveQA")))StartDriveQA();
}
bool ADistrictGameMode::LoadTile(FIntPoint K){
 if(Tiles.Contains(K))return true;if(K.X<0||K.Y<0||K.X>=38||K.Y>=38)return false;
 FString Path=FPaths::ProjectContentDir()/TEXT("WorldData")/FString::Printf(TEXT("%02d_%02d.adw"),K.X,K.Y);
 AActor* A=GetWorld()->SpawnActor<AActor>();if(!A)return false;
 auto* Mesh=NewObject<UProceduralMeshComponent>(A);A->SetRootComponent(Mesh);A->AddInstanceComponent(Mesh);Mesh->RegisterComponent();Mesh->bUseAsyncCooking=false;Mesh->SetCollisionProfileName("BlockAll");Mesh->bUseComplexAsSimpleCollision=true;
 A->SetActorLocation(FVector((K.X*100-1900)*100,(1900-K.Y*100)*100,0));
 if(!ReadMesh(Mesh,Path,Materials,true)){A->Destroy();UE_LOG(LogTemp,Error,TEXT("Tile missing or invalid: %s"),*Path);return false;}Tiles.Add(K,A);return true;
}
void ADistrictGameMode::TrimTiles(FIntPoint C,int Radius){
 for(auto It=Tiles.CreateIterator();It;++It){FIntPoint D=It.Key()-C;if(FMath::Abs(D.X)>Radius+1||FMath::Abs(D.Y)>Radius+1){if(PhotoPawn&&IsValid(PreviousPawn)&&FVector::Dist2D(It.Value()->GetActorLocation(),PreviousPawn->GetActorLocation())<14500)continue;It.Value()->Destroy();It.RemoveCurrent();}}
}
void ADistrictGameMode::UpdateTiles(FVector Center,int Radius){
 FIntPoint C(FMath::FloorToInt((Center.X/100+1900)/100),FMath::FloorToInt((1900-Center.Y/100)/100));
 for(int i=-Radius;i<=Radius;i++)for(int j=-Radius;j<=Radius;j++)LoadTile(C+FIntPoint(i,j));
 TrimTiles(C,Radius);PendingTiles.Reset();StreamRadius=-1;
}
void ADistrictGameMode::StreamTiles(FVector Center,int Radius){
 FIntPoint C(FMath::FloorToInt((Center.X/100+1900)/100),FMath::FloorToInt((1900-Center.Y/100)/100));
 if(C!=StreamCenter||Radius!=StreamRadius){
  StreamCenter=C;StreamRadius=Radius;PendingTiles.Reset();
  // Collision-critical 3x3 neighbourhood is always ready immediately.
  for(int I=-1;I<=1;++I)for(int J=-1;J<=1;++J)LoadTile(C+FIntPoint(I,J));
  // Distant tiles load incrementally, instead of synchronously cooking an entire row on one frame.
  for(int Ring=2;Ring<=Radius;++Ring)for(int I=-Ring;I<=Ring;++I)for(int J=-Ring;J<=Ring;++J){
   if(FMath::Max(FMath::Abs(I),FMath::Abs(J))!=Ring)continue;
   FIntPoint K=C+FIntPoint(I,J);
   if(K.X>=0&&K.Y>=0&&K.X<38&&K.Y<38&&!Tiles.Contains(K))PendingTiles.Add(K);
  }
  TrimTiles(C,Radius);
 }
 if(!PendingTiles.IsEmpty()){const FIntPoint K=PendingTiles[0];PendingTiles.RemoveAt(0);LoadTile(K);}
}
void ADistrictGameMode::Tick(float Dt){
 Super::Tick(Dt);if(Dt>0.f)FrameMs=FrameMs<=0.f?Dt*1000.f:FMath::Lerp(FrameMs,Dt*1000.f,.06f);
 if(auto* P=UGameplayStatics::GetPlayerPawn(this,0)){
  if(SmokeActive||DriveQAActive)UpdateTiles(P->GetActorLocation(),2);else StreamTiles(P->GetActorLocation(),WorldRadius);
  if(auto* Camera=P->FindComponentByClass<UCameraComponent>())Camera->SetFieldOfView(Fov);
  if(PhotoPawn&&IsValid(PreviousPawn)){FVector Q=PreviousPawn->GetActorLocation();FIntPoint K(FMath::FloorToInt((Q.X/100+1900)/100),FMath::FloorToInt((1900-Q.Y/100)/100));LoadTile(K);}
  if(P->GetActorLocation().Z<-1500||FMath::Abs(P->GetActorLocation().X)>193000||FMath::Abs(P->GetActorLocation().Y)>193000){
   FVector C=FVector(-13000,4000,0);UpdateTiles(C,2);FHitResult H;if(GetWorld()->LineTraceSingleByChannel(H,C+FVector(0,0,6000),C-FVector(0,0,1000),ECC_Visibility)){P->SetActorLocation(H.ImpactPoint+FVector(0,0,120),false);if(auto* V=Cast<ADistrictCar>(P))V->Chassis->SetPhysicsLinearVelocity(FVector::ZeroVector);}
  }
 }
 if(!PhotoPawn){Hour=FMath::Fmod(Hour+Dt/240.f,24.f);EnvironmentClock+=Dt;if(EnvironmentClock>=.25f){EnvironmentClock=0.f;ApplyEnvironment();}}if(SmokeActive)RunSmoke(Dt);if(DriveQAActive)RunDriveQA(Dt);if(ProfileEnabled)ProfileFrame(Dt);
}
void ADistrictGameMode::ProfileFrame(float Dt){
 if(Dt<=0)return;ProfileSeconds+=Dt;ProfileFrames++;ProfileWorstMs=FMath::Max(ProfileWorstMs,Dt*1000.f);
 if(ProfileSeconds<5.f)return;
 const FPlatformMemoryStats Stats=FPlatformMemory::GetStats();
 const FString Line=FString::Printf(TEXT("%.2f,%.2f,%.2f,%d,%d\n"),ProfileFrames/ProfileSeconds,ProfileWorstMs,double(Stats.UsedPhysical)/(1024.0*1024.0),Tiles.Num(),Preset);
 FFileHelper::SaveStringToFile(Line,*(FPaths::ProjectSavedDir()/TEXT("Profiling/aalst.csv")),FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM,&IFileManager::Get(),FILEWRITE_Append);
 UE_LOG(LogTemp,Display,TEXT("Aalst profile: %s"),*Line);ProfileSeconds=ProfileWorstMs=0;ProfileFrames=0;
}
void ADistrictGameMode::CycleMusic(){ChangeMenuSetting(TEXT("music"),1);}
void ADistrictGameMode::ApplyMusic(){if(Music){Music->SetVolumeMultiplier(MusicLevel*.10f);if(MusicLevel>0&&!Music->IsPlaying())Music->Play();}}
void ADistrictGameMode::CyclePreset(){ChangeMenuSetting(TEXT("quality"),1);}
void ADistrictGameMode::CycleWeather(){WeatherMode=(WeatherMode+1)%5;Wet=WeatherMode==2||WeatherMode==4;ApplyEnvironment();}
void ADistrictGameMode::CycleTime(){Hour=FMath::Fmod(Hour+4.f,24.f);ApplyEnvironment();}
void ADistrictGameMode::CycleFov(){Fov=Fov>=115?65:Fov+10;}
void ADistrictGameMode::ToggleMotionBlur(){MotionBlur=!MotionBlur;if(auto* PC=UGameplayStatics::GetPlayerController(this,0))PC->ConsoleCommand(MotionBlur?TEXT("r.MotionBlurQuality 3"):TEXT("r.MotionBlurQuality 0"));}
void ADistrictGameMode::CycleTraffic(){ChangeMenuSetting(TEXT("traffic"),1);}
void ADistrictGameMode::CyclePeople(){ChangeMenuSetting(TEXT("people"),1);}
void ADistrictGameMode::CycleDestination(){if(Simulation)Simulation->CycleDestination();}
void ADistrictGameMode::ApplyEnvironment(){
 const float Day=FMath::Max(0.f,float(FMath::Sin((Hour-6)*PI/12)));
 if(Sun){Sun->SetActorRotation(FRotator(-Day*65,Hour*15,0));Sun->GetLightComponent()->SetIntensity(FMath::Lerp(.03f,WeatherMode==0?8.f:WeatherMode==1?4.f:2.5f,Day));}
 if(Fog){auto* F=Fog->GetComponent();F->SetFogDensity(WeatherMode==3?.075f:WeatherMode==2?.025f:.008f);}
 if(Materials.IsValidIndex(1))if(auto* M=Cast<UMaterialInstanceDynamic>(Materials[1]))M->SetScalarParameterValue(TEXT("Roughness"),Wet?.29f:.85f);
}
void ADistrictGameMode::SaveGame(){
 MenuStatus=TEXT("Opslaan niet beschikbaar in deze spelmodus.");
 auto* P=UGameplayStatics::GetPlayerPawn(this,0);if(!P||PhotoPawn)return;
 auto* S=Cast<UDistrictSave>(UGameplayStatics::CreateSaveGameObject(UDistrictSave::StaticClass()));if(!S)return;
 S->Location=P->GetActorLocation();S->Rotation=P->GetActorRotation();S->Driving=P->IsA<ADistrictCar>();S->Hour=Hour;S->Weather=WeatherMode;S->Quality=Preset;S->Traffic=TrafficDensity;S->People=PeopleDensity;S->MusicLevel=MusicLevel;
 MenuStatus=UGameplayStatics::SaveGameToSlot(S,TEXT("AalstDistrict"),0)?TEXT("Spel opgeslagen."):TEXT("Opslaan mislukt.");
}
void ADistrictGameMode::RestoreGame(){
 MenuStatus=TEXT("Geen bruikbaar opgeslagen spel gevonden.");
 auto* P=UGameplayStatics::GetPlayerPawn(this,0);if(!P||PhotoPawn)return;auto* S=Cast<UDistrictSave>(UGameplayStatics::LoadGameFromSlot(TEXT("AalstDistrict"),0));if(!S)return;
 if(FMath::Abs(S->Location.X)>190000||FMath::Abs(S->Location.Y)>190000)return;
 // Persist position and settings; restore current pawn safely rather than spawning inside a building.
 UpdateTiles(S->Location,2);FHitResult H;FCollisionQueryParams Q(SCENE_QUERY_STAT(SaveRestore),true,P);if(!GetWorld()->LineTraceSingleByChannel(H,S->Location+FVector(0,0,200),S->Location-FVector(0,0,250),ECC_Visibility,Q))return;
 auto* PC=UGameplayStatics::GetPlayerController(this,0);if(!PC)return;
 if(S->Driving&&!P->IsA<ADistrictCar>()){
  auto* Walking=Cast<ADistrictWalker>(P);if(!Walking)return;auto* V=GetWorld()->SpawnActor<ADistrictCar>(H.ImpactPoint+FVector(0,0,110),S->Rotation);if(!V)return;
  V->Walker=Walking;Walking->SetActorHiddenInGame(true);Walking->SetActorEnableCollision(false);PC->Possess(V);P=V;
 }else if(!S->Driving&&P->IsA<ADistrictCar>()){
  auto* V=Cast<ADistrictCar>(P);ADistrictWalker* W=V->Walker;if(!W)W=GetWorld()->SpawnActor<ADistrictWalker>(H.ImpactPoint+FVector(0,0,95),S->Rotation);if(!W)return;
  V->Walker=nullptr;V->Gas=0;V->bBrake=true;W->SetActorHiddenInGame(false);W->SetActorEnableCollision(true);PC->Possess(W);P=W;
 }
 P->SetActorLocationAndRotation(H.ImpactPoint+FVector(0,0,P->IsA<ADistrictCar>()?100:94),S->Rotation,false);if(auto* V=Cast<ADistrictCar>(P)){V->Chassis->SetPhysicsLinearVelocity(FVector::ZeroVector);V->Chassis->SetPhysicsAngularVelocityInDegrees(FVector::ZeroVector);}
 Hour=S->Hour;WeatherMode=FMath::Clamp(S->Weather,0,4);Wet=WeatherMode==2||WeatherMode==4;ApplyEnvironment();MenuStatus=TEXT("Opgeslagen spel geladen. Hervat om verder te spelen.");
}
void ADistrictGameMode::TogglePhoto(){
 auto* PC=UGameplayStatics::GetPlayerController(this,0);if(!PC)return;
 if(PhotoPawn){if(IsValid(PreviousPawn)){UpdateTiles(PreviousPawn->GetActorLocation(),2);if(auto* V=Cast<ADistrictCar>(PreviousPawn))V->Chassis->SetSimulatePhysics(true);PC->Possess(PreviousPawn);}PhotoPawn->Destroy();PhotoPawn=nullptr;PreviousPawn=nullptr;return;}
 PreviousPawn=PC->GetPawn();if(!PreviousPawn)return;if(auto* V=Cast<ADistrictCar>(PreviousPawn)){V->Gas=0;V->bBrake=true;V->Chassis->SetPhysicsLinearVelocity(FVector::ZeroVector);V->Chassis->SetSimulatePhysics(false);}
 FVector V;FRotator R;PC->GetPlayerViewPoint(V,R);PhotoPawn=GetWorld()->SpawnActor<ADistrictPhotoPawn>(V,R);if(PhotoPawn){PC->Possess(PhotoPawn);PC->SetControlRotation(R);}
}
void ADistrictGameMode::Screenshot(){if(PhotoPawn)FScreenshotRequest::RequestScreenshot(false);}
ADistrictPhotoPawn::ADistrictPhotoPawn(){
 auto* Root=CreateDefaultSubobject<USceneComponent>("Root");SetRootComponent(Root);Camera=CreateDefaultSubobject<UCameraComponent>("Camera");Camera->SetupAttachment(Root);Camera->bUsePawnControlRotation=true;bUseControllerRotationYaw=true;bUseControllerRotationPitch=true;
 auto* Move=CreateDefaultSubobject<UFloatingPawnMovement>("Movement");Move->MaxSpeed=1500;Move->Acceleration=1200;Move->Deceleration=1800;
}
void ADistrictPhotoPawn::SetupPlayerInputComponent(UInputComponent* I){
 Super::SetupPlayerInputComponent(I);I->BindAxis("Forward",this,&ADistrictPhotoPawn::Forward);I->BindAxis("Right",this,&ADistrictPhotoPawn::Right);I->BindAxis("PhotoUp",this,&ADistrictPhotoPawn::Up);I->BindAxis("Turn",this,&APawn::AddControllerYawInput);I->BindAxis("Look",this,&APawn::AddControllerPitchInput);BindOptions(I,GetWorld()->GetAuthGameMode<ADistrictGameMode>());
}
void ADistrictPhotoPawn::Forward(float V){AddMovementInput(GetActorForwardVector(),V);}
void ADistrictPhotoPawn::Right(float V){AddMovementInput(GetActorRightVector(),V);}
void ADistrictPhotoPawn::Up(float V){AddMovementInput(FVector::UpVector,V);}

void ADistrictGameMode::RunSmoke(float Dt){
 SmokeClock+=Dt;auto* PC=UGameplayStatics::GetPlayerController(this,0);APawn* P=nullptr;if(PC)P=PC->GetPawn();
 auto Finish=[&](bool Pass,const TCHAR* Why){UE_LOG(LogTemp,Display,TEXT("AALST SMOKE %s: %s"),Pass?TEXT("PASS"):TEXT("FAIL"),Why);SmokeActive=false;FPlatformMisc::RequestExitWithStatus(false,Pass?0:1);};
 if(!P||!Simulation||!Simulation->RouteReady||Simulation->Citizens.Num()!=6||Tiles.Num()<9){if(SmokeClock>8)Finish(false,TEXT("missing world/rig/population data"));return;}
 if(SmokeStage==0){if(SmokeClock<2)return;SmokeStage=1;SmokeClock=0;SmokeOrigin=P->GetActorLocation();}
 if(SmokeStage==1){
  if(auto* W=Cast<ADistrictWalker>(P))W->AddMovementInput(W->GetActorForwardVector(),1,true);else{Finish(false,TEXT("walker spawn failed"));return;}
  if(SmokeClock>2){
   if(!Cast<ADistrictWalker>(P)||!Cast<ADistrictWalker>(P)->bFacingCalibrated||FVector::Dist2D(P->GetActorLocation(),SmokeOrigin)<70||!Car||Car->WheelContacts<2){Finish(false,TEXT("walk movement or initial wheel contacts failed"));return;}
   Car->Walker=Cast<ADistrictWalker>(P);P->SetActorHiddenInGame(true);P->SetActorEnableCollision(false);PC->Possess(Car);SmokeStage=2;SmokeClock=0;SmokeOrigin=Car->GetActorLocation();
  }
 }else if(SmokeStage==2&&SmokeClock>4){
  bool Pass=Car&&Car->WheelContacts>=2&&FVector::Dist2D(Car->GetActorLocation(),SmokeOrigin)>120&&Car->GetActorLocation().Z>0;
  Finish(Pass,Pass?TEXT("map, six rigs, walk displacement, vehicle displacement and suspension contact"):TEXT("vehicle movement/contact check failed"));
 }
}

void ADistrictGameMode::StartDriveQA(){
 DriveQAActive=true;TrafficDensity=PeopleDensity=0;FString T;TArray<TSharedPtr<FJsonValue>> Rows;
 if(!FFileHelper::LoadFileToString(T,*(FPaths::ProjectContentDir()/TEXT("WorldData/drive-qa.json")))||!FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(T),Rows)){UE_LOG(LogTemp,Error,TEXT("AALST DRIVE QA missing scenario data"));FPlatformMisc::RequestExitWithStatus(false,1);return;}
 auto Point=[](const TArray<TSharedPtr<FJsonValue>>& A){return A.Num()==3?FVector(A[0]->AsNumber(),A[1]->AsNumber(),A[2]->AsNumber())*100:FVector::ZeroVector;};
 for(auto& R:Rows){auto O=R->AsObject();if(!O.IsValid())continue;FDriveCase C;C.Kind=O->GetStringField(TEXT("kind"));C.Id=O->GetStringField(TEXT("source_id"));C.Start=Point(O->GetArrayField(TEXT("start")));C.End=Point(O->GetArrayField(TEXT("end")));C.Speed=O->GetNumberField(TEXT("speed_kmh"));C.Length=O->GetNumberField(TEXT("length_m"));C.Wet=O->GetBoolField(TEXT("wet"));DriveCases.Add(C);}
 if(DriveCases.Num()!=24||!Car){UE_LOG(LogTemp,Error,TEXT("AALST DRIVE QA invalid case count or missing car"));FPlatformMisc::RequestExitWithStatus(false,1);return;}
 QACar=Car;if(auto* PC=UGameplayStatics::GetPlayerController(this,0)){if(APawn* P=PC->GetPawn()){P->SetActorHiddenInGame(true);P->SetActorEnableCollision(false);}PC->Possess(QACar);}NextDriveCase();
}
void ADistrictGameMode::NextDriveCase(){
 QAIndex++;QAElapsed=0;QAFrames=QAContactFrames=0;QAMaxTilt=0;
 if(!DriveCases.IsValidIndex(QAIndex)){UE_LOG(LogTemp,Display,TEXT("AALST DRIVE QA: %d/%d passed"),DriveCases.Num()-QAFailed,DriveCases.Num());DriveQAActive=false;FPlatformMisc::RequestExitWithStatus(false,QAFailed?1:0);return;}
 auto& C=DriveCases[QAIndex];UpdateTiles(C.Start,2);FHitResult H;FCollisionQueryParams Q(SCENE_QUERY_STAT(DriveQA),true,QACar);
 if(!GetWorld()->LineTraceSingleByChannel(H,C.Start+FVector(0,0,350),C.Start-FVector(0,0,350),ECC_Visibility,Q)){UE_LOG(LogTemp,Error,TEXT("QA FAIL %s: no terrain contact"),*C.Kind);QAFailed++;NextDriveCase();return;}
 QACar->Chassis->SetPhysicsLinearVelocity(FVector::ZeroVector);QACar->Chassis->SetPhysicsAngularVelocityInDegrees(FVector::ZeroVector);
 FRotator R=(C.End-C.Start).Rotation();R.Pitch=0;R.Roll=0;QACar->SetActorLocationAndRotation(H.ImpactPoint+FVector(0,0,95),R,false,nullptr,ETeleportType::TeleportPhysics);
 WeatherMode=C.Wet?2:0;Wet=WeatherMode==2;ApplyEnvironment();
 UE_LOG(LogTemp,Display,TEXT("QA START %s %s %.0f km/h %s"),*C.Kind,*C.Id,C.Speed,C.Wet?TEXT("wet"):TEXT("dry"));
}
void ADistrictGameMode::RunDriveQA(float Dt){
 if(!DriveCases.IsValidIndex(QAIndex)||!IsValid(QACar))return;
 auto& C=DriveCases[QAIndex];QAElapsed+=Dt;if(QAElapsed<1)return;QAFrames++;if(QACar->WheelContacts>=2)QAContactFrames++;
 auto R=QACar->GetActorRotation();QAMaxTilt=FMath::Max(QAMaxTilt,float(FMath::Max(FMath::Abs(R.Pitch),FMath::Abs(R.Roll))));
 FVector P=QACar->GetActorLocation();FVector Axis=(C.End-C.Start).GetSafeNormal2D();float Progress=float(FVector::DotProduct(P-C.Start,Axis));float Length=float(FVector::Dist2D(C.Start,C.End));
 bool Reached=Progress>=Length-100&&FVector::Dist2D(P,C.End)<300;
 bool Timeout=QAElapsed>C.Length/(C.Speed/3.6f)*2.5f+10.f||P.Z<0||QAMaxTilt>65.f;
 if(Reached||Timeout){
  bool Pass=Reached&&QAContactFrames>=QAFrames*.60f&&QAMaxTilt<55.f;
  if(!Pass)QAFailed++;UE_LOG(LogTemp,Display,TEXT("QA %s %s %.0f km/h: progress %.1fm, contact %d/%d, max tilt %.1f"),Pass?TEXT("PASS"):TEXT("FAIL"),*C.Kind,C.Speed,Progress/100,QAContactFrames,QAFrames,QAMaxTilt);NextDriveCase();
 }
}
