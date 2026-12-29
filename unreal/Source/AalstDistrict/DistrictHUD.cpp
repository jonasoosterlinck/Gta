#include "DistrictHUD.h"
#include "DistrictGameMode.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Dom/JsonObject.h"
#include "Engine/World.h"
void ADistrictHUD::BeginPlay(){
 Super::BeginPlay();FString Text;
 if(!FFileHelper::LoadFileToString(Text,*(FPaths::ProjectContentDir()/TEXT("WorldData/routes.json"))))return;
 TArray<TSharedPtr<FJsonValue>> Rows;auto Reader=TJsonReaderFactory<>::Create(Text);
 if(!FJsonSerializer::Deserialize(Reader,Rows))return;
 for(auto& Value:Rows){
  const auto& O=Value->AsObject();if(!O.IsValid())continue;FStreet Row;O->TryGetStringField(TEXT("name"),Row.Name);
  const TArray<TSharedPtr<FJsonValue>>* Points=nullptr;
  if(!O->TryGetArrayField(TEXT("points"),Points))continue;
  for(const auto& P:*Points){const auto& A=P->AsArray();if(A.Num()>=2)Row.Points.Add(FVector2D(A[0]->AsNumber(),A[1]->AsNumber()));}
  if(Row.Points.Num()>1)Streets.Add(MoveTemp(Row));
 }
}
void ADistrictHUD::DrawHUD(){
 Super::DrawHUD();APawn* Pawn=GetOwningPawn();if(!Canvas||!Pawn)return;
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();
 FLinearColor White(.92,.94,.96,1),Panel(.015,.025,.04,.86),Road(.57,.63,.66,.9);
 FVector P=Pawn->GetActorLocation();FVector2D Center(P.X/100,P.Y/100);
 float x=26,y=Canvas->ClipY-225,sz=190,scale=.48;
 DrawRect(Panel,x-5,y-5,sz+10,sz+10);
 FString Name;float Nearest=100000.f;
 for(const auto& S:Streets)for(int32 i=1;i<S.Points.Num();i++){
  FVector2D A=S.Points[i-1]-Center,B=S.Points[i]-Center;
  float D=A.SizeSquared();if(D<Nearest&&S.Name!=TEXT("nvt")&&!S.Name.IsEmpty()){Nearest=D;Name=S.Name;}
  // Clip by map radius; avoid drawing lines outside the box.
  if(FMath::Abs(A.X)*scale>sz/2||FMath::Abs(A.Y)*scale>sz/2||FMath::Abs(B.X)*scale>sz/2||FMath::Abs(B.Y)*scale>sz/2)continue;
  DrawLine(x+sz/2+A.X*scale,y+sz/2+A.Y*scale,x+sz/2+B.X*scale,y+sz/2+B.Y*scale,Road,1.3);
 }
 DrawRect(FLinearColor(.2,.8,.93,1),x+sz/2-3,y+sz/2-3,6,6);
 DrawText(TEXT("N"),White,x+sz/2-4,y+1,GEngine->GetSmallFont(),1);
 DrawText(Name,White,x,y+sz+9,GEngine->GetSmallFont(),1.1);
 DrawRect(Panel,26,26,260,55);DrawText(FString::Printf(TEXT("Aalst District | %.0f km/h"),Pawn->GetVelocity().Size2D()*.036),White,35,34,GEngine->GetMediumFont(),1);
 if(GM)DrawText(FString::Printf(TEXT("%02d:00  |  %s  |  %.1f m TAW"),int(GM->Hour),GM->Wet?TEXT("Nat"):TEXT("Droog"),P.Z/100),White,35,56,GEngine->GetSmallFont(),.95);
 DrawText(TEXT("E voertuig  C camera  F5 kwaliteit  F6 weer  F7 tijd"),White,26,90,GEngine->GetSmallFont(),.9);
}
