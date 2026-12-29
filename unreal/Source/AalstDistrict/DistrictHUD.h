#pragma once
#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "DistrictHUD.generated.h"
UCLASS()
class ADistrictHUD : public AHUD {
 GENERATED_BODY()
 public:
 virtual void BeginPlay() override;
 virtual void DrawHUD() override;
 private:
 struct FStreetSegment { FVector2D A,B; int32 Name=INDEX_NONE; };
 TArray<FString> StreetNames;
 TArray<FStreetSegment> Segments;
 TMap<FIntPoint,TArray<int32>> SpatialIndex;
 TArray<int32> NearbySegments;
 FIntPoint LastMapCell=FIntPoint(-9999,-9999);
 void RefreshMapCells(FVector2D Center);
};
