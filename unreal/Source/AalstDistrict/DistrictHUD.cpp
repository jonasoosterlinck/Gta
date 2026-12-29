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
  const auto& O=Value->AsObject();if(!O.IsValid())continue;FStreet Row;O->TryGetStringField(TEXT("name"),Row.Name);
  const TArray<TSharedPtr<FJsonValue>>* Points=nullptr;
  if(!O->TryGetArrayField(TEXT("points"),Points))continue;
  for(const auto& P:*Points){const auto& A=P->AsArray();if(A.Num()>=2)Row.Points.Add(FVector2D(A[0]->AsNumber(),A[1]->AsNumber()));}
  if(Row.Points.Num()>1)Streets.Add(MoveTemp(Row));
 }
}
void ADistrictHUD::DrawHUD(){
 Super::DrawHUD();APawn* Pawn=GetOwningPawn();if(!Canvas||!Pawn)return;
 auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(GM&&GM->PhotoPawn&&!GM->MenuOpen)return;
 FLinearColor White(.92f,.94f,.96f,1),Panel(.015f,.025f,.04f,.86f),Road(.57f,.63f,.66f,.9f);
 if(GM&&(!GM->Simulation||!GM->Simulation->RouteReady||GM->Simulation->Citizens.Num()!=6||GM->Tiles.Num()<9)){
  float W=FMath::Min(660.f,Canvas->ClipX-30.f);float X=(Canvas->ClipX-W)/2.f;
  DrawRect(FLinearColor(.04f,.05f,.07f,.96f),X,20,W,98);
  DrawText(TEXT("Aalst District - wereld niet volledig geladen"),FLinearColor::White,X+16,33,GEngine->GetMediumFont(),1.f);
  DrawText(FString::Printf(TEXT("Kaarttegels: %d | Personages: %d | Routes: %s"),GM->Tiles.Num(),GM->Simulation?GM->Simulation->Citizens.Num():0,GM->Simulation&&GM->Simulation->RouteReady?TEXT("OK"):TEXT("ontbreken")),FLinearColor::White,X+16,65,GEngine->GetSmallFont(),1.f);
  return;
 }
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
 if(GM&&GM->Simulation){
 const auto& Nav=GM->Simulation->Navigation;
 for(int32 i=1;i<Nav.Num();i++){FVector2D A(Nav[i-1].X/100,Nav[i-1].Y/100),B(Nav[i].X/100,Nav[i].Y/100);A-=Center;B-=Center;if(FMath::Abs(A.X)*scale>sz/2||FMath::Abs(A.Y)*scale>sz/2||FMath::Abs(B.X)*scale>sz/2||FMath::Abs(B.Y)*scale>sz/2)continue;DrawLine(x+sz/2+A.X*scale,y+sz/2+A.Y*scale,x+sz/2+B.X*scale,y+sz/2+B.Y*scale,FLinearColor(.12f,.75f,1,1),3);}
 if(!GM->Simulation->NavigationName.IsEmpty())DrawText(FString::Printf(TEXT("GPS: %s  %.1f km"),*GM->Simulation->NavigationName,GM->Simulation->NavigationDistance/1000),White,26,y-25,GEngine->GetSmallFont(),1);
 }
 DrawRect(FLinearColor(.2f,.8f,.93f,1),x+sz/2-3,y+sz/2-3,6,6);
 DrawText(TEXT("N"),White,x+sz/2-4,y+1,GEngine->GetSmallFont(),1);
 DrawText(Name,White,x,y+sz+9,GEngine->GetSmallFont(),1.1);
 DrawRect(Panel,26,26,260,55);DrawText(FString::Printf(TEXT("Aalst District | %.0f km/h"),Pawn->GetVelocity().Size2D()*.036),White,35,34,GEngine->GetMediumFont(),1);
 if(GM)DrawText(FString::Printf(TEXT("%02d:00  |  %s  |  %.1f m TAW"),int(GM->Hour),GM->Wet?TEXT("Nat"):TEXT("Droog"),P.Z/100),White,35,56,GEngine->GetSmallFont(),.95);
 DrawText(TEXT("E voertuig  C camera  N GPS  M muziek  ESC instellingen  F10 foto"),White,26,90,GEngine->GetSmallFont(),.9);
 if(GM&&GM->MenuOpen){
  float W=FMath::Min(540.f,Canvas->ClipX-40),X=(Canvas->ClipX-W)/2,H=FMath::Min(570.f,Canvas->ClipY-20),Y=(Canvas->ClipY-H)/2;float RowH=FMath::Min(36.f,(H-75.f)/12.f);
  DrawRect(FLinearColor(.02f,.035f,.05f,.97f),X,Y,W,H);DrawText(TEXT("INSTELLINGEN"),White,X+24,Y+18,GEngine->GetLargeFont(),1.15);
  const TCHAR* Quality[]={TEXT("Laag"),TEXT("Medium"),TEXT("Hoog"),TEXT("Ultra")};const TCHAR* Weather[]={TEXT("Zonnig"),TEXT("Bewolkt"),TEXT("Regen"),TEXT("Mist"),TEXT("Sneeuw")};
  auto Item=[&](int Row,const TCHAR* Key,const FString& Caption){float PY=Y+54+Row*RowH;DrawRect(FLinearColor(.09f,.13f,.16f,1),X+20,PY,W-40,RowH-3);DrawText(Caption,White,X+30,PY+6,GEngine->GetSmallFont(),1.1);DrawText(TEXT(">"),White,X+W-42,PY+6,GEngine->GetSmallFont(),1);AddHitBox(FVector2D(X+20,PY),FVector2D(W-40,RowH-3),FName(Key),true,1);};
  Item(0,TEXT("quality"),FString::Printf(TEXT("Grafische kwaliteit  |  %s"),Quality[GM->Preset]));
  Item(1,TEXT("weather"),FString::Printf(TEXT("Weer  |  %s"),Weather[GM->WeatherMode]));
  Item(2,TEXT("time"),FString::Printf(TEXT("Tijd  |  %02d:00"),int(GM->Hour)));
  Item(3,TEXT("traffic"),FString::Printf(TEXT("Verkeer  |  %d%%"),GM->TrafficDensity*100/3));
  Item(4,TEXT("people"),FString::Printf(TEXT("Voetgangers/fietsers  |  %d%%"),GM->PeopleDensity*100/3));
  Item(5,TEXT("fov"),FString::Printf(TEXT("Gezichtsveld  |  %.0f°"),GM->Fov));
  Item(6,TEXT("motion"),FString::Printf(TEXT("Motion blur  |  %s"),GM->MotionBlur?TEXT("Aan"):TEXT("Uit")));
  Item(7,TEXT("music"),FString::Printf(TEXT("Muziekvolume  |  %d%%"),GM->MusicLevel*20));
  Item(8,TEXT("gps"),TEXT("Volgende GPS-bestemming"));
  Item(9,TEXT("save"),TEXT("Spel opslaan"));
  Item(10,TEXT("restore"),TEXT("Spel hervatten"));
  Item(11,TEXT("close"),TEXT("Terug naar de stad"));
 }

}

void ADistrictHUD::NotifyHitBoxClick(FName Name){
 Super::NotifyHitBoxClick(Name);auto* GM=GetWorld()->GetAuthGameMode<ADistrictGameMode>();if(!GM||!GM->MenuOpen)return;
 if(Name==TEXT("quality"))GM->CyclePreset();else if(Name==TEXT("weather"))GM->CycleWeather();else if(Name==TEXT("time"))GM->CycleTime();else if(Name==TEXT("traffic"))GM->CycleTraffic();else if(Name==TEXT("people"))GM->CyclePeople();else if(Name==TEXT("fov"))GM->CycleFov();else if(Name==TEXT("motion"))GM->ToggleMotionBlur();else if(Name==TEXT("music"))GM->CycleMusic();else if(Name==TEXT("gps"))GM->CycleDestination();else if(Name==TEXT("save"))GM->SaveGame();else if(Name==TEXT("restore"))GM->RestoreGame();else if(Name==TEXT("close"))GM->ToggleMenu();
}
