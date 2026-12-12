// HMOOD__TG@i_8_f
 

#import "Engine.h"
#import "WOLFLicense.h"
#include "menu.h"
#include "esp.h"
#import "mahoa.h"
#include "sys/mman.h"
#include "Tools.h"
#include <stdio.h>
#include <stdint.h>
#import <sys/utsname.h>
#include <string>
#include <vector>
#include <locale>
#include <codecvt>
#include <sys/sysctl.h>
#include <signal.h>
#include <unistd.h>
#include <math.h>
#include <cmath>
#include <limits>
#include <chrono>
#include <tuple>
#include <map>
#include <unordered_map>
#include <vector>
#include <dlfcn.h>
#include <unistd.h>
#include <stdlib.h>
#include <string>
#include <filesystem>
#import "HideFunsion.h"

#include <stdio.h>
#include <string.h>
#include "Vector3.hpp"
#include "Vector2.hpp"
#import <Foundation/Foundation.h>
#import "UE4.h"
#import "PubgLoad.h"
#include "imgui.h"
#import "HeeeNoScreenShotView.h"
#import "ini_rw.h"
#define ImClamp(X, MIN, MAX) ((X) < (MIN) ? (MIN) : ((X) > (MAX) ? (MAX) : (X)))
#define kWidth  [UIScreen mainScreen].bounds.size.width
#define kHeight [UIScreen mainScreen].bounds.size.height
#define timer(sec) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, sec * NSEC_PER_SEC), dispatch_s_main_queue(), ^

#define ICON_FA_EXCLAMATION_TRIANGLE "\xef\x81\xb1"

#define E(str) _xor_(str).c_str()


#define iPhone8P ([UIScreen instancesRespondToSelector:@selector(currentMode)] ? CGSizeEqualToSize(CGSizeMake(1242, 2208), [[UIScreen mainScreen] currentMode].size) : NO)

#define HMOOD_METALBIEW_IMPLEMENTATION
#include "ESP/Engine_2.h"
#undef HMOOD_METALBIEW_IMPLEMENTATION

// HMOOD__TG@i_8_f
static bool IsAimTriggerActive(const ASTExtraPlayerCharacter* player) {
    if (!player) return false;
    const bool fire = player->bIsWeaponFiring;
    const bool ads = player->bIsGunADS;
    switch (Settings::Aimbot::TriggerMode.load(std::memory_order_relaxed)) {
        case 0: return fire;
        case 1: return ads;
        case 2: return fire && ads;
        case 3: return fire || ads;
        default: return false;
    }
}

@implementation metalbiew
INI* config;


// HMOOD__TG@i_8_f
- (MTKView *)mtkView
{
    return (MTKView *)self.view;
}


// HMOOD__TG@i_8_f
- (void)loadView {

self.view = [[MTKView alloc] initWithFrame:CGRectMake(0, 0, kWidth, kHeight)];

}

// HMOOD__TG@i_8_f
- (void)viewDidLoad {
    
    
    [super viewDidLoad];
    
    self.mtkView.device = self.device;
    self.mtkView.delegate = self;
    self.mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    self.mtkView.backgroundColor = [UIColor colorWithRed:0 green:0 blue:0 alpha:0];
    self.mtkView.clipsToBounds = YES;
   
}


// HMOOD__TG@i_8_f
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil
{
    
    
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    NSString *documentsDirectory = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];

    NSFileManager *fileManager = [NSFileManager defaultManager];

    NSString *filePath = [documentsDirectory stringByAppendingPathComponent:@"IMGUI.ini"];

    if(![fileManager fileExistsAtPath:filePath]){

        [fileManager createFileAtPath:filePath contents:[NSData data] attributes:nil];
    }

    config = ini_load((char*)filePath.UTF8String);
    _device = MTLCreateSystemDefaultDevice();
    _commandQueue = [_device newCommandQueue];
    if (!self.device) abort();
    
    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGui::StyleColorsDark();
    ImGuiIO& io = ImGui::GetIO(); (void)io;

    ApplyImGuiStyle();


    InitializeMenuFonts(io);
    ImGui_ImplMetal_Init(_device);
    
    return self;
}


 

static auto start = std::chrono::steady_clock::now();
static auto noww = std::chrono::high_resolution_clock::now();

namespace Settings
{
    int Tab = 0;

    // ------------------------------------------------------------------
    // Aimbot option storage lives here (single definition for the whole
    // tweak). Do NOT declare these in Engine_2.h as well - one definition
    // only, externs are in Menu.mm / Esp.mm.
    // ------------------------------------------------------------------
    namespace Aimbot
    {
        namespace Options
        {
            bool AimKnocked = false;
            bool Highprecisiontracking = false;
            int  Aimpositon = 0;
            bool Prediction = true;
            bool EnableFov = true;
            bool BypassFOVLimit = false;
            bool AimingLine = false;
            float MaxStepDeg = 2.0f;
            int  LegitTrackSwitchrate = 6;
        }
    }
}

float AimMaxDistance = 355.f;

namespace Variables {
    int ActiveTab = 1;
}


// HMOOD__TG@i_8_f
- (void)drawInMTKView:(MTKView*)view
{
  
    [[HideFunsion sharedManager] addView:view
                         isStreaming:hideHacker
                      MenDeal:MenDeal];

    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize.x = view.bounds.size.width;
    io.DisplaySize.y = view.bounds.size.height;
    aimDisplayWidth.store(io.DisplaySize.x, std::memory_order_relaxed);
    aimDisplayHeight.store(io.DisplaySize.y, std::memory_order_relaxed);
    static bool s_configLoaded = false;
    if (!s_configLoaded) { [self readIniConfig]; s_configLoaded = true; }
    
    
#if TARGET_OS_OSX
    CGFloat framebufferScale = view.window.screen.backingScaleFactor ?: NSScreen.mainScreen.backingScaleFactor;
#else
    CGFloat framebufferScale = view.window.screen.nativeScale;
#endif
    io.DisplayFramebufferScale = ImVec2(framebufferScale, framebufferScale);
    io.DeltaTime = 1 / float(view.preferredFramesPerSecond ?: 60);
    
    
    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    
// The Metal surface must not intercept UIKit license controls.
// Before license activation, only the native UITextField/UIButton overlay
// should receive touches. After activation, Metal receives touches only
// while the in-game menu is open.
[self.view setUserInteractionEnabled:(WOLFLicenseIsReady() && MenDeal)];


MTLRenderPassDescriptor* renderPassDescriptor = view.currentRenderPassDescriptor;
    if (renderPassDescriptor != nil)
    {
        id <MTLRenderCommandEncoder> renderEncoder = [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];
        [renderEncoder pushDebugGroup:@""];
        
        ImGui_ImplMetal_NewFrame(renderPassDescriptor);
        ImGui::NewFrame();
        WOLFLicenseStart();
        if (WOLFLicenseIsReady()) {
            if (imgui::ESP || Settings::Aimbot::Tick) {
                Drawesp();
            }
            DrawWorldEsp();
        }
        RenderMenu();
        
            
        ImGui::Render();
        ImDrawData* draw_data = ImGui::GetDrawData();
        ImGui_ImplMetal_RenderDrawData(draw_data, commandBuffer, renderEncoder);
        
        
        [renderEncoder popDebugGroup];
        [renderEncoder endEncoding];
        
        [commandBuffer presentDrawable:view.currentDrawable];
            
        }


[commandBuffer commit];


}
    
// HMOOD__TG@i_8_f
// флаги аим-видимости (определены ниже, рядом с модулем AimVis)
extern bool AimVisibleCheck, AimOnlyVisible, AimNoWallShot;

