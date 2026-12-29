#include "DistrictMenu.h"
#include "DistrictGameMode.h"
#include "InputCoreTypes.h"
#include "Input/Reply.h"
#include "Input/Events.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Styling/CoreStyle.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Text/STextBlock.h"

namespace {
const FLinearColor Background(.025f,.034f,.046f,1.f);
const FLinearColor Muted(.64f,.70f,.76f,1.f);
const FLinearColor Accent(.21f,.76f,.86f,1.f);
FSlateFontInfo MenuFont(int32 Size,bool Bold=false){return FCoreStyle::GetDefaultFontStyle(Bold?TEXT("Bold"):TEXT("Regular"),Size);}
TSharedRef<STextBlock> LabelText(const FString& Value,int32 Size=15,bool Bold=false,FLinearColor Color=FLinearColor::White){
 return SNew(STextBlock).Text(FText::FromString(Value)).Font(MenuFont(Size,Bold)).ColorAndOpacity(FSlateColor(Color));
}
}
void SDistrictMenu::Construct(const FArguments& Args){
 GM=Args._Owner;
 TSharedRef<SHorizontalBox> Tabs=SNew(SHorizontalBox);
 const TCHAR* Names[]={TEXT("Spel"),TEXT("Beeld"),TEXT("Audio & wereld"),TEXT("Besturing"),TEXT("Prestaties")};
 for(int32 I=0;I<5;++I){
  Tabs->AddSlot().FillWidth(1).Padding(3,0)
  [SNew(SButton).HAlign(HAlign_Center).ContentPadding(FMargin(9,10))
   .ButtonColorAndOpacity(FSlateColor(FLinearColor(.35f,.40f,.48f,1.f)))
   .OnClicked_Lambda([this,I](){CurrentPage=I;ConfirmQuit=false;Rebuild();return FReply::Handled();})
   [SNew(STextBlock).Text(FText::FromString(Names[I])).Font(MenuFont(14,true)).ColorAndOpacity_Lambda([this,I](){return FSlateColor(CurrentPage==I?Accent:FLinearColor::White);})]];
 }
 ChildSlot[
  SNew(SOverlay)
  +SOverlay::Slot()[SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush(TEXT("WhiteBrush"))).BorderBackgroundColor(FSlateColor(FLinearColor(0,0,0,.68f)))]
  +SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)[
   SNew(SBox).WidthOverride(800).MaxDesiredHeight(660)
   [SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush(TEXT("WhiteBrush"))).BorderBackgroundColor(FSlateColor(Background)).Padding(FMargin(24))
    [SNew(SVerticalBox)
     +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,12)
      [SNew(SHorizontalBox)
       +SHorizontalBox::Slot().FillWidth(1)[LabelText(TEXT("Aalst District"),30,true)]
       +SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
        [SNew(SButton).ContentPadding(FMargin(14,8)).OnClicked_Lambda([this](){if(GM.IsValid())GM->ToggleMenu();return FReply::Handled();})[LabelText(TEXT("Hervatten  [ESC]"),15,true)]]]
     +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,12)[Tabs]
     +SVerticalBox::Slot().FillHeight(1)
      [SNew(SBox).HeightOverride(410)
       [SAssignNew(Scroll,SScrollBox).AllowOverscroll(EAllowOverscroll::No)
        +SScrollBox::Slot()[SAssignNew(Page,SVerticalBox)]]]
     +SVerticalBox::Slot().AutoHeight().Padding(0,14,0,0)
      [SNew(STextBlock).Font(MenuFont(13)).ColorAndOpacity(FSlateColor(Muted)).AutoWrapText(true)
       .Text_Lambda([this](){return FText::FromString(GM.IsValid()&&!GM->MenuStatus.IsEmpty()?GM->MenuStatus:TEXT("Tab / pijltjestoetsen om te navigeren  |  Enter om te kiezen  |  Esc om terug te keren"));})]
    ]
   ]
  ]
 ];
 Rebuild();
}
FReply SDistrictMenu::OnKeyDown(const FGeometry& Geometry,const FKeyEvent& Event){
 if(Event.GetKey()==EKeys::Escape){if(GM.IsValid())GM->ToggleMenu();return FReply::Handled();}
 return SCompoundWidget::OnKeyDown(Geometry,Event);
}
void SDistrictMenu::Setting(const FString& Label,FName Key,const FString& Hint){
 if(!Page.IsValid())return;
 auto Button=[this,Key](int32 Direction,const FString& Glyph){
  return SNew(SButton).HAlign(HAlign_Center).ContentPadding(FMargin(16,8))
   .OnClicked_Lambda([this,Key,Direction](){if(GM.IsValid())GM->ChangeMenuSetting(Key,Direction);return FReply::Handled();})[LabelText(Glyph,17,true)];
 };
 TSharedRef<SVerticalBox> Caption=SNew(SVerticalBox)+SVerticalBox::Slot().AutoHeight()[LabelText(Label,16,true)];
 if(!Hint.IsEmpty())Caption->AddSlot().AutoHeight().Padding(0,3,0,0)[LabelText(Hint,12,false,Muted)];
 Page->AddSlot().AutoHeight().Padding(0,0,0,8)
 [SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush(TEXT("WhiteBrush"))).BorderBackgroundColor(FSlateColor(FLinearColor(.065f,.082f,.103f,1.f))).Padding(FMargin(12,8))
  [SNew(SHorizontalBox)
   +SHorizontalBox::Slot().FillWidth(1).VAlign(VAlign_Center)[Caption]
   +SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Button(-1,TEXT("<"))]
   +SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(8,0)
    [SNew(SBox).WidthOverride(180).HAlign(HAlign_Center)
     [SNew(STextBlock).Font(MenuFont(15,true)).Text_Lambda([this,Key](){return FText::FromString(GM.IsValid()?GM->MenuValue(Key):FString(TEXT("-")));})]]
   +SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Button(1,TEXT(">"))]
  ]];
}
void SDistrictMenu::Action(const FString& Label,FName Key){
 Page->AddSlot().AutoHeight().Padding(0,0,0,9)
 [SNew(SButton).ContentPadding(FMargin(15,13)).HAlign(HAlign_Left)
  .OnClicked_Lambda([this,Key](){
   if(!GM.IsValid())return FReply::Handled();
   if(Key==TEXT("quit")&&!ConfirmQuit){ConfirmQuit=true;GM->MenuStatus=TEXT("Klik nogmaals op Afsluiten om het spel te verlaten.");Rebuild();return FReply::Handled();}
   GM->MenuAction(Key);return FReply::Handled();
  })[LabelText(Label,17,true)]];
}
void SDistrictMenu::Rebuild(){
 if(!Page)return;
 Page->ClearChildren();if(Scroll.IsValid())Scroll->ScrollToStart();
 if(CurrentPage==0){
  Action(TEXT("Verder spelen"),TEXT("resume"));
  Action(TEXT("Spel opslaan"),TEXT("save"));
  Action(TEXT("Opgeslagen spel laden"),TEXT("restore"));
  Action(TEXT("Fotomodus"),TEXT("photo"));
  Action(TEXT("Volgende GPS-bestemming"),TEXT("gps"));
  Action(ConfirmQuit?TEXT("Afsluiten bevestigen"):TEXT("Spel afsluiten"),TEXT("quit"));
 }else if(CurrentPage==1){
  Setting(TEXT("Grafisch profiel"),TEXT("quality"),TEXT("Pas GPU-belasting en beeldkwaliteit samen aan."));
  Setting(TEXT("Schermmodus"),TEXT("mode"));
  Setting(TEXT("Vensterresolutie"),TEXT("resolution"),TEXT("Randloos gebruikt de desktopresolutie."));
  Setting(TEXT("Renderschaal"),TEXT("scale"));
  Setting(TEXT("FPS-limiet"),TEXT("fpslimit"));
  Setting(TEXT("Verticale synchronisatie"),TEXT("vsync"));
  Setting(TEXT("Motion blur"),TEXT("motion"));
  Setting(TEXT("Gezichtsveld"),TEXT("fov"));
  Action(TEXT("Laptopprofiel herstellen (Balanced)"),TEXT("resetvideo"));
 }else if(CurrentPage==2){
  Setting(TEXT("Muziekvolume"),TEXT("music"));
  Setting(TEXT("Verkeersdichtheid"),TEXT("traffic"));
  Setting(TEXT("Voetgangers en fietsers"),TEXT("people"));
  Setting(TEXT("Weer"),TEXT("weather"));
  Setting(TEXT("Tijdstip"),TEXT("time"));
  Setting(TEXT("Zichtafstand"),TEXT("distance"),TEXT("Grotere afstand laadt meer echte kaarttegels."));
 }else if(CurrentPage==3){
  const TCHAR* Controls[]={TEXT("W / A / S / D  - bewegen en sturen"),TEXT("Muis  - camera"),TEXT("Shift  - sprinten"),TEXT("Spatie  - springen / remmen"),TEXT("E  - in- of uitstappen"),TEXT("C  - camerastand"),TEXT("N  - volgende GPS-bestemming"),TEXT("M  - muziekvolume"),TEXT("L  - voertuiglichten"),TEXT("F2 / F3  - opslaan / laden"),TEXT("F10 / F11  - fotomodus / screenshot"),TEXT("Esc  - pauze / hervatten")};
  for(auto* C:Controls)Page->AddSlot().AutoHeight().Padding(9,7)[LabelText(C,16)];
 }else{
  Setting(TEXT("FPS-indicator"),TEXT("showfps"));
  Setting(TEXT("Minimap"),TEXT("minimap"));
  for(const FName Key:{FName(TEXT("gpu")),FName(TEXT("stats")),FName(TEXT("ram"))})
   Page->AddSlot().AutoHeight().Padding(8,11)
   [SNew(STextBlock).Font(MenuFont(15)).AutoWrapText(true).Text_Lambda([this,Key](){return FText::FromString(GM.IsValid()?GM->MenuValue(Key):FString(TEXT("-")));})];
  Page->AddSlot().AutoHeight().Padding(8,12)[LabelText(TEXT("FPS en systeemgeheugen worden gemeten. VRAM en GPU-belasting controleer je in Windows Taakbeheer."),13,false,Muted)];
 }
}
