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
 virtual void NotifyHitBoxClick(FName BoxName) override;
 private:
 struct FStreet { FString Name; TArray<FVector2D> Points; };
 TArray<FStreet> Streets;
};