-(void) readIniConfig {
     
    if(config) {
        ini_remove(config,(char*)"modSkin",nullptr);
        ini_remove(config,(char*)"modSwitch",nullptr);
    }
    imgui::ESP         = configManager::readBoolean(config, "ESP", "ESP", false);
    imgui::Health      = configManager::readBoolean(config, "ESP", "HEALTH", false);
    imgui::Line        = configManager::readBoolean(config, "ESP", "LINE", false);
    imgui::Name        = configManager::readBoolean(config, "ESP", "NAME", false);
    imgui::TeamID      = configManager::readBoolean(config, "ESP", "TEAM_ID", false);
    imgui::Distance    = configManager::readBoolean(config, "ESP", "DISTANCE", false);
    imgui::EnemyCount  = configManager::readBoolean(config, "ESP", "ENEMY_COUNT", false);
    imgui::Bone        = configManager::readBoolean(config, "ESP", "BONE", false);
    imgui::GameInfo    = configManager::readBoolean(config, "ESP", "GAME_INFO", false);
    imgui::EnemyAiming    = configManager::readBoolean(config, "ESP", "ENEMY_AIMING", false);
    imgui::Alert360    = configManager::readBoolean(config, "ESP", "ALERT_360", false);
    IsStyle            = configManager::readInteger(config, "ESP", "STYLE", 1);
    imgui::Boxes = configManager::readBoolean(config, "ESP", "BOXES", false);
    imgui::Items = configManager::readBoolean(config, "ESP", "ITEMS", false);
    imgui::Lootbox = configManager::readBoolean(config, "ESP", "LOOTBOX", false);
    imgui::Vehicle = configManager::readBoolean(config, "ESP", "VEHICLE", false);
    globalHpAlphaF = ImClamp(configManager::readFloat(config, "ESP", "HP_SCALE", 1.f), .5f, 5.f);
    strokeIntensity = ImClamp(configManager::readFloat(config, "ESP", "STROKE_WIDTH", 1.f), .5f, 5.f);
    bgColor.Value.x = ImClamp(configManager::readFloat(config, "ESP", "BORDER_R", bgColor.Value.x), 0.f, 1.f);
    bgColor.Value.y = ImClamp(configManager::readFloat(config, "ESP", "BORDER_G", bgColor.Value.y), 0.f, 1.f);
    bgColor.Value.z = ImClamp(configManager::readFloat(config, "ESP", "BORDER_B", bgColor.Value.z), 0.f, 1.f);
    bgColor.Value.w = ImClamp(configManager::readFloat(config, "ESP", "BORDER_A", bgColor.Value.w), 0.f, 1.f);
    SetMenuLanguage(configManager::readInteger(config, "SYSTEM", "LANGUAGE", 0));
    const int triggerMode = configManager::readInteger(config, "AIMBOT", "TRIGGER_MODE", 3);
    Settings::Aimbot::TriggerMode.store(ImClamp(triggerMode, 0, 3), std::memory_order_relaxed);

    Settings::Aimbot::Tick = configManager::readBoolean(config, "AIMBOT", "ENABLED", false);
    Settings::Aimbot::AimMethod = ImClamp(configManager::readInteger(config, "AIMBOT", "MODE", 0), 0, 2);
    Settings::Aimbot::Options::AimingLine = configManager::readBoolean(config, "AIMBOT", "AIM_LINE", false);
    Settings::Aimbot::Options::EnableFov = configManager::readBoolean(config, "AIMBOT", "SHOWFOV", true);
    Settings::Aimbot::Options::Prediction = configManager::readBoolean(config, "AIMBOT", "PREDICTION", true);
    Settings::Aimbot::Options::AimKnocked = configManager::readBoolean(config, "AIMBOT", "IGNOREKNOCKED", false);
    Settings::Aimbot::Options::Highprecisiontracking = configManager::readBoolean(config, "AIMBOT", "IGNOREBOTS", false);
    Settings::Aimbot::Options::Aimpositon = ImClamp(configManager::readInteger(config, "AIMBOT", "TARGET", 0), 0, 4);
    Settings::Aimbot::Options::MaxStepDeg = ImClamp(configManager::readFloat(config, "AIMBOT", "MAX_STEP", 2.f), .3f, 8.f);
    Settings::isVisibilityCheck = configManager::readBoolean(config, "AIMBOT", "VISCHECK", true);
    // аим бьёт только в реально видимую часть тела (по умолчанию включено)
    AimVisibleCheck = configManager::readBoolean(config, "AIMBOT", "AIM_VISCHECK", true);
    AimOnlyVisible  = configManager::readBoolean(config, "AIMBOT", "AIM_ONLYVIS", true);
    AimNoWallShot   = configManager::readBoolean(config, "AIMBOT", "AIM_NOWALL",  true);
    AimSmooth = ImClamp(configManager::readFloat(config, "AIMBOT", "SPEED", 5.f), 2.f, 30.f);
    Cross = ImClamp(configManager::readFloat(config, "AIMBOT", "FOV", 200.f), 30.f, 300.f);
    AimMaxDistance = ImClamp(configManager::readFloat(config, "AIMBOT", "DISTANCE_MAX", 150.f), 50.f, 355.f);
    自动开火 = configManager::readBoolean(config, "AIMBOT", "AUTOFIRE", false) && Settings::Aimbot::Tick;
    瞄准线 = configManager::readBoolean(config, "AIMBOT", "AIMLINE", false);
    ShowFov = Settings::Aimbot::Options::EnableFov;
    VisCheck = Settings::isVisibilityCheck;
    FixShoot = configManager::readBoolean(config, "AIMBOT", "FIXSHOOT", false);
    打击圈 = configManager::readInteger(config, "AIMBOT", "FOVSTYLE", 0);
    CL = configManager::readInteger(config, "AIMBOT", "CIRCLECOLOR", 1);
    AimF = configManager::readInteger(config, "AIMBOT", "ATTACKMETHOD", 1);
    g_disstance = configManager::readFloat(config, "AIMBOT", "DISTANCE", 300.f);


    
    hideHacker = configManager::readBoolean(config, "SYSTEM", "HIDERECORD", false);


}


// HMOOD__TG@i_8_f
- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size
{
    
}




// HMOOD__TG@i_8_f
- (void)updateIOWithTouchEvent:(UIEvent *)event
{
    UITouch *anyTouch = event.allTouches.anyObject;
    CGPoint touchLocation = [anyTouch locationInView:self.view];
    ImGuiIO &io = ImGui::GetIO();
    io.MousePos = ImVec2(touchLocation.x, touchLocation.y);
    
    BOOL hasActiveTouch = NO;
    for (UITouch *touch in event.allTouches)
    {
        if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled)
        {
            hasActiveTouch = YES;
            break;
        }
    }
    io.MouseDown[0] = hasActiveTouch;
}

// HMOOD__TG@i_8_f
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    [self updateIOWithTouchEvent:event];
}

// HMOOD__TG@i_8_f
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    [self updateIOWithTouchEvent:event];
}

// HMOOD__TG@i_8_f
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    [self updateIOWithTouchEvent:event];
}

// HMOOD__TG@i_8_f
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    [self updateIOWithTouchEvent:event];
}




typedef uintptr_t kaddr;
using namespace std;
using namespace SDK;

struct sRegion {
    uintptr_t start, end;
};
std::vector<sRegion> trapRegions;


// HMOOD__TG@i_8_f
bool isObjectInvalid(UObject *obj) {
    if (!Tools::IsPtrValid(obj)) {
        return true;
    }

    if (!Tools::IsPtrValid(obj->ClassPrivate)) {
        return true;
    }

    if (obj->InternalIndex <= 0) {
        return true;
    }

    if (obj->NamePrivate.ComparisonIndex <= 0) {
        return true;
    }

    if ((uintptr_t)(obj) % sizeof(uintptr_t) != 0x0 && (uintptr_t)(obj) % sizeof(uintptr_t) != 0x4) {
        return true;
    }

    if (std::any_of(trapRegions.begin(), trapRegions.end(), [obj](sRegion region) { return ((uintptr_t) obj) >= region.start && ((uintptr_t) obj) <= region.end; }) ||
        std::any_of(trapRegions.begin(), trapRegions.end(), [obj](sRegion region) { return ((uintptr_t) obj->ClassPrivate) >= region.start && ((uintptr_t) obj->ClassPrivate) <= region.end; })) {
        return true;
    }

    return false;
}

// HMOOD__TG@i_8_f
kaddr getRealOffset(kaddr offset){
    return (unsigned long)Get_module_base()+offset;
}

long obbbbl() {  
    NSDictionary *infoDictionary = [[NSBundle mainBundle] infoDictionary];
    NSString *BundID = [infoDictionary objectForKey:@"CFBundleIdentifier"];
  if([BundID containsString:@"com.tencent.ig"]){
      return getRealOffset(0x10AEEA7E8);  
  }
  if([BundID containsString:@"kr"]){
      return getRealOffset(0x10A566580);  
  }
  if([BundID containsString:@"rekoo"]){
      return getRealOffset(0x10AF7CE68);  
  }
  if([BundID containsString:@"vn.vng.pubgmobile"]){  
      return getRealOffset(0x10AAAC2E8);
  }
  if([BundID containsString:@"imobile"]){
      return getRealOffset(0x1098bac80);
  }
       return false;
   };
UWorld *GEWorld;
int GWorldNum = 0;
TUObjectArray gobjects;
// HMOOD__TG@i_8_f
UWorld *GetFullWorld() 
{ 
    // Временно отключаем быстрый поиск GWorld через смещения —
    // они не подходят к VNG 4.7.0 и возвращают мусор.
    // Оставляем только перебор объектов (медленно, но безопасно).

    if(GWorldNum == 0) {
        gobjects = UObject::GUObjectArray->ObjObjects;
        for (int i = 0; i < gobjects.Num(); i++) {
            if (auto obj = gobjects.GetByIndex(i)) {
                if(obj->IsA(UEngine::StaticClass())) {
                    auto GEngine = (UEngine *) obj;
                    if(GEngine) {
                        tslFont = GEngine->MediumFont;
                        robotoTinyFont = GEngine->MediumFont;
                        robotoFont = GEngine->MediumFont;
                        auto ViewPort = GEngine->GameViewport;
                        if (ViewPort) {
                            GEWorld = ViewPort->World;
                            GWorldNum = i;
                            NSLog(@"[HMOOD] GWorld найден через перебор, index=%d, ptr=%p", i, (void*)GEWorld);
                            return ViewPort->World;
                        }
                    }
                }
            }
        }
    } else {
        auto GEngine = (UEngine *) (gobjects.GetByIndex(GWorldNum));
        if(GEngine) {
            auto ViewPort = GEngine->GameViewport;
            if(ViewPort) {
                GEWorld = ViewPort->World;
                return ViewPort->World;
            }
        }
    }
    return 0;
}

// HMOOD__TG@i_8_f
TNameEntryArray *GetGNames() {  
   NSDictionary *infoDictionary = [[NSBundle mainBundle] infoDictionary];
        NSString *BundID = [infoDictionary objectForKey:@"CFBundleIdentifier"];
      if([BundID containsString:@"ig"]){
          return ((TNameEntryArray *(*)()) ((unsigned long)Get_module_base() +0x105487F70))();  
      }
      if([BundID containsString:@"kr"]){
          return ((TNameEntryArray *(*)()) ((unsigned long)Get_module_base()+0x104D9FA14))();  
      }
      if([BundID containsString:@"rekoo"]){
          return ((TNameEntryArray *(*)()) ((unsigned long)Get_module_base()+0x10553879C))();  
      }
      if([BundID containsString:@"vn"]){
          return ((TNameEntryArray *(*)()) ((unsigned long)Get_module_base()+0x105231F04))();  
      }
      if([BundID containsString:@"imobile"]){
          return ((TNameEntryArray *(*)()) ((unsigned long)Get_module_base()+0x10454d2a4))();
      }
        return 0;
    }




