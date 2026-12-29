#include "DistrictHUD.h"
#include "DistrictGameMode.h"
#include "DistrictSimulation.h"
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
  const auto& O=Value->AsObject();if(!O.IsValid())continue;FString Name;O->TryGetStringField(TEXT("name"),Name);TArray<FVector2D> Line;
  const TArray<TSharedPtr<FJsonValue>>* Points=nullptr;
  if(!O->TryGetArrayField(TEXT("points"),Points))continue;
  for(const auto& P:*Points){const auto& A=P->AsArray();if(A.Num()>=2)Line.Add(FVector2D(A[0]->AsNumber(),A[1]->AsNumber()));}
  if(Line.Num()<2)continue;
  const int32 Street=StreetNames.Add(MoveTemp(Name));
  for(int32 I=1;I<Line.Num();++I){
   const FVector2D A=Line[I-1],B=Line[I];const int32 Index=Segments.Add(FStreetSegment{A,B,Street});
   for(int32 X=FMath::FloorToInt(FMath::Min(A.X,B.X)/100.);X<=FMath::FloorToInt(FMath::Max(A.X,B.X)/100.);++X)
    for(int32 Y=FMath::FloorToInt(FMath::Min(A.Y,B.Y)/100.);Y<=FMath::FloorToInt(FMath::Max(A.Y,B.Y)/100.);++Y)SpatialIndex.FindOrAdd(FIntPoint(X,Y)).Add(Index);
  }
 }
}
void ADistrictHUD::RefreshMapCells(FVector2D Center){
 FIntPoint Cell(FMath::FloorToInt(Center.X/100.),FMath::FloorToInt(Center.Y/100.));
 if(Cell==LastMapCell)return;LastMapCell=Cell;NearbySegments.Reset();TSet<int32> Unique;
 // Cache only cells near the player. A 190px map at .48 px/m sees about 200m in each direction.
 for(int32 X=-3;X<=3;++X)for(int32 Y=-3;Y<=3;++Y)
  if(const auto* List=SpatialIndex.Find(Cell+FIntPoint(X,Y)))for(int32 I:*List)Unique.Add(I);
 NearbySegments=Unique.Array();
}
void ADistrictHUD::DrawHUD(){
 Super::DrawHUD();APawn* Pawn=GetOwningPawn();if(!Canvas||!Pawn)return;
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(GM&&(GM->MenuOpen||GM->PhotoPawn))return;
 FLinearColor White(.92f,.94f,.96f,1),Panel(.015f,.025f,.04f,.86f),Road(.57f,.63f,.66f,.9f);
 if(GM&&(!GM->Simulation||!GM->Simulation->RouteReady||GM->Simulation->Citizens.Num()!=6||GM->Tiles.Num()<9)){
  float W=FMath::Min(660.f,Canvas->ClipX-30.f);float X=(Canvas->ClipX-W)/2.f;
  DrawRect(FLinearColor(.04f,.05f,.07f,.96f),X,20,W,98);
  DrawText(TEXT("Aalst District - wereld niet volledig geladen"),FLinearColor::White,X+16,33,GEngine->GetMediumFont(),1.f);
  DrawText(FString::Printf(TEXT("Kaarttegels: %d | Personages: %d | Routes: %s"),GM->Tiles.Num(),GM->Simulation?GM->Simulation->Citizens.Num():0,GM->Simulation&&GM->Simulation->RouteReady?TEXT("OK"):TEXT("ontbreken")),FLinearColor::White,X+16,65,GEngine->GetSmallFont(),1.f);
  return;
 }
 FVector P=Pawn->GetActorLocation();FVector2D Center(P.X/100,P.Y/100);
 if(!GM||GM->ShowMinimap){
 RefreshMapCells(Center);
 float x=26,y=Canvas->ClipY-225,sz=190,scale=.48;
 DrawRect(Panel,x-5,y-5,sz+10,sz+10);
 FString Name;float Nearest=100000.f;
 for(int32 Index:NearbySegments){
  const auto& S=Segments[Index];FVector2D A=S.A-Center,B=S.B-Center;
  const FVector2D AB=B-A;double T=AB.SizeSquared()>0?FMath::Clamp(-FVector2D::DotProduct(A,AB)/AB.SizeSquared(),0.,1.):0.;
  float D=(A+AB*T).SizeSquared();const FString& StreetName=StreetNames[S.Name];if(D<Nearest&&StreetName!=TEXT("nvt")&&!StreetName.IsEmpty()){Nearest=D;Name=StreetName;}
  // Clip by map radius; avoid drawing lines outside the box.
  if(FMath::Abs(A.X)*scale>sz/2||FMath::Abs(A.Y)*scale>sz/2||FMath::Abs(B.X)*scale>sz/2||FMath::Abs(B.Y)*scale>sz/2)continue;
  DrawLine(x+sz/2+A.X*scale,y+sz/2+A.Y*scale,x+sz/2+B.X*scale,y+sz/2+B.Y*scale,Road,1.3);
 }
 if(GM&&GM->Simulation){
 const auto& Nav=GM->Simulation->Navigation;
 for(int32 i=1;i<Nav.Num();i++){FVector2D A(Nav[i-1].X/100,Nav[i-1].Y/100),B(Nav[i].X/100,Nav[i].Y/100);A-=Center;B-=Center;if(FMath::Abs(A.X)*scale>sz/2||FMath::Abs(A.Y)*scale>sz/2||FMath::Abs(B.X)*scale>sz/2||FMath::Abs(B.Y)*scale>sz/2)continue;DrawLine(x+sz/2+A.X*scale,y+sz/2+A.Y*scale,x+sz/2+B.X*scale,y+sz/2+B.Y*scale,FLinearColor(.12f,.75f,1,1),3);}
 if(!GM->Simulation->NavigationName.IsEmpty())DrawText(FString::Printf(TEXT("GPS: %s  %.1f km"),*GM->Simulation->NavigationName,GM->Simulation->NavigationDistance/1000),White,26,y-25,GEngine->GetSmallFont(),1);
 }
 DrawRect(FLinearColor(.2f,.8f,.93f,1),x+sz/2-3,y+sz/2-3,6,6);
 DrawText(TEXT("N"),White,x+sz/2-4,y+1,GEngine->GetSmallFont(),1);
 DrawText(Name,White,x,y+sz+9,GEngine->GetSmallFont(),1.1);
 }
 DrawRect(Panel,26,26,260,55);DrawText(FString::Printf(TEXT("Aalst District | %.0f km/h"),Pawn->GetVelocity().Size2D()*.036),White,35,34,GEngine->GetMediumFont(),1);
 if(GM)DrawText(FString::Printf(TEXT("%02d:00  |  %s  |  %.1f m TAW"),int(GM->Hour),GM->Wet?TEXT("Nat"):TEXT("Droog"),P.Z/100),White,35,56,GEngine->GetSmallFont(),.95);
 DrawText(TEXT("E voertuig  C camera  N GPS  M muziek  ESC instellingen  F10 foto"),White,26,90,GEngine->GetSmallFont(),.9);
 if(GM&&GM->ShowFPS){float X=FMath::Max(26.f,Canvas->ClipX-225.f);DrawRect(Panel,X,26,200,40);DrawText(FString::Printf(TEXT("%.0f FPS | %.1f ms"),GM->FrameMs>0.f?1000.f/GM->FrameMs:0.f,GM->FrameMs),White,X+10,37,GEngine->GetSmallFont(),1.1f);}
}
