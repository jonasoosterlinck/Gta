#pragma once
#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"
class ADistrictGameMode;
class SVerticalBox;
class SScrollBox;

class SDistrictMenu : public SCompoundWidget {
public:
 SLATE_BEGIN_ARGS(SDistrictMenu) {}
  SLATE_ARGUMENT(ADistrictGameMode*, Owner)
 SLATE_END_ARGS()
 void Construct(const FArguments& Args);
 virtual bool SupportsKeyboardFocus() const override { return true; }
 virtual FReply OnKeyDown(const FGeometry& Geometry,const FKeyEvent& Event) override;
private:
 TWeakObjectPtr<ADistrictGameMode> GM;
 TSharedPtr<SVerticalBox> Page;
 TSharedPtr<SScrollBox> Scroll;
 int32 CurrentPage=0;
 bool ConfirmQuit=false;
 void Rebuild();
 void Setting(const FString& Label,FName Key,const FString& Hint=FString());
 void Action(const FString& Label,FName Key);
};