// HMOOD__TG@i_8_f
std::vector<AActor *> getActorsSafe(UWorld* World) 
{ 
    if (!World) return {}; 
    ULevel* PersistentLevel = World->PersistentLevel; 
    if (!PersistentLevel) return 
{};
NSDictionary *infoDictionary = [[NSBundle mainBundle] infoDictionary];
NSString *BundID = [infoDictionary objectForKey:@"CFBundleIdentifier"];

uintptr_t decryptOffset = 0;
if([BundID containsString:@"com.tencent.ig"]){
    decryptOffset = 0x106800304; 
} else if([BundID containsString:@"vn.vng.pubgmobile"] || [BundID containsString:@"vn"]){
    decryptOffset = 0x1065AA240; 
}

TArray<AActor*>* decryptedActors = nullptr;

if (decryptOffset != 0) {
    typedef TArray<AActor*>* (*ActorArrayDecrypt_t)(uintptr_t);
    ActorArrayDecrypt_t decryptFunc = (ActorArrayDecrypt_t)((uintptr_t)Get_module_base() + decryptOffset);
    
    uintptr_t encryptedArrayPtr = *(uintptr_t*)((uintptr_t)PersistentLevel + 0xa0);
    decryptedActors = decryptFunc(encryptedArrayPtr);
} else {
    decryptedActors = (TArray<AActor*>*)((uintptr_t)PersistentLevel + 0xa0);
}

if (!decryptedActors) return {};

const TArray<AActor *>& Actors = *decryptedActors;
std::vector<AActor *> ValidActors;
ValidActors.reserve(Actors.Num());

for (int i = 0; i < Actors.Num(); i++) {
    auto* Actor = Actors[i];
    if (!isObjectInvalid(Actor) && !Actor->IsChildActor()) {
        ValidActors.push_back(Actor);
    }
}
return ValidActors;
}


// HMOOD__TG@i_8_f
FVector GetBoneLocationByName(ASTExtraPlayerCharacter *Actor, const char *BoneName) {
    return Actor->GetBonePos(BoneName, FVector());
}
// HMOOD__TG@i_8_f
bool WriteAddr(void *addr, void *buffer, size_t length) {
    unsigned long page_size = sysconf(_SC_PAGESIZE);
    unsigned long size = page_size * sizeof(kaddr);
    return mprotect((void *) ((kaddr) addr - ((kaddr) addr % page_size) - page_size), (size_t) size, PROT_EXEC | PROT_READ | PROT_WRITE) == 0 && memcpy(addr, buffer, length) != 0;
}


class Rect2 {
public:
    float x;
    float y;
    float width;
    float height;

    Rect2() {
        this->x = 0;
        this->y = 0;
        this->width = 0;
        this->height = 0;
    }

    Rect2(float x, float y, float width, float height) {
        this->x = x;
        this->y = y;
        this->width = width;
        this->height = height;
    }

    bool operator==(const Rect2 &src) const {
        return (src.x == this->x && src.y == this->y && src.height == this->height &&
                src.width == this->width);
    }

    bool operator!=(const Rect2 &src) const {
        return (src.x != this->x && src.y != this->y && src.height != this->height &&
                src.width != this->width);
    }
};
struct FLinearColor visCol;
ASTExtraPlayerCharacter *g_LocalPlayer;
ASTExtraPlayerController *g_PlayerController;
#define COLOR_BLACK FLinearColor(0, 0, 0, 1.f)
#define COLOR_WHITE FLinearColor(1.f, 1.f, 1.f, 1.f)
#define COLOR_RED   FLinearColor(1.f, 0, 0, 1.f)
#define COLOR_LIME  FLinearColor(0, 1.f, 0, 1.f)
#define COLOR_BLUE  FLinearColor(0, 0, 1.f, 1.f)
#define COLOR_CAR   FLinearColor(1.f, 0.5f, 1.f, 1.f)
#define GREEN       FLinearColor(0 / 255.f, 153 / 255.f, 0 / 255.f, 1.f)
#define ABU         FLinearColor(0 / 255.f, 204 / 255.f, 204 / 255.f, 1.f)
#define COLOR_GREEN FLinearColor(0, 0.5f, 0, 1.f)
#define COLOR_PLAYER FLinearColor(1.000f, 0.620f, 0.150f, 1.000f)
#define COLOR_YELLOW FLinearColor(1.000f, 1.000f, 0.000f, 1.000f)
#define 黑色 FLinearColor(0, 0, 0, 1.f)
#define 白色 FLinearColor(1.f, 1.f, 1.f, 1.f)
 
#define 灰色  FLinearColor(0, 1.f, 0, 1.f)
 
 
#define 红色 FLinearColor(1.f, 0, 0, 0.7f)
#define 绿色 FLinearColor(0, 0.5f, 0, 1.f)
 
 
#define 黄色 FLinearColor(1.00f, 1.00f, 0.0f, 1.0f) 
#define 青色 FLinearColor(0.0f, 1.00f, 1.00f, 1.0f) 
#define 橄榄绿 FLinearColor(0.5f, 0.5f, 0.0f, 1.0f) 
#define 棕色 FLinearColor(0.6f, 0.3f, 0.1f, 1.0f) 
#define 紫色 FLinearColor(0.894f, 0.0f, 0.671f, 1.0f) 
#define 橙色 FLinearColor(1.00f, 0.45f, 0.0f, 1.0f) 
#define 粉色 FLinearColor(1.00f, 0.39f, 0.78f, 1.0f) 
#define 蓝色 FLinearColor(0, 2, 2.f, 0.f) 
 
UGameplayStatics* iosde = (UGameplayStatics*)UGameplayStatics::StaticClass();

//#define W2S(w, s) iosde->ProjectWorldToScreen(localPlayerController, w, true, s)


// HMOOD__TG@i_8_f
FVector2D WorldToRadar(float Yaw, FVector Origin, FVector LocalOrigin, float PosX, float PosY,
                       FVector Size, bool & outbuff)
{
    bool flag = false;
    double num = (double)Yaw;
    double num2 = num * 0.017453292519943295;
    float num3 = (float)std::cos(num2);
    float num4 = (float)std::sin(num2);
    float num5 = Origin.X - LocalOrigin.X;
    float num6 = Origin.Y - LocalOrigin.Y;
    FVector2D vector;
    vector.X = (num6 * num3 - num5 * num4) / 150.f;
    vector.Y = (num5 * num3 + num6 * num4) / 150.f;
    FVector2D vector2;
    vector2.X = vector.X + PosX + Size.X / 2.f;
    vector2.Y = -vector.Y + PosY + Size.Y / 2.f;
    bool flag2 = vector2.X > PosX + Size.X;
    if (flag2)
    {
        vector2.X = PosX + Size.X;
    }
    else
    {
        bool flag3 = vector2.X < PosX;
        if (flag3)
        {
            vector2.X = PosX;
        }
    }
    bool flag4 = vector2.Y > PosY + Size.Y;
    if (flag4)
    {
        vector2.Y = PosY + Size.Y;
    }
    else
    {
        bool flag5 = vector2.Y < PosY;
        if (flag5)
        {
            vector2.Y = PosY;
        }
    }
    bool flag6 = vector2.Y == PosY || vector2.X == PosX;
    if (flag6)
    {
        flag = true;
    }
    outbuff = flag;
    return vector2;
}

// HMOOD__TG@i_8_f
FVector2D rotateCoord(float angle, FVector2D coord) {
    float s = sin(angle * M_PI / 180);
    float c = cos(angle * M_PI / 180);
    
    return {coord.X * c + coord.Y * s, -coord.X * s + coord.Y * c};
}

// HMOOD__TG@i_8_f
float DegreeToRadian(float degree){

    return degree * (M_PI / 180);
}


 


 
// HMOOD__TG@i_8_f
void DrawFilledRectangle(AHUD *HUD, FVector2D Pos, float Width, float Height, FLinearColor Color) {
    HUD->DrawRect(Color, Pos.X, Pos.Y, Width, Height);
}

 
// HMOOD__TG@i_8_f
void DrawLine(AHUD *HUD, FVector2D posFrom, FVector2D posTo, float Thickness, FLinearColor Color) {
    HUD->DrawLine(posFrom.X, posFrom.Y, posTo.X, posTo.Y, Color, Thickness);
}


 
#define TSL_FONT_DEFAULT_SIZE 26
static UFont *robotoFont = 0, *robotoTinyFont = 0,*tslFont = 0;
 

 

 


 


 
// HMOOD__TG@i_8_f
void DrawCircle(AHUD *HUD, int x, int y, int radius, int numsides, FLinearColor OutlineColor){
    float Step = M_PI * 2.0 / numsides;
    int Count = 0;
    FVector2D V[128];
    for (float a = 0; a < M_PI * 2.0; a += Step)
    {
        float X1 = radius * cos(a) + x;
        float Y1 = radius * sin(a) + y;
        float X2 = radius * cos(a + Step) + x;
        float Y2 = radius * sin(a + Step) + y;
        V[Count].X = X1;
        V[Count].Y = Y1;
        V[Count + 1].X = X2;
        V[Count + 1].Y = Y2;
        HUD->Canvas->K2_DrawLine(FVector2D({ V[Count].X, V[Count].Y }), FVector2D({ X2, Y2 }), 1.f, OutlineColor);
    }
}
// HMOOD__TG@i_8_f
void DrawCircle(UCanvas *Canvas, int x, int y, int radius, int numsides, FLinearColor OutlineColor){
    float Step = M_PI * 2.0 / numsides;
    int Count = 0;
    FVector2D V[128];
    for (float a = 0; a < M_PI * 2.0; a += Step)
    {
        float X1 = radius * cos(a) + x;
        float Y1 = radius * sin(a) + y;
        float X2 = radius * cos(a + Step) + x;
        float Y2 = radius * sin(a + Step) + y;
        V[Count].X = X1;
        V[Count].Y = Y1;
        V[Count + 1].X = X2;
        V[Count + 1].Y = Y2;
        Canvas->K2_DrawLine(FVector2D({ V[Count].X, V[Count].Y }), FVector2D({ X2, Y2 }), 1.f, OutlineColor);
    }
}


 
// HMOOD__TG@i_8_f
void *LoadFont() {
    while (!robotoFont || !robotoTinyFont || !tslFont) {
        tslFont = UObject::FindObject<UFont>("Font TSLFont.TSLFont");
        robotoFont = UObject::FindObject<UFont>("Font Roboto.Roboto");
        robotoTinyFont = UObject::FindObject<UFont>("Font RobotoTiny.RobotoTiny");
        sleep(1);
    }
    return 0;
}


// HMOOD__TG@i_8_f
bool _read(kaddr addr, void *buffer, int len)
{
    if (!IsValidAddress(addr)) return false;
    vm_size_t size = 0;
    kern_return_t error = vm_read_overwrite(mach_task_self(), (vm_address_t)addr, len, (vm_address_t)buffer, &size);
    if(error != KERN_SUCCESS || size != len)
    {
        return false;
    }
    return true;
}


 


#define W2S(w, s) UGameplayStatics::ProjectWorldToScreen(g_PlayerController, w, false, s)
 
// HMOOD__TG@i_8_f
FVector WorldToRadar(float Yaw, FVector Origin, FVector LocalOrigin, float PosX, float PosY, Vector3 Size, bool &outbuff) {
 bool flag = false;
 double num = (double)Yaw;
 double num2 = num * 0.017453292519943295;
 float num3 = (float)std::cos(num2);
 float num4 = (float)std::sin(num2);
 float num5 = Origin.X - LocalOrigin.X;
 float num6 = Origin.Y - LocalOrigin.Y;
 struct FVector Xector;
 Xector.X = (num6 * num3 - num5 * num4) / 150.f;
 Xector.Y = (num5 * num3 + num6 * num4) / 150.f;
 struct FVector Xector2;
 Xector2.X = Xector.X + PosX + Size.X / 2.f;
 Xector2.Y = -Xector.Y + PosY + Size.Y / 2.f;
 bool flag2 = Xector2.X > PosX + Size.X;
 if (flag2) {
  Xector2.X = PosX + Size.X;
 }else{
  bool flag3 = Xector2.X < PosX;
  if (flag3) {
   Xector2.X = PosX;
  }
 }
 bool flag4 = Xector2.Y > PosY + Size.Y;
 if (flag4) {
  Xector2.Y = PosY + Size.Y;
 }else{
  bool flag5 = Xector2.Y < PosY;
  if (flag5){
   Xector2.Y = PosY;
  }
 }
 bool flag6 = Xector2.Y == PosY || Xector2.X == PosX;
 if (flag6){
  flag = true;
 }
 outbuff = flag;
 return Xector2;
}


void (*orig_Broadcast)(ASTExtraPlayerController* thiz, FFatalDamageParameter* FatalDamageParameter);

// HMOOD__TG@i_8_f
void hk_Broadcast(ASTExtraPlayerController* thiz, FFatalDamageParameter* FatalDamageParameter)
{
    if (!thiz || !FatalDamageParameter)
        return orig_Broadcast(thiz, FatalDamageParameter);

    if (!g_PlayerController)
        return orig_Broadcast(thiz, FatalDamageParameter);

    if (!g_LocalPlayer)
        return orig_Broadcast(thiz, FatalDamageParameter);

    if (g_PlayerController->PlayerKey == 0)
        return orig_Broadcast(thiz, FatalDamageParameter);


if (hideNameKillMsg && g_PlayerController->PlayerKey == FatalDamageParameter->CauserKey) {
        static uint16_t hideBuf[] = { '?','?','?', 0 };
        struct FStr16 { uint16_t *D; int32_t C; int32_t M; };
        FStr16 *r;
        r = reinterpret_cast<FStr16*>(&FatalDamageParameter->String.causerName);
        r->D = hideBuf; r->C = r->M = 4;
        r = reinterpret_cast<FStr16*>(&FatalDamageParameter->String.FuzzyCauserName);
        r->D = hideBuf; r->C = r->M = 4;
        r = reinterpret_cast<FStr16*>(&FatalDamageParameter->String.RealKillerName);
        r->D = hideBuf; r->C = r->M = 4;
    }

    return orig_Broadcast(thiz, FatalDamageParameter);
}


int glWidth, glHeight;

// ============================================================================
//  HMOOD__TG@i_8_f
//  AIM VISIBLE  -  наводка и выстрел только в реально видимую часть тела.
//
//  Раньше аим брал одну фиксированную кость (Head / spine_03 / pelvis) и
//  вообще не смотрел, торчит она из-за укрытия или нет. Отсюда наводка
//  уходила в стену, а silent aim отправлял пулю в бетон.
//
//  Здесь каждая кость проверяется отдельно тем же способом, что и скелетный
//  visible check: луч идёт от точки у поверхности кости к камере игрока.
//  Дополнительно щупаются точки вбок/вверх-вниз по толщине конечности - так
//  ловится рука, плечо или голова, торчащие из-за угла. Возвращается именно
//  видимая точка у поверхности, поэтому пуля летит в тело, а не в укрытие.
// ============================================================================

bool AimVisibleCheck = true;   // мастер-выключатель: целиться только в видимые кости
bool AimOnlyVisible   = true;  // нет ни одной видимой кости - цель не берём совсем
bool AimNoWallShot    = true;  // не подменять выстрел, если упреждение уводит за стену

namespace AimVis {

constexpr int kCount = 17;

const char* const kBoneNames[kCount] = {
    "Head", "neck_01", "spine_03", "spine_01", "pelvis",
    "upperarm_r", "lowerarm_r", "hand_r",
    "upperarm_l", "lowerarm_l", "hand_l",
    "thigh_r", "calf_r", "foot_r",
    "thigh_l", "calf_l", "foot_l"
};

// «толщина» кости в сантиметрах
const float kRadius[kCount] = {
    7.f, 5.f, 6.f, 6.f, 8.f,
    4.f, 3.5f, 3.f,
    4.f, 3.5f, 3.f,
    6.f, 5.f, 3.f,
    6.f, 5.f, 3.f
};

// чем меньше число, тем охотнее целимся в эту кость
const int kPriority[kCount] = {
    0, 1, 2, 3, 4,
    8, 10, 12, 9, 11, 13,
    15, 17, 19, 16, 18, 20
};

const int kLinks[][2] = {
    {1,2}, {2,3}, {3,4},
    {1,5}, {5,6}, {6,7},
    {1,8}, {8,9}, {9,10},
    {4,11}, {11,12}, {12,13},
    {4,14}, {14,15}, {15,16}
};
constexpr int kLinkCount = 15;

struct Entry {
    bool    vis[kCount]   = {};
    bool    have[kCount]  = {};
    FVector point[kCount] = {};
    double  stamp[kCount] = {};
    int     visibleCount  = 0;
    bool    any           = false;
    bool    primed        = false;
    double  lastUpdate    = 0.0;
    double  lastSeen      = 0.0;
};

static std::unordered_map<ASTExtraPlayerCharacter*, Entry> gCache;
static double gNow        = 0.0;
static double gRefresh    = 0.07;
static double gLastPrune  = 0.0;
static int    gBudget     = 0;

// HMOOD__TG@i_8_f
static inline FVector CrossVec(const FVector& a, const FVector& b) {
    return FVector{a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X};
}

// Луч от точки к камере. Та же схема, что в скелетном visible check,
// который на глаз работает правильно.
// HMOOD__TG@i_8_f
static inline bool PointVisible(const FVector& point, bool useBudget) {
    if (!g_PlayerController || !g_PlayerController->PlayerCameraManager) return false;
    if (useBudget) {
        if (gBudget <= 0) return false;
        --gBudget;
    }
    FVector from = point;   // в SDK аргумент может быть неконстантной ссылкой
    return g_PlayerController->LineOfSightTo(g_PlayerController->PlayerCameraManager, from, true);
}

// точка чуть в стороне от кости по направлению к камере: луч не должен
// начинаться внутри собственного меша цели
static inline FVector SurfacePoint(const FVector& bone, const FVector& eye, float radius) {
    const float tx = eye.X - bone.X, ty = eye.Y - bone.Y, tz = eye.Z - bone.Z;
    const float len = sqrtf(tx * tx + ty * ty + tz * tz);
    if (len < 20.f) return bone;
    const float k = (radius * 1.5f + 4.f) / len;
    return FVector{bone.X + tx * k, bone.Y + ty * k, bone.Z + tz * k};
}

static void Update(ASTExtraPlayerCharacter* p, const FVector& eye, Entry& e) {
    FVector pts[kCount];

    // 1) каждая кость отдельно: точка у поверхности -> камера
    for (int i = 0; i < kCount; ++i) {
        pts[i]   = p->GetBonePos(kBoneNames[i], FVector());
        e.have[i] = (pts[i].X || pts[i].Y || pts[i].Z);
        if (!e.have[i]) { e.vis[i] = false; continue; }
        if (gBudget <= 0) continue;          // бюджет кончился - держим прошлое состояние

        const FVector probe = SurfacePoint(pts[i], eye, kRadius[i]);
        if (PointVisible(probe, true)) {
            e.vis[i]   = true;
            e.point[i] = probe;
        } else if (PointVisible(pts[i], true)) {
            e.vis[i]   = true;
            e.point[i] = pts[i];
        } else {
            e.vis[i] = false;
        }
        if (e.vis[i]) e.stamp[i] = gNow;
    }

    // 2) пограничные кости: сосед виден, а сама кость нет - рука / плечо /
    //    голова, торчащие из-за укрытия. Щупаем вбок и вверх-вниз.
    for (int i = 0; i < kCount; ++i) {
        if (!e.have[i] || e.vis[i]) continue;
        if (gBudget < 24) break;

        bool edge = false;
        for (int l = 0; l < kLinkCount; ++l) {
            const int a = kLinks[l][0], b = kLinks[l][1];
            if ((a == i && e.vis[b]) || (b == i && e.vis[a])) { edge = true; break; }
        }
        if (!edge) continue;

        const float vx = eye.X - pts[i].X, vy = eye.Y - pts[i].Y, vz = eye.Z - pts[i].Z;
        FVector side = CrossVec(FVector{vx, vy, vz}, FVector{0.f, 0.f, 1.f});
        const float sl = sqrtf(side.X * side.X + side.Y * side.Y + side.Z * side.Z);
        if (sl < .01f) continue;

        const float r = kRadius[i] * 1.6f + 3.f;
        side = FVector{side.X / sl * r, side.Y / sl * r, side.Z / sl * r};

        const FVector probes[4] = {
            FVector{pts[i].X + side.X, pts[i].Y + side.Y, pts[i].Z + side.Z},
            FVector{pts[i].X - side.X, pts[i].Y - side.Y, pts[i].Z - side.Z},
            FVector{pts[i].X, pts[i].Y, pts[i].Z + r},
            FVector{pts[i].X, pts[i].Y, pts[i].Z - r}
        };
        for (int k = 0; k < 4; ++k) {
            if (gBudget <= 0) break;
            if (PointVisible(probes[k], true)) {
                e.vis[i]   = true;
                e.point[i] = probes[k];
                e.stamp[i] = gNow;
                break;
            }
        }
    }

    int count = 0;
    for (int i = 0; i < kCount; ++i) {
        // короткий hold 50 мс, чтобы кость не мигала между кадрами
        const bool on = e.vis[i] || (e.stamp[i] > 0.0 && gNow - e.stamp[i] < 0.05);
        e.vis[i] = on;
        if (on) ++count;
    }
    e.visibleCount = count;
    e.any = count > 0;
}

void BeginFrame(double now, int budget) {
    gNow   = now;
    gBudget = budget;
    gRefresh = 0.06 + 0.004 * (double)gCache.size();
    if (gRefresh > 0.16) gRefresh = 0.16;
    if (now - gLastPrune > 3.0) {
        gLastPrune = now;
        for (auto it = gCache.begin(); it != gCache.end();) {
            if (now - it->second.lastSeen > 3.5) it = gCache.erase(it);
            else ++it;
        }
    }
}

static Entry* Evaluate(ASTExtraPlayerCharacter* p, const FVector& eye) {
    if (!p) return nullptr;
    Entry& e = gCache[p];
    e.lastSeen = gNow;

    const bool need = !e.primed || (gNow - e.lastUpdate >= gRefresh);
    if (need) {
        const int saved = gBudget;
        if (gBudget < 110) gBudget = 110;   // вне кадра рендера даём локальный бюджет
        e.lastUpdate = gNow;
        e.primed     = true;
        Update(p, eye, e);
        if (saved < 110) gBudget = 0;
    }
    return &e;
}

static inline int PreferToBone(int prefer) {
    switch (prefer) {
        case 0:  return 0;    // Head
        case 1:  return 1;    // Neck
        case 2:  return 2;    // Body (spine_03)
        case 3:  return 4;    // Pelvis
        default: return -1;   // Auto
    }
}

// Кость напрямую, без трассировок: нужна, когда видимость не проверяем
// (Aim Visible Check выключен) или когда бить по скрытой цели всё же разрешено.
bool RawPoint(ASTExtraPlayerCharacter* p, int prefer, FVector* out) {
    if (!p || !out) return false;
    int idx = PreferToBone(prefer);
    if (idx < 0) {
        int best = -1, bestScore = 1 << 20;
        for (int i = 0; i < kCount; ++i) {
            const FVector b = p->GetBonePos(kBoneNames[i], FVector());
            if (!(b.X || b.Y || b.Z)) continue;
            if (kPriority[i] < bestScore) { bestScore = kPriority[i]; best = i; }
        }
        if (best < 0) return false;
        idx = best;
    }
    const FVector bone = p->GetBonePos(kBoneNames[idx], FVector());
    if (!(bone.X || bone.Y || bone.Z)) return false;
    *out = bone;
    return true;
}

// Возвращает видимую точку на теле. prefer - индекс из меню (Aim Target).
bool BestPoint(ASTExtraPlayerCharacter* p, const FVector& eye, int prefer, FVector* out) {
    if (!p || !out) return false;
    *out = FVector{0.f, 0.f, 0.f};

    if (!AimVisibleCheck) {
        int idx = PreferToBone(prefer);
        if (idx < 0) idx = 0;
        const FVector b = p->GetBonePos(kBoneNames[idx], FVector());
        if (!(b.X || b.Y || b.Z)) return false;
        *out = b;
        return true;
    }

    Entry* e = Evaluate(p, eye);
    if (!e || !e->any) return false;

    const int chosen = PreferToBone(prefer);
    if (chosen >= 0 && e->vis[chosen] && (e->point[chosen].X || e->point[chosen].Y || e->point[chosen].Z)) {
        *out = e->point[chosen];
        return true;
    }

    int best = -1, bestScore = 1 << 20;
    for (int i = 0; i < kCount; ++i) {
        if (!e->vis[i]) continue;
        if (!(e->point[i].X || e->point[i].Y || e->point[i].Z)) continue;
        int score = kPriority[i];
        if (chosen >= 0) {
            // то, что ближе к выбранной части тела, предпочтительнее
            const int d = (i == chosen) ? 0 : abs(kPriority[i] - kPriority[chosen]);
            score = d;
        }
        if (score < bestScore) { bestScore = score; best = i; }
    }
    if (best < 0) return false;
    *out = e->point[best];
    return true;
}

// Разовая проверка точки (для упреждения) - без общего бюджета кадра
bool VisibleNow(const FVector& point) {
    if (!AimVisibleCheck || !AimNoWallShot) return true;
    const int saved = gBudget;
    gBudget = 2;
    const bool v = PointVisible(point, true);
    gBudget = saved;
    return v;
}

// Упреждение уводит точку за стену - откатываемся назад, к видимой части тела
FVector ClampPrediction(const FVector& base, const FVector& predicted) {
    if (!AimVisibleCheck || !AimNoWallShot) return predicted;
    if (VisibleNow(predicted)) return predicted;

    FVector mid{
        predicted.X + (base.X - predicted.X) * 0.5f,
        predicted.Y + (base.Y - predicted.Y) * 0.5f,
        predicted.Z + (base.Z - predicted.Z) * 0.5f
    };
    if (VisibleNow(mid)) return mid;
    return base;
}

}  // namespace AimVis

// HMOOD__TG@i_8_f
static FVector AimEye(ASTExtraPlayerController* controller) {
    if (controller && controller->PlayerCameraManager)
        return controller->PlayerCameraManager->CameraCache.POV.Location;
    if (g_LocalPlayer) {
        FVector h = g_LocalPlayer->GetBonePos("Head", FVector());
        h.Z += 10.f;
        return h;
    }
    return FVector{0.f, 0.f, 0.f};
}

static FVector GetBestBonePosVisible(ASTExtraPlayerCharacter* P, APlayerController* PC, const FVector& viewLoc);

// Точка прицеливания: только видимая часть тела
// HMOOD__TG@i_8_f
static bool AimVisiblePoint(ASTExtraPlayerCharacter* player, ASTExtraPlayerController* controller, FVector* out) {
    if (!player || !player->Mesh || !out) return false;
    const FVector eye = AimEye(controller);
    const int prefer = Settings::Aimbot::Options::Aimpositon;
    if (AimVis::BestPoint(player, eye, prefer, out)) return true;
    // ни одной видимой кости: если пользователь снял "Skip enemies fully behind cover",
    // берём кость напрямую (иначе аим/сила-аим молча не работали по скрытой цели)
    if (AimVisibleCheck && !AimOnlyVisible) {
        if (AimVis::RawPoint(player, prefer, out)) return true;
    }
    if (!AimVisibleCheck) {
        const FVector f = GetBestBonePosVisible(player, controller, eye);
        if (f.X || f.Y || f.Z) { *out = f; return true; }
    }
    return false;
}

// HMOOD__TG@i_8_f
ASTExtraPlayerCharacter* GetTargetByCrossDist() {
    auto* player = g_LocalPlayer;
    auto* controller = g_PlayerController;
    if (!IsLogin || !player || !controller || !player->RootComponent || glWidth <= 0 || glHeight <= 0)
        return nullptr;
    const float displayWidth = aimDisplayWidth.load(std::memory_order_relaxed);
    const float displayHeight = aimDisplayHeight.load(std::memory_order_relaxed);
    if (displayWidth <= 0.f || displayHeight <= 0.f || !std::isfinite(Cross) || Cross <= 0.f)
        return nullptr;
    int viewportWidth = 0, viewportHeight = 0;
    controller->GetViewportSize(&viewportWidth, &viewportHeight);
    if (viewportWidth <= 0 || viewportHeight <= 0) return nullptr;
    const float scaleX = displayWidth / viewportWidth, scaleY = displayHeight / viewportHeight;
    const float centerX = displayWidth * .5f, centerY = displayHeight * .5f;
    float nearest = Cross * Cross;
    ASTExtraPlayerCharacter* result = nullptr;
    std::vector<ASTExtraPlayerCharacter*> players;
    GetAllActors(players);
    for (auto* candidate : players) {
        if (!candidate || candidate == player || candidate->PlayerKey == player->PlayerKey ||
            candidate->TeamID == player->TeamID || candidate->bDead || candidate->bHidden ||
            !candidate->Mesh || !candidate->RootComponent)
            continue;
        if (Settings::Aimbot::Options::AimKnocked && candidate->Health <= 0.f)
            continue;
        if (Settings::Aimbot::Options::Highprecisiontracking && (candidate->bEnsure || candidate->bIsAI))
            continue;
        const float distance = player->GetDistanceTo(candidate) / 100.f;
        if (!std::isfinite(distance) || distance > AimMaxDistance)
            continue;
        const FVector eye = AimEye(controller);
        FVector point{};
        {
            const int prefer = Settings::Aimbot::Options::Aimpositon;
            if (!AimVis::BestPoint(candidate, eye, prefer, &point)) {
                // всё тело за укрытием: либо цель не берём (по умолчанию),
                // либо, если пользователь разрешил, берём кость напрямую
                if (AimVisibleCheck && AimOnlyVisible) continue;
                if (!AimVis::RawPoint(candidate, prefer, &point)) continue;
            }
        }
        if (!(point.X || point.Y || point.Z)) continue;
        float metric = distance * distance;
        {
            FVector2D screen;
            if (!UGameplayStatics::ProjectWorldToScreen(controller, point, false, &screen)) continue;
            const float x = screen.X * scaleX, y = screen.Y * scaleY;
            if (!std::isfinite(x) || !std::isfinite(y) || x < 0.f || x > displayWidth || y < 0.f || y > displayHeight)
                continue;
            const float dx = x - centerX, dy = y - centerY;
            metric = dx * dx + dy * dy;
            if (metric > Cross * Cross) continue;
        }
        if (metric <= nearest) {
            nearest = metric;
            result = candidate;
        }
    }
    return result;
}

// HMOOD__TG@i_8_f
auto VIP_Fov_Based() -> ASTExtraPlayerCharacter* { return GetTargetByCrossDist(); }

// HMOOD__TG@i_8_f
static void UpdateAutoFire(ASTExtraPlayerCharacter* player, ASTExtraPlayerController* controller) {
    static uintptr_t previousController = 0;
    static bool pressed = false;
    const uintptr_t identity = (uintptr_t)controller;
    if (previousController != identity) { pressed = false; previousController = identity; }
    bool fire = IsLogin && Settings::Aimbot::Tick && 自动开火 && player && controller &&
                player->RootComponent && !player->bDead;
    if (fire) {
        auto* manager = player->WeaponManagerComponent;
        fire = manager && manager->CurrentWeaponReplicated;
        if (fire) {
            const int slot = (int)manager->GetCurrentUsingPropSlot().GetValue();
            fire = slot >= 1 && slot <= 3 &&
                   manager->CurrentWeaponReplicated->IsA(ASTExtraShootWeapon::StaticClass());
        }
        const int trigger = Settings::Aimbot::TriggerMode.load(std::memory_order_relaxed);
        if ((trigger == 1 || trigger == 2) && !player->bIsGunADS) fire = false;
        if (fire) fire = GetTargetByCrossDist() != nullptr;
    }
    if (fire && !pressed) { controller->OnPressFire(); pressed = true; }
    else if (!fire && pressed) {
        if (controller) controller->OnReleaseFire();
        pressed = false;
    }
}


static inline float Dot3(const FVector& a, const FVector& b){ return a.X*b.X + a.Y*b.Y + a.Z*b.Z; }
// HMOOD__TG@i_8_f
static inline float Len (const FVector& v){ return sqrtf(v.X*v.X + v.Y*v.Y + v.Z*v.Z); }
// HMOOD__TG@i_8_f
static inline float DegToRad(float d){ return d * 0.017453292519943295f; }  



// HMOOD__TG@i_8_f
static bool IsVisiblePoint(APlayerController* PC, AActor* Target, const FVector& from, const FVector& to) {
    if (!PC || !Target || !PC->PlayerCameraManager) return false;
    FVector p = to;
    // луч от точки на теле к камере: именно так проверяется видимость,
    // а не "от кости к телу той же цели" (так всегда true)
    return PC->LineOfSightTo(PC->PlayerCameraManager, p, true);
}

// HMOOD__TG@i_8_f
static FVector GetBestBonePosVisible(ASTExtraPlayerCharacter* P, APlayerController* PC, const FVector& viewLoc){
    if (!P) return FVector{0,0,0};

     
    static const char* bones[] = {
        "Head","neck_01","spine_03","spine_02",
        "hand_r","hand_l","lowerarm_r","lowerarm_l","upperarm_r","upperarm_l",
        "foot_r","foot_l","calf_r","calf_l","thigh_r","thigh_l",
        "spine_01","pelvis"
    };

    FVector fallback{0,0,0};
    for (int i=0;i<(int)(sizeof(bones)/sizeof(bones[0])); ++i) {
        FVector p = P->GetBonePos(bones[i], {});
        if (!(p.X||p.Y||p.Z)) continue;
        if (IsVisiblePoint(PC, (AActor*)P, viewLoc, p)) {
            return p;  
        }
        if (!(fallback.X||fallback.Y||fallback.Z)) fallback = p;
    }
    if (fallback.X||fallback.Y||fallback.Z) return fallback;
    FVector h = P->GetBonePos("Head", {}); if (h.X||h.Y||h.Z) return h;
    return P->GetBonePos("pelvis", {});
}

 
// HMOOD__TG@i_8_f
void (*orig_shoot_event)(USTExtraShootWeaponComponent *thiz, FVector start, FRotator rot, void *unk1, int unk2) = 0;
// HMOOD__TG@i_8_f
const char *GetVehicleName(ASTExtraVehicleBase *Vehicle)
{
switch (Vehicle->VehicleShapeType)
{
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Motorbike:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Motorbike_SideCart:
return "Motorbike";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Dacia:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_HeavyDacia:
return "Dacia";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_MiniBus:
return "Mini Bus";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_PickUp:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_PickUp01:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_HeavyPickup:
return "Pick Up";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Buggy:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_HeavyBuggy:
return "Buggy";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UAZ:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UAZ01:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UAZ02:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UAZ03:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_HeavyUAZ:
return "UAZ";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_PG117:
return "PG117";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Aquarail:
return "Aquarail";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Mirado:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Mirado01:
return "Mirado";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Rony:
return "Rony";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Scooter:
return "Scooter";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_SnowMobile:
return "Snow Mobile";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_TukTukTuk:
return "Tuk Tuk";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_SnowBike:
return "Snow Bike";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Surfboard:
return "Surf Board";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Snowboard:
return "Snow Board";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Amphibious:
return "Amphibious";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_LadaNiva:
return "Lada Niva";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UAV:
return "UAV";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_MegaDrop:
return "Mega Drop";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Lamborghini:
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_Lamborghini01:
return "Lamborghini";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_GoldMirado:
return "Gold Mirado";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_BigFoot:
return "Big Foot";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_HeavyUH60:
return "UH60";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_CoupeRB:
return "CoupeRB";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_UTV:
return "UTV";
break;
case ESTExtraVehicleShapeType::ESTExtraVehicleShapeType__VST_WingMan:
return "Helicopter";
break;
default:
return "Vehicle";
break;
}
return "Vehicle";
}
// HMOOD__TG@i_8_f
static void WipeKeychain() {



    NSArray *classes = @[



        (__bridge id)kSecClassGenericPassword,



        (__bridge id)kSecClassInternetPassword,



        (__bridge id)kSecClassKey,



        (__bridge id)kSecClassCertificate,



        (__bridge id)kSecClassIdentity,



    ];



    for (id c in classes) {



        NSDictionary *q = @{



            (__bridge id)kSecClass : c,



            (__bridge id)kSecAttrSynchronizable : (__bridge id)kSecAttrSynchronizableAny



        };



        SecItemDelete((__bridge CFDictionaryRef)q);



    }



}

void ResetGuestAccount() {



    static bool busy = false;



    if (busy) return;



    busy = true;







    NSFileManager *fm = NSFileManager.defaultManager;



    NSString *home = NSHomeDirectory();







    [[NSUserDefaults standardUserDefaults]



        removePersistentDomainForName:[[NSBundle mainBundle] bundleIdentifier]];



    [[NSHTTPCookieStorage sharedHTTPCookieStorage]



        removeCookiesSinceDate:[NSDate dateWithTimeIntervalSince1970:0]];



    [[NSURLCache sharedURLCache] removeAllCachedResponses];







    for (NSString *sub in @[@"Documents", @"Library", @"tmp"]) {



        NSString *p = [home stringByAppendingPathComponent:sub];



        [fm removeItemAtPath:p error:nil];



        [fm createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];



    }







    NSString *prefs = [home stringByAppendingPathComponent:@"Library/Preferences"];



    [fm createDirectoryAtPath:prefs withIntermediateDirectories:YES attributes:nil error:nil];



    for (NSString *f in [fm contentsOfDirectoryAtPath:prefs error:nil])



        if ([f hasSuffix:@".plist"])



            [fm removeItemAtPath:[prefs stringByAppendingPathComponent:f] error:nil];







    WipeKeychain();          // ключи в самом конце







    NSLog(@"[reset] done");



    exit(0);              



}

// HMOOD__TG@i_8_f
void RenderESP(AHUD *HUD, int ScreenWidth, int ScreenHeight) {
                     
    
 
ASTExtraPlayerCharacter *localPlayer = 0;
    ASTExtraPlayerController *localPlayerController = 0;
    USTExtraGameInstance *playerChar = 0;
    screenWidth = ScreenWidth;
    screenHeight = ScreenHeight;
    ASTExtraBaseCharacter *STExtraBaseCharacter = 0;
    ASTExtraCharacter *Charac = 0;
    FVerifySwitch *VerifySwitch = 0;
    FDistanceContinueHitCheck *DistanceContinueHitCheck = 0;
    FAntiCheatDetailData *AntiCheatDetailData = 0;
    UWeaponAntiCheatComp *WeaponAntiCheatComp = 0;
    AGameNetworkManager *GameNetworkManager = 0;
    UCheatManager *CheatManager = 0;
    UPlayerAntiCheatManager *PlayerAntiCheatManager = 0;
    USTExtraFloatingVehicleMovementComponent *STExtraFloatingVehicleMovementComponent = 0;
    USTExtraHelicopterVehicleMovementComponent *Helicopter = 0;
    ASTExtraShootWeapon *STExtraShootWeapon = 0;
    USceneComponent *SceneComponent = 0;
    UAntiCheatUtils *AntiCheatUtils = 0;
    UGMCheatManager *GMCheatManager = 0;
    


    UActorComponent *ActorComponent = 0;
     
    FMoveCheatAntiStrategy *MoveCheatAntiStrategy = 0;
    UAssetUserData *AssetUserData = 0;
    USTBuildSystemComponent *STBuildSystemComponent = 0;
    UDefaultAntiCheatComponent *DefaultAntiCheatComponent = 0;
     
    FClientTimeSpeedCheck *ClientTimeSpeedCheck = 0;
    FRealtimeMoveSpeedCheck *RealtimeMoveSpeedCheck = 0;
    FShovelAntiCheat *ShovelAntiCheat = 0;
        glWidth = ScreenWidth;
        glHeight = ScreenHeight;
        // бюджет трассировок аим-видимости на кадр
        AimVis::BeginFrame((double)std::chrono::duration<double>(
            std::chrono::steady_clock::now().time_since_epoch()).count(), 220);
        UCanvas *Canvas = HUD->Canvas;
        if (Canvas && IsLogin) {

            static bool loadFont = false;
        if (!loadFont && IsLogin) {
            LoadFont();
            loadFont = true;
        }

if (!tslFont)
return;



UKismetMathLibrary* UMC = (UKismetMathLibrary*)UKismetMathLibrary::StaticClass();
UGameplayStatics *gGameplayStatics = (UGameplayStatics *) UGameplayStatics::StaticClass();

            auto GWorld = GetFullWorld();


if (GWorld   && IsLogin) {
                UNetDriver *NetDriver = GWorld->NetDriver;
                if (NetDriver) {
                    UNetConnection *ServerConnection = NetDriver->ServerConnection;
                    if (ServerConnection) {
                        localPlayerController = (ASTExtraPlayerController *) ServerConnection->PlayerController;
                    }
                }


if (localPlayerController) {


std::vector<ASTExtraPlayerCharacter *> PlayerCharacter;
                    GetAllActors(PlayerCharacter);
                
                    for (auto actor = PlayerCharacter.begin();
                         actor != PlayerCharacter.end(); actor++) {
                        auto Actor = *actor;

                        if (Actor->PlayerKey ==
                            ((ASTExtraPlayerController *) localPlayerController)->PlayerKey) {
                            localPlayer = Actor;
                            break;
                        }
                    }


{
                    
                        if (localPlayer) {
                            g_LocalPlayer = localPlayer;
                            g_PlayerController = localPlayerController;
                            g_LocalController = localPlayerController;

if (Settings::Aimbot::Tick) {
                                                            ASTExtraPlayerCharacter *Target = GetTargetByCrossDist();
                                                            
                                                            if (Target && Target->RootComponent) {


bool triggerOk = false;

triggerOk = IsAimTriggerActive(localPlayer);


if (triggerOk && localPlayerController->PlayerCameraManager) {
    FVector targetAimPos{};
    const bool aimPointOk = AimVisiblePoint(Target, localPlayerController, &targetAimPos);
    const FVector aimBase = targetAimPos;
    if (!aimPointOk) targetAimPos = Target->K2_GetActorLocation();
                                                                    auto WeaponManagerComponent = localPlayer->WeaponManagerComponent;
                                                                                    if (WeaponManagerComponent)
                                                                                    {
                                                                                        auto propSlot = WeaponManagerComponent->GetCurrentUsingPropSlot();
                                                                                        if ((int)propSlot.GetValue() >= 1 && (int)propSlot.GetValue() <= 3)
                                                                                        {
                                                                                            auto CurrentWeaponReplicated = (ASTExtraShootWeapon *)WeaponManagerComponent->CurrentWeaponReplicated;
                                                                                            if (CurrentWeaponReplicated)
                                                                                            {
                                                                                                auto ShootWeaponComponent = CurrentWeaponReplicated->ShootWeaponComponent;
                                                                                                if (ShootWeaponComponent)
                                                                                                {
                                                                                                    UShootWeaponEntity *ShootWeaponEntityComponent = ShootWeaponComponent->ShootWeaponEntityComponent;
                                                                                                    
                                                                                                    if (ShootWeaponEntityComponent && ShootWeaponEntityComponent->BulletFireSpeed > 1.f && Settings::Aimbot::Options::Prediction) {
                                                                                                        ASTExtraVehicleBase *CurrentVehicle = Target->CurrentVehicle;
                                                                                                        if (CurrentVehicle) {
                                                                                                            FVector LinearVelocity = CurrentVehicle->ReplicatedMovement.LinearVelocity;
                                                                                                            float dist = g_LocalPlayer->GetDistanceTo(Target);
                                                                                                            auto timeToTravel = dist / ShootWeaponEntityComponent->BulletFireSpeed;
                                                                                                            targetAimPos = UMC->Add_VectorVector(targetAimPos, UMC->Multiply_VectorFloat(LinearVelocity, timeToTravel));
                                                                                                        } else {
                                                                                                            FVector Velocity = Target->GetVelocity();
                                                                                                            float dist = g_LocalPlayer->GetDistanceTo(Target);
                                                                                                            auto timeToTravel = dist / ShootWeaponEntityComponent->BulletFireSpeed;
                                                                                                            targetAimPos =UMC->Add_VectorVector(targetAimPos, UMC->Multiply_VectorFloat(Velocity, timeToTravel));
                                                                                                        }
                                                                                                        
                                                                                 }
                                                                                                    // упреждение не должно уводить за укрытие
if (!aimPointOk) {
    localPlayer->AddControllerYawInput(0.f);
    localPlayer->AddControllerPitchInput(0.f);
} else {
    targetAimPos = AimVis::ClampPrediction(aimBase, targetAimPos);

                                                FVector fDir = UKismetMathLibrary::Subtract_VectorVector(
    targetAimPos,
    localPlayerController->PlayerCameraManager->CameraCache.POV.Location
);

FRotator Yaptr = UKismetMathLibrary::Conv_VectorToRotator(fDir);
FRotator CpYaT = localPlayerController->PlayerCameraManager->CameraCache.POV.Rotation;

Yaptr.Yaw = std::remainder(Yaptr.Yaw - CpYaT.Yaw, 360.f);
Yaptr.Pitch -= CpYaT.Pitch;
Yaptr.Roll = 0.f;

const float maxStep = ImClamp(Settings::Aimbot::Options::MaxStepDeg, .3f, 8.f);
const float smooth = ImClamp(AimSmooth, 2.f, 30.f);
auto clampDelta = [](float v, float step) -> float {
    return v > step ? step : (v < -step ? -step : v);
};
localPlayer->AddControllerYawInput(clampDelta(Yaptr.Yaw / smooth, maxStep));
localPlayer->AddControllerPitchInput(clampDelta(Yaptr.Pitch / smooth, maxStep));
}

                                                                                    
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }


                                }


                            int totalEnemies = 0, totalBots = 0;
                            std::vector<ASTExtraPlayerCharacter *> PlayerCharacter;
                            GetAllActors(PlayerCharacter);
                            for (auto actor = PlayerCharacter.begin();
                                 actor != PlayerCharacter.end(); actor++) {
                                auto Player = *actor;

                                if (Player->PlayerKey == localPlayer->PlayerKey)
                                    continue;

                                if (Player->TeamID == localPlayer->TeamID)
                                    continue;

                                if (Player->bDead)
                                    continue;

                                if (Player->bHidden)
                                    continue;


if (!Player->RootComponent)
                                    continue;


if (Config.ESPMenu.IgnoreBot  && IsLogin) {
                                    if (Player->bEnsure)
                                        continue;
                                }


                                if (Player->bEnsure)
                                    totalBots++;

                                else totalEnemies++;
玩家 = totalEnemies;
人机 = totalBots;
                                if (hideNameKillMsg) {
                                    auto wep = localPlayerController;
                                    int its = 1002;
                                    auto VTable = (void**)wep->VTable;
                                    if (VTable && ( VTable[its] != hk_Broadcast)) {
                                        orig_Broadcast = decltype(orig_Broadcast)(VTable[its]);
                                        VTable[its] = (void *) hk_Broadcast;
                                    }
                                }
FVector Head = GetBoneLocationByName(Player, "Head");
Head.Z += 12.5f;
FVector Root = GetBoneLocationByName(Player, "Root");


float Distance = Player->GetDistanceTo(localPlayer) / 100.f;
                                                    bool IsVisible = localPlayerController->LineOfSightTo(Player, {0,0,0}, true);
                        
                        if(IsVisible) {
    if(Player->bEnsure){
         
        visCol.R = 0.f;
        visCol.G = 0.5f;
        visCol.B = 0.f;
        visCol.A = 1.f;
    }else if(Player->Health == 0.0f){
         
        visCol.R = 0.0f;
        visCol.G = 0.3f;
        visCol.B = 0.0f;
        visCol.A = 1.0f;
    }else{
         
        visCol.R = 0.f;
        visCol.G = 0.5f;
        visCol.B = 0.f;
        visCol.A = 1.f;
    }
}else if (Player->bEnsure){
     
    visCol.R = 1.f;
    visCol.G = 0.f;
    visCol.B = 0.f;
    visCol.A = 1.f;
}else if(Player->Health == 0.0f){
     
    visCol.R = 0.549019607f;
    visCol.G = 0.039215686f;
    visCol.B = 0.050980392f;
    visCol.A = 1.0f;
}else{
     
    visCol.R = 1.f;
    visCol.G = 0.f;
    visCol.B = 0.f;
    visCol.A = 1.f;
}

if (Player->IsInvincible)
{
     
    visCol.R = 1.f;
    visCol.G = 1.f;
    visCol.B = 0.f;
    visCol.A = 1.f;
}


if (Distance < 500.f) {


if(Radar == 1  && IsLogin){
                                        bool out = false;
                                        struct Vector3 Pos;
                                                                                Pos.X = (RadarX * 10);
Pos.Y = (RadarY * 13);
                                        struct Vector3 Size;
                                        Size.X = 210;
                                        Size.Y = 200;    
                                        float RadarCenterX = Pos.X + (Size.X / 2);
                                        float RadarCenterY = Pos.Y + (Size.Y / 2);
                                        
                                        FVector MyPosition, EnemyPosition;
                                        ASTExtraVehicleBase * CurrentVehiclea = Player->CurrentVehicle;
                                            if (CurrentVehiclea) {
                                        MyPosition = CurrentVehiclea->RootComponent->RelativeLocation;
                                        } else {
                                        MyPosition = Player->RootComponent->RelativeLocation;
                                        }
                                        ASTExtraVehicleBase * CurrentVehicle = localPlayer->CurrentVehicle;
                                           if (CurrentVehicle) {
                                                EnemyPosition = CurrentVehicle->RootComponent->RelativeLocation;
                                        } else {
                                                EnemyPosition = localPlayer->RootComponent->RelativeLocation;
                                        }
                                        
                                        FVector RadarSketch = WorldToRadar(g_PlayerController->PlayerCameraManager->CameraCache.POV.Rotation.Yaw, MyPosition, EnemyPosition, Pos.X, Pos.Y, Vector3(Size.X, Size.Y, 0), out);
                                          
                                        DrawCircle(HUD, RadarCenterX + 0.5f,RadarCenterY + 0.5f, 100.0f, 100.0f, COLOR_WHITE);      
                                        
                                        DrawFilledRectangle(HUD, FVector2D{RadarCenterX + 0.5f,RadarCenterY + 0.5f}, 5, 5, COLOR_YELLOW);
                                        if (!g_PlayerController->LineOfSightTo(g_PlayerController->PlayerCameraManager,Head, true))
                                            {
                                            DrawFilledRectangle(HUD, FVector2D{RadarSketch.X,RadarSketch.Y}, 5, 5,COLOR_BLUE);
                                           }else{
                                            DrawFilledRectangle(HUD, FVector2D{RadarSketch.X,RadarSketch.Y}, 5, 5,COLOR_RED);
                                            }    
                                        }
        
 
                            if (Radar == 2  && IsLogin) {
                            float lateralAngleView = (localPlayerController->ControlRotation.Yaw) - 90;
                            
                            FVector selfcoord = g_PlayerController->PlayerCameraManager->CameraCache.POV.Location;
                            FVector Objectcoord = Player->RootComponent->RelativeLocation;
                
                             
                             
                            
                             
                            int Ev = 200;
                            
                            FVector2D radar = rotateCoord(lateralAngleView,FVector2D((selfcoord.X - Objectcoord.X) / Ev,(selfcoord.Y - Objectcoord.Y) / Ev));
                            
                            FVector2D 雷达位置 = {500,200};
                            float 雷达大小 = 55;
                            Canvas->K2_DrawLine({(float)雷达位置.X - (225 * 雷达大小 / 100),(float)雷达位置.Y},{(float)雷达位置.X + (225 * 雷达大小 / 100) ,(float)雷达位置.Y}, 1, FLinearColor(1.f,1.f,1.f,1.f));
                            
                            Canvas->K2_DrawLine({(float)雷达位置.X,(float)雷达位置.Y - (225 * 雷达大小 / 100)},{(float)雷达位置.X ,(float)雷达位置.Y + (225 * 雷达大小 / 100)}, 1, FLinearColor(1.f,1.f,1.f,1.f));


 
                            
                            Canvas->K2_DrawLine({(float)雷达位置.X  - (225 * 雷达大小 / 100),(float)雷达位置.Y - (225 * 雷达大小 / 100)},{(float)雷达位置.X  - (225 * 雷达大小 / 100) ,(float)雷达位置.Y + (225 * 雷达大小 / 100)}, 1, FLinearColor(1.f,1.f,1.f,1.f));
                            
                            Canvas->K2_DrawLine({(float)雷达位置.X  + (225 * 雷达大小 / 100),(float)雷达位置.Y - (225 * 雷达大小 / 100)},{(float)雷达位置.X  + (225 * 雷达大小 / 100) ,(float)雷达位置.Y + (225 * 雷达大小 / 100)}, 1, FLinearColor(1.f,1.f,1.f,1.f));
                            
                            Canvas->K2_DrawLine({(float)雷达位置.X - (225 * 雷达大小 / 100),(float)雷达位置.Y  - (225 * 雷达大小 / 100)},{(float)雷达位置.X + (225 * 雷达大小 / 100) ,(float)雷达位置.Y  - (225 * 雷达大小 / 100)}, 1, FLinearColor(1.f,1.f,1.f,1.f));
                            
                            Canvas->K2_DrawLine({(float)雷达位置.X - (225 * 雷达大小 / 100),(float)雷达位置.Y  + (225 * 雷达大小 / 100)},{(float)雷达位置.X + (225 * 雷达大小 / 100) ,(float)雷达位置.Y  + (225 * 雷达大小 / 100)}, 1, FLinearColor(1.f,1.f,1.f,1.f));
                            
                            
                            DrawCircle(Canvas, (float)雷达位置.X + radar.X * (雷达大小 / 100),(float)雷达位置.Y + radar.Y  * (雷达大小 / 100),2,50, FLinearColor(1.0f,0.0f,0.0f,1.0f));
                            
                            } 


            }
                           
            UGameplayStatics* gGameplayStatics = (UGameplayStatics*)UGameplayStatics::StaticClass();


                    }
                }
}


            }}
    g_LocalPlayer = localPlayer;
    g_PlayerController = localPlayerController;
    g_LocalController = localPlayerController;
    UpdateAutoFire(localPlayer, localPlayerController);
    CaptureWorldEsp(localPlayer, localPlayerController);
        }


 
    
     


void *(*oProcessEvent)(UObject *pObj, UFunction *pFunc, void *pArgs);
// HMOOD__TG@i_8_f
    void *hkProcessEvent(UObject *pObj, UFunction *pFunc, void *pArgs) {
        if (pFunc) {
            if (pFunc->GetFullName() == ("Function Engine.HUD.ReceiveDrawHUD") ){
                AHUD *pHUD = (AHUD *) pObj;
                if (pHUD) {
                    auto Params = (AHUD_ReceiveDrawHUD_Params *) pArgs;
                    if (Params) {


RenderESP(pHUD, Params->SizeX, Params->SizeY);
                      screenWidth = Params->SizeX;
                     screenHeight = Params->SizeY;
                    }
                }
            }
        }
        return oProcessEvent(pObj, pFunc, pArgs);

    }


// HMOOD__TG@i_8_f
void  *RTL_language(){
    
    auto MAIN =(FUObjectArray *) (obbbbl());
    auto gobjects = MAIN->ObjObjects;
    for (int i=0;i< gobjects.Num(); i++)
        if (auto obj = gobjects.GetByIndex(i)) {
            
            if(obj->IsA(AHUD::StaticClass())) {
                auto HUD = (AHUD *) obj;
                int its = 76;
                auto VTable = (void**)HUD->VTable;
                if (VTable && ( VTable[its] != hkProcessEvent)) {
                    oProcessEvent = decltype(oProcessEvent)(VTable[its]);
                    VTable[its] = (void *) hkProcessEvent;
                }
            }
          if(obj->IsA(ASTExtraPlayerController::StaticClass())) {
                auto HUD = (ASTExtraPlayerController *) obj;
                int its = 76;
                auto VTable = (void**)HUD->VTable;
                if (VTable && ( VTable[its] != hkProcessEvent)) {
                    oProcessEvent = decltype(oProcessEvent)(VTable[its]);
                    VTable[its] = (void *) hkProcessEvent;
                }
            }
            
        }
    return 0;
}


// HMOOD__TG@i_8_f
+ (void)load
{
        FName::GNames = GetGNames();
    while (!FName::GNames) {
        FName::GNames = GetGNames();
          sleep(1);
    }
    
    
    UObject::GUObjectArray = (FUObjectArray *) (obbbbl());
    
    while (!UObject::GUObjectArray) {
    UObject::GUObjectArray = (FUObjectArray *) (obbbbl());
          sleep(1);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5* NSEC_PER_SEC)), dispatch_get_main_queue(), ^{


[self load1];
        
    });
}
// HMOOD__TG@i_8_f
+ (void)load1
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        RTL_language();
    });
}


@end
