// ============================================================================
// MirStarLuaSkins.mm — Universal Standalone Drop-In Edition (V5)
// ============================================================================
// 100% Self-Contained — ZERO External Dependencies (No SDK.hpp Needed!):
//   - Drop MirStarLuaSkins.h + MirStarLuaSkins.mm into ANY iOS PUBG Mobile
//     project (Theos Makefile or Xcode, SDK-based or Offset-based).
//   - Auto-starts on load via constructor + built-in 5s maintenance heartbeat
//     (works automatically even with ZERO edits to your ESP / ImGui code!).
//   - Supports ALL regions automatically: Global, VNG, Korea, Taiwan (4.7 / 4.8+).
//   - Includes V5 Upgrades:
//       * 293+ Max-Level Upgradable Weapon Skins + Auto-Discovery for 4.8+
//       * 256 Verified Outfit / X-Suit / Gilt / Honor / Collab Full-Set Weapon
//         & Glider Pairings + Auto Runtime Collection/Theme Matcher (EN & AR)
//       * Userdata-Safe Blank-Card Filter (isRenderableItem) + s4 Auto-Cache
//       * Vehicle Skins (Garage / Spawn Island / Parachute / 1908-1901) +
//         X-Suit Born-Island & Match Emotes + Kill Messages & Dead Boxes
//       * Lobby 50,000 UC visual display + Persistent Preferences across restarts
//       * Built-in Universal Heap Hook on UHiggsBosonComponent::RPC_ClientCoronaLab
//         (Zero __TEXT / __DATA_CONST patches, Zero hardcoded offsets)
// ============================================================================

#import "MirStarLuaSkins.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunused-private-field"

#if !MIRSTAR_SKINS_FEATURE_ENABLED

__attribute__((weak)) bool LuaSkinsEnabled = false;
__attribute__((weak)) bool LuaSkinsLobbyCosmetics = false;
__attribute__((weak)) bool LuaSkinsKillCounter = false;
__attribute__((weak)) bool LuaSkinsBanClub = false;
__attribute__((weak)) bool LuaSkinsKillMsg = false;
__attribute__((weak)) bool LuaSkinsDeadBox = false;
__attribute__((weak)) bool LuaSkinsAutoDiscover = false;
__attribute__((weak)) int  LuaSkinsPlayerLevel = 0;
__attribute__((weak)) int  LuaSkinsCollectLevel = 0;
__attribute__((weak)) int  LuaSkinsCollectScore = 0;

void MirStarLuaSkinsStart(void) { LuaSkinsEnabled = false; }
void MirStarLuaSkinsTick(void) {}
void MirStarLuaSkinsForceInject(void) {}
void MirStarLuaSkinsRefreshNow(void) {}
void MirStarLuaSkinsSyncSettings(void) {}
void MirStarLuaSkinsOnEnabledChanged(void) { LuaSkinsEnabled = false; }
void MirStarLuaSkinsSetFrameBusy(bool busy) { (void)busy; }
void MirStarLuaSkinsSetInMatch(bool inMatch) { (void)inMatch; }
const char *MirStarLuaSkinsStatusText(void) { return "Skins Disabled"; }
bool MirStarLuaSkinsRunBypass(void) { return false; }
int  MirStarLuaSkinsBypassState(void) { return 0; }
bool MirStarLuaSkinsGetBypassStats(int *outApplied, int *outFailed, int *outModules,
                                   int *outTables, int *outRuns, const char **outFirstError) {
    if (outApplied) *outApplied = 0;
    if (outFailed) *outFailed = 0;
    if (outModules) *outModules = 0;
    if (outTables) *outTables = 0;
    if (outRuns) *outRuns = 0;
    if (outFirstError) *outFirstError = nullptr;
    return false;
}
void MirStarLuaSkinsGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10) {
    if (outInjected) *outInjected = 0;
    if (outShadowVt) *outShadowVt = 0;
    if (outCoronaHits) *outCoronaHits = 0;
    if (outLuaFlushCount) *outLuaFlushCount = 0;
    if (outLuaFlushPeakMsX10) *outLuaFlushPeakMsX10 = 0;
}

#else // MIRSTAR_SKINS_FEATURE_ENABLED

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <stdint.h>
#include <string.h>
#include <atomic>
#include <string>
#include <mutex>
#include <vector>
#include <utility>
#include <cstdio>
#include <dispatch/dispatch.h>
#include <unistd.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/vm_prot.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <dlfcn.h>
#include <pthread.h>
#include <CoreFoundation/CoreFoundation.h>
// Weak default configuration (links cleanly standalone; automatically overridden
// if your project defines strong globals with the same names elsewhere).
__attribute__((weak)) bool LuaSkinsEnabled = false;
__attribute__((weak)) bool LuaSkinsLobbyCosmetics = true;
__attribute__((weak)) bool LuaSkinsKillCounter = false;
__attribute__((weak)) bool LuaSkinsBanClub = false;
__attribute__((weak)) bool LuaSkinsKillMsg = true;
__attribute__((weak)) bool LuaSkinsDeadBox = true;
__attribute__((weak)) bool LuaSkinsAutoDiscover = true;
__attribute__((weak)) int  LuaSkinsPlayerLevel = 0;
__attribute__((weak)) int  LuaSkinsCollectLevel = 0;
__attribute__((weak)) int  LuaSkinsCollectScore = 0;

// ============================================================================
// Self-Contained Minimal UE4 Reflection Layer (Internal TU Linkage)
// Avoids requiring SDK.hpp or colliding with any existing SDK in host projects.
// ============================================================================
namespace {
namespace MirStarUE4 {

static inline bool IsValidHeapPtr(const void *p) {
    uintptr_t u = (uintptr_t)p;
    return u >= 0x100000000ULL && u < 0x10000000000ULL && (u & 0x7ULL) == 0;
}

class UObject;
class UClass;
class UFunction;

class FNameEntry {
public:
    int32_t Index;
    char pad[0x8];
    union {
        char AnsiName[1024];
        wchar_t WideName[1024];
    };
    inline const char *GetAnsiName() const { return AnsiName; }
};

template <typename ElementType, int32_t MaxTotalElements, int32_t ElementsPerChunk>
class TStaticIndirectArrayThreadSafeRead {
public:
    inline size_t Num() const { return NumElements > 0 ? (size_t)NumElements : 0; }
    inline const ElementType *GetSafe(int32_t index) const {
        if (index < 0 || index >= NumElements || index >= MaxTotalElements) return nullptr;
        int32_t chunkIdx = index / ElementsPerChunk;
        int32_t withinIdx = index % ElementsPerChunk;
        if (chunkIdx < 0 || chunkIdx >= ChunkTableSize) return nullptr;
        ElementType **chunk = Chunks[chunkIdx];
        if (!IsValidHeapPtr(chunk)) return nullptr;
        const ElementType *entry = chunk[withinIdx];
        return IsValidHeapPtr(entry) ? entry : nullptr;
    }
private:
    enum { ChunkTableSize = (MaxTotalElements + ElementsPerChunk - 1) / ElementsPerChunk };
    ElementType **Chunks[ChunkTableSize];
    int32_t NumElements;
    int32_t NumChunks;
};

using TNameEntryArray = TStaticIndirectArrayThreadSafeRead<FNameEntry, 2 * 1024 * 1024, 16384>;

struct FName {
    int32_t ComparisonIndex = 0;
    int32_t Number = 0;
    static TNameEntryArray *GNames;
    inline const char *GetName() const {
        if (!GNames) return "";
        const FNameEntry *e = GNames->GetSafe(ComparisonIndex);
        return e ? e->GetAnsiName() : "";
    }
};
TNameEntryArray *FName::GNames = nullptr;

struct FString {
    uint16_t *Data = nullptr;
    int32_t Count = 0;
    int32_t Max = 0;
};

class FUObjectItem {
public:
    UObject *Object;
    int32_t Flags;
    int32_t ClusterIndex;
    int32_t SerialNumber;
};

class TUObjectArray {
public:
    inline int32_t Num() const { return NumElements; }
    inline UObject *GetByIndex(int32_t index) const {
        if (!IsValidHeapPtr(Objects) || index < 0 || index >= NumElements) return nullptr;
        return Objects[index].Object;
    }
private:
    FUObjectItem *Objects;
    int32_t MaxElements;
    int32_t NumElements;
};

class FUObjectArray {
public:
    int32_t ObjFirstGCIndex;
    int32_t ObjLastNonGCIndex;
    int32_t MaxObjectsNotConsideredByGC;
    int32_t OpenForDisregardForGC;
    TUObjectArray ObjObjects;
};

class UObject {
public:
    static FUObjectArray *GUObjectArray;
    void *VTable;
    int32_t ObjectFlags;
    int32_t InternalIndex;
    UClass *ClassPrivate;
    FName NamePrivate;
    UObject *OuterPrivate;

    static inline TUObjectArray &GetGlobalObjects() {
        return GUObjectArray->ObjObjects;
    }

    inline std::string GetName() const {
        if (!IsValidHeapPtr(this)) return std::string();
        const char *raw = NamePrivate.GetName();
        if (!raw || !raw[0]) return std::string();
        std::string name(raw);
        if (NamePrivate.Number > 0) {
            name += '_' + std::to_string(NamePrivate.Number);
        }
        auto pos = name.rfind('/');
        return (pos == std::string::npos) ? name : name.substr(pos + 1);
    }

    inline std::string GetFullName() const;
    inline bool IsA(UClass *cmp) const;

    inline void ProcessEvent(UFunction *function, void *parms) {
        if (!IsValidHeapPtr(this) || !function) return;
        void **vt = *reinterpret_cast<void ***>(this);
        if (!vt || !vt[76]) return;
        using Fn = void (*)(UObject *, UFunction *, void *);
        reinterpret_cast<Fn>(vt[76])(this, function, parms);
    }

    template <typename T>
    static T *GetDefaultObjectFromArray(UClass *cls) {
        if (!GUObjectArray || !cls) return nullptr;
        const int n = GetGlobalObjects().Num();
        const int lim = n > 300000 ? 300000 : n;
        for (int i = 0; i < lim; ++i) {
            UObject *obj = GetGlobalObjects().GetByIndex(i);
            if (!IsValidHeapPtr(obj)) continue;
            if (obj->IsA(cls) && obj->GetName().find("Default__") != std::string::npos) {
                return static_cast<T *>(obj);
            }
        }
        return nullptr;
    }

    template <typename T>
    static T *FindObject(const std::string &name) {
        if (!GUObjectArray) return nullptr;
        std::string cleanName = name;
        size_t sp = cleanName.find(" /Script/");
        if (sp != std::string::npos) cleanName.replace(sp, 9, " ");
        const int n = GetGlobalObjects().Num();
        const int lim = n > 300000 ? 300000 : n;
        for (int i = 0; i < lim; ++i) {
            UObject *obj = GetGlobalObjects().GetByIndex(i);
            if (!IsValidHeapPtr(obj)) continue;
            std::string full = obj->GetFullName();
            if (full == cleanName || full == name) {
                return static_cast<T *>(obj);
            }
        }
        return nullptr;
    }

    static inline UClass *FindClass(const std::string &name) {
        return FindObject<UClass>(name);
    }
};
FUObjectArray *UObject::GUObjectArray = nullptr;

class UField : public UObject {
public:
    UField *Next;
};

class UStruct : public UField {
public:
    UStruct *SuperStruct;
    UField *Children;
    int32_t PropertySize;
    int32_t MinAlignment;
    unsigned char UnknownData0x48[0x40];
};

class UClass : public UStruct {
public:
    inline UObject *GetDefaultObject() {
        return UObject::GetDefaultObjectFromArray<UObject>(this);
    }
};

class UFunction : public UStruct {
public:
    static inline UClass *StaticClass() {
        static UClass *sCls = nullptr;
        if (!sCls) sCls = UObject::FindClass("Class CoreUObject.Function");
        return sCls;
    }
};

inline std::string UObject::GetFullName() const {
    std::string name;
    if (!IsValidHeapPtr(this) || !IsValidHeapPtr((const void *)ClassPrivate)) return name;
    std::string temp;
    int depth = 0;
    for (UObject *p = OuterPrivate; IsValidHeapPtr(p) && depth < 32; p = p->OuterPrivate, ++depth) {
        temp = p->GetName() + "." + temp;
    }
    name = reinterpret_cast<const UObject *>(ClassPrivate)->GetName();
    name += " ";
    name += temp;
    name += GetName();
    return name;
}

inline bool UObject::IsA(UClass *cmp) const {
    if (!IsValidHeapPtr(this) || !IsValidHeapPtr(cmp)) return false;
    int depth = 0;
    for (UClass *super = ClassPrivate;
         IsValidHeapPtr(super) && depth < 32;
         super = static_cast<UClass *>(super->SuperStruct), ++depth) {
        if (super == cmp) return true;
    }
    return false;
}

class UGameInstance : public UObject {};
class UFrontendHUD : public UObject {};
class ULuaStateWrapper : public UObject {};
class UGameBackendHUD : public UObject {};

class UGameFrontendHUD : public UFrontendHUD {
public:
    static inline UClass *StaticClass() {
        static UClass *sCls = nullptr;
        if (!sCls) sCls = UObject::FindClass("Class Client.GameFrontendHUD");
        return sCls;
    }
};

struct UUAEGameInstance_LuaDoString_Params {
    FString LuaString;
};
struct UUAEGameInstance_GetLuaStateWrapper_Params {
    ULuaStateWrapper *ReturnValue;
};
struct UUAEGameInstance_GetAssociatedFrontendHUD_Params {
    UFrontendHUD *ReturnValue;
};
struct UGameFrontendHUD_GetLuaStateWrapper_Params {
    ULuaStateWrapper *ReturnValue;
};
struct UGameBackendHUD_GetInstance_Params {
    UGameBackendHUD *ReturnValue;
};
struct UGameBackendHUD_GetGameFrontendHUDByGameInstance_Params {
    UGameInstance *GameInstance;
    UGameFrontendHUD *ReturnValue;
};
struct UGameBackendHUD_GetFirstGameFrontendHUD_Params {
    UObject *WorldContextObject;
    UGameFrontendHUD *ReturnValue;
};

class UUAEGameInstance : public UGameInstance {
public:
    inline UFrontendHUD *GetAssociatedFrontendHUD() {
        static UFunction *fn = nullptr;
        if (!fn) fn = UObject::FindObject<UFunction>("Function Basic.UAEGameInstance.GetAssociatedFrontendHUD");
        UUAEGameInstance_GetAssociatedFrontendHUD_Params params{};
        params.ReturnValue = nullptr;
        if (fn) ProcessEvent(fn, &params);
        return params.ReturnValue;
    }
};

class USTExtraGameInstance;
struct USTExtraGameInstance_GetInstance_Params {
    USTExtraGameInstance *ReturnValue;
};

class USTExtraGameInstance : public UUAEGameInstance {
public:
    static inline UClass *StaticClass() {
        static UClass *sCls = nullptr;
        if (!sCls) sCls = UObject::FindClass("Class ShadowTrackerExtra.STExtraGameInstance");
        return sCls;
    }
    inline USTExtraGameInstance *GetInstance() {
        static UFunction *fn = nullptr;
        if (!fn) fn = UObject::FindObject<UFunction>("Function ShadowTrackerExtra.STExtraGameInstance.GetInstance");
        USTExtraGameInstance_GetInstance_Params params{};
        params.ReturnValue = nullptr;
        if (fn) ProcessEvent(fn, &params);
        return params.ReturnValue;
    }
};

} // namespace MirStarUE4
} // anonymous namespace

using namespace MirStarUE4;

struct MirStarLuaModule {
    const char *name;
    const char *code;
};


static const char kMirStarUCSpoof[] =
        "pcall(function()\n"
        "if _G.__MirStarUCInjected then return end\n"
        "_G.__MirStarUCInjected=true\n"
        "local function spoofUC()\n"
        "-- Skip while Outfit Data/Apply owns the lobby Lua state (IPS 014048 null at 3/8).\n"
        "if _G.__MirStarOutfitInjecting or _G.__MirStarLiteDepotBusy then return end\n"
        "pcall(function()\n"
        "if not DataMgr or DataMgr.ticket==50000 then return end\n"
        "DataMgr.ticket=50000\n"
        "if EventSystem and EVENTTYPE_DATA_MGR and EVENTID_DATAMGR_TICKET_CHANGE then\n"
        "EventSystem:postEvent(EVENTTYPE_DATA_MGR,EVENTID_DATAMGR_TICKET_CHANGE,50000,{gen_ticket=0})\n"
        "end\n"
        "end)\n"
        "end\n"
        "spoofUC()\n"
        "local ok=false\n"
        "pcall(function()\n"
        "local t=require('common.time_ticker')\n"
        "if t and t.AddTimerLoop then t.AddTimerLoop(5.0,spoofUC,-1,2.0) ok=true end\n"
        "end)\n"
        "end)\n"
        "\n"
        ;




static const char kMirStarWardrobe[] =
        "pcall(function()\n"
        "-- 4.5 wardrobe guns (aligned to decompiled_source 2):\n"
        "-- UI list = depot ∩ ArmorySystem.rsp_list.skin_list\n"
        "-- Equip fashionbag.weapon_skin_list + install_list (via install_weapon_skin_rsp)\n"
        "-- Lobby mesh = UpdateCurrentGunAvatar(ins) → PutOnGunAvatar(gun,res) → LobbyAvatarManager.EquipWeapon(skinId=resID)\n"
        "-- class() UIs: patch __inner_impl only (class.lua blocks __newindex)\n"
        "\n"
        "-- Zero-hardcode dynamic weapon & throwable skin registry (4.7 / 4.8 / 4.9+ universal)\n"
        "local TS={}\n"
        "local TS_BY_SID={}\n"
        "local TS_BY_WID={}\n"
        "_G.__MirStarWeaponTS=TS\n"
        "_G.__MirStarWeaponBySid=TS_BY_SID\n"
        "_G.__MirStarWeaponByWid=TS_BY_WID\n"
        "_G.__MirStarAllWeaponIDs=_G.__MirStarAllWeaponIDs or {}\n"
        "\n"
        "local THROW_BASE={\n"
        "  [602004]=612004000, -- Frag Grenade\n"
        "  [602002]=613004000, -- Smoke Grenade\n"
        "  [602001]=614004000, -- Stun/Flash Grenade\n"
        "  [602003]=615004000, -- Molotov Cocktail\n"
        "}\n"
        "_G.__MirStarThrowBase=THROW_BASE\n"
        "\n"
        "local function regWeaponSkin(wid,sid)\n"
        "  wid,sid=tonumber(wid),tonumber(sid)\n"
        "  if not wid or not sid or wid<=0 or sid<=0 then return false end\n"
        "  if TS_BY_SID[sid] then return false end\n"
        "  TS[#TS+1]={wid,sid}\n"
        "  TS_BY_SID[sid]=wid\n"
        "  local wl=TS_BY_WID[wid]\n"
        "  if not wl then wl={}; TS_BY_WID[wid]=wl end\n"
        "  wl[#wl+1]=sid\n"
        "  return true\n"
        "end\n"
        "_G.MirStarRegisterWeaponSkin=regWeaponSkin\n"
        "\n"
        "do\n"
        "  local _upSeed=table.concat({\n"
        "    \"101001:1101001276,1101001265,1101001242,1101001213,1101001174,1101001256,1101001249,1101001231,1101001154,1101001143,1101001128,1101001116,1101001103,1101001089,1101001063,1101001042,1101001068;\",\n"
        "    \"1010019:1101001276,1101001265,1101001242,1101001213,1101001174,1101001256,1101001249,1101001231,1101001154,1101001143,1101001128,1101001116,1101001103,1101001089,1101001063,1101001042,1101001068;\",\n"
        "    \"101002:1101002156,1101002081,1101002056,1101002029,1101002149,1101002142,1101002133,1101002125,1101002117,1101002110,1101002103,1101002068,1101002128;\",\n"
        "    \"101003:1101003227,1101003167,1101003146,1101003219,1101003208,1101003195,1101003188,1101003119,1101003099,1101003080,1101003070,1101003057,1101003233,1101003173,1101003212;\",\n"
        "    \"101004:1101004246,1101004236,1101004226,1101004218,1101004209,1101004201,1101004163,1101004138,1101004098,1101004086,1101004078,1101004062,1101004046;\",\n"
        "    \"1010049:1101004246,1101004236,1101004226,1101004218,1101004209,1101004201,1101004163,1101004138,1101004098,1101004086,1101004078,1101004062,1101004046;\",\n"
        "    \"101005:1101005115,1101005098,1101005052,1101005038,1101005105,1101005090,1101005082,1101005043,1101005025,1101005019;\",\n"
        "    \"101006:1101006106,1101006098,1101006085,1101006062,1101006075,1101006067,1101006044,1101006033;\",\n"
        "    \"1010065:1101006106,1101006098,1101006085,1101006062,1101006075,1101006067,1101006044,1101006033;\",\n"
        "    \"101007:1101007071,1101007062,1101007046,1101007084,1101007078,1101007036,1101007025;\",\n"
        "    \"101008:1101008154,1101008146,1101008104,1101008081,1101008170,1101008163,1101008136,1101008126,1101008116,1101008070,1101008061,1101008051,1101008036,1101008026;\",\n"
        "    \"101009:1101009019;\",\n"
        "    \"101010:1101010029;\",\n"
        "    \"101012:1101012033,1101012018,1101012009,1101012039,1101012036;\",\n"
        "    \"101100:1101100012,1101100028,1101100018;\",\n"
        "    \"101101:1101101007;\",\n"
        "    \"101102:1101102049,1101102041,1101102025,1101102056,1101102017,1101102007,1101102032;\",\n"
        "    \"102001:1102001151,1102001143,1102001120,1102001130,1102001149,1102001024,1102001103,1102001102,1102001089,1102001069,1102001058,1102001036,1102001112;\",\n"
        "    \"102002:1102002446,1102002438,1102002424,1102002136,1102002061,1102002043,1102002143,1102002129,1102002117,1102002112,1102002090,1102002070,1102002053,1102002124;\",\n"
        "    \"102003:1102003100,1102003080,1102003111,1102003090,1102003072,1102003065,1102003052,1102003039,1102003031,1102003020;\",\n"
        "    \"102004:1102004060,1102004034,1102004018,1102004048;\",\n"
        "    \"102005:1102005064,1102005084,1102005078,1102005072,1102005057,1102005041,1102005020,1102005007,1102005045;\",\n"
        "    \"102007:1102007019,1102007022;\",\n"
        "    \"102008:1102008006;\",\n"
        "    \"102105:1102105028,1102105012,1102105018;\",\n"
        "    \"103001:1103001202,1103001191,1103001179,1103001154,1103001146,1103001129,1103001101,1103001079,1103001060,1103001160,1103001085,1103001206,1103001183;\",\n"
        "    \"103002:1103002156,1103002136,1103002087,1103002059,1103002030,1103002094,1103002049,1103002047,1103002018,1103002119;\",\n"
        "    \"103003:1103003099,1103003087,1103003079,1103003062,1103003051,1103003042,1103003030,1103003022,1103003092;\",\n"
        "    \"103004:1103004037,1103004087,1103004080,1103004058,1103004046;\",\n"
        "    \"103005:1103005055,1103005024,1103005048;\",\n"
        "    \"103006:1103006084,1103006030,1103006075,1103006063,1103006058,1103006046;\",\n"
        "    \"103007:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"1030073:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"1030074:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"1030075:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"1030076:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"1030077:1103007028,1103007043,1103007038,1103007020;\",\n"
        "    \"103009:1103009051,1103009037,1103009022,1103009055,1103009042;\",\n"
        "    \"103012:1103012010,1103012039,1103012031,1103012019,1103012044,1103012024;\",\n"
        "    \"103100:1103100007;\",\n"
        "    \"103102:1103102007;\",\n"
        "    \"103103:1103103007;\",\n"
        "    \"104001:1104001035;\",\n"
        "    \"104002:1104002055,1104002022,1104002049;\",\n"
        "    \"104003:1104003053,1104003046,1104003037;\",\n"
        "    \"104004:1104004051,1104004041,1104004035,1104004024;\",\n"
        "    \"104102:1104102004;\",\n"
        "    \"105001:1105001088,1105001069,1105001048,1105001034,1105001075,1105001062,1105001054;\",\n"
        "    \"105002:1105002091,1105002106,1105002083,1105002076,1105002071,1105002063,1105002058,1105002035,1105002018,1105002096;\",\n"
        "    \"105010:1105010019,1105010026,1105010008;\",\n"
        "    \"1050109:1105010019,1105010026,1105010008;\",\n"
        "    \"106008:1106008013,1106008022;\",\n"
        "    \"106011:1106011008,1106011003;\",\n"
        "    \"107001:1107001018;\",\n"
        "    \"107098:1107098003;\",\n"
        "    \"108001:1108001111,1108001107,1108001103,1108001098,1108001085,1108001081,1108001069,1108001064,1108001057;\",\n"
        "    \"108002:1108002059;\",\n"
        "    \"108004:1108004337,1108004283,1108004377,1108004160,1108004145,1108004125,1108004416,1108004365,1108004356;\",\n"
        "    \"108005:1108005050;\",\n"
        "  })\n"
        "  for wStr,sList in string.gmatch(_upSeed,\"(%d+):([%d,]+);\") do\n"
        "    local wid=tonumber(wStr)\n"
        "    if wid then\n"
        "      for sStr in string.gmatch(sList,\"%d+\") do regWeaponSkin(wid,tonumber(sStr)) end\n"
        "    end\n"
        "  end\n"
        "end\n"
        "\n"
        "local function _parseWeaponCatalogRaw(txt)\n"
        "  if type(txt)~=\"string\" or txt==\"\" then return 0,false end\n"
        "  local curVer=tostring(_G.__MirStarAppVer or \"\")\n"
        "  local firstLine=string.match(txt,\"^([^\\r\\n]+)\")\n"
        "  local cachedVer=firstLine and string.match(firstLine,\"^ver=(.+)$\") or \"\"\n"
        "  if curVer~=\"\" and cachedVer~=\"\" and cachedVer~=curVer then return 0,false end\n"
        "  local wDone=(string.find(txt,\"\\nwdone=1\",1,true)~=nil)\n"
        "  local cnt=0\n"
        "  for wStr,sList in string.gmatch(txt,\"W:(%d+):([%d,]+)\") do\n"
        "    local wid=tonumber(wStr)\n"
        "    if wid then\n"
        "      for sStr in string.gmatch(sList,\"%d+\") do\n"
        "        local sid=tonumber(sStr)\n"
        "        if sid and regWeaponSkin(wid,sid) then cnt=cnt+1 end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  return cnt,wDone\n"
        "end\n"
        "\n"
        "do\n"
        "  local loaded,wDone=0,false\n"
        "  pcall(function()\n"
        "    if type(_G.__MirStarBootCatalogRaw)==\"string\" and _G.__MirStarBootCatalogRaw~=\"\" then\n"
        "      loaded,wDone=_parseWeaponCatalogRaw(_G.__MirStarBootCatalogRaw)\n"
        "    end\n"
        "    if loaded==0 and io and io.open and type(_G.__MirStarCatalogPath)==\"string\" and _G.__MirStarCatalogPath~=\"\" then\n"
        "      local f=io.open(_G.__MirStarCatalogPath,\"r\")\n"
        "      if f then\n"
        "        local raw=f:read(\"*a\")\n"
        "        f:close()\n"
        "        if raw and raw~=\"\" then\n"
        "          _G.__MirStarBootCatalogRaw=raw\n"
        "          loaded,wDone=_parseWeaponCatalogRaw(raw)\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end)\n"
        "  _G.__MirStarWeaponsFromCache=(wDone and loaded>=100)\n"
        "end\n"
        "\n"
        "local function discoverAllWeaponIDs()\n"
        "  local seen={}\n"
        "  local guns={}\n"
        "  local throws={}\n"
        "  local function addW(wid)\n"
        "    wid=tonumber(wid)\n"
        "    if not wid or wid<=0 or seen[wid] then return end\n"
        "    seen[wid]=true\n"
        "    if THROW_BASE[wid] then\n"
        "      throws[#throws+1]=wid\n"
        "    elseif wid>=101000 and wid<=109999 then\n"
        "      guns[#guns+1]=wid\n"
        "    end\n"
        "  end\n"
        "  -- 1. Try full ArmoryConfig table directly (zero hardcoding across future PUBG versions)\n"
        "  pcall(function()\n"
        "    if CDataTable and CDataTable.GetTable then\n"
        "      local okT,tbl=pcall(CDataTable.GetTable,\"ArmoryConfig\")\n"
        "      if okT and type(tbl)==\"table\" then\n"
        "        for k,v in pairs(tbl) do\n"
        "          local wid=tonumber((type(v)==\"table\" and (v.WeaponID or v.GunID or v.ID or v.ItemID)) or k)\n"
        "          if wid then addW(wid) end\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end)\n"
        "  -- 2. Always probe all PUBG weapon ID families (AR/SMG/SR/DMR/SG/LMG/Pistol/Melee) so no class is ever missed\n"
        "  if CDataTable and CDataTable.GetTableData then\n"
        "    local bands={\n"
        "      {101001,101040},{101100,101125},\n"
        "      {102001,102030},{102100,102120},\n"
        "      {103001,103030},{103100,103120},\n"
        "      {104001,104020},{104100,104120},\n"
        "      {105001,105025},{106001,106025},\n"
        "      {107001,107020},{107090,107105},\n"
        "      {108001,108025},\n"
        "    }\n"
        "    for _,b in ipairs(bands) do\n"
        "      for wid=b[1],b[2] do\n"
        "        if not seen[wid] then\n"
        "          local okA,ac=pcall(CDataTable.GetTableData,\"ArmoryConfig\",wid)\n"
        "          if okA and ac then\n"
        "            addW(wid)\n"
        "          else\n"
        "            local okI,ic=pcall(CDataTable.GetTableData,\"Item\",wid)\n"
        "            if okI and ic then\n"
        "              local nm=tostring(ic.ItemName or ic.itemName or \"\")\n"
        "              if nm~=\"\" and nm~=\"New\" and string.sub(nm,1,5)~=\"Item_\" then addW(wid) end\n"
        "            end\n"
        "          end\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  -- 3. Include Throwables AFTER all guns (never let throwables occupy TS[1] ahead of guns!)\n"
        "  for wid,_ in pairs(TS_BY_WID) do addW(wid) end\n"
        "  for tw,_ in pairs(THROW_BASE) do addW(tw) end\n"
        "  table.sort(guns)\n"
        "  table.sort(throws)\n"
        "  local list={}\n"
        "  for i=1,#guns do list[#list+1]=guns[i] end\n"
        "  for i=1,#throws do list[#list+1]=throws[i] end\n"
        "  _G.__MirStarAllWeaponIDs=list\n"
        "  return list\n"
        "end\n"
        "_G.MirStarDiscoverAllWeaponIDs=discoverAllWeaponIDs\n"
        "\n"
        "-- Gun maps only — never share __MirStarLiteInjected* (cloth/08) or fashion tabs treat guns as wearable.\n"
        "_G.__MirStarGunInjectedIns=_G.__MirStarGunInjectedIns or {}\n"
        "_G.__MirStarGunInjectedByRes=_G.__MirStarGunInjectedByRes or {}\n"
        "_G.MirStarSkins=_G.MirStarSkins or {}\n"
        "_G.__MirStarLobbyWeapons=_G.__MirStarLobbyWeapons or {}\n"
        "_G.MirStarMotionSlots=_G.MirStarMotionSlots or {}\n"
        "local injected=_G.__MirStarGunInjectedIns\n"
        "local injectedByRes=_G.__MirStarGunInjectedByRes\n"
        "\n"
        "-- ============================================================================\n"
        "-- Persistent Skin State Manager (Lobby + Match + Post-Match + App Restart)\n"
        "-- ============================================================================\n"
        "_G.MirStarVehicleSkinsBySubType = _G.MirStarVehicleSkinsBySubType or {}\n"
        "_G.MirStarVehicleSkinsByGroup = _G.MirStarVehicleSkinsByGroup or {}\n"
        "_G.MirStarMatchSkins = _G.MirStarMatchSkins or {bag=0, helmet=0, parachute=0, glide=0, plane=0}\n"
        "\n"
        "local function _parsePrefsText(txt)\n"
        "  if type(txt)~=\"string\" or txt==\"\" then return end\n"
        "  for line in string.gmatch(txt,\"[^\\r\\n]+\") do\n"
        "    local k,v=string.match(line,\"^([^=]+)=(.+)$\")\n"
        "    if k and v then\n"
        "      local nv=tonumber(v)\n"
        "      if k==\"suit\" and nv and nv>0 then\n"
        "        _G.MirStarSuitID=nv; _G.SuitSkin=nv\n"
        "      elseif k==\"head\" and nv and nv>=0 then\n"
        "        _G.MirStarHeadID=nv\n"
        "      elseif k==\"mainWid\" and nv and nv>0 then\n"
        "        _G.MirStarLobbyMainWeaponID=nv\n"
        "      elseif k==\"vehRes\" and nv and nv>0 then\n"
        "        _G.MirStarVehicleRes=nv\n"
        "      elseif k==\"bag\" and nv and nv>0 then\n"
        "        _G.MirStarMatchSkins.bag=nv\n"
        "        if nv>=1501001000 and nv<1501004000 then\n"
        "          local sfx=nv%1000\n"
        "          _G.BagSkin={[1]=1501001000+sfx,[2]=1501002000+sfx,[3]=1501003000+sfx}\n"
        "        else\n"
        "          _G.BagSkin={[1]=nv,[2]=nv,[3]=nv}\n"
        "        end\n"
        "      elseif k==\"helmet\" and nv and nv>0 then\n"
        "        _G.MirStarMatchSkins.helmet=nv\n"
        "        if nv>=1502001000 and nv<1502004000 then\n"
        "          local sfx=nv%1000\n"
        "          _G.HelmetSkin={[1]=1502001000+sfx,[2]=1502002000+sfx,[3]=1502003000+sfx}\n"
        "        else\n"
        "          _G.HelmetSkin={[1]=nv,[2]=nv,[3]=nv}\n"
        "        end\n"
        "      elseif k==\"para\" and nv and nv>0 then\n"
        "        _G.MirStarMatchSkins.parachute=nv; _G.ParachuteSkin=nv\n"
        "      elseif k==\"glide\" and nv and nv>=0 then\n"
        "        _G.MirStarMatchSkins.glide=nv\n"
        "      elseif k==\"plane\" and nv and nv>=0 then\n"
        "        _G.MirStarMatchSkins.plane=nv\n"
        "      else\n"
        "        local wid=string.match(k,\"^gun:(%d+)$\")\n"
        "        if wid and nv and nv>0 then\n"
        "          _G.MirStarSkins[tonumber(wid)]=nv\n"
        "        else\n"
        "          local mslot=string.match(k,\"^motion:(%d+)$\")\n"
        "          if mslot and nv and nv>0 then\n"
        "            _G.MirStarMotionSlots=_G.MirStarMotionSlots or {}\n"
        "            _G.MirStarMotionSlots[tonumber(mslot)]=nv\n"
        "          else\n"
        "            local vst=string.match(k,\"^vehSt:(%d+)$\")\n"
        "            if vst and nv and nv>0 then\n"
        "              _G.MirStarVehicleSkinsBySubType[tonumber(vst)]=nv\n"
        "            else\n"
        "              local vgrp=string.match(k,\"^vehGrp:(%d+)$\")\n"
        "              if vgrp and nv and nv>0 then\n"
        "                _G.MirStarVehicleSkinsByGroup[tonumber(vgrp)]=nv\n"
        "              end\n"
        "            end\n"
        "          end\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "end\n"
        "\n"
        "_G.MirStarLoadPrefs=function()\n"
        "  if _G.__MirStarPrefsLoadedOnce then return end\n"
        "  _G.__MirStarPrefsLoadedOnce=true\n"
        "  pcall(function()\n"
        "    if type(_G.__MirStarBootPrefsRaw)==\"string\" and _G.__MirStarBootPrefsRaw~=\"\" then\n"
        "      _parsePrefsText(_G.__MirStarBootPrefsRaw)\n"
        "    end\n"
        "    if io and io.open and type(_G.__MirStarPrefsPath)==\"string\" and _G.__MirStarPrefsPath~=\"\" then\n"
        "      local f=io.open(_G.__MirStarPrefsPath,\"r\")\n"
        "      if f then\n"
        "        local txt=f:read(\"*a\")\n"
        "        f:close()\n"
        "        _parsePrefsText(txt)\n"
        "      end\n"
        "    end\n"
        "  end)\n"
        "end\n"
        "\n"
        "_G.MirStarSavePrefs=function()\n"
        "  pcall(function()\n"
        "    local out={}\n"
        "    if tonumber(_G.MirStarSuitID or 0)>0 then out[#out+1]=\"suit=\"..tostring(tonumber(_G.MirStarSuitID)) end\n"
        "    if tonumber(_G.MirStarHeadID or 0)>0 then out[#out+1]=\"head=\"..tostring(tonumber(_G.MirStarHeadID)) end\n"
        "    if tonumber(_G.MirStarLobbyMainWeaponID or 0)>0 then out[#out+1]=\"mainWid=\"..tostring(tonumber(_G.MirStarLobbyMainWeaponID)) end\n"
        "    if tonumber(_G.MirStarVehicleRes or 0)>0 then out[#out+1]=\"vehRes=\"..tostring(tonumber(_G.MirStarVehicleRes)) end\n"
        "    local m=_G.MirStarMatchSkins or {}\n"
        "    if tonumber(m.bag or 0)>0 then out[#out+1]=\"bag=\"..tostring(tonumber(m.bag)) end\n"
        "    if tonumber(m.helmet or 0)>0 then out[#out+1]=\"helmet=\"..tostring(tonumber(m.helmet)) end\n"
        "    if tonumber(m.parachute or 0)>0 then out[#out+1]=\"para=\"..tostring(tonumber(m.parachute)) end\n"
        "    if tonumber(m.glide or 0)>0 then out[#out+1]=\"glide=\"..tostring(tonumber(m.glide)) end\n"
        "    if tonumber(m.plane or 0)>0 then out[#out+1]=\"plane=\"..tostring(tonumber(m.plane)) end\n"
        "    for wid,sid in pairs(_G.MirStarSkins or {}) do\n"
        "      if tonumber(wid) and tonumber(sid) and tonumber(sid)>0 then\n"
        "        out[#out+1]=\"gun:\"..tostring(tonumber(wid))..\"=\"..tostring(tonumber(sid))\n"
        "      end\n"
        "    end\n"
        "    for mslot,mres in pairs(_G.MirStarMotionSlots or {}) do\n"
        "      if tonumber(mslot) and tonumber(mres) and tonumber(mres)>0 then\n"
        "        out[#out+1]=\"motion:\"..tostring(tonumber(mslot))..\"=\"..tostring(tonumber(mres))\n"
        "      end\n"
        "    end\n"
        "    for st,sres in pairs(_G.MirStarVehicleSkinsBySubType or {}) do\n"
        "      if tonumber(st) and tonumber(sres) and tonumber(sres)>0 then\n"
        "        out[#out+1]=\"vehSt:\"..tostring(tonumber(st))..\"=\"..tostring(tonumber(sres))\n"
        "      end\n"
        "    end\n"
        "    for grp,sres in pairs(_G.MirStarVehicleSkinsByGroup or {}) do\n"
        "      if tonumber(grp) and tonumber(sres) and tonumber(sres)>0 then\n"
        "        out[#out+1]=\"vehGrp:\"..tostring(tonumber(grp))..\"=\"..tostring(tonumber(sres))\n"
        "      end\n"
        "    end\n"
        "    local payload=table.concat(out,\"\\n\")..\"\\n\"\n"
        "    _G.__MirStarBootPrefsRaw=payload\n"
        "    if io and io.open and type(_G.__MirStarPrefsPath)==\"string\" and _G.__MirStarPrefsPath~=\"\" then\n"
        "      local f=io.open(_G.__MirStarPrefsPath,\"w\")\n"
        "      if f then f:write(payload); f:close() end\n"
        "    end\n"
        "  end)\n"
        "end\n"
        "\n"
        "pcall(_G.MirStarLoadPrefs)\n"
        "\n"
        "-- Auto-watch ODPak download and invoke callback immediately when asset pack finishes\n"
        "local _odWatchGen={}\n"
        "_G.MirStarWatchOdPak=function(sid,onDone)\n"
        "  sid=tonumber(sid)\n"
        "  if not sid or sid<=0 then return end\n"
        "  pcall(function()\n"
        "    local PM=require(\"client.slua.logic.download.puffer.puffer_manager\")\n"
        "    local PC=require(\"client.slua.logic.download.puffer_const\")\n"
        "    if not (PM and PC and PM.GetState and PM.Download) then return end\n"
        "    if PM.GetState(PC.ENUM_DownloadType.ODPAK,{sid})==PC.ENUM_DownloadState.Done then\n"
        "      return\n"
        "    end\n"
        "    PM.Download(PC.ENUM_DownloadType.ODPAK,{sid})\n"
        "    if type(onDone)~=\"function\" then return end\n"
        "    local gen=(_odWatchGen[sid] or 0)+1\n"
        "    _odWatchGen[sid]=gen\n"
        "    local tries=0\n"
        "    local okT,t=pcall(require,\"common.time_ticker\")\n"
        "    if not (okT and t and t.AddTimerOnce) then return end\n"
        "    local function poll()\n"
        "      if _odWatchGen[sid]~=gen then return end\n"
        "      tries=tries+1\n"
        "      local done=false\n"
        "      pcall(function()\n"
        "        done=(PM.GetState(PC.ENUM_DownloadType.ODPAK,{sid})==PC.ENUM_DownloadState.Done)\n"
        "      end)\n"
        "      if done then\n"
        "        pcall(onDone)\n"
        "        return\n"
        "      end\n"
        "      if tries<30 then\n"
        "        pcall(function() t.AddTimerOnce(1.0,poll) end)\n"
        "      end\n"
        "    end\n"
        "    pcall(function() t.AddTimerOnce(1.0,poll) end)\n"
        "  end)\n"
        "end\n"
        "\n"
        "-- ============================================================================\n"
        "-- Auto Weapon Attachments Resolver (Pure Lua / Standalone Feature)\n"
        "-- By @SP3CTERIOS (https://t.me/SP3CTERIOS)\n"
        "-- ============================================================================\n"
        "local AutoAttachCache = {}\n"
        "local SLOT_KEYWORDS = {\n"
        "    [1]  = \"flash\",\n"
        "    [2]  = \"compensator\",\n"
        "    [3]  = \"suppressor\",\n"
        "    [4]  = \"quickdraw\",\n"
        "    [5]  = \"extended\",\n"
        "    [6]  = \"ext\",\n"
        "    [7]  = \"red dot\",\n"
        "    [8]  = \"holographic\",\n"
        "    [9]  = \"2x\",\n"
        "    [10] = \"3x\",\n"
        "    [11] = \"4x\",\n"
        "    [12] = \"6x\",\n"
        "    [13] = \"8x\",\n"
        "    [14] = \"vertical\",\n"
        "    [15] = \"angled\",\n"
        "    [16] = \"light\",\n"
        "    [17] = \"half\",\n"
        "    [18] = \"laser\",\n"
        "    [19] = \"thumb\",\n"
        "    [20] = \"cheek\",\n"
        "    [21] = \"stock\",\n"
        "    [22] = \"heavy\",\n"
        "}\n"
        "\n"
        "local function SP3CTER_ResolveWeaponAttachment(weaponSkinID, baseAttachID, slotIdx)\n"
        "    weaponSkinID = tonumber(weaponSkinID) or 0\n"
        "    baseAttachID = tonumber(baseAttachID) or 0\n"
        "    slotIdx = tonumber(slotIdx) or 0\n"
        "    if weaponSkinID <= 1100000000 or baseAttachID <= 0 then\n"
        "        return nil\n"
        "    end\n"
        "\n"
        "    local partsList = AutoAttachCache[weaponSkinID]\n"
        "    if not partsList then\n"
        "        partsList = {}\n"
        "        pcall(function()\n"
        "            local baseId = weaponSkinID\n"
        "            if CDataTable and CDataTable.GetTableData then\n"
        "                local okM, mCfg = pcall(CDataTable.GetTableData, \"WeaponMultiStateCfg\", weaponSkinID)\n"
        "                if okM and mCfg and mCfg.BaseID and tonumber(mCfg.BaseID) and tonumber(mCfg.BaseID) > 0 then\n"
        "                    baseId = tonumber(mCfg.BaseID)\n"
        "                end\n"
        "            end\n"
        "\n"
        "            local mgr = nil\n"
        "            if ModuleManager and ModuleManager.GetModule and ModuleManager.CommonModuleConfig then\n"
        "                local okMgr, m = pcall(ModuleManager.GetModule, ModuleManager.CommonModuleConfig.ItemUpgradeModule)\n"
        "                if okMgr then mgr = m end\n"
        "            end\n"
        "            if not mgr then\n"
        "                local okReq, m = pcall(require, \"client.logic.ItemUpgrade.ItemUpgradeModule\")\n"
        "                if okReq then mgr = m end\n"
        "            end\n"
        "\n"
        "            local gid = nil\n"
        "            if mgr and mgr.GetGroupID then\n"
        "                local okG, g = pcall(function() return mgr:GetGroupID(baseId) end)\n"
        "                if okG and g and tonumber(g) and tonumber(g) > 0 then gid = tonumber(g) end\n"
        "                if not gid and baseId ~= weaponSkinID then\n"
        "                    local okG2, g2 = pcall(function() return mgr:GetGroupID(weaponSkinID) end)\n"
        "                    if okG2 and g2 and tonumber(g2) and tonumber(g2) > 0 then gid = tonumber(g2) end\n"
        "                end\n"
        "            end\n"
        "            if not gid and CDataTable and CDataTable.GetTableDataByFilter then\n"
        "                for _, col in ipairs({ \"ItemId\", \"ItemID\" }) do\n"
        "                    local okF, fcfg = pcall(CDataTable.GetTableDataByFilter, \"ItemUpgradeConfig\", col, baseId)\n"
        "                    if okF and fcfg and fcfg.GroupID and tonumber(fcfg.GroupID) and tonumber(fcfg.GroupID) > 0 then\n"
        "                        gid = tonumber(fcfg.GroupID)\n"
        "                        break\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "            if not gid or not CDataTable then return end\n"
        "\n"
        "            local seen = {}\n"
        "            local function addPid(pid)\n"
        "                pid = tonumber(pid)\n"
        "                if not pid or pid <= 0 or seen[pid] then return end\n"
        "                seen[pid] = true\n"
        "\n"
        "                if CDataTable.GetTableData and mgr and mgr.GetLevelMatchedPartId then\n"
        "                    local okL, lcfg = pcall(CDataTable.GetTableData, \"ItemUpgradePartLevelMap\", pid)\n"
        "                    if okL and lcfg and lcfg.BasePartId then\n"
        "                        local okLM, matched = pcall(function() return mgr:GetLevelMatchedPartId(lcfg.BasePartId, gid, 9) end)\n"
        "                        if okLM and matched and tonumber(matched) and tonumber(matched) > 0 then\n"
        "                            pid = tonumber(matched)\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "\n"
        "                local okI, icfg = pcall(CDataTable.GetTableData, \"Item\", pid)\n"
        "                if okI and icfg then\n"
        "                    local nm = string.lower(tostring(icfg.ItemName or icfg.Name or icfg.name or \"\"))\n"
        "                    table.insert(partsList, { pid = pid, name = nm })\n"
        "                end\n"
        "            end\n"
        "\n"
        "            if mgr and mgr.GetPartsDic then\n"
        "                local okD, pdic = pcall(function() return mgr:GetPartsDic(gid, 9) end)\n"
        "                if okD and type(pdic) == \"table\" then\n"
        "                    for _, plist in pairs(pdic) do\n"
        "                        if type(plist) == \"table\" then\n"
        "                            for _, pid in ipairs(plist) do addPid(pid) end\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "            if CDataTable.GetTableByFilter then\n"
        "                local okC, cfgs = pcall(CDataTable.GetTableByFilter, \"ItemUpgradeUnLockConfig\", \"GroupID\", gid)\n"
        "                if okC and type(cfgs) == \"table\" then\n"
        "                    for _, info in pairs(cfgs) do\n"
        "                        if info then addPid(info.PartId or info.PartID) end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end)\n"
        "        AutoAttachCache[weaponSkinID] = partsList\n"
        "    end\n"
        "\n"
        "    if #partsList == 0 then return nil end\n"
        "\n"
        "    if CDataTable and CDataTable.GetTableData then\n"
        "        local okB, bcfg = pcall(CDataTable.GetTableData, \"Item\", baseAttachID)\n"
        "        if okB and bcfg then\n"
        "            local bname = string.lower(tostring(bcfg.ItemName or bcfg.Name or bcfg.name or \"\"))\n"
        "            if bname ~= \"\" then\n"
        "                for _, entry in ipairs(partsList) do\n"
        "                    if entry.name == bname or (entry.name ~= \"\" and (string.find(entry.name, bname, 1, true) or string.find(bname, entry.name, 1, true))) then\n"
        "                        return entry.pid\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    local kw = SLOT_KEYWORDS[slotIdx]\n"
        "    if kw then\n"
        "        for _, entry in ipairs(partsList) do\n"
        "            if entry.name ~= \"\" and string.find(entry.name, kw, 1, true) then\n"
        "                return entry.pid\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    return nil\n"
        "end\n"
        "_G.SP3CTER_ResolveWeaponAttachment = SP3CTER_ResolveWeaponAttachment\n"
        "\n"
        "-- TS lookup — do NOT claim entire 11e8..12e8 band (pollutes fashion + overlaps 08).\n"
        "\n"
        "local discoverGunSkins\n"
        "local function isOurs(id)\n"
        "  id=tonumber(id)\n"
        "  if not id then return false end\n"
        "  if injected[id] or injectedByRes[id] then return true end\n"
        "  return TS_BY_SID[id]~=nil\n"
        "end\n"
        "\n"
        "local function isGunListUI(self)\n"
        "  if type(self)~=\"table\" then return false end\n"
        "  if self.UpdateGunSkinList or self.CurrentGunID or self.OnClickButtonGun then return true end\n"
        "  if self.ShowEmptyGunSkinList or self.RefreshGunSkinList then return true end\n"
        "  return false\n"
        "end\n"
        "\n"
        "local function tlen(t)\n"
        "  if type(t)~=\"table\" then return 0 end\n"
        "  local n=#t\n"
        "  if n>0 then return n end\n"
        "  local c=0\n"
        "  for _ in pairs(t) do c=c+1 end\n"
        "  return c\n"
        "end\n"
        "\n"
        "local function firstSkinForWeapon(wid)\n"
        "  wid=tonumber(wid) or 0\n"
        "  local wl=TS_BY_WID[wid]\n"
        "  if wl and wl[1] then return wl[1] end\n"
        "  if discoverGunSkins then discoverGunSkins(wid) end\n"
        "  wl=TS_BY_WID[wid]\n"
        "  if wl and wl[1] then return wl[1] end\n"
        "  return nil\n"
        "end\n"
        "\n"
        "local okWL,WL=pcall(require,\"client.slua.logic.wardrobe.logic_wardrobe_new\")\n"
        "if not okWL or not WL then\n"
        "  _G.__MirStarGunsStatus=\"need_wardrobe_new\"\n"
        "  _G.__MirStarGunsHooked=false\n"
        "  pcall(function() if Client and Client.ClipBoardCopy then Client.ClipBoardCopy(\"need_wardrobe_new|hooked=false\") end end)\n"
        "  return\n"
        "end\n"
        "local okGun,wgl=pcall(require,\"client.slua.logic.wardrobe.logic_wardrobe_gun\")\n"
        "if not okGun or not wgl then\n"
        "  _G.__MirStarGunsStatus=\"need_wardrobe_gun\"\n"
        "  _G.__MirStarGunsHooked=false\n"
        "  pcall(function() if Client and Client.ClipBoardCopy then Client.ClipBoardCopy(\"need_wardrobe_gun|hooked=false\") end end)\n"
        "  return\n"
        "end\n"
        "local okAS,AS=pcall(require,\"client.logic.armory.logic_armory\")\n"
        "if not okAS or not AS then\n"
        "  _G.__MirStarGunsStatus=\"need_armory\"\n"
        "  _G.__MirStarGunsHooked=false\n"
        "  pcall(function() if Client and Client.ClipBoardCopy then Client.ClipBoardCopy(\"need_armory|hooked=false\") end end)\n"
        "  return\n"
        "end\n"
        "\n"
        "-- 4.5: ENUM_REQ_ItemUpgrade makes HandleWeaponSkinChange call UpdateCurrentGunAvatar\n"
        "local REQ_UPGRADE=AS.ENUM_REQ_ItemUpgrade or 3\n"
        "local REQ_WARDROBE=AS.ENUM_REQ_Wardrobe or 2\n"
        "\n"
        "-- Gates live on logic_wardrobe_new in 4.5 (not wardrobe_data).\n"
        "-- Only unlock TS gun skins — fashion click paths must keep stock gates (decompile PutOn/cloth crash).\n"
        "if not WL.__MirStarGateWrapped then\n"
        "  WL.__MirStarGateWrapped=true\n"
        "  local oCan,oChar,oIso,oIns=WL.IsCanUse,WL.IsCharacterUse,WL.IsItemIsolated,WL.GetWardrobeInsIdByResId\n"
        "  local function isGunSkinRes(resID)\n"
        "    resID=tonumber(resID)\n"
        "    if not resID or not isOurs(resID) then return false end\n"
        "    if resID>=612004000 and resID<616000000 then return true end\n"
        "    local ok,cfg=pcall(function() return CDataTable.GetTableData(\"Item\",resID) end)\n"
        "    if ok and cfg then\n"
        "      local mt=cfg.WardrobeMainTab or cfg.wardrobeMainTab\n"
        "      -- ENUM_WardrobePageType_Weapon == 4 in wardrobe_macro; reject Avatar(1)/etc.\n"
        "      if mt and mt~=4 and mt~=\"4\" then return false end\n"
        "    end\n"
        "    return true\n"
        "  end\n"
        "  WL.IsCanUse=function(self,resID) if isGunSkinRes(resID) then return true end return oCan and oCan(self,resID) end\n"
        "  WL.IsCharacterUse=function(self,resID) if isGunSkinRes(resID) then return true end return oChar and oChar(self,resID) end\n"
        "  WL.IsItemIsolated=function(self,resID) if isGunSkinRes(resID) then return false end return oIso and oIso(self,resID) end\n"
        "  WL.GetWardrobeInsIdByResId=function(self,resID)\n"
        "    resID=tonumber(resID)\n"
        "    if injectedByRes[resID] then return injectedByRes[resID] end\n"
        "    if isGunSkinRes(resID) then return resID end\n"
        "    return oIns and oIns(self,resID) or 0\n"
        "  end\n"
        "end\n"
        "\n"
        "-- Never ArrayHallDepotToCommonItem on fake rows — wardrobe_red_point:Touch + XSuit\n"
        "-- paths SIGSEGV (IPS string@address / FLuaDeadLoop under gun list rebuild).\n"
        "local function makeItem(resID,index,isWear)\n"
        "  resID=tonumber(resID)\n"
        "  local cfg\n"
        "  pcall(function() cfg=CDataTable.GetTableData(\"Item\",resID) end)\n"
        "  local name=tostring(resID)\n"
        "  if cfg then name=cfg.ItemName or cfg.itemName or name end\n"
        "  local sub=0\n"
        "  if cfg then sub=cfg.ItemSubType or cfg.itemSubType or 0 end\n"
        "  local q=6\n"
        "  if cfg then q=cfg.ItemQuality or cfg.itemQuality or 6 end\n"
        "  return {\n"
        "    index=index or 0,isUsing=isWear or false,showUseCount=true,isSelected=false,isSourceBook=false,hasLock=false,isRolewear=false,\n"
        "    itemName=name,count=1,lock_cnt=0,isNew=false,ins_id=resID,res_id=resID,color_id=0,pattern_id=0,validHours=0,\n"
        "    itemSubType=sub,expireTS=0,quality=q,hasLimitTime=false,High32Bits=0,Low19Bits=0,\n"
        "  }\n"
        "end\n"
        "\n"
        "local function synthesize(gunID)\n"
        "  local out={}\n"
        "  gunID=tonumber(gunID) or 0\n"
        "  if discoverGunSkins then discoverGunSkins(gunID) end\n"
        "  local curEquipped=tonumber(_G.MirStarSkins and _G.MirStarSkins[gunID]) or 0\n"
        "  local wl=TS_BY_WID[gunID]\n"
        "  if wl then\n"
        "    for i=1,#wl do\n"
        "      local sid=wl[i]\n"
        "      out[#out+1]=makeItem(sid,#out,(curEquipped>0 and sid==curEquipped))\n"
        "    end\n"
        "  end\n"
        "  return out\n"
        "end\n"
        "\n"
        "local function ensureDepotEntry(DE,sid)\n"
        "  -- Intentionally unused for mass inject. Decompile: fashion tabs walk DE._data\n"
        "  -- (mainTabType/subTabType). AddData of gun skins into shared depot = pollution/crash.\n"
        "  return false\n"
        "end\n"
        "\n"
        "-- Gun skin IDs for synthesize / equip only — never dump into HallDepot.\n"
        "local function sidsForGun(gunID)\n"
        "  local sids={}\n"
        "  gunID=tonumber(gunID) or 0\n"
        "  if discoverGunSkins then discoverGunSkins(gunID) end\n"
        "  local wl=TS_BY_WID[gunID]\n"
        "  if wl then\n"
        "    for i=1,#wl do sids[#sids+1]=wl[i] end\n"
        "  end\n"
        "  return sids\n"
        "end\n"
        "\n"
        "-- NO-OP: decompiled GetArrayHallDepotItemInfo returns entire entity:_data;\n"
        "-- Avatar/Helmet/Bag filter via IsValidCurrentPageItem(mainTabType,subTabType).\n"
        "-- Keep depot clean; use fake GetHallDepot*ByInsID + synthesize for gun UI only.\n"
        "local function forceDepot(onlySids)\n"
        "  return false\n"
        "end\n"
        "\n"
        "local _armoryFilled=false\n"
        "local DEFAULT_PREFER={\n"
        "  [101004]=1101004046, -- M416 Glacier (Lv. 7)\n"
        "  [101001]=1101001276, -- AKM Max\n"
        "  [101003]=1101003227, -- SCAR-L Max\n"
        "  [101008]=1101008154, -- M762 Max\n"
        "  [103003]=1103003099, -- AWM Max\n"
        "  [103001]=1103001202, -- Kar98k Max\n"
        "  [103002]=1103002156, -- M24 Max\n"
        "  [102002]=1102002446, -- UMP45 Max\n"
        "  [102001]=1102001151, -- UZI Max\n"
        "}\n"
        "local _discoveredGuns={}\n"
        "local _cachedUpgradeMgr=false\n"
        "local function getUpgradeModule()\n"
        "  if _cachedUpgradeMgr~=false then return _cachedUpgradeMgr end\n"
        "  local mgr=nil\n"
        "  pcall(function()\n"
        "    if ModuleManager and ModuleManager.GetModule and ModuleManager.CommonModuleConfig then\n"
        "      mgr=ModuleManager.GetModule(ModuleManager.CommonModuleConfig.ItemUpgradeModule)\n"
        "    end\n"
        "  end)\n"
        "  if not mgr then\n"
        "    pcall(function() mgr=require(\"client.logic.ItemUpgrade.ItemUpgradeModule\") end)\n"
        "  end\n"
        "  _cachedUpgradeMgr=mgr\n"
        "  return mgr\n"
        "end\n"
        "local function parseUpgradeLevelName(nm)\n"
        "  if type(nm)~=\"string\" or nm==\"\" then return nil,nil end\n"
        "  local bnm,lvStr=string.match(nm,\"^(.-)%s*%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)$\")\n"
        "  if bnm and lvStr then return bnm,tonumber(lvStr) end\n"
        "  bnm,lvStr=string.match(nm,\"^(.-)%s*%([^%d%(%)]*(%d+)%s*%)$\")\n"
        "  if bnm and lvStr then\n"
        "    local lv=tonumber(lvStr) or 0\n"
        "    if lv>=1 and lv<=12 then\n"
        "      -- Match localized level tags like (المستوى 7) / (مستوى 7) / (Cấp 7)\n"
        "      if string.find(nm,\"مستو\",1,true) or string.find(nm,\"Cấp\",1,true) or string.find(nm,\"级\",1,true) or string.find(nm,\"레벨\",1,true) then\n"
        "        return bnm,lv\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  return nil,nil\n"
        "end\n"
        "discoverGunSkins=function(wid)\n"
        "  if _G.__MirStarEnableAutoDiscover == false or _G.__MirStarSkipGunDiscover then return end\n"
        "  if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "    local okL,inL=pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "    if okL and not inL then return end\n"
        "  end\n"
        "  wid=tonumber(wid) or 0\n"
        "  local isThrow=(THROW_BASE[wid]~=nil)\n"
        "  if not isThrow and (wid<101000 or wid>109999) then return end\n"
        "  if _discoveredGuns[wid] then return end\n"
        "  _discoveredGuns[wid]=true\n"
        "  if not (CDataTable and CDataTable.GetTableData) then return end\n"
        "  local existingNames={}\n"
        "  local existingGroups={}\n"
        "  local upgMgr=(not isThrow) and getUpgradeModule() or nil\n"
        "  if TS_BY_WID[wid] then\n"
        "    for _,esid in ipairs(TS_BY_WID[wid]) do\n"
        "      local okE,ec=pcall(CDataTable.GetTableData,\"Item\",esid)\n"
        "      if okE and ec then\n"
        "        local enm=tostring(ec.ItemName or ec.itemName or \"\")\n"
        "        local bnm=parseUpgradeLevelName(enm) or enm\n"
        "        if bnm~=\"\" then existingNames[string.lower(bnm)]=true end\n"
        "      end\n"
        "      if upgMgr and upgMgr.GetGroupID then\n"
        "        local okG,gid=pcall(function() return upgMgr:GetGroupID(esid) end)\n"
        "        gid=okG and tonumber(gid) or 0\n"
        "        if gid and gid>0 then existingGroups[gid]=true end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  -- Exact PUBG Mobile skin ID formula: 1,000,000,000 + wid*1000 + sfx (e.g. M416 101004 -> 1101004xxx)\n"
        "  local base=isThrow and THROW_BASE[wid] or (1000000000+wid*1000)\n"
        "  local lvBest={}\n"
        "  local grpBest={}\n"
        "  local regulars={}\n"
        "  local maxSfx=isThrow and 400 or 998\n"
        "  local function probe(sid)\n"
        "    if TS_BY_SID[sid] then return true end\n"
        "    local ok,cfg=pcall(CDataTable.GetTableData,\"Item\",sid)\n"
        "    if not (ok and cfg) then return false end\n"
        "    local nm=tostring(cfg.ItemName or cfg.itemName or \"\")\n"
        "    if nm==\"\" or nm==\"New\" or string.sub(nm,1,5)==\"Item_\" or string.find(string.lower(nm),\"^test\") then return true end\n"
        "    if not isThrow then\n"
        "      local mt=tonumber(cfg.WardrobeMainTab or cfg.wardrobeMainTab)\n"
        "      if mt and mt==1 then return true end\n"
        "    end\n"
        "    local q=tonumber(cfg.ItemQuality or cfg.itemQuality) or 0\n"
        "    if isThrow then\n"
        "      if q>=3 or q==0 then\n"
        "        local key=string.lower(nm)\n"
        "        if not existingNames[key] then\n"
        "          regulars[#regulars+1]={sid=sid,q=q,lv=0,key=key}\n"
        "        end\n"
        "      end\n"
        "      return true\n"
        "    end\n"
        "    -- For Guns: strictly keep ONLY upgradable weapon skins at their MAX level (language-independent)!\n"
        "    local bnm,lv=parseUpgradeLevelName(nm)\n"
        "    local gid=0\n"
        "    if upgMgr and upgMgr.GetGroupID then\n"
        "      local okG,g=pcall(function() return upgMgr:GetGroupID(sid) end)\n"
        "      if okG and tonumber(g) and tonumber(g)>0 then gid=tonumber(g) end\n"
        "    end\n"
        "    if gid>0 then\n"
        "      if existingGroups[gid] then return true end\n"
        "      local cur=grpBest[gid]\n"
        "      local scoreLv=lv or 0\n"
        "      if not cur or scoreLv>cur.lv or (scoreLv==cur.lv and sid>cur.sid) then\n"
        "        grpBest[gid]={sid=sid,q=q,lv=scoreLv,key=bnm and string.lower(bnm) or nil,gid=gid}\n"
        "      end\n"
        "      return true\n"
        "    end\n"
        "    if bnm and lv and lv>=2 then\n"
        "      local key=string.lower(bnm)\n"
        "      if existingNames[key] then return true end\n"
        "      local cur=lvBest[key]\n"
        "      if not cur or lv>cur.lv or (lv==cur.lv and sid>cur.sid) then\n"
        "        lvBest[key]={sid=sid,q=q,lv=lv,key=key}\n"
        "      end\n"
        "    end\n"
        "    return true\n"
        "  end\n"
        "  for sfx=1,maxSfx do\n"
        "    probe(base+sfx)\n"
        "  end\n"
        "  local merged={}\n"
        "  for _,v in pairs(grpBest) do merged[#merged+1]=v end\n"
        "  for _,v in pairs(lvBest) do\n"
        "    if not (v.key and existingNames[v.key]) then merged[#merged+1]=v end\n"
        "  end\n"
        "  if isThrow then\n"
        "    for _,v in ipairs(regulars) do merged[#merged+1]=v end\n"
        "  end\n"
        "  table.sort(merged,function(a,b)\n"
        "    if (a.lv or 0)~=(b.lv or 0) then return (a.lv or 0)>(b.lv or 0) end\n"
        "    if (a.q or 0)~=(b.q or 0) then return (a.q or 0)>(b.q or 0) end\n"
        "    return (a.sid or 0)>(b.sid or 0)\n"
        "  end)\n"
        "  local bestSid=nil\n"
        "  local seenDisc={}\n"
        "  for _,it in ipairs(merged) do\n"
        "    if not (it.key and (existingNames[it.key] or seenDisc[it.key])) then\n"
        "      if it.key then seenDisc[it.key]=true end\n"
        "      if not bestSid then bestSid=it.sid end\n"
        "      regWeaponSkin(wid,it.sid)\n"
        "      injected[it.sid]=it.sid\n"
        "      injectedByRes[it.sid]=it.sid\n"
        "      if AS and AS.rsp_list then\n"
        "        AS.rsp_list.skin_list=AS.rsp_list.skin_list or {}\n"
        "        AS.rsp_list.skin_list[wid]=AS.rsp_list.skin_list[wid] or {}\n"
        "        AS.rsp_list.skin_list[wid][it.sid]=AS.rsp_list.skin_list[wid][it.sid] or {is_open=1}\n"
        "        AS.WardrobeInsList=AS.WardrobeInsList or {}\n"
        "        AS.WardrobeInsList[it.sid]=it.sid\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  if bestSid and not _G.MirStarSkins[wid] then\n"
        "    _G.MirStarSkins[wid]=bestSid\n"
        "    if AS and AS.rsp_list then\n"
        "      AS.rsp_list.install_list=AS.rsp_list.install_list or {}\n"
        "      AS.rsp_list.install_list[wid]={skin_id=bestSid}\n"
        "    end\n"
        "  end\n"
        "end\n"
        "_G.MirStarDiscoverGunSkins=discoverGunSkins\n"
        "local function fillArmory(force)\n"
        "  if _armoryFilled and not force then return _G.__MirStarSkinInjectCount or 0 end\n"
        "  AS.rsp_list=AS.rsp_list or {}\n"
        "  AS.rsp_list.skin_list=AS.rsp_list.skin_list or {}\n"
        "  AS.rsp_list.install_list=AS.rsp_list.install_list or {}\n"
        "  AS.WardrobeInsList=AS.WardrobeInsList or {}\n"
        "  local n=0\n"
        "  for _,e in ipairs(TS) do\n"
        "    local wid,sid=tonumber(e[1]),tonumber(e[2])\n"
        "    if wid and sid then\n"
        "      AS.rsp_list.skin_list[wid]=AS.rsp_list.skin_list[wid] or {}\n"
        "      AS.rsp_list.skin_list[wid][sid]={is_open=1}\n"
        "      AS.WardrobeInsList[sid]=sid\n"
        "      injected[sid]=sid\n"
        "      injectedByRes[sid]=sid\n"
        "      if not _G.MirStarSkins[wid] then\n"
        "        local pref=DEFAULT_PREFER[wid] or sid\n"
        "        _G.MirStarSkins[wid]=pref\n"
        "        AS.rsp_list.install_list[wid]={skin_id=pref}\n"
        "      elseif not AS.rsp_list.install_list[wid] then\n"
        "        AS.rsp_list.install_list[wid]={skin_id=_G.MirStarSkins[wid]}\n"
        "      end\n"
        "      n=n+1\n"
        "    end\n"
        "  end\n"
        "  -- Never ReBuildInitData — native rebuild during guns load → SIGSEGV@0 (IPS 014048).\n"
        "  _armoryFilled=true\n"
        "  _G.__MirStarSkinInjectCount=n\n"
        "  return n\n"
        "end\n"
        "_G.get_skin_id=function(wid)\n"
        "  wid=tonumber(wid)\n"
        "  if not wid then return nil end\n"
        "  if _G.MirStarSkins and _G.MirStarSkins[wid] then return _G.MirStarSkins[wid] end\n"
        "  if DEFAULT_PREFER[wid] then return DEFAULT_PREFER[wid] end\n"
        "  local first=firstSkinForWeapon(wid)\n"
        "  if first then return first end\n"
        "  return wid\n"
        "end\n"
        "_G.get_skin_id2=_G.get_skin_id\n"
        "\n"
        "local function mergeSkinList(skinList,gunID)\n"
        "  skinList=skinList or {}\n"
        "  gunID=tonumber(gunID) or 0\n"
        "  for _,e in ipairs(TS) do\n"
        "    if tonumber(e[1])==gunID then\n"
        "      local sid=tonumber(e[2])\n"
        "      if sid then skinList[sid]=skinList[sid] or {is_open=1} end\n"
        "    end\n"
        "  end\n"
        "  return skinList\n"
        "end\n"
        "\n"
        "-- Fashionbag is what WardrobeGunLogic:GetSkinIdByWeaponID reads on 4.5.\n"
        "local function syncFashionBag(weaponID,insID)\n"
        "  pcall(function()\n"
        "    local fbd=require(\"client.slua.logic.wardrobe.fashionbag.fashionbag_data\")\n"
        "    if fbd and fbd.UpdateCurrentFashionBagWeaponSkin then\n"
        "      fbd:UpdateCurrentFashionBagWeaponSkin(weaponID,insID)\n"
        "    end\n"
        "  end)\n"
        "end\n"
        "\n"
        "local function fakeDepotRow(sid)\n"
        "  sid=tonumber(sid)\n"
        "  local row={\n"
        "    insID=sid,resID=sid,count=1,lock_cnt=0,isNew=false,validHours=0,expireTS=0,\n"
        "    colorID=0,patternID=0,bConfigLoaded=false,itemQuality=6,\n"
        "  }\n"
        "  -- Stamp Weapon tab fields (WardrobeDataEntity:LoadConfigForData) so any\n"
        "  -- accidental fashion path that checks mainTabType still excludes Avatar pages.\n"
        "  pcall(function()\n"
        "    local cfg=CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"Item\",sid)\n"
        "    if not cfg then return end\n"
        "    row.itemType=cfg.ItemType or cfg.itemType\n"
        "    row.itemSubType=cfg.ItemSubType or cfg.itemSubType\n"
        "    row.mainTabType=cfg.WardrobeMainTab or cfg.wardrobeMainTab\n"
        "    row.subTabType=cfg.WardrobeTab or cfg.wardrobeTab\n"
        "    row.itemQuality=cfg.ItemQuality or cfg.itemQuality or 6\n"
        "    row.bConfigLoaded=true\n"
        "  end)\n"
        "  return row\n"
        "end\n"
        "\n"
        "-- 4.5: EquipWeapon no-ops when wardrobe weapon UI switch is closed.\n"
        "pcall(function()\n"
        "  if _G.__MirStarCheckOpenHooked then return end\n"
        "  if not LobbySystem or not LobbySystem.CheckOpen then return end\n"
        "  _G.__MirStarCheckOpenHooked=true\n"
        "  local o=LobbySystem.CheckOpen\n"
        "  LobbySystem.CheckOpen=function(id)\n"
        "    if BP_ENUM_WARDROBE_UI_WEAPON and id==BP_ENUM_WARDROBE_UI_WEAPON then return true end\n"
        "    return o(id)\n"
        "  end\n"
        "end)\n"
        "\n"
        "-- Depot hooks so GetSkinList intersection + UpdateCurrentGunAvatar can see our skins.\n"
        "pcall(function()\n"
        "  if _G.__MirStarDepotHooked then return end\n"
        "  local wd=require(\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "  if not wd then return end\n"
        "  _G.__MirStarDepotHooked=true\n"
        "  local oGet,oValid,oArr=wd.GetHallDepotItemDataByInsID,wd.GetValidHallDepotItemDataByInsID,wd.GetArrayHallDepotItemInfo\n"
        "  wd.GetHallDepotItemDataByInsID=function(self,insID)\n"
        "    insID=tonumber(insID)\n"
        "    local d=oGet and oGet(self,insID)\n"
        "    if d then d.expireTS=d.expireTS or 0; return d end\n"
        "    if isOurs(insID) then return fakeDepotRow(insID) end\n"
        "    return nil\n"
        "  end\n"
        "  wd.GetValidHallDepotItemDataByInsID=function(self,insID)\n"
        "    local d=oValid and oValid(self,insID)\n"
        "    if d then return d end\n"
        "    insID=tonumber(insID)\n"
        "    if isOurs(insID) then return fakeDepotRow(insID) end\n"
        "    return nil\n"
        "  end\n"
        "  -- Do NOT append TS guns here — stock already filters by DataSource/subtype.\n"
        "  -- Blind append put every gun skin into caps/helmets/bags → crash. Lookup fakes above are enough.\n"
        "  wd.GetArrayHallDepotItemInfo=function(self,DataSource)\n"
        "    return oArr and oArr(self,DataSource) or {}\n"
        "  end\n"
        "end)\n"
        "\n"
        "-- ODPAK before mesh — missing pack + multi-spawn left Glacier base M416 on lobby floor.\n"
        "local function ensureOdPak(sid)\n"
        "  sid=tonumber(sid)\n"
        "  if not sid or sid<=0 then return end\n"
        "  pcall(function()\n"
        "    local PM=require(\"client.slua.logic.download.puffer.puffer_manager\")\n"
        "    local PC=require(\"client.slua.logic.download.puffer_const\")\n"
        "    if not (PM and PC and PM.GetState and PM.Download) then return end\n"
        "    if PM.GetState(PC.ENUM_DownloadType.ODPAK,{sid})~=PC.ENUM_DownloadState.Done then\n"
        "      PM.Download(PC.ENUM_DownloadType.ODPAK,{sid})\n"
        "    end\n"
        "  end)\n"
        "end\n"
        "\n"
        "-- ONE canonical lobby path (FULL_SKIN): SetGunID + UpdateCurrentGunAvatar.\n"
        "-- Do NOT stack PutOn/CharEquip/CreateWeaponAndSkin/LAM — that orphans meshes on the floor.\n"
        "local function applyLobbyGunOnce(weaponID,insID,resID)\n"
        "  weaponID,insID,resID=tonumber(weaponID),tonumber(insID),tonumber(resID)\n"
        "  if not weaponID or not resID then return false end\n"
        "  if not insID or insID<=0 then insID=resID end\n"
        "  ensureOdPak(resID)\n"
        "  local steps={}\n"
        "  pcall(function() if DataMgr then DataMgr.Weapon_ID=weaponID end end)\n"
        "  pcall(function()\n"
        "    if wgl.SetPreviewGunResID then wgl:SetPreviewGunResID(0) end\n"
        "    if wgl.SetGunID then wgl:SetGunID(weaponID); steps[#steps+1]=\"SetGun\" end\n"
        "  end)\n"
        "  local ok=false\n"
        "  pcall(function()\n"
        "    if wgl.UpdateCurrentGunAvatar then\n"
        "      wgl:UpdateCurrentGunAvatar(weaponID,insID)\n"
        "      steps[#steps+1]=\"UpdateAvatar\"\n"
        "      ok=true\n"
        "    end\n"
        "  end)\n"
        "  if not ok then\n"
        "    pcall(function()\n"
        "      local LAM=require(\"client.logic.avatar.LobbyAvatarManager\")\n"
        "      if LAM and LAM.EquipWeapon then\n"
        "        LAM.EquipWeapon(tostring(DataMgr.roleData.uid),{weaponId=weaponID,skinId=resID},nil,true)\n"
        "        steps[#steps+1]=\"LAM\"\n"
        "        ok=true\n"
        "      end\n"
        "    end)\n"
        "  end\n"
        "  _G.__MirStarMeshSteps=table.concat(steps,\"+\")\n"
        "  return ok\n"
        "end\n"
        "\n"
        "local function forceLobbyGunMesh(weaponID,resID)\n"
        "  resID=tonumber(resID)\n"
        "  local ins=resID and (tonumber(injectedByRes[resID]) or resID) or 0\n"
        "  return applyLobbyGunOnce(weaponID,ins,resID)\n"
        "end\n"
        "\n"
        "local _attCache={}\n"
        "local EXPLICIT_ATT={\n"
        "  [1101004046]={[291004]=1010040461,[203008]=1010040462,[205005]=1010040463,[201010]=1010040474,[201009]=1010040475,[201011]=1010040476,[203001]=1010040470,[203002]=1010040469,[203003]=1010040468,[203014]=1010040467,[203004]=1010040466,[203015]=1010040481,[204012]=1010040471,[204011]=1010040472,[204013]=1010040473,[205002]=1010040480,[202002]=1010040479,[202006]=1010040478,[202001]=1010040477,[202004]=1010040482,[202005]=1010040483,[202007]=1010040484},\n"
        "  [1101004062]={[291004]=1010040611,[203008]=1010040612,[205005]=1010040613},\n"
        "  [1101004078]={[291004]=1010040781,[203008]=1010040782,[205005]=1010040783},\n"
        "  [1101004086]={[291004]=1010040861,[203008]=1010040862,[205005]=1010040863},\n"
        "  [1101004098]={[291004]=1010040981,[203008]=1010040982,[205005]=1010040983},\n"
        "  [1101004138]={[291004]=1010041381,[203008]=1010041382,[205005]=1010041383,[201010]=1010041136,[201009]=1010041137,[201011]=1010041138,[203001]=1010041128,[203002]=1010041127,[203003]=1010041126,[203014]=1010041125,[203004]=1010041124,[204012]=1010041134,[204011]=1010041129,[204013]=1010041135,[205002]=1010041146,[202002]=1010041145,[202001]=1010041139},\n"
        "  [1101004163]={[291004]=1010041631,[203008]=1010041632,[205005]=1010041633,[201009]=1010041574,[201011]=1010041575,[203001]=1010041566,[203002]=1010041565,[203003]=1010041564,[203014]=1010041560,[203004]=1010041554,[204012]=1010041568,[204011]=1010041569,[204013]=1010041567,[205002]=1010041579,[202002]=1010041578,[202001]=1010041576,[202006]=1010041577},\n"
        "  [1101004201]={[291004]=1010042011,[203008]=1010042012,[205005]=1010042013,[201010]=1010041956,[201009]=1010041957,[201011]=1010041958,[203001]=1010041948,[203002]=1010041947,[203003]=1010041946,[203014]=1010041945,[203004]=1010041944,[203015]=1010041967,[204012]=1010041949,[204011]=1010041950,[204013]=1010041955,[205002]=1010041966,[202002]=1010041965,[202001]=1010041959},\n"
        "  [1101004209]={[291004]=1010042073,[203008]=1010042083,[205005]=1010042093,[201009]=1010042037,[201011]=1010042039,[203001]=1010042029,[203002]=1010042028,[203003]=1010042027,[203014]=1010042026,[203004]=1010042025,[203015]=1010042024,[204012]=1010042034,[204011]=1010042035,[204013]=1010042036,[205002]=1010042047,[202002]=1010042046,[202001]=1010042044},\n"
        "  [1101004218]={[291004]=1010042153,[203008]=1010042163,[205005]=1010042173,[201010]=1010042128,[201009]=1010042127,[201011]=1010042129,[203001]=1010042119,[203002]=1010042118,[203003]=1010042117,[203014]=1010042116,[203004]=1010042115,[203015]=1010042114,[204012]=1010042124,[204011]=1010042125,[204013]=1010042126,[205002]=1010042137,[202002]=1010042136,[202001]=1010042134,[202004]=1010042138,[202005]=1010042139,[202007]=1010042144,[202006]=1010042135},\n"
        "}\n"
        "local COMMON_BASE_ATTS={\n"
        "  201001,201002,201003,201004,201005,201006,201007,201008,201009,201010,201011,201012,\n"
        "  202001,202002,202003,202004,202005,202006,202007,202008,\n"
        "  203001,203002,203003,203004,203005,203008,203014,203015,203018,\n"
        "  204001,204002,204003,204004,204005,204006,204007,204008,204009,204011,204012,204013,204014,\n"
        "  205001,205002,205003,205004,205005,205007,205009,\n"
        "}\n"
        "local function getAttMapForSkin(wid,resID)\n"
        "  wid,resID=tonumber(wid) or 0,tonumber(resID) or 0\n"
        "  if resID<1100000000 then return {} end\n"
        "  if _attCache[resID] then return _attCache[resID] end\n"
        "  local m={}\n"
        "  local defMagProbe=291000+(wid%1000)\n"
        "  if _G.SP3CTER_ResolveWeaponAttachment then\n"
        "    pcall(function()\n"
        "      local dm=_G.SP3CTER_ResolveWeaponAttachment(resID,defMagProbe,5)\n"
        "      if dm and dm>0 then m[defMagProbe]=dm end\n"
        "      for _,ba in ipairs(COMMON_BASE_ATTS) do\n"
        "        local pid=_G.SP3CTER_ResolveWeaponAttachment(resID,ba,0)\n"
        "        if pid and pid>0 then m[ba]=pid end\n"
        "      end\n"
        "    end)\n"
        "  end\n"
        "  if EXPLICIT_ATT[resID] then\n"
        "    for k,v in pairs(EXPLICIT_ATT[resID]) do if not m[k] then m[k]=v end end\n"
        "  end\n"
        "  local sub10=(resID-1000000000)*10\n"
        "  local defMag=291000+(wid%1000)\n"
        "  pcall(function()\n"
        "    if not (CDataTable and CDataTable.GetTableData) then return end\n"
        "    local function tryCand(cand)\n"
        "      local ok,cfg=pcall(CDataTable.GetTableData,\"Item\",cand)\n"
        "      if not (ok and cfg) then return end\n"
        "      local p=tonumber(cfg.ParentItemID or cfg.parent_id or cfg.BaseItemID or cfg.OriginalItemID or cfg.RelationItemID or 0) or 0\n"
        "      if p>=201000 and p<=299999 and not m[p] then m[p]=cand end\n"
        "    end\n"
        "    for d=-85,45 do tryCand(sub10+d) end\n"
        "    local ok1,c1=pcall(CDataTable.GetTableData,\"Item\",sub10+1)\n"
        "    if ok1 and c1 and not m[defMag] then m[defMag]=sub10+1 end\n"
        "    local ok2,c2=pcall(CDataTable.GetTableData,\"Item\",sub10+2)\n"
        "    if ok2 and c2 then\n"
        "      if wid==101004 and not m[203008] then m[203008]=sub10+2\n"
        "      elseif wid==101002 and not m[205007] then m[205007]=sub10+2\n"
        "      elseif wid==105001 and not m[205009] then m[205009]=sub10+2 end\n"
        "    end\n"
        "    local ok3,c3=pcall(CDataTable.GetTableData,\"Item\",sub10+3)\n"
        "    if ok3 and c3 and wid==101004 and not m[205005] then m[205005]=sub10+3 end\n"
        "  end)\n"
        "  if m[defMag] then\n"
        "    if not m[204011] then m[204011]=m[defMag] end\n"
        "    if not m[204012] then m[204012]=m[defMag] end\n"
        "    if not m[204013] then m[204013]=m[defMag] end\n"
        "  end\n"
        "  _attCache[resID]=m\n"
        "  return m\n"
        "end\n"
        "_G.MirStarGetAttMap=getAttMapForSkin\n"
        "\n"
        "local function equipWeaponSkin(weaponID,insID,keepPrevMain)\n"
        "  weaponID,insID=tonumber(weaponID),tonumber(insID)\n"
        "  if not weaponID or not insID or not isOurs(insID) then return false end\n"
        "  local resID=tonumber(injectedByRes[insID]) or insID\n"
        "  pcall(fillArmory)\n"
        "  ensureOdPak(resID)\n"
        "  if not keepPrevMain then\n"
        "    _G.MirStarLobbyMainWeaponID=weaponID\n"
        "    pcall(function() if DataMgr then DataMgr.Weapon_ID=weaponID end end)\n"
        "  end\n"
        "  local attMap=getAttMapForSkin(weaponID,resID)\n"
        "  local partList={}\n"
        "  for baseAtt,attSkin in pairs(attMap) do\n"
        "    partList[baseAtt]=attSkin\n"
        "    injected[attSkin]=attSkin\n"
        "    injectedByRes[attSkin]=attSkin\n"
        "    AS.WardrobeInsList[attSkin]=attSkin\n"
        "    ensureOdPak(attSkin)\n"
        "  end\n"
        "\n"
        "  AS.rsp_list.install_list[weaponID]={skin_id=insID,part_skins=partList,wear_part_list=partList,attachment_list=partList}\n"
        "  AS.WardrobeInsList[resID]=insID\n"
        "  AS.rsp_list.skin_list[weaponID]=AS.rsp_list.skin_list[weaponID] or {}\n"
        "  AS.rsp_list.skin_list[weaponID][resID]={is_open=1,part_skins=partList,wear_part_list=partList,attachment_list=partList}\n"
        "  syncFashionBag(weaponID,insID)\n"
        "  _G.MirStarSkins[weaponID]=insID\n"
        "  _G.__MirStarLobbyWeapons[weaponID]={resID=resID,insID=insID,parts=partList}\n"
        "  pcall(function() if DataMgr and DataMgr.InitWeaponData then DataMgr.InitWeaponData(weaponID,resID,insID) end end)\n"
        "\n"
        "  pcall(function()\n"
        "    local HT=require(\"client.logic.lobby.hall_theme_utils\")\n"
        "    if HT and HT.proc_skin_list_chg then\n"
        "      local bagIdx=0\n"
        "      pcall(function()\n"
        "        local fbd=require(\"client.slua.logic.wardrobe.fashionbag.fashionbag_data\")\n"
        "        if fbd and fbd.GetFashionBagUseIndex then bagIdx=fbd:GetFashionBagUseIndex() or 0 end\n"
        "      end)\n"
        "      HT.proc_skin_list_chg(\"weapon_skin\",weaponID,insID,bagIdx,partList)\n"
        "    end\n"
        "  end)\n"
        "\n"
        "  if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "  -- Single mesh apply — never also call install_weapon_skin_rsp (stock re-applies avatar).\n"
        "  local meshOk=applyLobbyGunOnce(weaponID,insID,resID)\n"
        "  if _G.MirStarWatchOdPak then\n"
        "    _G.MirStarWatchOdPak(resID,function()\n"
        "      local cur=_G.__MirStarLobbyWeapons[weaponID]\n"
        "      if cur and tonumber(cur.insID)==insID then applyLobbyGunOnce(weaponID,insID,resID) end\n"
        "    end)\n"
        "  end\n"
        "  pcall(function()\n"
        "    local t=require(\"common.time_ticker\")\n"
        "    if t and t.AddTimerOnce then\n"
        "      t.AddTimerOnce(1.2,function()\n"
        "        local cur=_G.__MirStarLobbyWeapons[weaponID]\n"
        "        if cur and tonumber(cur.insID)==insID then applyLobbyGunOnce(weaponID,insID,resID) end\n"
        "      end)\n"
        "    end\n"
        "  end)\n"
        "\n"
        "  pcall(function()\n"
        "    if EventSystem and EVENTTYPE_ARMORY and EVENTID_ARMORY_EQUIP_STAT_CHANGE then\n"
        "      EventSystem:postEvent(EVENTTYPE_ARMORY,EVENTID_ARMORY_EQUIP_STAT_CHANGE,resID)\n"
        "    end\n"
        "    if EventSystem and EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN then\n"
        "      EventSystem:postEvent(EVENTTYPE_WARDROBE,EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN,resID)\n"
        "    end\n"
        "  end)\n"
        "  return meshOk\n"
        "end\n"
        "\n"
        "local _reapplyGen=0\n"
        "local function reapplyLobbyEquipped()\n"
        "  if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "    local ok,inLobby=pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "    if ok and not inLobby then return false end\n"
        "  end\n"
        "  _reapplyGen=_reapplyGen+1\n"
        "  local gen=_reapplyGen\n"
        "  pcall(fillArmory)\n"
        "  -- Never forceDepot — shared HallDepot is fashion+gun source (decompile).\n"
        "  local mainWid=tonumber(_G.MirStarLobbyMainWeaponID) or 0\n"
        "  if mainWid<=0 then pcall(function() mainWid=tonumber(DataMgr.Weapon_ID) or 0 end) end\n"
        "  if mainWid<=0 then mainWid=101004 end\n"
        "  pcall(function() if DataMgr then DataMgr.Weapon_ID=mainWid end end)\n"
        "  local wantedSid=tonumber(_G.MirStarSkins[mainWid]) or 0\n"
        "  local cch=_G.__MirStarLobbyWeapons\n"
        "  local mw=cch[mainWid]\n"
        "  if wantedSid>0 and (not mw or tonumber(mw.resID)~=wantedSid) then\n"
        "    mw=nil\n"
        "  end\n"
        "  if not (mw and mw.insID and isOurs(mw.insID)) then\n"
        "    local sid=(wantedSid>0 and wantedSid) or firstSkinForWeapon(mainWid) or firstSkinForWeapon(101004)\n"
        "    if sid then\n"
        "      if not isOurs(sid) then\n"
        "        TS[#TS+1]={mainWid,sid}; TS_BY_SID[sid]=mainWid\n"
        "        TS_BY_WID[mainWid]=TS_BY_WID[mainWid] or {}; TS_BY_WID[mainWid][#TS_BY_WID[mainWid]+1]=sid\n"
        "        injected[sid]=sid; injectedByRes[sid]=sid\n"
        "      end\n"
        "      if gen~=_reapplyGen then return false end\n"
        "      local okEq=equipWeaponSkin(mainWid,sid,true)\n"
        "      mw=cch[mainWid]\n"
        "      _G.__MirStarLobbyEquip=(okEq and (\"EQUIP:\"..tostring(mw and mw.resID or 0)..\":\"..tostring(_G.__MirStarMeshSteps or \"\")) or \"EQUIP_PENDING\")\n"
        "      return okEq\n"
        "    end\n"
        "    return false\n"
        "  end\n"
        "  if gen~=_reapplyGen then return false end\n"
        "  local okEquip=applyLobbyGunOnce(mainWid,mw.insID,mw.resID)\n"
        "  -- Do NOT post UPDATE_AVATAR_LIST — rebuilds caps/helmets/bags while gun mesh applies.\n"
        "  _G.__MirStarLobbyEquip=(okEquip and (\"EQUIP:\"..tostring(mw.resID)..\":\"..tostring(_G.__MirStarMeshSteps or \"\")) or \"EQUIP_PENDING\")\n"
        "  return okEquip and true or false\n"
        "end\n"
        "\n"
        "_G.MirStarEquipWeaponSkin=equipWeaponSkin\n"
        "_G.MirStarReapplyLobbyEquipped=reapplyLobbyEquipped\n"
        "_G.MirStarRegisterAndEquipGun=function(wid,sid,makeMain)\n"
        "  wid,sid=tonumber(wid),tonumber(sid)\n"
        "  if not wid or not sid or wid<=0 or sid<=0 then return false end\n"
        "  pcall(fillArmory)\n"
        "  if not TS_BY_SID[sid] then\n"
        "    TS[#TS+1]={wid,sid}\n"
        "    TS_BY_SID[sid]=wid\n"
        "    TS_BY_WID[wid]=TS_BY_WID[wid] or {}\n"
        "    TS_BY_WID[wid][#TS_BY_WID[wid]+1]=sid\n"
        "  end\n"
        "  injected[sid]=sid\n"
        "  injectedByRes[sid]=sid\n"
        "  if AS and AS.rsp_list then\n"
        "    AS.rsp_list.skin_list=AS.rsp_list.skin_list or {}\n"
        "    AS.rsp_list.skin_list[wid]=AS.rsp_list.skin_list[wid] or {}\n"
        "    AS.rsp_list.skin_list[wid][sid]=AS.rsp_list.skin_list[wid][sid] or {is_open=1}\n"
        "    AS.WardrobeInsList=AS.WardrobeInsList or {}\n"
        "    AS.WardrobeInsList[sid]=sid\n"
        "  end\n"
        "  _G.MirStarSkins[wid]=sid\n"
        "  if makeMain then\n"
        "    _G.MirStarLobbyMainWeaponID=wid\n"
        "    pcall(function() if DataMgr then DataMgr.Weapon_ID=wid end end)\n"
        "    return equipWeaponSkin(wid,sid,false)\n"
        "  else\n"
        "    local attMap=getAttMapForSkin(wid,sid)\n"
        "    if AS and AS.rsp_list and AS.rsp_list.install_list then\n"
        "      AS.rsp_list.install_list[wid]={skin_id=sid,part_skins=attMap,wear_part_list=attMap,attachment_list=attMap}\n"
        "    end\n"
        "    syncFashionBag(wid,sid)\n"
        "    if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "    return true\n"
        "  end\n"
        "end\n"
        "_G.MirStarForceLobbyGunMesh=function(weaponID,resID)\n"
        "  resID=tonumber(resID)\n"
        "  local ins=resID and (tonumber(injectedByRes[resID]) or resID) or 0\n"
        "  return applyLobbyGunOnce(weaponID,ins,resID)\n"
        "end\n"
        "_G.MirStarEnsureOdPak=ensureOdPak\n"
        "\n"
        "-- GetSkinList: synthesize only. Stock orig walks FULL HallDepot (08 = 12k rows) →\n"
        "-- FLuaDeadLoop / SIGSEGV on gun tab (IPS 185153 string-as-pointer).\n"
        "do\n"
        "  local orig=wgl.__MirStarOrigGetSkinList or wgl.GetSkinList\n"
        "  wgl.__MirStarOrigGetSkinList=orig\n"
        "  wgl.GetSkinList=function(self,skinList,sortViaTime,gunID,DataSource,tExtraData)\n"
        "    pcall(fillArmory) -- once; maps only\n"
        "    gunID=tonumber(gunID) or 0\n"
        "    if gunID==0 and self and self.GetGunID then pcall(function() gunID=tonumber(self:GetGunID()) or 0 end) end\n"
        "    if gunID==0 and self and self.GetKeepGunID then pcall(function() gunID=tonumber(self:GetKeepGunID()) or 0 end) end\n"
        "    if gunID==0 then gunID=101004 end\n"
        "    local out=synthesize(gunID)\n"
        "    _G.__MirStarLastGunList={gunID=gunID,n=tlen(out),via=\"syn-only\"}\n"
        "    -- Prefetch at most 3 ODPAKs (full list download inside GetSkinList dead-loops).\n"
        "    pcall(function()\n"
        "      local n=0\n"
        "      for _,it in ipairs(out or {}) do\n"
        "        if n>=3 then break end\n"
        "        local sid=tonumber(it and it.res_id)\n"
        "        if sid and isOurs(sid) then ensureOdPak(sid); n=n+1 end\n"
        "      end\n"
        "    end)\n"
        "    return out or {}\n"
        "  end\n"
        "  wgl._MirStarGetSkinListHooked=true\n"
        "end\n"
        "\n"
        "-- Fashionbag GetSkinIdByWeaponID (wardrobe) + armory install_list fallback.\n"
        "do\n"
        "  local o=wgl.GetSkinIdByWeaponID\n"
        "  wgl.GetSkinIdByWeaponID=function(self,wid)\n"
        "    wid=tonumber(wid)\n"
        "    local prefer=_G.MirStarSkins[wid]\n"
        "    if prefer and isOurs(prefer) then return prefer end\n"
        "    local entry=AS.rsp_list and AS.rsp_list.install_list and AS.rsp_list.install_list[wid]\n"
        "    local sid=entry and tonumber(entry.skin_id)\n"
        "    if sid and isOurs(sid) then return sid end\n"
        "    if o then return o(self,wid) end\n"
        "    return 0\n"
        "  end\n"
        "end\n"
        "\n"
        "do\n"
        "  local og=AS.__MirStarOrigGetSkinListByWid or AS.GetSkinListByWeaponID\n"
        "  AS.__MirStarOrigGetSkinListByWid=og\n"
        "  AS.GetSkinListByWeaponID=function(wid)\n"
        "    wid=tonumber(wid) or 0\n"
        "    if discoverGunSkins then discoverGunSkins(wid) end\n"
        "    -- Prefer inject maps only — stock og can walk armory∩depot (slow/crash with 08).\n"
        "    local base={}\n"
        "    local has=false\n"
        "    local wl=TS_BY_WID[wid]\n"
        "    if wl then\n"
        "      for i=1,#wl do base[wl[i]]={is_open=1}; has=true end\n"
        "    end\n"
        "    if has then return base end\n"
        "    return mergeSkinList((og and og(wid)) or {},wid)\n"
        "  end\n"
        "end\n"
        "\n"
        "if not AS._MirStarRspHooked then\n"
        "  AS._MirStarRspHooked=true\n"
        "  local oa=AS.get_weapon_skin_list_rsp\n"
        "  if type(oa)==\"function\" then\n"
        "    AS.get_weapon_skin_list_rsp=function(...)\n"
        "      local r=oa(...)\n"
        "      pcall(fillArmory)\n"
        "      return r\n"
        "    end\n"
        "  end\n"
        "end\n"
        "\n"
        "if not AS._MirStarInstallHooked then\n"
        "  AS._MirStarInstallHooked=true\n"
        "  local _ri=AS.install_weapon_skin\n"
        "  AS.install_weapon_skin=function(cd,wid,iid)\n"
        "    iid=tonumber(iid)\n"
        "    if iid and isOurs(iid) then\n"
        "      -- One local equip path — do not reapply (avoids second mesh spawn).\n"
        "      equipWeaponSkin(wid,iid)\n"
        "    else\n"
        "      _ri(cd,wid,iid)\n"
        "    end\n"
        "  end\n"
        "end\n"
        "\n"
        "if not AS._MirStarUninstallHooked then\n"
        "  AS._MirStarUninstallHooked=true\n"
        "  local _ru=AS.uninstall_weapon_skin\n"
        "  AS.uninstall_weapon_skin=function(cd,wid)\n"
        "    local cur=AS.GetSkinIdByWeaponID and AS.GetSkinIdByWeaponID(wid)\n"
        "    if isOurs(cur) then\n"
        "      pcall(AS.uninstall_weapon_skin_rsp,cd or REQ_WARDROBE,0,wid)\n"
        "      _G.MirStarSkins[wid]=nil\n"
        "      _G.__MirStarLobbyWeapons[wid]=nil\n"
        "      if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "    else\n"
        "      _ru(cd,wid)\n"
        "    end\n"
        "  end\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "  if _G.__MirStarArmoryHandlerHooked then return end\n"
        "  _G.__MirStarArmoryHandlerHooked=true\n"
        "  local AH=require(\"client.network.Protocol.ArmoryHandler\")\n"
        "  if not (AH and AH.send_install_weapon_skin) then return end\n"
        "  local o=AH.send_install_weapon_skin\n"
        "  AH.send_install_weapon_skin=function(cd,wid,ins)\n"
        "    ins=tonumber(ins)\n"
        "    if ins and isOurs(ins) then\n"
        "      equipWeaponSkin(wid,ins)\n"
        "      return\n"
        "    end\n"
        "    return o(cd,wid,ins)\n"
        "  end\n"
        "end)\n"
        "\n"
        "pcall(function()\n"
        "  if _G.__MirStarInitDataHooked then return end\n"
        "  _G.__MirStarInitDataHooked=true\n"
        "  local WDE=require(\"client.slua.logic.wardrobe.WardrobeDataEntity\")\n"
        "  if WDE and WDE.InitData then\n"
        "    local orig=WDE.InitData\n"
        "    WDE.InitData=function(self,pkg)\n"
        "      local r=orig(self,pkg)\n"
        "      -- Armory maps only — never re-AddData guns into shared HallDepot after stock InitData.\n"
        "      pcall(fillArmory)\n"
        "      return r\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "\n"
        "-- CRITICAL: class() blocks __newindex — patch __inner_impl + rawset live instances.\n"
        "-- Stock ShowEmpty/RefreshGunSkinList wipe LoopScroll AFTER a good list; defeat instance cache.\n"
        "_G.ArmorySystem = AS\n"
        "_G.logic_wardrobe_gun = wgl\n"
        "package.loaded[\"client.logic.armory.logic_armory\"] = AS\n"
        "package.loaded[\"client.slua.logic.wardrobe.logic_wardrobe_gun\"] = wgl\n"
        "\n"
        "-- Claim list ready — do NOT call OnGunSkinListRes here (native refresh → SIGSEGV@0).\n"
        "pcall(function()\n"
        "  wgl.HasGunSkinList=function() return true end\n"
        "end)\n"
        "\n"
        "local WG_IMPL_REF\n"
        "local WG_CLASS\n"
        "local ORIG_SHOW_EMPTY_REF\n"
        "\n"
        "-- Minimal guns load: unhide grid (if previously hidden by empty gun) + LoopScrollGrid_Normal:SetData.\n"
        "-- Extra UpdateItemList / tags / WidgetSwitcher / OnGunSkinListRes → null native (IPS 014048).\n"
        "local function applyListToGunUI(self, list, gunID)\n"
        "  if not self or tlen(list)==0 then return false end\n"
        "  local g=self.LoopScrollGrid_Normal\n"
        "  if not (g and type(g.SetData)==\"function\") then return false end\n"
        "  local curGid=tonumber(gunID) or tonumber(self.CurrentGunID) or 0\n"
        "  _G.__MirStarGunListShield={\n"
        "    list=list,\n"
        "    gunID=curGid,\n"
        "    ui=self,\n"
        "    grid=g,\n"
        "  }\n"
        "  local ok=false\n"
        "  pcall(function()\n"
        "    if ORIG_SHOW_EMPTY_REF then\n"
        "      pcall(ORIG_SHOW_EMPTY_REF,self,false,true)\n"
        "    end\n"
        "    if g.SetVisibility then\n"
        "      pcall(function() g:SetVisibility(0) end)\n"
        "    end\n"
        "    if not g._MirStarSetDataHook then\n"
        "      g._MirStarSetDataHook=true\n"
        "      local oSet=g.SetData\n"
        "      g.SetData=function(this,data)\n"
        "        if (not data or (type(data)==\"table\" and #data==0))\n"
        "            and _G.__MirStarGunListShield and _G.__MirStarGunListShield.list\n"
        "            and _G.__MirStarGunListShield.grid==g then\n"
        "          local shUi=_G.__MirStarGunListShield.ui\n"
        "          local liveGid=tonumber(shUi and shUi.CurrentGunID) or 0\n"
        "          if liveGid==0 or liveGid==_G.__MirStarGunListShield.gunID then\n"
        "            data=_G.__MirStarGunListShield.list\n"
        "          end\n"
        "        end\n"
        "        return oSet(this,data)\n"
        "      end\n"
        "    end\n"
        "    g:SetData(list)\n"
        "    ok=true\n"
        "  end)\n"
        "  return ok\n"
        "end\n"
        "\n"
        "local function forceShowGunList(self,gunID)\n"
        "  pcall(fillArmory)\n"
        "  gunID=tonumber(gunID) or 0\n"
        "  if gunID==0 then pcall(function() gunID=tonumber(self and self.CurrentGunID) or 0 end) end\n"
        "  if gunID==0 and wgl.GetGunID then pcall(function() gunID=tonumber(wgl:GetGunID()) or 0 end) end\n"
        "  if gunID==0 and DataMgr then pcall(function() gunID=tonumber(DataMgr.Weapon_ID) or 0 end) end\n"
        "  if gunID==0 then gunID=101004 end\n"
        "  local list=synthesize(gunID)\n"
        "  if tlen(list)==0 then\n"
        "    -- Retry on-demand discovery strictly for THIS weapon (never substitute another weapon or grenades!)\n"
        "    _discoveredGuns[gunID]=nil\n"
        "    list=synthesize(gunID)\n"
        "  end\n"
        "  if tlen(list)==0 then\n"
        "    if _G.__MirStarGunListShield and _G.__MirStarGunListShield.ui==self then\n"
        "      _G.__MirStarGunListShield=nil\n"
        "    end\n"
        "    _G.__MirStarLastGunList={gunID=gunID,n=0,via=\"ui-empty\"}\n"
        "    return false\n"
        "  end\n"
        "  local applied=applyListToGunUI(self,list,gunID)\n"
        "  -- No delayed retry on stale self — dispatch→SetData after tab close = SIGSEGV@0.\n"
        "  _G.__MirStarLastGunList={gunID=gunID,n=tlen(list),via=applied and \"ui-ok\" or \"ui-pending\"}\n"
        "  return applied and true or false\n"
        "end\n"
        "\n"
        "local function bindGunInstance(ins)\n"
        "  if not ins then return end\n"
        "  pcall(function()\n"
        "    -- class.lua EnableLuaClassIndexCache rawsets stock methods onto the instance.\n"
        "    -- Clear stale cache so __index picks patched __inner_impl (4.5 class.lua).\n"
        "    for _,k in ipairs({\"UpdateGunSkinList\",\"RefreshGunSkinList\",\"ShowEmptyGunSkinList\",\"OnShow\",\"OnClickButtonGun\",\"UpdateItemList\"}) do\n"
        "      rawset(ins,k,nil)\n"
        "    end\n"
        "    if WG_IMPL_REF then\n"
        "      rawset(ins,\"UpdateGunSkinList\",WG_IMPL_REF.UpdateGunSkinList)\n"
        "      rawset(ins,\"RefreshGunSkinList\",WG_IMPL_REF.RefreshGunSkinList)\n"
        "      rawset(ins,\"ShowEmptyGunSkinList\",WG_IMPL_REF.ShowEmptyGunSkinList)\n"
        "      if WG_IMPL_REF.OnShow then rawset(ins,\"OnShow\",WG_IMPL_REF.OnShow) end\n"
        "      if WG_IMPL_REF.OnClickButtonGun then rawset(ins,\"OnClickButtonGun\",WG_IMPL_REF.OnClickButtonGun) end\n"
        "    end\n"
        "    -- Block empty wipes on this instance\n"
        "    local oUpdate=rawget(ins,\"UpdateItemList\") or (ins.__class and ins.__class.__super and ins.__class.__super.UpdateItemList)\n"
        "    rawset(ins,\"UpdateItemList\",function(self,itemListTable)\n"
        "      if (not itemListTable or tlen(itemListTable)==0)\n"
        "          and _G.__MirStarGunListShield and _G.__MirStarGunListShield.list\n"
        "          and (_G.__MirStarGunListShield.ui==self or isGunListUI(self)) then\n"
        "        local liveGid=tonumber(self and self.CurrentGunID) or 0\n"
        "        if liveGid==0 or liveGid==_G.__MirStarGunListShield.gunID then\n"
        "          itemListTable=_G.__MirStarGunListShield.list\n"
        "        end\n"
        "      end\n"
        "      if WG_CLASS and WG_CLASS.__super and WG_CLASS.__super.UpdateItemList then\n"
        "        return WG_CLASS.__super.UpdateItemList(self,itemListTable)\n"
        "      end\n"
        "      if oUpdate then return oUpdate(self,itemListTable) end\n"
        "      if self.LoopScrollGrid_Normal and self.LoopScrollGrid_Normal.SetData then\n"
        "        self.LoopScrollGrid_Normal:SetData(itemListTable or {})\n"
        "      end\n"
        "    end)\n"
        "  end)\n"
        "  -- Do not force-paint list here — wait for UpdateGunSkinList/Refresh (avoids boot null).\n"
        "end\n"
        "\n"
        "local function findGunUIs()\n"
        "  local out={}\n"
        "  local seen={}\n"
        "  local function add(o)\n"
        "    if type(o)~=\"table\" or seen[o] then return end\n"
        "    local isGun=false\n"
        "    pcall(function()\n"
        "      if o.UpdateGunSkinList or o.ShowEmptyGunSkinList or o.RefreshGunSkinList then\n"
        "        isGun=true\n"
        "      elseif o.LoopScrollGrid_Normal and (o.CurrentGunID~=nil or o.CurrentGunType~=nil) then\n"
        "        isGun=true\n"
        "      end\n"
        "    end)\n"
        "    if isGun then seen[o]=true; out[#out+1]=o end\n"
        "  end\n"
        "  local function walk(ui)\n"
        "    if not ui then return end\n"
        "    add(ui)\n"
        "    pcall(function() add(ui.curIns) end)\n"
        "    for _,key in ipairs({\"childList\",\"child_list\",\"Children\",\"children\",\"subUIList\",\"pageList\",\"tabList\",\"_children\"}) do\n"
        "      local t=ui[key]\n"
        "      if type(t)==\"table\" then\n"
        "        for _,ch in pairs(t) do add(ch); pcall(function() walk(ch) end) end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  pcall(function()\n"
        "    if UIManager and UIManager.UI_Config and UIManager.GetUI then\n"
        "      walk(UIManager.GetUI(UIManager.UI_Config.wardrobe))\n"
        "    end\n"
        "  end)\n"
        "  pcall(function()\n"
        "    local mgr=require(\"client.slua_ui_framework.manager\")\n"
        "    if not mgr then return end\n"
        "    local function tryCfg(cfg)\n"
        "      if not cfg or not mgr.GetUI then return end\n"
        "      walk(mgr.GetUI(cfg))\n"
        "    end\n"
        "    if mgr.UI_Config then\n"
        "      tryCfg(mgr.UI_Config.wardrobe)\n"
        "      tryCfg(mgr.UI_Config.Wardrobe)\n"
        "      for k,cfg in pairs(mgr.UI_Config) do\n"
        "        if type(k)==\"string\" and k:lower():find(\"wardrob\") then tryCfg(cfg) end\n"
        "      end\n"
        "    end\n"
        "  end)\n"
        "  _G.__MirStarGunUICount=#out\n"
        "  return out\n"
        "end\n"
        "\n"
        "local function bindLiveGunUI()\n"
        "  for _,ins in ipairs(findGunUIs()) do\n"
        "    bindGunInstance(ins)\n"
        "  end\n"
        "  pcall(function()\n"
        "    local mgr=require(\"client.slua_ui_framework.manager\")\n"
        "    local cfg=mgr.UI_Config and (mgr.UI_Config.wardrobe or mgr.UI_Config.Wardrobe)\n"
        "    local main=cfg and mgr.GetUI and mgr.GetUI(cfg)\n"
        "    if main and WG_IMPL_REF==nil then return end\n"
        "    if main and main.__class and main.__class.__inner_impl and main.__class.__inner_impl.AttachChildBP then\n"
        "      rawset(main,\"AttachChildBP\",main.__class.__inner_impl.AttachChildBP)\n"
        "    end\n"
        "  end)\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "  local ok,WG=pcall(require,\"client.slua.umg.Wardrobe.subtab_gun\")\n"
        "  if not ok or not WG or not WG.__inner_impl then\n"
        "    _G.__MirStarGunsStatus=\"need_subtab_gun_impl\"\n"
        "    return\n"
        "  end\n"
        "  WG_CLASS=WG\n"
        "  local impl=WG.__inner_impl\n"
        "  WG_IMPL_REF=impl\n"
        "\n"
        "  if not impl._MirStarUpdateGunSkinList then\n"
        "    impl._MirStarUpdateGunSkinList=true\n"
        "    local orig=impl.UpdateGunSkinList\n"
        "    -- Exact 4.5 path from subtab_gun.lua UpdateGunSkinList:\n"
        "    -- ArmorySystem.GetSkinListByWeaponID → logic_wardrobe_gun:GetSkinList → __super.UpdateItemList\n"
        "    impl.UpdateGunSkinList=function(self,gunID,bForceUpdateTags)\n"
        "      gunID=tonumber(gunID) or 0\n"
        "      pcall(fillArmory)\n"
        "      if gunID<=0 then pcall(function() gunID=tonumber(self and self.CurrentGunID) or 0 end) end\n"
        "      if gunID<=0 then gunID=101004 end\n"
        "      pcall(function()\n"
        "        if gunID>0 and self then\n"
        "          local cfg=CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"ArmoryConfig\",gunID)\n"
        "          if cfg and cfg.WeaponType then self.CurrentGunType=cfg.WeaponType end\n"
        "          self.CurrentGunID=gunID\n"
        "        end\n"
        "      end)\n"
        "      -- Never call stock UpdateGunSkinList — it hits GetSkinList∩HallDepot (crash with 08).\n"
        "      local list=synthesize(gunID)\n"
        "      if tlen(list)>0 then\n"
        "        applyListToGunUI(self,list,gunID)\n"
        "        return\n"
        "      end\n"
        "      if forceShowGunList(self,gunID) then return end\n"
        "      pcall(function()\n"
        "        if self and self.LoopScrollGrid_Normal and self.LoopScrollGrid_Normal.SetData then\n"
        "          self.LoopScrollGrid_Normal:SetData({})\n"
        "        end\n"
        "      end)\n"
        "    end\n"
        "  end\n"
        "\n"
        "  if not impl._MirStarShowEmpty then\n"
        "    impl._MirStarShowEmpty=true\n"
        "    local origShowEmpty=impl.ShowEmptyGunSkinList\n"
        "    ORIG_SHOW_EMPTY_REF=origShowEmpty\n"
        "    impl.ShowEmptyGunSkinList=function(self,show,bIgnoreData)\n"
        "      if show==false then\n"
        "        if origShowEmpty then return origShowEmpty(self,false,bIgnoreData) end\n"
        "        return\n"
        "      end\n"
        "      local gid=self and self.CurrentGunID\n"
        "      if forceShowGunList(self,gid) then return end\n"
        "      if origShowEmpty then return origShowEmpty(self,show,bIgnoreData) end\n"
        "    end\n"
        "  end\n"
        "\n"
        "  if not impl._MirStarOnShow then\n"
        "    impl._MirStarOnShow=true\n"
        "    local origShow=impl.OnShow\n"
        "    impl.OnShow=function(self,...)\n"
        "      if origShow then origShow(self,...) end\n"
        "      bindGunInstance(self)\n"
        "    end\n"
        "  end\n"
        "\n"
        "  if not impl._MirStarRefreshGun then\n"
        "    impl._MirStarRefreshGun=true\n"
        "    -- 4.5 RefreshGunSkinList gates on WeaponType==CurrentGunType else ShowEmpty.\n"
        "    impl.RefreshGunSkinList=function(self,gunID,bForceUpdateTags)\n"
        "      gunID=tonumber(gunID) or tonumber(self and self.CurrentGunID) or 0\n"
        "      if gunID<=0 then gunID=101004 end\n"
        "      pcall(function()\n"
        "        local cfg=CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"ArmoryConfig\",gunID)\n"
        "        if cfg and cfg.WeaponType and self then self.CurrentGunType=cfg.WeaponType end\n"
        "        if self then self.CurrentGunID=gunID end\n"
        "      end)\n"
        "      if impl.UpdateGunSkinList then\n"
        "        impl.UpdateGunSkinList(self,gunID,bForceUpdateTags)\n"
        "      else\n"
        "        forceShowGunList(self,gunID)\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "\n"
        "  if not impl._MirStarClickGun then\n"
        "    impl._MirStarClickGun=true\n"
        "    local oClick=impl.OnClickButtonGun\n"
        "    if type(oClick)==\"function\" then\n"
        "      impl.OnClickButtonGun=function(self,...)\n"
        "        local r=oClick(self,...)\n"
        "        bindGunInstance(self)\n"
        "        return r\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "\n"
        "pcall(function()\n"
        "  local ok,WM=pcall(require,\"client.slua.umg.Wardrobe.wardrobe_main\")\n"
        "  if not ok or not WM or not WM.__inner_impl then return end\n"
        "  local impl=WM.__inner_impl\n"
        "  if impl._MirStarAttachHook then return end\n"
        "  local oAttach=impl.AttachChildBP\n"
        "  if type(oAttach)~=\"function\" then return end\n"
        "  impl._MirStarAttachHook=true\n"
        "  impl.AttachChildBP=function(self,moduleName,bpPath,parentName,uiStat_name,config)\n"
        "    oAttach(self,moduleName,bpPath,parentName,uiStat_name,config)\n"
        "    if type(moduleName)==\"string\" and moduleName:find(\"subtab_gun\",1,true) then\n"
        "      bindGunInstance(self.curIns)\n"
        "      bindLiveGunUI()\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "\n"
        "-- Do NOT patch subtab_item_list_base — that parent also owns caps/helmets/bags.\n"
        "-- Empty fashion UpdateItemList + GunListShield was injecting guns into every tab.\n"
        "\n"
        "pcall(function()\n"
        "  if _G.__MirStarWardrobeEvents then return end\n"
        "  if not (EventSystem and EventSystem.registEvent and EVENTTYPE_WARDROBE) then return end\n"
        "  _G.__MirStarWardrobeEvents=true\n"
        "  -- Gun-list events only — SubTab_Clicked / SUBPAGE_OPEN / REFRESH fired on fashion tabs too.\n"
        "  local function kick()\n"
        "    if _G.__MirStarKickPending then return end\n"
        "    _G.__MirStarKickPending=true\n"
        "    pcall(function()\n"
        "      local t=require(\"common.time_ticker\")\n"
        "      if t and t.AddTimerOnce then\n"
        "        t.AddTimerOnce(0.35,function()\n"
        "          _G.__MirStarKickPending=false\n"
        "          pcall(fillArmory); bindLiveGunUI()\n"
        "        end)\n"
        "      else\n"
        "        _G.__MirStarKickPending=false\n"
        "        pcall(fillArmory); bindLiveGunUI()\n"
        "      end\n"
        "    end)\n"
        "  end\n"
        "  if EVENTID_WARDROBE_UPDATE_GUN_LIST then EventSystem:registEvent(EVENTTYPE_WARDROBE,EVENTID_WARDROBE_UPDATE_GUN_LIST,kick) end\n"
        "end)\n"
        "\n"
        "-- Hooks-only on load. Heavy fill/depot/equip/UI kicks are deferred — sync pcall\n"
        "-- of fillArmory+forceDepot+reapply+GetSkinList at inject end → FLuaDeadLoop / SIGSEGV.\n"
        "_G.MirStarBindLiveGunUI=bindLiveGunUI\n"
        "_G.MirStarForceShowGunList=forceShowGunList\n"
        "_G.__MirStarSkinInjectCount=0\n"
        "_G.__MirStarGunsHooked=true\n"
        "_G.__MirStarGunsStatus=\"hooks_ok\"\n"
        "\n"
        "pcall(function()\n"
        "  local t=require(\"common.time_ticker\")\n"
        "  if not (t and t.AddTimerOnce) then return end\n"
        "  if _G.__MirStarWardrobeBoot then return end\n"
        "  _G.__MirStarWardrobeBoot=true\n"
        "  -- Maps only. No OnGunSkinListRes / UpdateSubTabItemCount / bindLiveGunUI / mesh.\n"
        "  t.AddTimerOnce(0.8,function()\n"
        "    local allW=discoverAllWeaponIDs()\n"
        "    local n=0\n"
        "    pcall(function() n=fillArmory(true) or 0 end)\n"
        "    _G.__MirStarSkinInjectCount=n\n"
        "    _G.__MirStarGunsStatus=\"ok_auto:\"..tostring(n)\n"
        "    -- If cache missed (first launch / new PUBG version), gently auto-discover all weapons & throwables on frame budget\n"
        "    if not _G.__MirStarWeaponsFromCache and _G.__MirStarEnableAutoDiscover~=false and #allW>0 then\n"
        "      local wIdx=1\n"
        "      local function bgGunTick()\n"
        "        if wIdx>#allW then\n"
        "          pcall(function() _G.__MirStarSkinInjectCount=fillArmory(true) or #TS end)\n"
        "          _G.__MirStarWeaponDiscoveryDone=true\n"
        "          if _G.MirStarInvalidateThemeIndex then pcall(_G.MirStarInvalidateThemeIndex) end\n"
        "          if _G.MirStarSaveCatalogCache then pcall(_G.MirStarSaveCatalogCache) end\n"
        "          return\n"
        "        end\n"
        "        if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "          local okL,inL=pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "          if okL and not inL then\n"
        "            t.AddTimerOnce(2.0,bgGunTick)\n"
        "            return\n"
        "          end\n"
        "        end\n"
        "        local wid=allW[wIdx]\n"
        "        wIdx=wIdx+1\n"
        "        if wid and not _discoveredGuns[wid] then\n"
        "          pcall(discoverGunSkins,wid)\n"
        "        end\n"
        "        t.AddTimerOnce(0.05,bgGunTick)\n"
        "      end\n"
        "      t.AddTimerOnce(1.4,bgGunTick)\n"
        "    else\n"
        "      _G.__MirStarWeaponDiscoveryDone=true\n"
        "    end\n"
        "  end)\n"
        "end)\n"
        "end)\n"
        "\n"
        "\n"
        ;





static const char kMirStarGlobalHooks[] =
        "local function InjectGlobalHooks()\n"
        "if _G.__ChetanGlobalHooksInjected then return end\n"
        "_G.__ChetanGlobalHooksInjected = true\n"
        "pcall(function()\n"
        "local CDBF = package.loaded[\"GameLua.Mod.Library.GamePlay.Feature.CarryDeadBoxFeature\"] or require(\"GameLua.Mod.Library.GamePlay.Feature.CarryDeadBoxFeature\")\n"
        "if CDBF and CDBF.__inner_impl then\n"
        "local o_ChangeInfoBgByWeaponAvatarIDLua = CDBF.__inner_impl.ChangeInfoBgByWeaponAvatarIDLua\n"
        "if o_ChangeInfoBgByWeaponAvatarIDLua then\n"
        "CDBF.__inner_impl.ChangeInfoBgByWeaponAvatarIDLua = function(self, WeaponAvatarID)\n"
        "local isOurKill = false\n"
        "pcall(function()\n"
        "local pc = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if pc and self.Actor and self.Actor.DamageCauser and self.Actor.DamageCauser.PlayerKey == pc.PlayerKey then\n"
        "isOurKill = true\n"
        "end\n"
        "end)\n"
        "if isOurKill and _G.get_skin_id then\n"
        "local forcedSkin = _G.get_skin_id(WeaponAvatarID)\n"
        "if _G.DeadBox_TemperRequest then pcall(_G.DeadBox_TemperRequest, WeaponAvatarID, forcedSkin) end\n"
        "if forcedSkin then return o_ChangeInfoBgByWeaponAvatarIDLua(self, forcedSkin) end\n"
        "end\n"
        "return o_ChangeInfoBgByWeaponAvatarIDLua(self, WeaponAvatarID)\n"
        "end\n"
        "end\n"
        "end\n"
        "end)\n"
        "pcall(function()\n"
        "local _dbGameplayStatics,_dbTombBoxClass,_dbAvatarCompClass,_dbUIUtil\n"
        "local _dbSkinnedBoxes = setmetatable({}, {__mode = \"k\"})\n"
        "local _lastDbScanAt = 0\n"
        "function _G.DeadBox_TemperRequest(forcedWeaponId, forcedSkinId)\n"
        "local appliedAny = false\n"
        "local now = os.clock()\n"
        "if (now - _lastDbScanAt) < 0.12 then return false end\n"
        "_lastDbScanAt = now\n"
        "pcall(function()\n"
        "if _G.__MirStarEnableDeadBox == false then return end\n"
        "if (not forcedSkinId or tonumber(forcedSkinId) <= 0) and (not _G.MirStarSkins or not next(_G.MirStarSkins)) then return end\n"
        "_dbGameplayStatics = _dbGameplayStatics or import(\"GameplayStatics\")\n"
        "_dbTombBoxClass = _dbTombBoxClass or import(\"PlayerTombBox\")\n"
        "_dbAvatarCompClass = _dbAvatarCompClass or import(\"DeadBoxAvatarComponent\")\n"
        "_dbUIUtil = _dbUIUtil or require(\"client.common.ui_util\")\n"
        "local GameplayStatics = _dbGameplayStatics\n"
        "local APlayerTombBox = _dbTombBoxClass\n"
        "local DeadBoxAvatarCompClass = _dbAvatarCompClass\n"
        "local UIUtil = _dbUIUtil\n"
        "local gameInstance = UIUtil and UIUtil.GetGameInstance and UIUtil.GetGameInstance()\n"
        "if not gameInstance then return end\n"
        "local allTombBoxes = GameplayStatics.GetAllActorsOfClass(gameInstance, APlayerTombBox, {})\n"
        "if not allTombBoxes then return end\n"
        "local pc = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc then return end\n"
        "local pcKey = pc.PlayerKey or pc.Playerkey\n"
        "for i = 0, allTombBoxes:Num() - 1 do\n"
        "local boxActor = allTombBoxes:Get(i)\n"
        "if boxActor and slua.isValid(boxActor) and not _dbSkinnedBoxes[boxActor] then\n"
        "local causer = boxActor.DamageCauser\n"
        "local cKey = causer and (causer.PlayerKey or causer.Playerkey)\n"
        "if (causer == pc) or (pcKey and cKey and cKey == pcKey) then\n"
        "local skinID = tonumber(forcedSkinId) or 0\n"
        "if skinID <= 0 then\n"
        "local wid = tonumber(forcedWeaponId) or 0\n"
        "if wid <= 0 then\n"
        "pcall(function()\n"
        "local ch = pc:GetPlayerCharacterSafety()\n"
        "local w = ch and ch:GetCurrentWeapon()\n"
        "if w and slua.isValid(w) then wid = w:GetWeaponID() or 0 end\n"
        "end)\n"
        "end\n"
        "skinID = tonumber((_G.get_skin_id and _G.get_skin_id(wid)) or (_G.MirStarSkins and _G.MirStarSkins[wid])) or 0\n"
        "end\n"
        "if skinID > 0 then\n"
        "local avatarComp = boxActor.DeadBoxAvatarComponent_BP\n"
        "if not avatarComp or not slua.isValid(avatarComp) then\n"
        "if boxActor.GetComponentByClass then avatarComp = boxActor:GetComponentByClass(DeadBoxAvatarCompClass) end\n"
        "end\n"
        "if avatarComp and slua.isValid(avatarComp) then\n"
        "if avatarComp.ResetItemAvatar then pcall(function() avatarComp:ResetItemAvatar() end) end\n"
        "if avatarComp.PreChangeItemAvatar then pcall(function() avatarComp:PreChangeItemAvatar(skinID) end) end\n"
        "if avatarComp.SyncChangeItemAvatar then pcall(function() avatarComp:SyncChangeItemAvatar(skinID, true) end) end\n"
        "_dbSkinnedBoxes[boxActor] = skinID\n"
        "appliedAny = true\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end)\n"
        "return appliedAny\n"
        "end\n"
        "end)\n"
        "-- Cosmetic-only AvatarCheck guard (leaves gameplay & network callbacks untouched)\n"
        "pcall(function()\n"
        "_G.AvatarCheckCallback = _G.AvatarCheckCallback or {}\n"
        "function _G.AvatarCheckCallback.StartAvatarCheck() end\n"
        "function _G.AvatarCheckCallback.OnReportItemID()\n"
        "pcall(function()\n"
        "local pc = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if pc and pc.FFItemIDMap then pc.FFItemIDMap:Empty() end\n"
        "if pc and pc.HiggsBoson and slua.isValid(pc.HiggsBoson) then\n"
        "pcall(function() if pc.HiggsBoson.FFItemIDMap then pc.HiggsBoson.FFItemIDMap:Empty() end end)\n"
        "pcall(function() if pc.HiggsBoson.FFWeaponItemIDMap then pc.HiggsBoson.FFWeaponItemIDMap:Empty() end end)\n"
        "end\n"
        "end)\n"
        "end\n"
        "pcall(function()\n"
        "local HBC = require(\"GameLua.Mod.Library.GamePlay.Utility.Security.HiggsBosonComponent\")\n"
        "if HBC then\n"
        "HBC.BlackList = {}\n"
        "if HBC.__inner_impl then\n"
        "HBC.__inner_impl.GetItemIdByMeshString = function() return nil end\n"
        "HBC.__inner_impl.StartAvatarCheck = function() end\n"
        "HBC.__inner_impl.IsExcludedSingleId = function() return true end\n"
        "end\n"
        "end\n"
        "end)\n"
        "end)\n"
        "end\n"
        "InjectGlobalHooks()\n"
        ;


static const char kMirStarWeaponSkins[] =
        "pcall(function()\n"
        "if _G.__MirStarWeaponSkinInjected then return end\n"
        "_G.__MirStarWeaponSkinInjected=true\n"
        "_G.MirStarSkins=_G.MirStarSkins or {}\n"
        "_G.skinIdCache=_G.skinIdCache or {}\n"
        "local function dl(sid)\n"
        "if not sid or sid<=0 or _G.skinIdCache[sid] then return end\n"
        "pcall(function()\n"
        "local PM=require('client.slua.logic.download.puffer.puffer_manager')\n"
        "local PC=require('client.slua.logic.download.puffer_const')\n"
        "if PM and PC and PM.GetState(PC.ENUM_DownloadType.ODPAK,{sid})~=PC.ENUM_DownloadState.Done then\n"
        "PM.Download(PC.ENUM_DownloadType.ODPAK,{sid})\n"
        "end\n"
        "end)\n"
        "_G.skinIdCache[sid]=true\n"
        "end\n"
        "local _revAttBase={}\n"
        "local function resolveAttBase(curId)\n"
        "curId=tonumber(curId) or 0\n"
        "if curId<=0 then return 0 end\n"
        "if curId>=201000 and curId<=299999 then return curId end\n"
        "if _revAttBase[curId]~=nil then return _revAttBase[curId] end\n"
        "local base=0\n"
        "pcall(function()\n"
        "if CDataTable and CDataTable.GetTableData then\n"
        "local cfg=CDataTable.GetTableData('Item',curId)\n"
        "if cfg then\n"
        "base=tonumber(cfg.ParentItemID or cfg.parent_id or cfg.BaseItemID or cfg.OriginalItemID or cfg.RelationItemID or 0) or 0\n"
        "end\n"
        "end\n"
        "end)\n"
        "_revAttBase[curId]=base\n"
        "return base\n"
        "end\n"
        "local _weapCache=setmetatable({},{__mode='k'})\n"
        "local _attResolveCache={}\n"
        "local function ov(w)\n"
        "if not w or not slua.isValid(w) then return end\n"
        "local wid=w:GetWeaponID()\n"
        "if not wid or wid==0 then return end\n"
        "local sid=tonumber((_G.get_skin_id and _G.get_skin_id(wid)) or (_G.MirStarSkins and _G.MirStarSkins[wid]))\n"
        "if not sid or sid<=0 then return end\n"
        "dl(sid)\n"
        "local sd=w.synData\n"
        "if not sd then return end\n"
        "local wc=_weapCache[w]\n"
        "if not wc then wc={}; _weapCache[w]=wc end\n"
        "local changed=false\n"
        "local s7=sd:Get(7)\n"
        "if s7 then\n"
        "local ref7=slua.IndexReference(s7,'defineID')\n"
        "if ref7 and ref7.TypeSpecificID~=sid then\n"
        "ref7.TypeSpecificID=sid\n"
        "sd:Set(7,s7)\n"
        "changed=true\n"
        "end\n"
        "end\n"
        "local attMap=_G.MirStarGetAttMap and _G.MirStarGetAttMap(wid,sid) or nil\n"
        "local spResolve=_G.SP3CTER_ResolveWeaponAttachment\n"
        "if spResolve or (attMap and next(attMap)) then\n"
        "local num=sd.Num and (tonumber(sd:Num()) or 8) or 7\n"
        "local maxIdx=math.min(num-1,6)\n"
        "local sidChanged=(wc.sid~=sid)\n"
        "for idx=0,maxIdx do\n"
        "local si=sd:Get(idx)\n"
        "if si then\n"
        "local ref=slua.IndexReference(si,'defineID')\n"
        "local curAtt=tonumber(ref and ref.TypeSpecificID) or 0\n"
        "if curAtt>0 and (sidChanged or wc[idx]~=curAtt) then\n"
        "local cKey=tostring(sid)..':'..tostring(curAtt)\n"
        "local targetAtt=_attResolveCache[cKey]\n"
        "if targetAtt==nil then\n"
        "local baseAtt=resolveAttBase(curAtt)\n"
        "if spResolve then\n"
        "if baseAtt>0 then targetAtt=spResolve(sid,baseAtt,0) end\n"
        "if not targetAtt then targetAtt=spResolve(sid,curAtt,0) end\n"
        "end\n"
        "if not targetAtt and attMap then\n"
        "targetAtt=attMap[curAtt] or (baseAtt>0 and attMap[baseAtt]) or nil\n"
        "end\n"
        "_attResolveCache[cKey]=targetAtt or 0\n"
        "else\n"
        "if targetAtt==0 then targetAtt=nil end\n"
        "end\n"
        "if targetAtt and targetAtt>0 and curAtt~=targetAtt then\n"
        "dl(targetAtt)\n"
        "ref.TypeSpecificID=targetAtt\n"
        "sd:Set(idx,si)\n"
        "wc[idx]=targetAtt\n"
        "changed=true\n"
        "else\n"
        "wc[idx]=curAtt\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "wc.sid=sid\n"
        "if changed then\n"
        "pcall(function() w:DelayHandleAvatarMeshChanged() end)\n"
        "end\n"
        "end\n"
        "local function ApplyWeaponSkins()\n"
        "pcall(function()\n"
        "if not _G.MirStarSkins or not next(_G.MirStarSkins) then return end\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local ch=pc:GetPlayerCharacterSafety()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "local curW=ch:GetCurrentWeapon()\n"
        "if curW then pcall(ov,curW) end\n"
        "local wmc=ch.WeaponManagerComponent\n"
        "if not wmc or not slua.isValid(wmc) then return end\n"
        "for i=0,5 do\n"
        "local sw=wmc:GetWeaponBySlot(i)\n"
        "if sw and sw~=curW then pcall(ov,sw) end\n"
        "end\n"
        "end)\n"
        "end\n"
        "_G.ApplyWeaponSkins=ApplyWeaponSkins\n"
        "local function writeSlotFake(slot,resID)\n"
        "resID=tonumber(resID) or 0\n"
        "if resID<=0 then return false end\n"
        "local cur=tonumber(slot.FakeItemID or slot.FakeItemId) or 0\n"
        "if cur==resID then return false end\n"
        "pcall(function() slot.FakeItemID=resID end)\n"
        "pcall(function() slot.FakeItemId=resID end)\n"
        "return true\n"
        "end\n"
        "local _lastMatchSuitChar=nil\n"
        "local _lastMatchSuitSid=0\n"
        "local _lastMatchHeadId=0\n"
        "local _outfitCleanChar=nil\n"
        "local _outfitCleanSig=\"\"\n"
        "local function ApplyOutfitSkins(forceCheck)\n"
        "pcall(function()\n"
        "local sid=tonumber(_G.MirStarSuitID or _G.SuitSkin) or 0\n"
        "if sid<=0 then return end\n"
        "local hid=tonumber(_G.MirStarHeadID) or 0\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local ch=pc:GetPlayerCharacterSafety()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "local sig=tostring(sid)..\":\"..tostring(hid)\n"
        "if not forceCheck and ch==_outfitCleanChar and sig==_outfitCleanSig then return end\n"
        "local av2=ch.AvatarComponent2 or ch.CharacterAvatarComp2_BP\n"
        "if not av2 or not slua.isValid(av2) then return end\n"
        "local nd=av2.NetAvatarData\n"
        "if not nd then return end\n"
        "local sd=nd.SlotSyncData\n"
        "if not sd or not sd.Num then return end\n"
        "dl(sid)\n"
        "if hid>0 then dl(hid) end\n"
        "local headTargetSlot=3\n"
        "if hid>0 then\n"
        "  pcall(function()\n"
        "    local c=CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"Item\",hid)\n"
        "    local st=c and tonumber(c.ItemSubType or c.itemSubType) or 0\n"
        "    if st==406 or st==407 then headTargetSlot=4 elseif st==408 then headTargetSlot=12 end\n"
        "  end)\n"
        "end\n"
        "local foundSlot5=false\n"
        "local foundHeadSlot=false\n"
        "local changed=false\n"
        "for i=0,sd:Num()-1 do\n"
        "local slot=sd:Get(i)\n"
        "if slot then\n"
        "local sId=tonumber(slot.SlotID) or 0\n"
        "if sId==5 then\n"
        "foundSlot5=true\n"
        "local cur=tonumber(slot.ItemId or slot.ItemID) or 0\n"
        "if cur~=sid then\n"
        "pcall(function() slot.ItemId=sid end)\n"
        "pcall(function() slot.ItemID=sid end)\n"
        "pcall(function() slot.FakeItemID=0 end)\n"
        "sd:Set(i,slot)\n"
        "changed=true\n"
        "end\n"
        "elseif sId==6 or sId==7 then\n"
        "local cur=tonumber(slot.ItemId or slot.ItemID) or 0\n"
        "if cur~=0 then\n"
        "pcall(function() slot.ItemId=0 end)\n"
        "pcall(function() slot.ItemID=0 end)\n"
        "pcall(function() slot.FakeItemID=0 end)\n"
        "sd:Set(i,slot)\n"
        "changed=true\n"
        "end\n"
        "elseif sId==3 or sId==4 or sId==12 then\n"
        "local want=(hid>0 and sId==headTargetSlot) and hid or 0\n"
        "if sId==headTargetSlot then foundHeadSlot=true end\n"
        "local cur=tonumber(slot.ItemId or slot.ItemID) or 0\n"
        "local curF=tonumber(slot.FakeItemID or slot.FakeItemId) or 0\n"
        "if cur~=want or curF~=0 then\n"
        "pcall(function() slot.ItemId=want end)\n"
        "pcall(function() slot.ItemID=want end)\n"
        "pcall(function() slot.FakeItemID=0 end)\n"
        "pcall(function() slot.FakeItemId=0 end)\n"
        "sd:Set(i,slot)\n"
        "changed=true\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "if not foundSlot5 then\n"
        "pcall(function()\n"
        "if sd.Add then\n"
        "sd:Add({SlotID=5,ItemId=sid,FakeItemID=0,AdditionalData={}})\n"
        "changed=true\n"
        "end\n"
        "end)\n"
        "end\n"
        "if hid>0 and not foundHeadSlot then\n"
        "pcall(function()\n"
        "if sd.Add then\n"
        "sd:Add({SlotID=headTargetSlot,ItemId=hid,FakeItemID=0,AdditionalData={}})\n"
        "changed=true\n"
        "end\n"
        "end)\n"
        "end\n"
        "if ch~=_lastMatchSuitChar or _lastMatchSuitSid~=sid or _lastMatchHeadId~=hid then\n"
        "_lastMatchSuitChar=ch\n"
        "_lastMatchSuitSid=sid\n"
        "_lastMatchHeadId=hid\n"
        "pcall(function()\n"
        "_G.__MirStarAllowedEquipRes=_G.__MirStarAllowedEquipRes or {}\n"
        "_G.__MirStarAllowedEquipRes[sid]=true\n"
        "if hid>0 then _G.__MirStarAllowedEquipRes[hid]=true end\n"
        "if av2.CheckItemValid and not av2.__MirStarCVWrapped then\n"
        "av2.__MirStarCVWrapped=true\n"
        "local oCV=av2.CheckItemValid\n"
        "av2.CheckItemValid=function(s,r)\n"
        "if _G.__MirStarAllowedEquipRes and _G.__MirStarAllowedEquipRes[tonumber(r)] then return true end\n"
        "return oCV(s,r)\n"
        "end\n"
        "end\n"
        "if av2.PutOnEquipmentByResID then av2:PutOnEquipmentByResID(sid); changed=true\n"
        "elseif av2.PutOnCustomEquipmentByID then av2:PutOnCustomEquipmentByID(sid); changed=true end\n"
        "if hid>0 then\n"
        "  if av2.PutOnEquipmentByResID then av2:PutOnEquipmentByResID(hid); changed=true\n"
        "  elseif av2.PutOnCustomEquipmentByID then av2:PutOnCustomEquipmentByID(hid); changed=true end\n"
        "end\n"
        "end)\n"
        "end\n"
        "_outfitCleanChar=ch\n"
        "_outfitCleanSig=sig\n"
        "if changed then\n"
        "_G.__MirStarLastSuitID=sid\n"
        "pcall(function() av2:OnRep_BodySlotStateChanged() end)\n"
        "end\n"
        "end)\n"
        "end\n"
        "_G.ApplyOutfitSkins=ApplyOutfitSkins\n"
        "-- Exact SDK EAvatarSlotType values (PUBGM_ShadowTrackerExtra_structs.hpp):\n"
        "-- Head=1, Hair=2, Hat=3, Face=4, Clothes=5, Pants=6, Shoes=7, Backpack=8, Helmet=9, Parachute=11, Glass=12, Glide=15\n"
        "local DEFAULT_BAG={501001,501002,501003,501004,501005,501006}\n"
        "local DEFAULT_HELMET={502001,502002,502003,502103,502104,502105,502106}\n"
        "local DEFAULT_PARACHUTE={703001}\n"
        "local DEFAULT_GLIDE_PREFIXES={4151,4152,6021}\n"
        "local SLOT_BACKPACK=8\n"
        "local SLOT_HELMET=9\n"
        "local SLOT_PARACHUTE=11\n"
        "local SLOT_GLIDE=15\n"
        "local _cachedBU=nil\n"
        "local _cachedEPS=nil\n"
        "local function getBU()\n"
        "if not _cachedBU then pcall(function() _cachedBU=import(\"BackpackUtils\") end) end\n"
        "return _cachedBU\n"
        "end\n"
        "local function getEPS()\n"
        "if not _cachedEPS then pcall(function() _cachedEPS=import(\"EParachuteState\") end) end\n"
        "return _cachedEPS\n"
        "end\n"
        "local function inferBagLevel(itemId,ch)\n"
        "itemId=tonumber(itemId) or 0\n"
        "if itemId==501001 or itemId==501004 or (itemId>=1501001000 and itemId<1501002000) then return 1 end\n"
        "if itemId==501002 or itemId==501005 or (itemId>=1501002000 and itemId<1501003000) then return 2 end\n"
        "if itemId==501003 or itemId==501006 or (itemId>=1501003000 and itemId<1501004000) then return 3 end\n"
        "local lv=0\n"
        "pcall(function()\n"
        "local BU=getBU()\n"
        "if BU and BU.GetEquipmentBagLevel then lv=tonumber(BU.GetEquipmentBagLevel(ch)) or 0 end\n"
        "end)\n"
        "return lv\n"
        "end\n"
        "local function inferHelmetLevel(itemId,ch)\n"
        "itemId=tonumber(itemId) or 0\n"
        "if itemId==502001 or (itemId>=1502001000 and itemId<1502002000) then return 1 end\n"
        "if itemId==502002 or (itemId>=1502002000 and itemId<1502003000) then return 2 end\n"
        "if itemId==502003 or (itemId>=1502003000 and itemId<1502004000) then return 3 end\n"
        "local lv=0\n"
        "pcall(function()\n"
        "local BU=getBU()\n"
        "if BU and BU.GetEquipmentHelmetLevel then lv=tonumber(BU.GetEquipmentHelmetLevel(ch)) or 0 end\n"
        "end)\n"
        "return lv\n"
        "end\n"
        "local function getBagSkinForLevel(baseSkin,ch,slotItemId)\n"
        "baseSkin=tonumber(baseSkin) or 0\n"
        "if baseSkin<=0 then return 0,0 end\n"
        "local lv=inferBagLevel(slotItemId,ch)\n"
        "local resolved=baseSkin\n"
        "if lv>=1 and lv<=3 then\n"
        "  if _G.BagSkin and type(_G.BagSkin)==\"table\" and tonumber(_G.BagSkin[lv]) and tonumber(_G.BagSkin[lv])>0 then\n"
        "    resolved=tonumber(_G.BagSkin[lv])\n"
        "  elseif baseSkin>=1501001000 and baseSkin<1501004000 then\n"
        "    resolved=1501000000+(lv*1000)+(baseSkin%1000)\n"
        "  end\n"
        "end\n"
        "return resolved,lv\n"
        "end\n"
        "local function getHelmetSkinForLevel(baseSkin,ch,slotItemId)\n"
        "baseSkin=tonumber(baseSkin) or 0\n"
        "if baseSkin<=0 then return 0,0 end\n"
        "local lv=inferHelmetLevel(slotItemId,ch)\n"
        "local resolved=baseSkin\n"
        "if lv>=1 and lv<=3 then\n"
        "  if _G.HelmetSkin and type(_G.HelmetSkin)==\"table\" and tonumber(_G.HelmetSkin[lv]) and tonumber(_G.HelmetSkin[lv])>0 then\n"
        "    resolved=tonumber(_G.HelmetSkin[lv])\n"
        "  elseif baseSkin>=1502001000 and baseSkin<1502004000 then\n"
        "    resolved=1502000000+(lv*1000)+(baseSkin%1000)\n"
        "  end\n"
        "end\n"
        "return resolved,lv\n"
        "end\n"
        "local function itemMatchesList(itemId,list)\n"
        "itemId=tonumber(itemId) or 0\n"
        "if itemId<=0 then return false end\n"
        "for _,d in ipairs(list) do\n"
        "if itemId==d then return true end\n"
        "end\n"
        "return false\n"
        "end\n"
        "local function itemMatchesGlideDefault(itemId)\n"
        "itemId=tonumber(itemId) or 0\n"
        "if itemId<=0 then return false end\n"
        "local s=tostring(itemId)\n"
        "for _,pfx in ipairs(DEFAULT_GLIDE_PREFIXES) do\n"
        "local ps=tostring(pfx)\n"
        "if string.sub(s,1,#ps)==ps then return true end\n"
        "end\n"
        "return false\n"
        "end\n"
        "local function getParachuteState(ch)\n"
        "local ps=0\n"
        "pcall(function()\n"
        "local EPS=getEPS()\n"
        "if EPS and ch.ParachuteState~=nil then ps=tonumber(ch.ParachuteState) or 0 end\n"
        "end)\n"
        "return ps\n"
        "end\n"
        "local function isFreeFallState(ch)\n"
        "local EPS=getEPS()\n"
        "if not EPS or EPS.PS_FreeFall==nil then return false end\n"
        "return getParachuteState(ch)==EPS.PS_FreeFall\n"
        "end\n"
        "local function isOpeningState(ch)\n"
        "local EPS=getEPS()\n"
        "if not EPS or EPS.PS_Opening==nil then return false end\n"
        "return getParachuteState(ch)==EPS.PS_Opening\n"
        "end\n"
        "local function writeSlotItem(slot,resID)\n"
        "resID=tonumber(resID) or 0\n"
        "if resID<=0 then return false end\n"
        "local cur=tonumber(slot.ItemID or slot.ItemId) or 0\n"
        "if cur==resID then return false end\n"
        "pcall(function() slot.ItemID=resID end)\n"
        "pcall(function() slot.ItemId=resID end)\n"
        "pcall(function() slot.FakeItemID=0 end)\n"
        "pcall(function() slot.FakeItemId=0 end)\n"
        "return true\n"
        "end\n"
        "local function clearSlotItem(slot)\n"
        "local cur=tonumber(slot.ItemID or slot.ItemId) or 0\n"
        "local fake=tonumber(slot.FakeItemID or slot.FakeItemId) or 0\n"
        "if cur==0 and fake==0 then return false end\n"
        "pcall(function() slot.ItemID=0 end)\n"
        "pcall(function() slot.ItemId=0 end)\n"
        "pcall(function() slot.FakeItemID=0 end)\n"
        "pcall(function() slot.FakeItemId=0 end)\n"
        "return true\n"
        "end\n"
        "local _cosChar=nil\n"
        "local _cosSig=\"\"\n"
        "local function allowAndEquipRes(av2,resID)\n"
        "if not av2 or not slua.isValid(av2) or not resID or resID<=0 then return false end\n"
        "_G.__MirStarAllowedEquipRes=_G.__MirStarAllowedEquipRes or {}\n"
        "_G.__MirStarAllowedEquipRes[tonumber(resID)]=true\n"
        "pcall(function()\n"
        "if av2.CheckItemValid and not av2.__MirStarCVWrapped then\n"
        "av2.__MirStarCVWrapped=true\n"
        "local oCV=av2.CheckItemValid\n"
        "av2.CheckItemValid=function(s,r)\n"
        "if _G.__MirStarAllowedEquipRes and _G.__MirStarAllowedEquipRes[tonumber(r)] then return true end\n"
        "return oCV(s,r)\n"
        "end\n"
        "end\n"
        "end)\n"
        "local ok=false\n"
        "pcall(function() if av2.PutOnEquipmentByResID then av2:PutOnEquipmentByResID(resID); ok=true end end)\n"
        "if not ok then\n"
        "pcall(function() if av2.PutOnCustomEquipmentByID then av2:PutOnCustomEquipmentByID(resID); ok=true end end)\n"
        "end\n"
        "if not ok then\n"
        "pcall(function() if av2.HandleEquipItem then av2:HandleEquipItem(FItemDefineID(4,resID),FAvatarCustomDefault()); ok=true end end)\n"
        "end\n"
        "return ok\n"
        "end\n"
        "local function ApplyMatchCosmeticSkins()\n"
        "pcall(function()\n"
        "local m=_G.MirStarMatchSkins or {}\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local ch=pc:GetPlayerCharacterSafety()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "local av2=ch.AvatarComponent2 or ch.CharacterAvatarComp2_BP or ch.CharacterAvatarComp or ch.AvatarComp\n"
        "if not av2 or not slua.isValid(av2) then return end\n"
        "local nd=av2.NetAvatarData\n"
        "if not nd then return end\n"
        "local sd=nd.SlotSyncData\n"
        "if not sd or not sd.Num then return end\n"
        "local baseBag=tonumber(m.bag or (_G.BagSkin and _G.BagSkin[1])) or 0\n"
        "local baseHelm=tonumber(m.helmet or (_G.HelmetSkin and _G.HelmetSkin[1])) or 0\n"
        "local paraSkin=tonumber(m.parachute or _G.ParachuteSkin) or 0\n"
        "local glideSkin=tonumber(m.glide) or 0\n"
        "local freeFall=isFreeFallState(ch)\n"
        "local opening=isOpeningState(ch)\n"
        "local slotBagItem,slotBagFake,slotHelmItem,slotHelmFake=0,0,0,0\n"
        "local numSlots=tonumber(sd:Num()) or 0\n"
        "for i=0,numSlots-1 do\n"
        "  local slot=sd:Get(i)\n"
        "  if slot then\n"
        "    local sid=tonumber(slot.SlotID) or 0\n"
        "    local itemId=tonumber(slot.ItemID or slot.ItemId) or 0\n"
        "    local fakeId=tonumber(slot.FakeItemID or slot.FakeItemId) or 0\n"
        "    if sid==SLOT_BACKPACK or (itemId>0 and itemMatchesList(itemId,DEFAULT_BAG)) then\n"
        "      slotBagItem=itemId; slotBagFake=fakeId\n"
        "    elseif sid==SLOT_HELMET or (itemId>0 and itemMatchesList(itemId,DEFAULT_HELMET)) then\n"
        "      slotHelmItem=itemId; slotHelmFake=fakeId\n"
        "    end\n"
        "  end\n"
        "end\n"
        "local bagSkin,bagLv=getBagSkinForLevel(baseBag,ch,slotBagItem)\n"
        "local helmetSkin,helmLv=getHelmetSkinForLevel(baseHelm,ch,slotHelmItem)\n"
        "local curSig=tostring(bagSkin)..\":\"..tostring(bagLv)..\":\"..tostring(slotBagItem)..\":\"..tostring(slotBagFake)..\"|\"..tostring(helmetSkin)..\":\"..tostring(helmLv)..\":\"..tostring(slotHelmItem)..\":\"..tostring(slotHelmFake)..\"|\"..tostring(paraSkin)..\":\"..tostring(glideSkin)..\":\"..(freeFall and \"1\" or \"0\")..\":\"..(opening and \"1\" or \"0\")\n"
        "if ch==_cosChar and curSig==_cosSig and not freeFall and not opening then return end\n"
        "local changed=false\n"
        "local bagApplied=0\n"
        "local helmApplied=0\n"
        "local foundGlideSlot=false\n"
        "for i=0,numSlots-1 do\n"
        "local slot=sd:Get(i)\n"
        "if slot then\n"
        "local sid=tonumber(slot.SlotID) or 0\n"
        "local itemId=tonumber(slot.ItemID or slot.ItemId) or 0\n"
        "local touched=false\n"
        "if bagSkin>0 and itemId>0 and (sid==SLOT_BACKPACK or itemMatchesList(itemId,DEFAULT_BAG)) then\n"
        "  dl(bagSkin)\n"
        "  if writeSlotFake(slot,bagSkin) then touched=true end\n"
        "  if itemId>=1501000000 and itemId~=bagSkin then\n"
        "    pcall(function() slot.ItemId=bagSkin end)\n"
        "    pcall(function() slot.ItemID=bagSkin end)\n"
        "    touched=true\n"
        "  end\n"
        "  bagApplied=bagSkin\n"
        "end\n"
        "if helmetSkin>0 and itemId>0 and (sid==SLOT_HELMET or itemMatchesList(itemId,DEFAULT_HELMET)) then\n"
        "  dl(helmetSkin)\n"
        "  if writeSlotFake(slot,helmetSkin) then touched=true end\n"
        "  if itemId>=1502000000 and itemId~=helmetSkin then\n"
        "    pcall(function() slot.ItemId=helmetSkin end)\n"
        "    pcall(function() slot.ItemID=helmetSkin end)\n"
        "    touched=true\n"
        "  end\n"
        "  helmApplied=helmetSkin\n"
        "end\n"
        "if paraSkin>0 and itemId>0 and itemMatchesList(itemId,DEFAULT_PARACHUTE) and itemId~=paraSkin then\n"
        "  dl(paraSkin)\n"
        "  if writeSlotItem(slot,paraSkin) then touched=true end\n"
        "elseif paraSkin>0 and sid==SLOT_PARACHUTE and (opening or freeFall) and itemId~=paraSkin then\n"
        "  dl(paraSkin)\n"
        "  if writeSlotItem(slot,paraSkin) then touched=true end\n"
        "end\n"
        "if sid==SLOT_GLIDE then\n"
        "  foundGlideSlot=true\n"
        "  if freeFall and glideSkin>0 and itemId~=glideSkin then\n"
        "    dl(glideSkin)\n"
        "    if writeSlotItem(slot,glideSkin) then touched=true end\n"
        "  elseif not freeFall and glideSkin>0 and itemId==glideSkin then\n"
        "    if clearSlotItem(slot) then touched=true end\n"
        "  end\n"
        "end\n"
        "if touched then\n"
        "  sd:Set(i,slot)\n"
        "  changed=true\n"
        "end\n"
        "end\n"
        "end\n"
        "if freeFall and glideSkin>0 then\n"
        "dl(glideSkin)\n"
        "if not foundGlideSlot and sd.Add then\n"
        "pcall(function()\n"
        "sd:Add({SlotID=SLOT_GLIDE,ItemId=glideSkin,FakeItemID=0,AdditionalData={}})\n"
        "changed=true\n"
        "end)\n"
        "end\n"
        "pcall(function()\n"
        "if av2.ModifyLogicSlotDescID then av2:ModifyLogicSlotDescID(SLOT_GLIDE,glideSkin) end\n"
        "end)\n"
        "elseif changed then\n"
        "pcall(function() if av2.ModifyLogicSlotDescID then av2:ModifyLogicSlotDescID(SLOT_GLIDE,0) end end)\n"
        "end\n"
        "_cosChar=ch\n"
        "_cosSig=curSig\n"
        "if changed then\n"
        "pcall(function()\n"
        "if av2.ModifySlotFakeID then\n"
        "if bagApplied>0 then av2:ModifySlotFakeID(SLOT_BACKPACK,bagApplied) end\n"
        "if helmApplied>0 then av2:ModifySlotFakeID(SLOT_HELMET,helmApplied) end\n"
        "end\n"
        "end)\n"
        "pcall(function() av2:OnRep_BodySlotStateChanged() end)\n"
        "if bagApplied>0 then allowAndEquipRes(av2,bagApplied) end\n"
        "if helmApplied>0 then allowAndEquipRes(av2,helmApplied) end\n"
        "end\n"
        "end)\n"
        "end\n"
        "_G.ApplyMatchCosmeticSkins=ApplyMatchCosmeticSkins\n"
        "local _lastPlaneObj=nil\n"
        "local _lastPlaneRes=0\n"
        "local function ApplyPlaneSkin()\n"
        "pcall(function()\n"
        "local m=_G.MirStarMatchSkins\n"
        "local planeRes=tonumber(m and m.plane) or 0\n"
        "if planeRes<=0 then return end\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local plane=pc.GetThePlane and pc:GetThePlane()\n"
        "if not plane or not slua.isValid(plane) then return end\n"
        "if plane==_lastPlaneObj and planeRes==_lastPlaneRes then return end\n"
        "dl(planeRes)\n"
        "pc.planeAvatarId=planeRes\n"
        "local ps=pc.PlayerState\n"
        "if ps then ps.planeAvatarId=planeRes end\n"
        "pcall(function()\n"
        "local PAC=import(\"PlaneAvatarComponent\")\n"
        "local comp=plane.PlaneAvatarComponent_BP\n"
        "if not comp or not slua.isValid(comp) then\n"
        "if plane.GetComponentByClass then comp=plane:GetComponentByClass(PAC) end\n"
        "end\n"
        "if comp and slua.isValid(comp) then\n"
        "if comp.PreChangePlaneAvatar then comp:PreChangePlaneAvatar(planeRes)\n"
        "elseif comp.AsyncChangePlaneAvatar then comp:AsyncChangePlaneAvatar(planeRes) end\n"
        "end\n"
        "end)\n"
        "pcall(function()\n"
        "local UGS=import(\"GameplayStatics\")\n"
        "local UIUtil=require(\"client.common.ui_util\")\n"
        "local gs=UGS.GetGameState(UIUtil.GetGameInstance())\n"
        "if not gs or not gs.UpassInfoList then return end\n"
        "for i=0,gs.UpassInfoList:Num()-1 do\n"
        "local info=gs.UpassInfoList:Get(i)\n"
        "if info then info.planeAvatarId=planeRes end\n"
        "end\n"
        "end)\n"
        "_lastPlaneObj=plane\n"
        "_lastPlaneRes=planeRes\n"
        "end)\n"
        "end\n"
        "_G.ApplyPlaneSkin=ApplyPlaneSkin\n"
        "\n"
        "-- CAR HOOKED match-side helmet/backpack depot fix (PutOnCustomEquipmentByID)\n"
        "pcall(function()\n"
        "if _G.__MirStarHelmetBagFixHook then return end\n"
        "_G.__MirStarHelmetBagFixHook=true\n"
        "local ST_HELMET=202\n"
        "local ST_BAG=401\n"
        "local function cfgItem(rid)\n"
        "if not rid or not CDataTable or not CDataTable.GetTableData then return nil end\n"
        "return CDataTable.GetTableData(\"Item\",rid)\n"
        "end\n"
        "local function stOf(c) return c and (c.ItemSubType or c.itemSubType) or 0 end\n"
        "local function getLocalChar()\n"
        "local ok2,GD=pcall(require,\"GameLua.GameCore.Data.GameplayData\")\n"
        "if ok2 and GD and GD.GetPlayerCharacter then\n"
        "local c=GD.GetPlayerCharacter()\n"
        "if c and slua.isValid(c) then return c end\n"
        "end\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if pc and slua.isValid(pc) and pc.GetPlayerCharacterSafety then\n"
        "local c=pc:GetPlayerCharacterSafety()\n"
        "if c and slua.isValid(c) then return c end\n"
        "end\n"
        "end\n"
        "local _depotHelmProbed=false\n"
        "local _depotBagProbed=false\n"
        "local _depotHelmCache=nil\n"
        "local _depotBagCache=nil\n"
        "local function depotEquippedBy(predicate)\n"
        "local ok2,wd=pcall(require,\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "if not ok2 or not wd then return nil end\n"
        "local depot\n"
        "if wd.GetHallDepotData then depot=wd:GetHallDepotData() end\n"
        "if not depot and wd.depot_data_list then depot=wd.depot_data_list end\n"
        "if type(depot)~=\"table\" then return nil end\n"
        "for _,item in pairs(depot) do\n"
        "if type(item)==\"table\" then\n"
        "local res=tonumber(item.res_id or item.resID or item.ItemID or 0) or 0\n"
        "local worn=item.bWear or item.is_wear or item.b_wear\n"
        "if worn and res>0 then\n"
        "local st=stOf(cfgItem(res))\n"
        "if predicate(st,res) then return res end\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "local function getDesiredHelmet()\n"
        "local m=_G.MirStarMatchSkins\n"
        "if m and tonumber(m.helmet) and tonumber(m.helmet)>0 then return tonumber(m.helmet) end\n"
        "if _G.HelmetSkin and tonumber(_G.HelmetSkin[1]) and tonumber(_G.HelmetSkin[1])>0 then return tonumber(_G.HelmetSkin[1]) end\n"
        "if not _depotHelmProbed then\n"
        "_depotHelmProbed=true\n"
        "_depotHelmCache=depotEquippedBy(function(st) return st==ST_HELMET end)\n"
        "end\n"
        "return _depotHelmCache\n"
        "end\n"
        "local function getDesiredBag()\n"
        "local m=_G.MirStarMatchSkins\n"
        "if m and tonumber(m.bag) and tonumber(m.bag)>0 then return tonumber(m.bag) end\n"
        "if _G.BagSkin and tonumber(_G.BagSkin[1]) and tonumber(_G.BagSkin[1])>0 then return tonumber(_G.BagSkin[1]) end\n"
        "if not _depotBagProbed then\n"
        "_depotBagProbed=true\n"
        "_depotBagCache=depotEquippedBy(function(st) return st==ST_BAG end)\n"
        "end\n"
        "return _depotBagCache\n"
        "end\n"
        "local _lastEquipChar=nil\n"
        "local _lastHelmetKey=\"\"\n"
        "local _lastBagKey=\"\"\n"
        "local _lastMeshHookAt=0\n"
        "local function applyHelmetBag(char,force)\n"
        "char=char or getLocalChar()\n"
        "if not char or not slua.isValid(char) then return end\n"
        "if char~=_lastEquipChar then _lastEquipChar=char; _lastHelmetKey=\"\"; _lastBagKey=\"\" end\n"
        "local comp=char.AvatarComponent2 or char.CharacterAvatarComp2_BP or char.CharacterAvatarComp or char.AvatarComp\n"
        "if not slua.isValid(comp) then return end\n"
        "local slotBagId,slotHelmId=0,0\n"
        "pcall(function()\n"
        "  local sd=comp.NetAvatarData and comp.NetAvatarData.SlotSyncData\n"
        "  if sd and sd.Num then\n"
        "    for i=0,sd:Num()-1 do\n"
        "      local sl=sd:Get(i)\n"
        "      if sl then\n"
        "        local sId=tonumber(sl.SlotID) or 0\n"
        "        local iid=tonumber(sl.ItemID or sl.ItemId) or 0\n"
        "        if sId==SLOT_BACKPACK and iid>0 then slotBagId=iid\n"
        "        elseif sId==SLOT_HELMET and iid>0 then slotHelmId=iid end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "local h=getDesiredHelmet()\n"
        "if h and h>0 then\n"
        "local hr,hlv=getHelmetSkinForLevel(h,char,slotHelmId)\n"
        "if hr and hr>0 and (hlv>=1 or slotHelmId>0) then\n"
        "  local hk=tostring(hlv)..\":\"..tostring(hr)\n"
        "  if force or hk~=_lastHelmetKey then\n"
        "    dl(hr)\n"
        "    pcall(function() if comp.ModifySlotFakeID then comp:ModifySlotFakeID(SLOT_HELMET,hr) end end)\n"
        "    if allowAndEquipRes(comp,hr) then _lastHelmetKey=hk end\n"
        "  end\n"
        "end\n"
        "end\n"
        "local b=getDesiredBag()\n"
        "if b and b>0 then\n"
        "local br,blv=getBagSkinForLevel(b,char,slotBagId)\n"
        "if br and br>0 and (blv>=1 or slotBagId>0) then\n"
        "  local bk=tostring(blv)..\":\"..tostring(br)\n"
        "  if force or bk~=_lastBagKey then\n"
        "    dl(br)\n"
        "    pcall(function() if comp.ModifySlotFakeID then comp:ModifySlotFakeID(SLOT_BACKPACK,br) end end)\n"
        "    if allowAndEquipRes(comp,br) then _lastBagKey=bk end\n"
        "  end\n"
        "end\n"
        "end\n"
        "end\n"
        "_G.ApplyHelmetBagFix=applyHelmetBag\n"
        "pcall(function()\n"
        "local ok2,CAC=pcall(require,\"GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent\")\n"
        "if CAC and CAC.OnAvatarAllMeshLoadedLua and not _G.__MirStarHelmetBagAvatarHook then\n"
        "_G.__MirStarHelmetBagAvatarHook=true\n"
        "local o=CAC.OnAvatarAllMeshLoadedLua\n"
        "CAC.OnAvatarAllMeshLoadedLua=function(self,...)\n"
        "o(self,...)\n"
        "pcall(function()\n"
        "if self.IsLobbyActor and self:IsLobbyActor() then return end\n"
        "if not (self.IsSelf and self:IsSelf()) then return end\n"
        "local now=os.clock()\n"
        "if (now-_lastMeshHookAt)<3.0 then return end\n"
        "_lastMeshHookAt=now\n"
        "local char=getLocalChar()\n"
        "if char and char.AddGameTimer then\n"
        "char:AddGameTimer(0.8,false,function() applyHelmetBag(char,false); ApplyOutfitSkins(true) end)\n"
        "else\n"
        "applyHelmetBag(char,false)\n"
        "ApplyOutfitSkins(true)\n"
        "end\n"
        "end)\n"
        "end\n"
        "end\n"
        "end)\n"
        "end)\n"
        "\n"
        "-- In-Match Emote Visibility & 100% Local Client-Side Playback (Zero Unowned Server RPCs)\n"
        "local function extractEmoteIdArg(arg)\n"
        "if type(arg)==\"number\" then return arg end\n"
        "if type(arg)==\"string\" then return tonumber(arg) end\n"
        "if type(arg)==\"table\" or type(arg)==\"userdata\" then\n"
        "  local id=nil\n"
        "  pcall(function()\n"
        "    id=tonumber(arg.resID or arg.res_id or arg.ItemID or arg.itemID or arg.EmoteID or arg.emoteId or arg.emote_id or arg.EmoteIndex or arg.MotionID or arg.motion_id or arg.TypeSpecificID or arg.insID or arg.ins_id)\n"
        "    if not id and arg.DefineID then id=tonumber(arg.DefineID.TypeSpecificID) end\n"
        "    if not id and arg.defineID then id=tonumber(arg.defineID.TypeSpecificID) end\n"
        "  end)\n"
        "  return id\n"
        "end\n"
        "return nil\n"
        "end\n"
        "\n"
        "local function resolveInjectedEmoteRes(arg)\n"
        "local id=extractEmoteIdArg(arg)\n"
        "id=tonumber(id) or 0\n"
        "if id<=0 then return nil end\n"
        "local insMap=_G.__MirStarLiteInjectedIns\n"
        "local byRes=_G.__MirStarLiteInjectedByRes\n"
        "if insMap and insMap[id] then return tonumber(insMap[id]) end\n"
        "if byRes and byRes[id] then\n"
        "  local em=_G.__MirStarEmoteRes\n"
        "  if (em and em[id]) or (id>=2200100 and id<=2209999) or (id>=22010000 and id<22100000) or (id>=12200000 and id<12300000) or (id>=4100000 and id<4110000) or (id>=41010000 and id<41040000) or (id>=61520000 and id<61520100) or (id>=6680500 and id<6680900) or (id>=80050000 and id<80060000) then\n"
        "    return id\n"
        "  end\n"
        "end\n"
        "for _,mres in pairs(_G.MirStarMotionSlots or {}) do\n"
        "  if tonumber(mres)==id then return id end\n"
        "end\n"
        "return nil\n"
        "end\n"
        "_G.MirStarResolveInjectedEmote=resolveInjectedEmoteRes\n"
        "\n"
        "local function isEmotePlayingNow(pec,ch,emoteResID)\n"
        "local ok=false\n"
        "pcall(function()\n"
        "  if pec and slua.isValid(pec) then\n"
        "    if pec.GetIsPlayingEmote and pec:GetIsPlayingEmote() then ok=true return end\n"
        "    if pec.IsPlayingEmotes and pec:IsPlayingEmotes() then ok=true return end\n"
        "    if tonumber(pec.CurrentPlayEmoteId)==emoteResID or tonumber(pec.CurrentEmoteIndex)==emoteResID then ok=true return end\n"
        "  end\n"
        "  if ch and slua.isValid(ch) then\n"
        "    if ch.GetIsPlayingEmote and ch:GetIsPlayingEmote() then ok=true return end\n"
        "    if tonumber(ch.CurrentPlayEmoteId)==emoteResID or tonumber(ch.CurrentEmoteIndex)==emoteResID then ok=true return end\n"
        "  end\n"
        "end)\n"
        "return ok\n"
        "end\n"
        "\n"
        "local _inLocalEmotePlay = false\n"
        "local function PlayMatchEmoteLocal(emoteResID)\n"
        "emoteResID=tonumber(emoteResID) or 0\n"
        "if emoteResID<=0 or _inLocalEmotePlay then return false end\n"
        "_inLocalEmotePlay = true\n"
        "dl(emoteResID)\n"
        "local played=false\n"
        "pcall(function()\n"
        "  local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "  if not pc or not slua.isValid(pc) then return end\n"
        "  local ch=pc.GetPlayerCharacterSafety and pc:GetPlayerCharacterSafety()\n"
        "  if not ch or not slua.isValid(ch) then return end\n"
        "  local pec=ch.PlayEmoteComponent\n"
        "  if (not pec or not slua.isValid(pec)) and ch.GetPlayEmoteComponent then\n"
        "    pec=ch:GetPlayEmoteComponent()\n"
        "  end\n"
        "  local playIdx = emoteResID\n"
        "  if pec and slua.isValid(pec) and pec.ResolveEmoteResID then\n"
        "    local okR, resolved = pcall(function() return tonumber(pec:ResolveEmoteResID(emoteResID)) or 0 end)\n"
        "    if okR and resolved > 0 and resolved ~= emoteResID then\n"
        "      dl(resolved)\n"
        "    end\n"
        "  end\n"
        "  -- Pure client-side SDK playback order (ZERO server ownership check, ZERO server RPCs!):\n"
        "  if pec and slua.isValid(pec) then\n"
        "    -- 1. SimulatedPlayEmote (same path UE4 uses on multicast receive!)\n"
        "    if pec.SimulatedPlayEmote then\n"
        "      pcall(function() pec:SimulatedPlayEmote(playIdx,0,0,false,\"\") end)\n"
        "      if isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "    -- 2. LocalStartPlayEmote\n"
        "    if not played and pec.LocalStartPlayEmote then\n"
        "      local okL,r=pcall(function() return pec:LocalStartPlayEmote(playIdx,0,false,\"\") end)\n"
        "      if (okL and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "    -- 3. OnPlayEmoteReally\n"
        "    if not played and pec.OnPlayEmoteReally then\n"
        "      local okR,r=pcall(function() return pec:OnPlayEmoteReally(playIdx,0,false,\"\") end)\n"
        "      if (okR and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "    -- 4. OnPlayEmote\n"
        "    if not played and pec.OnPlayEmote then\n"
        "      local okO,r=pcall(function() return pec:OnPlayEmote(playIdx,\"\") end)\n"
        "      if (okO and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "    -- 5. StartPlayEmoteAnim\n"
        "    if not played and pec.StartPlayEmoteAnim then\n"
        "      local okA,r=pcall(function() return pec:StartPlayEmoteAnim(playIdx,0,\"\") end)\n"
        "      if (okA and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "    -- 6. DoTriggerPlayEmote (UEmoteDriverComponent)\n"
        "    if not played and pec.DoTriggerPlayEmote then\n"
        "      local okD,r=pcall(function() return pec:DoTriggerPlayEmote(playIdx,0,\"\") end)\n"
        "      if (okD and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "    end\n"
        "  end\n"
        "  -- 7. Character LocalStartPlayEmote fallback\n"
        "  if not played and ch.LocalStartPlayEmote then\n"
        "    local okC,r=pcall(function() return ch:LocalStartPlayEmote(playIdx,0,false) end)\n"
        "    if (okC and r==true) or isEmotePlayingNow(pec,ch,playIdx) then played=true end\n"
        "  end\n"
        "end)\n"
        "_inLocalEmotePlay = false\n"
        "if not played and _G.MirStarWatchOdPak then\n"
        "  _G.MirStarWatchOdPak(emoteResID,function() pcall(PlayMatchEmoteLocal,emoteResID) end)\n"
        "end\n"
        "return played\n"
        "end\n"
        "_G.MirStarPlayMatchEmote=PlayMatchEmoteLocal\n"
        "\n"
        "local _hookedEmoteObjs = setmetatable({}, {__mode='k'})\n"
        "local function hookPlayEmoteInstance(ch)\n"
        "pcall(function()\n"
        "  if not ch or not slua.isValid(ch) then return end\n"
        "  if not _hookedEmoteObjs[ch] then\n"
        "    _hookedEmoteObjs[ch] = true\n"
        "    if type(ch.CheckIsValidXSuitBornIslandAction) == \"function\" then\n"
        "      local oX = ch.CheckIsValidXSuitBornIslandAction\n"
        "      ch.CheckIsValidXSuitBornIslandAction = function(self, emoteIdx, ...)\n"
        "        if resolveInjectedEmoteRes(emoteIdx) or (tonumber(_G.MirStarSuitID) or 0) > 0 then\n"
        "          return true\n"
        "        end\n"
        "        return oX(self, emoteIdx, ...)\n"
        "      end\n"
        "    end\n"
        "    if type(ch.CheckIsValidEmoteIDBP) == \"function\" then\n"
        "      local oBP = ch.CheckIsValidEmoteIDBP\n"
        "      ch.CheckIsValidEmoteIDBP = function(self, emoteIdx, ...)\n"
        "        if resolveInjectedEmoteRes(emoteIdx) then return true end\n"
        "        return oBP(self, emoteIdx, ...)\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  local pec = ch.PlayEmoteComponent\n"
        "  if (not pec or not slua.isValid(pec)) and ch.GetPlayEmoteComponent then\n"
        "    pec = ch:GetPlayEmoteComponent()\n"
        "  end\n"
        "  if pec and slua.isValid(pec) and not _hookedEmoteObjs[pec] then\n"
        "    _hookedEmoteObjs[pec] = true\n"
        "    if type(pec.CheckIsValidXSuitBornIslandAction) == \"function\" then\n"
        "      local oPX = pec.CheckIsValidXSuitBornIslandAction\n"
        "      pec.CheckIsValidXSuitBornIslandAction = function(self, emoteIdx, ...)\n"
        "        if resolveInjectedEmoteRes(emoteIdx) or (tonumber(_G.MirStarSuitID) or 0) > 0 then\n"
        "          return true\n"
        "        end\n"
        "        return oPX(self, emoteIdx, ...)\n"
        "      end\n"
        "    end\n"
        "    for _, cfn in ipairs({\"IsCanPlayEmote\", \"IsCanPlayEmoteLua\"}) do\n"
        "      if type(pec[cfn]) == \"function\" then\n"
        "        local oCan = pec[cfn]\n"
        "        pec[cfn] = function(self, emoteId, showTips, ...)\n"
        "          if resolveInjectedEmoteRes(emoteId) then return true end\n"
        "          return oCan(self, emoteId, showTips, ...)\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "    if type(pec.ReqStartPlayEmoteWithRand) == \"function\" then\n"
        "      local oReq = pec.ReqStartPlayEmoteWithRand\n"
        "      pec.ReqStartPlayEmoteWithRand = function(self, emoteIdx, rand, followKey, keepFollow, extra, ...)\n"
        "        local cand = (not _inLocalEmotePlay) and resolveInjectedEmoteRes(emoteIdx)\n"
        "        if cand then\n"
        "          PlayMatchEmoteLocal(cand)\n"
        "          return\n"
        "        end\n"
        "        return oReq(self, emoteIdx, rand, followKey, keepFollow, extra, ...)\n"
        "      end\n"
        "    end\n"
        "    if type(pec.OnPlayEmote) == \"function\" then\n"
        "      local oOn = pec.OnPlayEmote\n"
        "      pec.OnPlayEmote = function(self, emoteId, extra, ...)\n"
        "        local cand = (not _inLocalEmotePlay) and resolveInjectedEmoteRes(emoteId)\n"
        "        if cand then\n"
        "          PlayMatchEmoteLocal(cand)\n"
        "          return true\n"
        "        end\n"
        "        return oOn(self, emoteId, extra, ...)\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "end\n"
        "\n"
        "local function isInLobbySafe()\n"
        "local inL=false\n"
        "pcall(function()\n"
        "  if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "    inL=GameStatus.IsInLobbyOrMainCity() and true or false\n"
        "  end\n"
        "end)\n"
        "return inL\n"
        "end\n"
        "\n"
        "local _hookedEmoteMods={}\n"
        "local _hookedEmoteFns={}\n"
        "local function wrapEmoteModTarget(target)\n"
        "if type(target)~=\"table\" or _hookedEmoteFns[target] then return end\n"
        "_hookedEmoteFns[target]=true\n"
        "local playFns={\n"
        "  \"SendPlayEmote\",\"ReqPlayEmote\",\"RequestPlayEmote\",\"SendPlayMotion\",\"PlayEmoteReq\",\n"
        "  \"send_play_emote_req\",\"send_play_motion_req\",\"send_lobby_play_emote_req\",\"send_team_play_emote_req\",\n"
        "  \"TryPlayEmote\",\"PlayEmoteById\",\"PlayEmoteByID\",\"PlayEmote\",\"DoPlayEmote\",\"UseEmote\",\n"
        "  \"OnClickEmote\",\"OnClickEmoteItem\",\"OnEmoteItemClick\",\"ClickEmote\",\"OnClickMotionItem\",\n"
        "  \"ReqStartPlayEmoteWithRand\",\"OnPlayEmote\",\"OnPlayEmoteReally\",\"HandleClickEmote\"\n"
        "}\n"
        "for _,fnName in ipairs(playFns) do\n"
        "  local origFn=rawget(target,fnName)\n"
        "  if type(origFn)==\"function\" then\n"
        "    rawset(target,fnName,function(...)\n"
        "      local a1,a2,a3,a4=...\n"
        "      local cand=resolveInjectedEmoteRes(a1) or resolveInjectedEmoteRes(a2) or resolveInjectedEmoteRes(a3) or resolveInjectedEmoteRes(a4)\n"
        "      if cand then\n"
        "        if isInLobbySafe() and _G.MirStarPlayLobbyEmote then\n"
        "          pcall(_G.MirStarPlayLobbyEmote,cand)\n"
        "        else\n"
        "          pcall(PlayMatchEmoteLocal,cand)\n"
        "        end\n"
        "        return true\n"
        "      end\n"
        "      return origFn(...)\n"
        "    end)\n"
        "  end\n"
        "end\n"
        "for _,getName in ipairs({\"GetEmoteList\",\"GetOwnEmoteList\",\"GetCanUseEmoteList\",\"GetMotionSlotList\",\"GetAllEmoteList\"}) do\n"
        "  local origGet=rawget(target,getName)\n"
        "  if type(origGet)==\"function\" then\n"
        "    rawset(target,getName,function(...)\n"
        "      local res=origGet(...)\n"
        "      if type(res)==\"table\" and _G.MirStarMotionSlots and next(_G.MirStarMotionSlots) then\n"
        "        pcall(function()\n"
        "          local seen={}\n"
        "          for _,v in pairs(res) do\n"
        "            local eid=extractEmoteIdArg(v)\n"
        "            if eid then seen[eid]=true end\n"
        "          end\n"
        "          for slot,mres in pairs(_G.MirStarMotionSlots) do\n"
        "            mres=tonumber(mres) or 0\n"
        "            if mres>0 and not seen[mres] then\n"
        "              seen[mres]=true\n"
        "              res[#res+1]=mres\n"
        "            end\n"
        "          end\n"
        "        end)\n"
        "      end\n"
        "      return res\n"
        "    end)\n"
        "  end\n"
        "end\n"
        "end\n"
        "\n"
        "local function InstallEmotePlaybackHooks()\n"
        "pcall(function()\n"
        "  if Client and Client.SendPlayEmote and not _G.__MirStarClientPlayEmoteHooked then\n"
        "    _G.__MirStarClientPlayEmoteHooked=true\n"
        "    local origSend=Client.SendPlayEmote\n"
        "    Client.SendPlayEmote=function(hud,emoteIdx,...)\n"
        "      local res=resolveInjectedEmoteRes(emoteIdx)\n"
        "      if res then\n"
        "        if isInLobbySafe() and _G.MirStarPlayLobbyEmote then\n"
        "          pcall(_G.MirStarPlayLobbyEmote,res)\n"
        "        else\n"
        "          pcall(PlayMatchEmoteLocal,res)\n"
        "        end\n"
        "        return\n"
        "      end\n"
        "      return origSend(hud,emoteIdx,...)\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "pcall(function()\n"
        "  if not (package and type(package.loaded)==\"table\") then return end\n"
        "  for modName,mod in pairs(package.loaded) do\n"
        "    if type(modName)==\"string\" and type(mod)==\"table\" and not _hookedEmoteMods[mod] then\n"
        "      local ln=string.lower(modName)\n"
        "      if (string.find(ln,\"emote\",1,true) or string.find(ln,\"motion\",1,true)) and not string.find(ln,\"mirstar\",1,true) then\n"
        "        _hookedEmoteMods[mod]=true\n"
        "        wrapEmoteModTarget(mod)\n"
        "        if type(mod.__inner_impl)==\"table\" then wrapEmoteModTarget(mod.__inner_impl) end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "end)\n"
        "end\n"
        "_G.MirStarInstallEmotePlaybackHooks=InstallEmotePlaybackHooks\n"
        "\n"
        "-- Inject equipped Lobby emotes into In-Match UBackpackComponent so the Match Emote Wheel displays them!\n"
        "local _injectedBpObj=nil\n"
        "local _injectedBpIds={}\n"
        "local _injectedBpRetry={}\n"
        "local _cachedBBU=nil\n"
        "local function injectEmotesIntoMatchBackpack(pc)\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local slots=_G.MirStarMotionSlots\n"
        "if not slots or not next(slots) then return end\n"
        "pcall(function()\n"
        "  local bp=(pc.GetBackpackComponent and pc:GetBackpackComponent()) or pc.BackpackComponent\n"
        "  if not bp or not slua.isValid(bp) then return end\n"
        "  if bp~=_injectedBpObj then\n"
        "    _injectedBpObj=bp\n"
        "    _injectedBpIds={}\n"
        "    _injectedBpRetry={}\n"
        "  end\n"
        "  local existing={}\n"
        "  pcall(function()\n"
        "    if bp.GetItemHandleList then\n"
        "      local hl=bp:GetItemHandleList()\n"
        "      if hl and hl.Num then\n"
        "        for i=0,hl:Num()-1 do\n"
        "          local h=hl:Get(i)\n"
        "          if h then\n"
        "            local tid=tonumber((h.DefineID and h.DefineID.TypeSpecificID) or (h.ItemDefineID and h.ItemDefineID.TypeSpecificID) or 0) or 0\n"
        "            if tid>0 then existing[tid]=true end\n"
        "          end\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end)\n"
        "  if not _cachedBBU then pcall(function() _cachedBBU=import(\"BackpackBlueprintUtils\") end) end\n"
        "  local addedAny=false\n"
        "  for _,resID in pairs(slots) do\n"
        "    resID=tonumber(resID) or 0\n"
        "    if resID>0 and not existing[resID] and not _injectedBpIds[resID] then\n"
        "      dl(resID)\n"
        "      local itemType=22\n"
        "      pcall(function()\n"
        "        local c=CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"Item\",resID)\n"
        "        if c and tonumber(c.ItemType or c.itemType) then itemType=tonumber(c.ItemType or c.itemType) end\n"
        "      end)\n"
        "      local added=false\n"
        "      pcall(function()\n"
        "        if not FItemDefineID then return end\n"
        "        local def=FItemDefineID(itemType,resID)\n"
        "        pcall(function() def.bValidItem=true end)\n"
        "        if bp.NewItemDefineID then\n"
        "          local okN,nd=pcall(function() return bp:NewItemDefineID(def) end)\n"
        "          if okN and nd then def=nd end\n"
        "        end\n"
        "        if bp.IsItemExist then\n"
        "          local okE,ex=pcall(function() return bp:IsItemExist(def) end)\n"
        "          if okE and ex then _injectedBpIds[resID]=true; return end\n"
        "        end\n"
        "        local handle=nil\n"
        "        if bp.CreateItemHandle then\n"
        "          local okH,h=pcall(function() return bp:CreateItemHandle(def) end)\n"
        "          if okH and h and slua.isValid(h) then handle=h end\n"
        "        end\n"
        "        if not handle and bp.NewItemHandle then\n"
        "          local okH,h=pcall(function() return bp:NewItemHandle(def) end)\n"
        "          if okH and h and slua.isValid(h) then handle=h end\n"
        "        end\n"
        "        if not handle and _cachedBBU and _cachedBBU.CreateVirtualItemHandle then\n"
        "          local okH,h=pcall(function() return _cachedBBU.CreateVirtualItemHandle(def,bp) end)\n"
        "          if okH and h and slua.isValid(h) then handle=h end\n"
        "        end\n"
        "        if handle and bp.AddItemHandle then\n"
        "          pcall(function() handle.Count=1 end)\n"
        "          local okA,r=pcall(function() return bp:AddItemHandle(def,handle) end)\n"
        "          if okA and r~=false then\n"
        "            added=true\n"
        "            _injectedBpIds[resID]=true\n"
        "            addedAny=true\n"
        "          end\n"
        "        end\n"
        "      end)\n"
        "      if not added then\n"
        "        local rc=(_injectedBpRetry[resID] or 0)+1\n"
        "        _injectedBpRetry[resID]=rc\n"
        "        if rc>=8 then _injectedBpIds[resID]=true end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  if addedAny and bp.NotifyItemListUpdated then\n"
        "    pcall(function() bp:NotifyItemListUpdated() end)\n"
        "  end\n"
        "end)\n"
        "end\n"
        "\n"
        "local function SyncMatchMotionSlots(pc,ch)\n"
        "pcall(function()\n"
        "  if ch and slua.isValid(ch) then hookPlayEmoteInstance(ch) end\n"
        "  local slots=_G.MirStarMotionSlots\n"
        "  if not slots or not next(slots) then return end\n"
        "  local byRes=_G.__MirStarLiteInjectedByRes or {}\n"
        "  if DataMgr then\n"
        "    DataMgr.MotionSlotList=DataMgr.MotionSlotList or {}\n"
        "    for slot,resID in pairs(slots) do\n"
        "      slot=tonumber(slot); resID=tonumber(resID)\n"
        "      if slot and resID and resID>0 then\n"
        "        local ins=tonumber(byRes[resID]) or resID\n"
        "        if tonumber(DataMgr.MotionSlotList[slot])~=ins then\n"
        "          DataMgr.MotionSlotList[slot]=ins\n"
        "        end\n"
        "      end\n"
        "    end\n"
        "  end\n"
        "  if pc and not isInLobbySafe() then\n"
        "    injectEmotesIntoMatchBackpack(pc)\n"
        "  end\n"
        "  InstallEmotePlaybackHooks()\n"
        "end)\n"
        "end\n"
        "\n"
        "local function ApplyAll()\n"
        "if _G.__MirStarOutfitInjecting or _G.__MirStarLiteDepotBusy then return end\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local ch=pc.GetPlayerCharacterSafety and pc:GetPlayerCharacterSafety()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "ApplyWeaponSkins()\n"
        "ApplyOutfitSkins(true)\n"
        "ApplyMatchCosmeticSkins()\n"
        "SyncMatchMotionSlots(pc,ch)\n"
        "if pc.GetThePlane and pc:GetThePlane() then ApplyPlaneSkin() end\n"
        "if _G.ApplyHelmetBagFix then pcall(_G.ApplyHelmetBagFix,ch,false) end\n"
        "if ch.CurrentVehicle and slua.isValid(ch.CurrentVehicle) and _G.ApplyVehicleSkin then pcall(_G.ApplyVehicleSkin,ch.CurrentVehicle) end\n"
        "if _G.ApplyParachuteVehicleSkin then pcall(_G.ApplyParachuteVehicleSkin,ch) end\n"
        "end\n"
        "_G.MirStarApplyAll = ApplyAll\n"
        "local function ApplyFastMatch()\n"
        "if _G.__MirStarOutfitInjecting or _G.__MirStarLiteDepotBusy then return end\n"
        "local pc=slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "if not pc or not slua.isValid(pc) then return end\n"
        "local ch=pc.GetPlayerCharacterSafety and pc:GetPlayerCharacterSafety()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "ApplyWeaponSkins()\n"
        "ApplyOutfitSkins(false)\n"
        "ApplyMatchCosmeticSkins()\n"
        "SyncMatchMotionSlots(pc,ch)\n"
        "if pc.GetThePlane and pc:GetThePlane() then ApplyPlaneSkin() end\n"
        "end\n"
        "local ok=false\n"
        "pcall(function()\n"
        "local t=require('common.time_ticker')\n"
        "if t and t.AddTimerLoop then\n"
        "t.AddTimerLoop(2.0,ApplyFastMatch,-1,2.0)\n"
        "t.AddTimerLoop(6.0,ApplyAll,-1,6.0)\n"
        "if t.AddTimerOnce then t.AddTimerOnce(2.0,ApplyAll) elseif t.AddTimer then t.AddTimer(2.0,ApplyAll) end\n"
        "ok=true\n"
        "end\n"
        "end)\n"
        "if not ok then\n"
        "pcall(function()\n"
        "if slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "slua_GameFrontendHUD:AddGameTimer(2.0,true,ApplyFastMatch)\n"
        "slua_GameFrontendHUD:AddGameTimer(6.0,true,ApplyAll) ok=true\n"
        "end\n"
        "end)\n"
        "end\n"
        "end)\n"
        "\n"
        "\n"
        ;




static const char kMirStarVehicleSkins[] =
        "-- Safe lobby/match vehicle skin hooks (deferred install, lobby switch FX muted).\n"
        "pcall(function()\n"
        "if _G.__MirStarVehicleSkinHook then return end\n"
        "\n"
        "local function install()\n"
        "if _G.__MirStarVehicleSkinHook then return end\n"
        "local ok,VAC=pcall(require,\"GameLua.GameCore.Module.Vehicle.Component.VehicleAvatarComponent\")\n"
        "if not ok or not VAC then\n"
        "_G.__MirStarVehicleStatus=\"need_VAC\"\n"
        "return\n"
        "end\n"
        "local impl=VAC.__inner_impl\n"
        "if not impl then\n"
        "_G.__MirStarVehicleStatus=\"need_impl\"\n"
        "return\n"
        "end\n"
        "_G.__MirStarVehicleSkinHook=true\n"
        "\n"
        "local function cfgItem(rid)\n"
        "if not rid or not CDataTable or not CDataTable.GetTableData then return nil end\n"
        "return CDataTable.GetTableData(\"Item\",rid)\n"
        "end\n"
        "local function stOf(c) return c and (c.ItemSubType or c.itemSubType) or 0 end\n"
        "\n"
        "local VEHICLE_ST={}\n"
        "for s=501,540 do VEHICLE_ST[s]=true end\n"
        "\n"
        "local function ensureOdPak(sid)\n"
        "sid=tonumber(sid)\n"
        "if not sid or sid<=0 then return end\n"
        "pcall(function()\n"
        "local PM=require(\"client.slua.logic.download.puffer.puffer_manager\")\n"
        "local PC=require(\"client.slua.logic.download.puffer_const\")\n"
        "if not (PM and PC and PM.GetState and PM.Download) then return end\n"
        "if PM.GetState(PC.ENUM_DownloadType.ODPAK,{sid})~=PC.ENUM_DownloadState.Done then\n"
        "PM.Download(PC.ENUM_DownloadType.ODPAK,{sid})\n"
        "end\n"
        "end)\n"
        "end\n"
        "\n"
        "local function isVehId(n)\n"
        "n=tonumber(n) or 0\n"
        "return (n>=1900000 and n<2000000) or (n>=19000000 and n<20000000) or n==8888001 or n==8888002\n"
        "end\n"
        "local function vehiclePrefixGroup(id)\n"
        "local n=tonumber(id) or 0\n"
        "if n==8888001 or n==8888002 then return 8888 end\n"
        "local g=0\n"
        "if n>=1900000 and n<2000000 then g=math.floor(n/1000)\n"
        "elseif n>=19000000 and n<20000000 then g=math.floor(n/10000)\n"
        "else return 0 end\n"
        "if g==1909 or g==1910 or g==1913 or g==1933 then g=1908\n"
        "elseif g==1914 then g=1915\n"
        "elseif g==1906 then g=1905\n"
        "elseif g==1950 then g=1961 end\n"
        "return g\n"
        "end\n"
        "\n"
        "local function skinMatchesVehicle(skinRes,vehicleBaseID,baseST)\n"
        "skinRes=tonumber(skinRes) or 0\n"
        "vehicleBaseID=tonumber(vehicleBaseID) or 0\n"
        "baseST=tonumber(baseST) or 0\n"
        "if not isVehId(vehicleBaseID) then return false end\n"
        "if not isVehId(skinRes) then return false end\n"
        "local sc=cfgItem(skinRes)\n"
        "local parent=sc and tonumber(sc.ParentItemID or sc.parent_id or sc.BaseItemID or 0) or 0\n"
        "if parent>0 and (parent==vehicleBaseID or (vehiclePrefixGroup(parent)>0 and vehiclePrefixGroup(parent)==vehiclePrefixGroup(vehicleBaseID))) then\n"
        "return true\n"
        "end\n"
        "local st=stOf(sc)\n"
        "if baseST>0 and st>0 and VEHICLE_ST[st] and st==baseST then return true end\n"
        "local vg=vehiclePrefixGroup(vehicleBaseID)\n"
        "local sg=vehiclePrefixGroup(skinRes)\n"
        "if vg>0 and sg==vg then return true end\n"
        "return false\n"
        "end\n"
        "\n"
        "local function isMountOrAnimal(actor)\n"
        "local hit=false\n"
        "pcall(function()\n"
        "local nm=\"\"\n"
        "if actor.GetName then nm=nm..\" \"..tostring(actor:GetName()) end\n"
        "if actor.GetClass then\n"
        "local cls=actor:GetClass()\n"
        "if cls and cls.GetName then nm=nm..\" \"..tostring(cls:GetName()) end\n"
        "end\n"
        "if slua and slua.GetObjectName then nm=nm..\" \"..tostring(slua.GetObjectName(actor)) end\n"
        "nm=string.lower(nm)\n"
        "for _,kw in ipairs({\"horse\",\"pegasus\",\"mount\",\"animal\",\"camel\",\"dino\",\"mammoth\",\"ostrich\",\"reindeer\",\"dragon\"}) do\n"
        "if string.find(nm,kw,1,true) then hit=true break end\n"
        "end\n"
        "end)\n"
        "return hit\n"
        "end\n"
        "\n"
        "local function forcedVehicleSkinRes()\n"
        "local insID=DataMgr and tonumber(DataMgr.vst_skin) or 0\n"
        "if insID<=0 then return 0 end\n"
        "if _G.__MirStarLiteInjectedIns and _G.__MirStarLiteInjectedIns[insID] then\n"
        "local r=tonumber(_G.__MirStarLiteInjectedIns[insID]) or 0\n"
        "if isVehId(r) then return r end\n"
        "end\n"
        "local res=0\n"
        "pcall(function()\n"
        "local wd=require(\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "local d=wd and (wd:GetHallDepotItemDataByInsID(insID) or wd:GetValidHallDepotItemDataByInsID(insID))\n"
        "if d then res=tonumber(d.resID or d.res_id) or 0 end\n"
        "end)\n"
        "if isVehId(res) then return res end\n"
        "if isVehId(insID) then return insID end\n"
        "return 0\n"
        "end\n"
        "\n"
        "local _depotVehProbed={}\n"
        "local function depotEquippedVehicle(vehicleBaseID,baseST,bIsLobby)\n"
        "if not isVehId(vehicleBaseID) then return nil end\n"
        "if not bIsLobby then return nil end\n"
        "local vg=vehiclePrefixGroup(vehicleBaseID)\n"
        "local cKey=tostring(baseST)..':'..tostring(vg)\n"
        "if _depotVehProbed[cKey]~=nil then\n"
        "return _depotVehProbed[cKey]~=0 and _depotVehProbed[cKey] or nil\n"
        "end\n"
        "local ok2,wd=pcall(require,\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "if not ok2 or not wd then return nil end\n"
        "local depot\n"
        "if wd.GetHallDepotData then depot=wd:GetHallDepotData() end\n"
        "if not depot and wd.depot_data_list then depot=wd.depot_data_list end\n"
        "if type(depot)~=\"table\" then return nil end\n"
        "for _,item in pairs(depot) do\n"
        "if type(item)==\"table\" then\n"
        "local res=tonumber(item.res_id or item.resID or item.ItemID or 0) or 0\n"
        "local worn=item.bWear or item.is_wear or item.b_wear\n"
        "if worn and isVehId(res) and skinMatchesVehicle(res,vehicleBaseID,baseST) then\n"
        "_depotVehProbed[cKey]=res\n"
        "return res\n"
        "end\n"
        "end\n"
        "end\n"
        "_depotVehProbed[cKey]=0\n"
        "return nil\n"
        "end\n"
        "\n"
        "local function getDesiredVehicleSkin(vehicleBaseID,bIsLobby)\n"
        "vehicleBaseID=tonumber(vehicleBaseID) or 0\n"
        "if bIsLobby and not isVehId(vehicleBaseID) then\n"
        "local lres=tonumber(_G.MirStarVehicleRes) or forcedVehicleSkinRes() or 0\n"
        "if isVehId(lres) then return lres end\n"
        "end\n"
        "if not isVehId(vehicleBaseID) then return nil end\n"
        "local baseCfg=cfgItem(vehicleBaseID)\n"
        "local baseST=stOf(baseCfg)\n"
        "local vg=vehiclePrefixGroup(vehicleBaseID)\n"
        "-- #1 Priority: User's explicitly selected vehicle skin by SubType\n"
        "if _G.MirStarVehicleSkinsBySubType and baseST>0 and _G.MirStarVehicleSkinsBySubType[baseST] then\n"
        "local stSkin=tonumber(_G.MirStarVehicleSkinsBySubType[baseST]) or 0\n"
        "if stSkin>0 and skinMatchesVehicle(stSkin,vehicleBaseID,baseST) then return stSkin end\n"
        "end\n"
        "-- #2 Priority: User's explicitly selected vehicle skin by Vehicle Group (e.g. 1901/1908 Dacia/Coupe, 1903 UAZ)\n"
        "if _G.MirStarVehicleSkinsByGroup and vg>0 and _G.MirStarVehicleSkinsByGroup[vg] then\n"
        "local gSkin=tonumber(_G.MirStarVehicleSkinsByGroup[vg]) or 0\n"
        "if gSkin>0 and skinMatchesVehicle(gSkin,vehicleBaseID,baseST) then return gSkin end\n"
        "end\n"
        "-- #3 Priority: User's latest selected vehicle skin (MirStarVehicleRes / DataMgr.vst_skin)\n"
        "local latest=tonumber(_G.MirStarVehicleRes) or 0\n"
        "if latest>0 and (bIsLobby or skinMatchesVehicle(latest,vehicleBaseID,baseST)) then\n"
        "return latest\n"
        "end\n"
        "local forced=forcedVehicleSkinRes()\n"
        "if forced>0 and (bIsLobby or skinMatchesVehicle(forced,vehicleBaseID,baseST)) then\n"
        "return forced\n"
        "end\n"
        "-- Fallback: Wardrobe worn item or GarageThemeSystem\n"
        "local res=depotEquippedVehicle(vehicleBaseID,baseST,bIsLobby)\n"
        "if res and res>0 then return res end\n"
        "local ok2,GTS=pcall(require,\"GameLua.Activity.Commercialize.GamePlay.Vehicle.GarageThemeSystem\")\n"
        "local info=ok2 and GTS and GTS.GarageVehicleInfo\n"
        "if type(info)==\"table\" then\n"
        "for _,v in pairs(info) do\n"
        "if type(v)==\"table\" then\n"
        "local skinRes=tonumber(v.skin_res_id or v.res_id or v.item_id or 0) or 0\n"
        "if skinRes>0 and skinMatchesVehicle(skinRes,vehicleBaseID,baseST) then\n"
        "return skinRes\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "return nil\n"
        "end\n"
        "\n"
        "local function vehicleAssetsReady(vac,avatarID,bIsLobby)\n"
        "avatarID=tonumber(avatarID) or 0\n"
        "if avatarID<=0 then return false end\n"
        "ensureOdPak(avatarID)\n"
        "if bIsLobby then\n"
        "local ok2,PM=pcall(require,\"client.slua.logic.download.puffer.puffer_manager\")\n"
        "local ok3,PC=pcall(require,\"client.slua.logic.download.puffer_const\")\n"
        "if ok2 and ok3 and PM and PM.GetState and PC then\n"
        "local st=PM.GetState(PC.ENUM_DownloadType.ODPAK,{avatarID})\n"
        "return st==PC.ENUM_DownloadState.Done\n"
        "end\n"
        "return true\n"
        "end\n"
        "if vac and vac.IsAssetsAlreadyAvailable then\n"
        "return vac:IsAssetsAlreadyAvailable(avatarID) and true or false\n"
        "end\n"
        "return true\n"
        "end\n"
        "\n"
        "-- Gate only: never spawn custom switch FX actors from Lua (lobby crash source).\n"
        "if impl.CheckCanPlaySkinSwitchEffect and not _G.__MirStarVehicleSwitchGateHook then\n"
        "_G.__MirStarVehicleSwitchGateHook=true\n"
        "local oCheck=impl.CheckCanPlaySkinSwitchEffect\n"
        "impl.CheckCanPlaySkinSwitchEffect=function(self,curVehicleId,lastVehicleId)\n"
        "curVehicleId=tonumber(curVehicleId) or 0\n"
        "lastVehicleId=tonumber(lastVehicleId) or 0\n"
        "if curVehicleId<=0 or lastVehicleId<=0 or curVehicleId==lastVehicleId then return false end\n"
        "local bLobby=self.IsLobbyActor and self:IsLobbyActor() or false\n"
        "if not vehicleAssetsReady(self,curVehicleId,bLobby) then return false end\n"
        "if not vehicleAssetsReady(self,lastVehicleId,bLobby) then return false end\n"
        "if oCheck then\n"
        "local okc,r=pcall(oCheck,self,curVehicleId,lastVehicleId)\n"
        "if okc then return r and true or false end\n"
        "end\n"
        "return false\n"
        "end\n"
        "end\n"
        "\n"
        "-- Soft mute lobby switch FX to stock no-op when assets missing / inject window.\n"
        "if impl.ShowVehicleSwitchEffect and not _G.__MirStarVehicleSwitchFxHook then\n"
        "_G.__MirStarVehicleSwitchFxHook=true\n"
        "local oShow=impl.ShowVehicleSwitchEffect\n"
        "impl.ShowVehicleSwitchEffect=function(self,...)\n"
        "local bLobby=self.IsLobbyActor and self:IsLobbyActor() or false\n"
        "if bLobby then\n"
        "return false\n"
        "end\n"
        "if oShow then\n"
        "local ok,r=pcall(oShow,self,...)\n"
        "if ok then return r end\n"
        "end\n"
        "return false\n"
        "end\n"
        "end\n"
        "\n"
        "local _appliedVehSkin=setmetatable({},{__mode='k'})\n"
        "local function applyVehicleSkin(vehicleActor)\n"
        "if not slua.isValid(vehicleActor) then return end\n"
        "if isMountOrAnimal(vehicleActor) then return end\n"
        "local bLobby=vehicleActor.IsLobbyActor and vehicleActor:IsLobbyActor() or false\n"
        "local vac=vehicleActor.VehicleAvatar\n"
        "if not slua.isValid(vac) and vehicleActor.GetVehicleAvatar then\n"
        "vac=vehicleActor:GetVehicleAvatar()\n"
        "end\n"
        "if not slua.isValid(vac) then return end\n"
        "local baseID=0\n"
        "pcall(function() baseID=tonumber(vac:GetDefaultAvatarID()) or 0 end)\n"
        "if baseID<=0 then\n"
        "pcall(function() baseID=tonumber(vehicleActor:GetDefaultAvatarID()) or 0 end)\n"
        "end\n"
        "if not bLobby and not isVehId(baseID) then return end\n"
        "local skin=getDesiredVehicleSkin(baseID,bLobby)\n"
        "if not skin or skin<=0 then return end\n"
        "if (not bLobby) and _appliedVehSkin[vehicleActor]==skin and tonumber(vehicleActor.ClientUsedAvatarID)==skin then\n"
        "return\n"
        "end\n"
        "if not vehicleAssetsReady(vac,skin,bLobby) then\n"
        "if _G.MirStarWatchOdPak then\n"
        "_G.MirStarWatchOdPak(skin,function()\n"
        "if slua and slua.isValid and slua.isValid(vehicleActor) then pcall(applyVehicleSkin,vehicleActor) end\n"
        "end)\n"
        "end\n"
        "return\n"
        "end\n"
        "pcall(function() vehicleActor.ClientUsedAvatarID=skin end)\n"
        "pcall(function() vac:ChangeItemAvatar(skin,true) end)\n"
        "pcall(function() vac:BP_ChangeItemAvatar(skin) end)\n"
        "_appliedVehSkin[vehicleActor]=skin\n"
        "if (not bLobby) and vac.CheckAndShowVehicleSwitchEffect then\n"
        "pcall(function() vac:CheckAndShowVehicleSwitchEffect() end)\n"
        "end\n"
        "end\n"
        "_G.ApplyVehicleSkin=applyVehicleSkin\n"
        "\n"
        "local function SyncGarageThemeVehicles()\n"
        "pcall(function()\n"
        "local ok2,GTS=pcall(require,\"GameLua.Activity.Commercialize.GamePlay.Vehicle.GarageThemeSystem\")\n"
        "if not (ok2 and GTS and type(GTS.GarageVehicleInfo)==\"table\") then return end\n"
        "local byGrp=_G.MirStarVehicleSkinsByGroup or {}\n"
        "local bySt=_G.MirStarVehicleSkinsBySubType or {}\n"
        "local latest=tonumber(_G.MirStarVehicleRes) or 0\n"
        "for _,v in pairs(GTS.GarageVehicleInfo) do\n"
        "if type(v)==\"table\" then\n"
        "local cur=tonumber(v.skin_res_id or v.res_id or v.item_id or 0) or 0\n"
        "local grp=cur>0 and vehiclePrefixGroup(cur) or 0\n"
        "local want=(grp>0 and tonumber(byGrp[grp])) or (latest>0 and grp>0 and vehiclePrefixGroup(latest)==grp and latest) or 0\n"
        "if (not want or want<=0) and cur>0 then\n"
        "local st=stOf(cfgItem(cur))\n"
        "if st>0 and tonumber(bySt[st]) then want=tonumber(bySt[st]) end\n"
        "end\n"
        "if want and want>0 then\n"
        "if v.skin_res_id~=nil then v.skin_res_id=want end\n"
        "if v.res_id~=nil then v.res_id=want end\n"
        "if v.item_id~=nil then v.item_id=want end\n"
        "if v.is_own~=nil then v.is_own=true end\n"
        "if v.has~=nil then v.has=true end\n"
        "end\n"
        "end\n"
        "end\n"
        "end)\n"
        "end\n"
        "_G.MirStarSyncGarageVehicles=SyncGarageThemeVehicles\n"
        "\n"
        "if impl.ReceiveBeginPlay and not _G.__MirStarVehicleRBPHook then\n"
        "_G.__MirStarVehicleRBPHook=true\n"
        "local O_RBP=impl.ReceiveBeginPlay\n"
        "impl.ReceiveBeginPlay=function(self,...)\n"
        "pcall(O_RBP,self,...)\n"
        "pcall(function()\n"
        "local owner=self:GetOwner()\n"
        "if not owner or not slua.isValid(owner) then return end\n"
        "local bLobby=owner.IsLobbyActor and owner:IsLobbyActor() or false\n"
        "if bLobby then\n"
        "_G.__MirStarLobbyVehicleActor=owner\n"
        "local function tryApply()\n"
        "if slua.isValid(owner) then applyVehicleSkin(owner) end\n"
        "end\n"
        "local t\n"
        "pcall(function() t=require(\"common.time_ticker\") end)\n"
        "if t and t.AddTimerOnce then\n"
        "t.AddTimerOnce(0.6,tryApply)\n"
        "elseif slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "slua_GameFrontendHUD:AddGameTimer(0.6,false,tryApply)\n"
        "end\n"
        "elseif owner.bSpawnedInBornIsland then\n"
        "local function tryBornApply()\n"
        "if slua.isValid(owner) then applyVehicleSkin(owner) end\n"
        "end\n"
        "local t\n"
        "pcall(function() t=require(\"common.time_ticker\") end)\n"
        "if t and t.AddTimerOnce then\n"
        "t.AddTimerOnce(0.35,tryBornApply)\n"
        "elseif slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "slua_GameFrontendHUD:AddGameTimer(0.35,false,tryBornApply)\n"
        "end\n"
        "end\n"
        "end)\n"
        "end\n"
        "end\n"
        "\n"
        "_G.ApplyParachuteVehicleSkin=function(ch)\n"
        "pcall(function()\n"
        "if not ch or not slua.isValid(ch) then return end\n"
        "local vpc=ch.VehicleParachuteComponent\n"
        "if (not vpc or not slua.isValid(vpc)) and ch.GetComponentByClass then\n"
        "local okC,VPCCls=pcall(import,\"VehicleParachuteComponent\")\n"
        "if okC and VPCCls then vpc=ch:GetComponentByClass(VPCCls) end\n"
        "end\n"
        "if not vpc or not slua.isValid(vpc) then return end\n"
        "for _,pv in ipairs({vpc.ActiveVehicle, vpc.InActiveVehicle}) do\n"
        "if pv and slua.isValid(pv) then\n"
        "applyVehicleSkin(pv)\n"
        "end\n"
        "end\n"
        "end)\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "if not _G.__MirStarBornIslandVehHook then\n"
        "local okA,AU=pcall(import,\"AvatarUtils\")\n"
        "if okA and AU and AU.CheckShowVehicleInBornIsland then\n"
        "_G.__MirStarBornIslandVehHook=true\n"
        "local origShow=AU.CheckShowVehicleInBornIsland\n"
        "AU.CheckShowVehicleInBornIsland=function(InItemID,...)\n"
        "local n=tonumber(InItemID) or 0\n"
        "if n>0 then\n"
        "local byRes=_G.__MirStarLiteInjectedByRes\n"
        "if byRes and byRes[n] then return true end\n"
        "if tonumber(_G.MirStarVehicleRes)==n then return true end\n"
        "for _,v in pairs(_G.MirStarVehicleSkinsByGroup or {}) do\n"
        "if tonumber(v)==n then return true end\n"
        "end\n"
        "end\n"
        "return origShow(InItemID,...)\n"
        "end\n"
        "end\n"
        "end\n"
        "end)\n"
        "\n"
        "pcall(function()\n"
        "if not (package and type(package.loaded)==\"table\") then return end\n"
        "for modName,mod in pairs(package.loaded) do\n"
        "if type(modName)==\"string\" and type(mod)==\"table\" and string.find(string.lower(modName),\"vehicleparachute\",1,true) then\n"
        "local target=(type(mod.__inner_impl)==\"table\") and mod.__inner_impl or mod\n"
        "if not _G.__MirStarVPCModHooked then\n"
        "_G.__MirStarVPCModHooked=true\n"
        "for _,fn in ipairs({\"ActivateVehicle\",\"OnRep_ActiveVehicle\",\"SetCurrentVehicle\"}) do\n"
        "if type(target[fn])==\"function\" then\n"
        "local oFn=target[fn]\n"
        "target[fn]=function(self,...)\n"
        "local r=oFn(self,...)\n"
        "pcall(function()\n"
        "local owner=self.GetOwner and self:GetOwner()\n"
        "if owner and slua.isValid(owner) then _G.ApplyParachuteVehicleSkin(owner) end\n"
        "end)\n"
        "return r\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end\n"
        "end)\n"
        "\n"
        "pcall(SyncGarageThemeVehicles)\n"
        "\n"
        "_G.RefreshLobbyVehicleSkin=function()\n"
        "pcall(SyncGarageThemeVehicles)\n"
        "local actor=_G.__MirStarLobbyVehicleActor\n"
        "if actor and slua and slua.isValid and slua.isValid(actor) then\n"
        "pcall(applyVehicleSkin,actor)\n"
        "return\n"
        "end\n"
        "pcall(function()\n"
        "local UGS=import(\"GameplayStatics\")\n"
        "local VST=import(\"STExtraVehicleBase\")\n"
        "local UIUtil=require(\"client.common.ui_util\")\n"
        "local gi=UIUtil and UIUtil.GetGameInstance and UIUtil.GetGameInstance()\n"
        "if not (UGS and VST and gi) then return end\n"
        "local arr=UGS.GetAllActorsOfClass(gi,VST,{})\n"
        "if not arr or not arr.Num then return end\n"
        "for i=0,arr:Num()-1 do\n"
        "local a=arr:Get(i)\n"
        "if a and slua.isValid(a) and a.IsLobbyActor and a:IsLobbyActor() then\n"
        "_G.__MirStarLobbyVehicleActor=a\n"
        "pcall(applyVehicleSkin,a)\n"
        "break\n"
        "end\n"
        "end\n"
        "end)\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "if _G.__MirStarVehicleEnterHook then return end\n"
        "local ok2,CAC=pcall(require,\"GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent\")\n"
        "local cimpl=ok2 and CAC and CAC.__inner_impl\n"
        "if cimpl and cimpl.OnPlayerEnterVehicle then\n"
        "_G.__MirStarVehicleEnterHook=true\n"
        "local o=cimpl.OnPlayerEnterVehicle\n"
        "cimpl.OnPlayerEnterVehicle=function(self,InVehicle,...)\n"
        "pcall(o,self,InVehicle,...)\n"
        "pcall(function()\n"
        "if not (self.IsSelf and self:IsSelf()) then return end\n"
        "applyVehicleSkin(InVehicle)\n"
        "local function retryApply()\n"
        "if slua.isValid(InVehicle) then applyVehicleSkin(InVehicle) end\n"
        "end\n"
        "local t\n"
        "pcall(function() t=require(\"common.time_ticker\") end)\n"
        "if t and t.AddTimerOnce then\n"
        "t.AddTimerOnce(0.25,retryApply)\n"
        "t.AddTimerOnce(0.80,retryApply)\n"
        "elseif slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "slua_GameFrontendHUD:AddGameTimer(0.25,false,retryApply)\n"
        "slua_GameFrontendHUD:AddGameTimer(0.80,false,retryApply)\n"
        "end\n"
        "end)\n"
        "end\n"
        "end\n"
        "end)\n"
        "\n"
        "_G.__MirStarVehicleStatus=\"ok\"\n"
        "end\n"
        "\n"
        "-- Delay VAC class touch so inject C API is idle (avoid lobby VehicleAvatar load crash).\n"
        "local okT,t=pcall(require,\"common.time_ticker\")\n"
        "if okT and t and t.AddTimerOnce then\n"
        "t.AddTimerOnce(1.5,function() pcall(install) end)\n"
        "_G.__MirStarVehicleStatus=\"deferred_install\"\n"
        "else\n"
        "pcall(install)\n"
        "end\n"
        "end)\n"
        "\n"
        ;





static const char kMirStarKillCounter[] =
        "pcall(function()\n"
        "    if _G.killCounterLoaded then return end\n"
        "    _G.killCountInfo = _G.killCountInfo or {}\n"
        "    _G.LastKillTime = _G.LastKillTime or {}\n"
        "    function _G.getKills(weaponID)\n"
        "        return weaponID and _G.killCountInfo[weaponID] or 0\n"
        "    end\n"
        "    function _G.addKill(weaponID, count)\n"
        "        if not weaponID or not count then return end\n"
        "        local currentTime = os.clock()\n"
        "        if _G.LastKillTime[weaponID] and (currentTime - _G.LastKillTime[weaponID]) < 0.5 then return end\n"
        "        _G.LastKillTime[weaponID] = currentTime\n"
        "        _G.killCountInfo[weaponID] = (_G.killCountInfo[weaponID] or 0) + count\n"
        "        pcall(function()\n"
        "            local PlayerController = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "            if PlayerController then\n"
        "                local uCharacter = PlayerController:GetPlayerCharacterSafety()\n"
        "                if uCharacter then\n"
        "                    local currweapon = uCharacter:GetCurrentWeapon()\n"
        "                    if currweapon then\n"
        "                        local SkinID = slua.IndexReference(currweapon.synData:Get(7), \"defineID\").TypeSpecificID\n"
        "                        if _G.OurkillCountSystem then\n"
        "                            _G.OurkillCountSystem:UpdateMainKillCounterUI(true, weaponID, SkinID)\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "    pcall(function()\n"
        "        local SKillInfo = require(\"GameLua.Mod.BaseMod.Client.KillInfoTips.KillInfo\")\n"
        "        local ECharacterHealthStatus = import(\"ECharacterHealthStatus\")\n"
        "        local O_FileItem = SKillInfo.__inner_impl.FileItem\n"
        "        SKillInfo.__inner_impl.FileItem = function(self, DamageRecordData)\n"
        "            if not self or not DamageRecordData then return O_FileItem(self, DamageRecordData) end\n"
        "            pcall(function()\n"
        "                local pc = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "                local uCharacter = pc and pc:GetPlayerCharacterSafety()\n"
        "                if not uCharacter or not slua.isValid(uCharacter) then return end\n"
        "                local SelfName = uCharacter:GetPlayerNameSafety()\n"
        "                if DamageRecordData.Causer == SelfName then\n"
        "                    local currWeapon = uCharacter:GetCurrentWeapon()\n"
        "                    if currWeapon and slua.isValid(currWeapon) then\n"
        "                        local DefineID = currWeapon:GetItemDefineID() and currWeapon:GetItemDefineID().TypeSpecificID or 0\n"
        "                        -- 1) Always spoof CauserWeaponAvatarID first so Kill Message Broadcast banner always appears!\n"
        "                        pcall(function()\n"
        "                            local synData = currWeapon.synData\n"
        "                            local avatarID = 0\n"
        "                            if synData and slua.isValid(synData) then\n"
        "                                local weaponDefineID = slua.IndexReference(synData:Get(7), \"defineID\")\n"
        "                                if weaponDefineID and slua.isValid(weaponDefineID) then\n"
        "                                    avatarID = tonumber(weaponDefineID.TypeSpecificID) or 0\n"
        "                                end\n"
        "                            end\n"
        "                            if (not avatarID or avatarID == 0 or avatarID == DefineID) and _G.get_skin_id then\n"
        "                                avatarID = tonumber(_G.get_skin_id(DefineID)) or avatarID\n"
        "                            end\n"
        "                            if avatarID and avatarID > 0 then\n"
        "                                if _G.__MirStarEnableKillMsg ~= false then\n"
        "                                    DamageRecordData.CauserWeaponAvatarID = avatarID\n"
        "                                end\n"
        "                                if _G.__MirStarEnableDeadBox ~= false and _G.DeadBox_TemperRequest and (not ECharacterHealthStatus or DamageRecordData.ResultHealthStatus == ECharacterHealthStatus.FinishedLastBreath) then\n"
        "                                    local _dbWid, _dbSid = DefineID, avatarID\n"
        "                                    local _dbTriedRetry = false\n"
        "                                    local function _dbKick()\n"
        "                                        if not _G.DeadBox_TemperRequest then return end\n"
        "                                        local okDb, applied = pcall(_G.DeadBox_TemperRequest, _dbWid, _dbSid)\n"
        "                                        if not (okDb and applied) and not _dbTriedRetry then\n"
        "                                            _dbTriedRetry = true\n"
        "                                            local okT, t = pcall(require, \"common.time_ticker\")\n"
        "                                            if okT and t and t.AddTimerOnce then\n"
        "                                                t.AddTimerOnce(0.32, function() if _G.DeadBox_TemperRequest then pcall(_G.DeadBox_TemperRequest, _dbWid, _dbSid) end end)\n"
        "                                            elseif slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "                                                slua_GameFrontendHUD:AddGameTimer(0.32, false, function() if _G.DeadBox_TemperRequest then pcall(_G.DeadBox_TemperRequest, _dbWid, _dbSid) end end)\n"
        "                                            end\n"
        "                                        end\n"
        "                                    end\n"
        "                                    pcall(function()\n"
        "                                        local okT, t = pcall(require, \"common.time_ticker\")\n"
        "                                        if okT and t and t.AddTimerOnce then\n"
        "                                            t.AddTimerOnce(0.18, _dbKick)\n"
        "                                        elseif slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "                                            slua_GameFrontendHUD:AddGameTimer(0.18, false, _dbKick)\n"
        "                                        end\n"
        "                                    end)\n"
        "                                end\n"
        "                            end\n"
        "                        end)\n"
        "                        -- 2) Kill Counter ExpandData\n"
        "                        if DefineID ~= 0 then\n"
        "                            pcall(function()\n"
        "                                if ECharacterHealthStatus and DamageRecordData.ResultHealthStatus == ECharacterHealthStatus.FinishedLastBreath then\n"
        "                                    _G.addKill(DefineID, 1)\n"
        "                                end\n"
        "                                local ExpandData = nil\n"
        "                                pcall(function()\n"
        "                                    if LuaStateWrapper then\n"
        "                                        ExpandData = slua.LuaArchiverDecode(LuaStateWrapper, DamageRecordData.ExpandDataContent)\n"
        "                                    end\n"
        "                                end)\n"
        "                                if not ExpandData then\n"
        "                                    pcall(function() ExpandData = slua.LuaArchiverDecode(DamageRecordData.ExpandDataContent) end)\n"
        "                                end\n"
        "                                ExpandData = ExpandData or {}\n"
        "                                if ECharacterHealthStatus and DamageRecordData.ResultHealthStatus == ECharacterHealthStatus.FinishedLastBreath then\n"
        "                                    ExpandData.KillCounterItemId = DefineID\n"
        "                                    ExpandData.KillCounterNum = _G.getKills(DefineID)\n"
        "                                end\n"
        "                                local encoded = nil\n"
        "                                pcall(function()\n"
        "                                    if LuaStateWrapper then\n"
        "                                        encoded = slua.LuaArchiverEncode(LuaStateWrapper, ExpandData)\n"
        "                                    end\n"
        "                                end)\n"
        "                                if not encoded then\n"
        "                                    pcall(function() encoded = slua.LuaArchiverEncode(ExpandData) end)\n"
        "                                end\n"
        "                                if encoded then DamageRecordData.ExpandDataContent = encoded end\n"
        "                            end)\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end)\n"
        "            return O_FileItem(self, DamageRecordData)\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local MyMainKillCounter = require(\"GameLua.Mod.BaseMod.Client.KillCounter.MainKillCounter\")\n"
        "        local MyKillCountSubSystem = require(\"GameLua.Mod.BaseMod.Client.KillCounter.KillCounterUISubsystem\")\n"
        "        _G.OurkillCountSystem = MyKillCountSubSystem.__inner_impl\n"
        "        MyMainKillCounter.__inner_impl.OnRefreshUI = function(self, _, _, UID)\n"
        "            pcall(function()\n"
        "                local ModuleManager = require(\"client.module_framework.ModuleManager\")\n"
        "                local LogicKillCounter = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.LogicKillCounter)\n"
        "                local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()\n"
        "                if not uCharacter then return end\n"
        "                local currweapon = uCharacter:GetCurrentWeapon()\n"
        "                if currweapon then\n"
        "                    local DefineID = currweapon:GetItemDefineID().TypeSpecificID\n"
        "                    local currentEquipAvatarID = slua.IndexReference(currweapon.synData:Get(7), \"defineID\").TypeSpecificID\n"
        "                    local curEquipedKillCounter = LogicKillCounter:GetEquipedKillCounterId(6114302174, currentEquipAvatarID)\n"
        "                    self.KillCounterItem:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), currentEquipAvatarID)\n"
        "                end\n"
        "            end)\n"
        "        end\n"
        "        MyKillCountSubSystem.__inner_impl.CheckSupportKCUI = function(self) return true end\n"
        "        MyKillCountSubSystem.__inner_impl.CheckNeedMainKillCounterUI = function(self, Weapon, PlayerID)\n"
        "            pcall(function()\n"
        "                local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()\n"
        "                if not uCharacter then return end\n"
        "                local currweapon = uCharacter:GetCurrentWeapon()\n"
        "                if currweapon then\n"
        "                    local DefineID = currweapon:GetItemDefineID().TypeSpecificID\n"
        "                    if _G.WeaponEvents and _G.WeaponEvents.onWeaponChanged then _G.WeaponEvents.onWeaponChanged(DefineID) end\n"
        "                    self:UpdateMainKillCounterUI(true, DefineID, slua.IndexReference(currweapon.synData:Get(7), \"defineID\").TypeSpecificID)\n"
        "                end\n"
        "            end)\n"
        "        end\n"
        "        local o_UpdateMainKillCounterUI = MyKillCountSubSystem.__inner_impl.UpdateMainKillCounterUI\n"
        "        MyKillCountSubSystem.__inner_impl.UpdateMainKillCounterUI = function(self, bShow, WeaponID, AvatarID)\n"
        "            pcall(function()\n"
        "                o_UpdateMainKillCounterUI(self, bShow, WeaponID, AvatarID)\n"
        "                local UIManager = require(\"client.slua_ui_framework.manager\")\n"
        "                local MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)\n"
        "                local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()\n"
        "                if not uCharacter then return end\n"
        "                local currweapon = uCharacter:GetCurrentWeapon()\n"
        "                if not bShow and MainKillCounter then\n"
        "                    UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter)\n"
        "                elseif bShow and currweapon then\n"
        "                    local DefineID = currweapon:GetItemDefineID().TypeSpecificID\n"
        "                    local currentEquipAvatarID = slua.IndexReference(currweapon.synData:Get(7), \"defineID\").TypeSpecificID\n"
        "                    local ModuleManager = require(\"client.module_framework.ModuleManager\")\n"
        "                    local LogicKillCounter = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.LogicKillCounter)\n"
        "                    local SupportKillCounter = LogicKillCounter:GetBaseKillCounterIdByWeaponId(DefineID)\n"
        "                    if SupportKillCounter == nil and MainKillCounter then\n"
        "                        UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter)\n"
        "                    elseif DefineID == currentEquipAvatarID and MainKillCounter then\n"
        "                        UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter)\n"
        "                    else\n"
        "                        local curEquipedKillCounter = LogicKillCounter:GetEquipedKillCounterId(6114302174, currentEquipAvatarID)\n"
        "                        if not MainKillCounter then\n"
        "                            UIManager.ShowUI(UIManager.UI_Config_InGame.MainKillCounter, DefineID, currentEquipAvatarID)\n"
        "                            MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)\n"
        "                            if MainKillCounter then\n"
        "                                MainKillCounter:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), currentEquipAvatarID)\n"
        "                            end\n"
        "                        else\n"
        "                            MainKillCounter:UpdateWeaponID(DefineID, currentEquipAvatarID)\n"
        "                            MainKillCounter:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), currentEquipAvatarID)\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end)\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local MainWeaponKillCounter = require(\"GameLua.Mod.BaseMod.Client.WeaponUI.MainWeaponKillCounter\")\n"
        "        if MainWeaponKillCounter and MainWeaponKillCounter.__inner_impl then\n"
        "            MainWeaponKillCounter.__inner_impl.CheckSupportKCUI = function(self) return true end\n"
        "            MainWeaponKillCounter.__inner_impl.RefreshInfo = function(self, Weapon, Slot)\n"
        "                pcall(function()\n"
        "                    local ModuleManager = require(\"client.module_framework.ModuleManager\")\n"
        "                    local LogicKillCounter = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.LogicKillCounter)\n"
        "                    if not Weapon then self:Hide() return end\n"
        "                    self.CurSlot = Slot\n"
        "                    local DefineID = Weapon:GetItemDefineID().TypeSpecificID\n"
        "                    local SkinID = (_G.get_skin_id and _G.get_skin_id(DefineID)) or slua.IndexReference(Weapon.synData:Get(7), \"defineID\").TypeSpecificID\n"
        "                    local SupportKillCounter = LogicKillCounter:GetBaseKillCounterIdByWeaponId(DefineID)\n"
        "                    if SupportKillCounter == nil or DefineID == SkinID then self:Hide() return end\n"
        "                    local curEquipedKillCounter = LogicKillCounter:GetEquipedKillCounterId(6114302174, SkinID)\n"
        "                    self:UpdateKillCounterShow(Weapon, curEquipedKillCounter, SkinID)\n"
        "                end)\n"
        "            end\n"
        "            MainWeaponKillCounter.__inner_impl.UpdateKillCounterShow = function(self, Weapon, KillCounterId, WeaponAvatarID)\n"
        "                pcall(function()\n"
        "                    if not Weapon then return end\n"
        "                    if not KillCounterId then self:Hide() return end\n"
        "                    self:Show()\n"
        "                    self.CurrentKillCounterId = KillCounterId\n"
        "                    local DefineID = Weapon:GetItemDefineID().TypeSpecificID\n"
        "                    self.KillCounterItem:SetKillCounterItemShowWithNum(KillCounterId, _G.getKills(DefineID), WeaponAvatarID)\n"
        "                end)\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    _G.WeaponEvents = _G.WeaponEvents or { onWeaponChanged = function() end }\n"
        "    _G.WeaponEvents.onWeaponChanged = function(weaponId)\n"
        "        pcall(function()\n"
        "            local PlayerController = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()\n"
        "            if not PlayerController or not slua.isValid(PlayerController) then return end\n"
        "            local uCharacter = PlayerController:GetPlayerCharacterSafety()\n"
        "            if not uCharacter or not slua.isValid(uCharacter) or not _G.OurkillCountSystem then return end\n"
        "            local currweapon = uCharacter:GetCurrentWeapon()\n"
        "            if not currweapon then return end\n"
        "            local DefineID = currweapon:GetItemDefineID().TypeSpecificID\n"
        "            local SkinID = slua.IndexReference(currweapon.synData:Get(7), \"defineID\").TypeSpecificID\n"
        "            _G.OurkillCountSystem:UpdateMainKillCounterUI(true, DefineID, SkinID)\n"
        "        end)\n"
        "    end\n"
        "    _G.killCounterLoaded = true\n"
        "end)\n"
        ;


static const char kMirStarLobbyUI[] =
        "local ok1,IngamePhoneStateUI=pcall(require,\"GameLua.Mod.Library.Client.UI.IngamePhoneStateUI\")\n"
        "local ok2,Lobby_Main_Wifi_UIBP=pcall(require,\"client.slua.umg.lobby.Main.Lobby_Main_Wifi_UIBP\")\n"
        "if ok2 and Lobby_Main_Wifi_UIBP then\n"
        "local o_UQ=Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality\n"
        "Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality=function(self)\n"
        "if not self or not self.UIRoot then return end\n"
        "if o_UQ then pcall(function() o_UQ(self) end) end\n"
        "pcall(function()\n"
        "if not self.UIRoot then return end\n"
        "if self.UIRoot.WidgetSwitcher_Quality then\n"
        "self.UIRoot.WidgetSwitcher_Quality:SetActiveWidgetIndex(0)\n"
        "end\n"
        "if self.UIRoot.TextBlock_High then\n"
        "self.UIRoot.TextBlock_High:SetText(\"MirStar\")\n"
        "self.UIRoot.TextBlock_High:SetColorAndOpacity(FSlateColor(FLinearColor(1,0,0,1)))\n"
        "end\n"
        "if self.UIRoot.TextBlock_Low then\n"
        "self.UIRoot.TextBlock_Low:SetText(\"MirStar\")\n"
        "self.UIRoot.TextBlock_Low:SetColorAndOpacity(FSlateColor(FLinearColor(0,1,0,1)))\n"
        "end\n"
        "end)\n"
        "end\n"
        "end\n"
        "if ok1 and IngamePhoneStateUI then\n"
        "local o_UAQUI=IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI\n"
        "IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI=function(self,_,_)\n"
        "if not self or not self.UIRoot then return end\n"
        "if o_UAQUI then pcall(function() o_UAQUI(self,_,_) end) end\n"
        "pcall(function()\n"
        "if self.UIRoot.TextBlock_quality then\n"
        "self.UIRoot.TextBlock_quality:SetText(\"MirStar\")\n"
        "self.UIRoot.TextBlock_quality:SetColorAndOpacity(FSlateColor(FLinearColor(1,0,0,1)))\n"
        "end\n"
        "end)\n"
        "end\n"
        "local o_TRBI=IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo\n"
        "IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo=function(self)\n"
        "if not self or not self.UIRoot then return end\n"
        "if o_TRBI then pcall(function() o_TRBI(self) end) end\n"
        "pcall(function()\n"
        "if self.UIRoot.ProgressBar_Battery then\n"
        "self.UIRoot.ProgressBar_Battery:SetFillColorAndOpacity(FLinearColor(0.9,0,1,1))\n"
        "end\n"
        "end)\n"
        "end\n"
        "local o_SPT=IngamePhoneStateUI.__inner_impl.SetPingText\n"
        "IngamePhoneStateUI.__inner_impl.SetPingText=function(self,ping,bLostNet)\n"
        "if not self or not self.UIRoot then return end\n"
        "if o_SPT then pcall(function() o_SPT(self,ping,bLostNet) end) end\n"
        "pcall(function()\n"
        "if self.UIRoot.TextBlock_Ping then\n"
        "self.UIRoot.TextBlock_Ping:SetColorAndOpacity(FSlateColor(FLinearColor(1,0,0.6,1)))\n"
        "end\n"
        "end)\n"
        "end\n"
        "end\n"
        "\n"
        ;


static const char kMirStarFullItemsLiteHead[] =
        "pcall(function()\n"
        "if _G.__MirStarFullItemsLiteLoaded then return end\n"
        "_G.__MirStarLiteItems = _G.__MirStarLiteItems or {}\n"
        "-- Pause UC ticket timer while Outfit Data packs stream (avoids L re-entrancy SIGSEGV).\n"
        "_G.__MirStarOutfitInjecting = true\n"
        "end)\n"
        "\n"
        ;


static const char kMirStarFullItemsLiteTail[] =
        "pcall(function()\n"
        "if _G.__MirStarFullItemsLiteLoaded then return end\n"
        "_G.__MirStarFullItemsLiteLoaded = true\n"
        "\n"
        "local ITEMS = _G.__MirStarLiteItems or {}\n"
        "_G.__MirStarLiteItems = ITEMS\n"
        "_G.MirStarBagMap = _G.MirStarBagMap or {}\n"
        "_G.MirStarHelmetMap = _G.MirStarHelmetMap or {}\n"
        "_G.__MirStarEmoteRes = _G.__MirStarEmoteRes or {}\n"
        "_G.MirStarMatchSkins = _G.MirStarMatchSkins or {bag=0, helmet=0, parachute=0, glide=0, plane=0}\n"
        "_G.MirStarMotionSlots = _G.MirStarMotionSlots or {}\n"
        "\n"
        "if _G.MirStarLoadPrefs then pcall(_G.MirStarLoadPrefs) end\n"
        "\n"
        "local _seenItems = {}\n"
        "local function registerBagOrHelmTriplet(id)\n"
        "    if id >= 1501001000 and id < 1501004000 then\n"
        "        local sfx = id % 1000\n"
        "        local tbl = _G.MirStarBagMap[1501001000 + sfx] or { [1]=1501001000+sfx, [2]=1501002000+sfx, [3]=1501003000+sfx }\n"
        "        _G.MirStarBagMap[tbl[1]] = tbl\n"
        "        _G.MirStarBagMap[tbl[2]] = tbl\n"
        "        _G.MirStarBagMap[tbl[3]] = tbl\n"
        "    elseif id >= 1502001000 and id < 1502004000 then\n"
        "        local sfx = id % 1000\n"
        "        local tbl = _G.MirStarHelmetMap[1502001000 + sfx] or { [1]=1502001000+sfx, [2]=1502002000+sfx, [3]=1502003000+sfx }\n"
        "        _G.MirStarHelmetMap[tbl[1]] = tbl\n"
        "        _G.MirStarHelmetMap[tbl[2]] = tbl\n"
        "        _G.MirStarHelmetMap[tbl[3]] = tbl\n"
        "    end\n"
        "end\n"
        "\n"
        "local function addCatalogId(id, isEm)\n"
        "    id = tonumber(id)\n"
        "    if not id or id <= 0 or id == 99999999 or _seenItems[id] then return false end\n"
        "    _seenItems[id] = true\n"
        "    ITEMS[#ITEMS + 1] = id\n"
        "    if isEm then _G.__MirStarEmoteRes[id] = true end\n"
        "    registerBagOrHelmTriplet(id)\n"
        "    return true\n"
        "end\n"
        "\n"
        "-- Seed any pre-existing items (deduplicated)\n"
        "do\n"
        "    local prev = ITEMS\n"
        "    ITEMS = {}\n"
        "    _G.__MirStarLiteItems = ITEMS\n"
        "    for i = 1, #prev do addCatalogId(prev[i], false) end\n"
        "end\n"
        "\n"
        "-- ============================================================================\n"
        "-- Version-Keyed Auto-Catalog Disk Cache (Instant <5ms boot on same PUBG version,\n"
        "-- Automatic Full Re-Discovery whenever PUBG updates to 4.8 / 4.9 / 5.0+!)\n"
        "-- ============================================================================\n"
        "local function loadCatalogCache()\n"
        "    local raw = nil\n"
        "    pcall(function()\n"
        "        if type(_G.__MirStarBootCatalogRaw) == \"string\" and _G.__MirStarBootCatalogRaw ~= \"\" then\n"
        "            raw = _G.__MirStarBootCatalogRaw\n"
        "        elseif io and io.open and type(_G.__MirStarCatalogPath) == \"string\" and _G.__MirStarCatalogPath ~= \"\" then\n"
        "            local f = io.open(_G.__MirStarCatalogPath, \"r\")\n"
        "            if f then\n"
        "                raw = f:read(\"*a\")\n"
        "                f:close()\n"
        "                _G.__MirStarBootCatalogRaw = raw\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    if type(raw) ~= \"string\" or raw == \"\" then return 0 end\n"
        "    local curVer = tostring(_G.__MirStarAppVer or \"\")\n"
        "    local firstLine = string.match(raw, \"^([^\\r\\n]+)\")\n"
        "    local cachedVer = firstLine and string.match(firstLine, \"^ver=(.+)$\") or \"\"\n"
        "    if curVer ~= \"\" and cachedVer ~= \"\" and cachedVer ~= curVer then\n"
        "        return 0\n"
        "    end\n"
        "    local loaded = 0\n"
        "    for line in string.gmatch(raw, \"[^\\r\\n]+\") do\n"
        "        local kind, rest = string.match(line, \"^([CE]):(.+)$\")\n"
        "        if kind and rest then\n"
        "            local isEm = (kind == \"E\")\n"
        "            for numStr in string.gmatch(rest, \"%d+\") do\n"
        "                if addCatalogId(numStr, isEm) then loaded = loaded + 1 end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    return loaded\n"
        "end\n"
        "\n"
        "_G.MirStarSaveCatalogCache = function()\n"
        "    pcall(function()\n"
        "        if not (io and io.open and type(_G.__MirStarCatalogPath) == \"string\" and _G.__MirStarCatalogPath ~= \"\") then\n"
        "            return\n"
        "        end\n"
        "        local lines = {}\n"
        "        local ver = tostring(_G.__MirStarAppVer or \"auto\")\n"
        "        lines[#lines + 1] = \"ver=\" .. ver\n"
        "        if _G.__MirStarWeaponDiscoveryDone or _G.__MirStarWeaponsFromCache then\n"
        "            lines[#lines + 1] = \"wdone=1\"\n"
        "        end\n"
        "        local cBuf, eBuf = {}, {}\n"
        "        local function flushBuf(prefix, buf)\n"
        "            if #buf > 0 then\n"
        "                lines[#lines + 1] = prefix .. table.concat(buf, \",\")\n"
        "                for i = #buf, 1, -1 do buf[i] = nil end\n"
        "            end\n"
        "        end\n"
        "        for i = 1, #ITEMS do\n"
        "            local id = ITEMS[i]\n"
        "            if _G.__MirStarEmoteRes[id] then\n"
        "                eBuf[#eBuf + 1] = tostring(id)\n"
        "                if #eBuf >= 120 then flushBuf(\"E:\", eBuf) end\n"
        "            else\n"
        "                cBuf[#cBuf + 1] = tostring(id)\n"
        "                if #cBuf >= 120 then flushBuf(\"C:\", cBuf) end\n"
        "            end\n"
        "        end\n"
        "        flushBuf(\"C:\", cBuf)\n"
        "        flushBuf(\"E:\", eBuf)\n"
        "        local byWid = _G.__MirStarWeaponByWid or {}\n"
        "        for wid, sids in pairs(byWid) do\n"
        "            if tonumber(wid) and type(sids) == \"table\" and #sids > 0 then\n"
        "                local wBuf = {}\n"
        "                for j = 1, #sids do wBuf[#wBuf + 1] = tostring(sids[j]) end\n"
        "                lines[#lines + 1] = \"W:\" .. tostring(wid) .. \":\" .. table.concat(wBuf, \",\")\n"
        "            end\n"
        "        end\n"
        "        local payload = table.concat(lines, \"\\n\") .. \"\\n\"\n"
        "        _G.__MirStarBootCatalogRaw = payload\n"
        "        local f = io.open(_G.__MirStarCatalogPath, \"w\")\n"
        "        if f then\n"
        "            f:write(payload)\n"
        "            f:close()\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local _cachedCount = loadCatalogCache()\n"
        "_G.__MirStarCatalogFromCache = (_cachedCount >= 300)\n"
        "\n"
        "-- ============================================================================\n"
        "-- Wardrobe Depot Stream Engine (Frame-Budgeted, Zero FLuaDeadLoop)\n"
        "-- ============================================================================\n"
        "local okDC, lwdc = pcall(require, \"client.slua.logic.wardrobe.logic_wardrobe_data_center\")\n"
        "local okTicker, ticker = pcall(require, \"common.time_ticker\")\n"
        "local INS_BASE = 2000000000\n"
        "local idx = 1\n"
        "local BATCH = 160\n"
        "local injected = _G.__MirStarLiteInjectedIns or {}\n"
        "local injectedByRes = _G.__MirStarLiteInjectedByRes or {}\n"
        "_G.__MirStarLiteInjectedIns = injected\n"
        "_G.__MirStarLiteInjectedByRes = injectedByRes\n"
        "_G.__MirStarLiteDepotBusy = false\n"
        "local _sentinels = {}\n"
        "local _catSentinels = {}\n"
        "local _lastDep = nil\n"
        "local _injectedDep = nil\n"
        "local _injectedUid = \"\"\n"
        "local _streamGen = 0\n"
        "local _reinjectCount = 0\n"
        "local _hasFinishedOnce = false\n"
        "local _reinjectPending = false\n"
        "local _lastPumpAt = 0\n"
        "local runTimerOnce\n"
        "local startStream\n"
        "local _autoDiscoverStarted = false\n"
        "\n"
        "local function curUid()\n"
        "    local uid = \"\"\n"
        "    pcall(function()\n"
        "        if DataMgr and DataMgr.roleData and DataMgr.roleData.uid then\n"
        "            uid = tostring(DataMgr.roleData.uid)\n"
        "        end\n"
        "    end)\n"
        "    return uid\n"
        "end\n"
        "\n"
        "local function getDepot()\n"
        "    if (not lwdc) or (not lwdc.GetWardrobeData) then\n"
        "        local okLazy, dc = pcall(require, \"client.slua.logic.wardrobe.logic_wardrobe_data_center\")\n"
        "        if okLazy and dc then lwdc = dc end\n"
        "    end\n"
        "    if not lwdc or not lwdc.GetWardrobeData then return nil end\n"
        "    local ok, dep = pcall(lwdc.GetWardrobeData)\n"
        "    if ok then return dep end\n"
        "    return nil\n"
        "end\n"
        "\n"
        "local function alreadyHaveNative(dep, resID)\n"
        "    if not dep or type(dep.ResIDToIndexArrayMap) ~= \"table\" or type(dep._data) ~= \"table\" then return false end\n"
        "    local arr = dep.ResIDToIndexArrayMap[resID]\n"
        "    if type(arr) ~= \"table\" then return false end\n"
        "    for _, rIdx in pairs(arr) do\n"
        "        local d = dep._data[rIdx]\n"
        "        if d and (tonumber(d.count) or 0) > 0 then\n"
        "            local existIns = tonumber(d.insID or d.instid)\n"
        "            if existIns and not injected[existIns] then return true end\n"
        "        end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function recordSentinel(insID, isVehicle, isEmote)\n"
        "    if #_sentinels < 8 then _sentinels[#_sentinels + 1] = insID end\n"
        "    if isVehicle then\n"
        "        if not _catSentinels.vehicle then _catSentinels.vehicle = insID end\n"
        "    elseif isEmote then\n"
        "        if not _catSentinels.emote then _catSentinels.emote = insID end\n"
        "    else\n"
        "        if not _catSentinels.outfit then _catSentinels.outfit = insID end\n"
        "    end\n"
        "end\n"
        "\n"
        "local _seenTabNames = {}\n"
        "local function hasResInDepot(dep, resID, insID)\n"
        "    if not dep then return false end\n"
        "    if dep.InsIDToIndexMap and (dep.InsIDToIndexMap[insID] or dep.InsIDToIndexMap[tostring(insID)]) then\n"
        "        return true\n"
        "    end\n"
        "    if dep.GetDataByInsID and dep:GetDataByInsID(insID) then return true end\n"
        "    if type(dep.ResIDToIndexArrayMap) == \"table\" then\n"
        "        local arr = dep.ResIDToIndexArrayMap[resID] or dep.ResIDToIndexArrayMap[tostring(resID)]\n"
        "        if type(arr) == \"table\" and next(arr) ~= nil then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function isEmoteItem(resID, it, st)\n"
        "    if _G.__MirStarEmoteRes and _G.__MirStarEmoteRes[resID] then return true end\n"
        "    if it == 22 or (st >= 2200 and st <= 2299) then return true end\n"
        "    return (resID >= 2200100 and resID <= 2209999) or (resID >= 22010000 and resID < 22100000) or\n"
        "           (resID >= 12200000 and resID < 12300000) or (resID >= 4100000 and resID < 4110000) or\n"
        "           (resID >= 41010001 and resID <= 41039999) or (resID >= 61520001 and resID <= 61520099) or\n"
        "           (resID >= 6680500 and resID <= 6680900) or (resID >= 80050000 and resID < 80060000)\n"
        "end\n"
        "\n"
        "local function isVehicleItem(resID, st)\n"
        "    return (resID >= 1900000 and resID < 2000000) or (resID >= 19000000 and resID < 20000000) or\n"
        "           (resID >= 8888001 and resID <= 8888020) or (st >= 501 and st <= 540)\n"
        "end\n"
        "\n"
        "local function trimStr(s)\n"
        "    s = tostring(s or \"\")\n"
        "    s = string.gsub(s, \"^%s+\", \"\")\n"
        "    s = string.gsub(s, \"%s+$\", \"\")\n"
        "    return s\n"
        "end\n"
        "\n"
        "local function safeField(obj, k)\n"
        "    if obj == nil then return nil end\n"
        "    local ok, v = pcall(function() return obj[k] end)\n"
        "    if ok then return v end\n"
        "    return nil\n"
        "end\n"
        "\n"
        "local function isPlaceholderName(raw)\n"
        "    local nm = trimStr(raw)\n"
        "    if nm == \"\" or #nm <= 1 or string.match(nm, \"^%d+$\") then return true end\n"
        "    local ln = string.lower(nm)\n"
        "    if ln == \"new\" or ln == \"none\" or ln == \"null\" or ln == \"nil\" or ln == \"tbd\"\n"
        "        or ln == \"todo\" or ln == \"placeholder\" or ln == \"coming soon\" or ln == \"default\" then\n"
        "        return true\n"
        "    end\n"
        "    if string.sub(nm, 1, 5) == \"Item_\" or string.sub(ln, 1, 4) == \"test\"\n"
        "        or string.sub(ln, 1, 5) == \"dummy\" or string.sub(ln, 1, 4) == \"temp\"\n"
        "        or string.sub(ln, 1, 4) == \"[ph]\" or string.sub(nm, 1, 1) == \"#\" then\n"
        "        return true\n"
        "    end\n"
        "    if string.find(nm, \"测试\", 1, true) or string.find(nm, \"占位\", 1, true)\n"
        "        or string.find(nm, \"待定\", 1, true) or string.find(nm, \"未命名\", 1, true) then\n"
        "        return true\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function cleanIconPath(v)\n"
        "    if v == nil then return nil end\n"
        "    local s = trimStr(v)\n"
        "    if s == \"\" then return nil end\n"
        "    local ls = string.lower(s)\n"
        "    if ls == \"none\" or ls == \"null\" or ls == \"nil\" or ls == \"0\" or ls == \"false\" or ls == \"default\" then\n"
        "        return nil\n"
        "    end\n"
        "    return s\n"
        "end\n"
        "\n"
        "local _blankCalibrated = false\n"
        "local _knownSuitHasBigIcon = false\n"
        "local _knownSuitEquippable = false\n"
        "local _avatarBPCheckEnabled = false\n"
        "\n"
        "local function avatarRowHasPath(row)\n"
        "    if not row then return false end\n"
        "    for _, k in ipairs({\"AvatarBPPath\", \"LobbyPath\", \"MeshPath\", \"AvatarBPPathHigh\", \"LobbyPathHigh\"}) do\n"
        "        if cleanIconPath(safeField(row, k)) then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function lookupAvatarBPValid(id, cfg)\n"
        "    if not (CDataTable and CDataTable.GetTableData) then return false end\n"
        "    local ok1, r1 = pcall(CDataTable.GetTableData, \"AvatarBPTable\", id)\n"
        "    if ok1 and avatarRowHasPath(r1) then return true end\n"
        "    local bpid = tonumber(safeField(cfg, \"BPID\")) or 0\n"
        "    if bpid and bpid > 0 and bpid ~= id then\n"
        "        local ok2, r2 = pcall(CDataTable.GetTableData, \"AvatarBPTable\", bpid)\n"
        "        if ok2 and avatarRowHasPath(r2) then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function calibrateBlankCardChecks()\n"
        "    if _blankCalibrated then return end\n"
        "    if not (CDataTable and CDataTable.GetTableData) then return end\n"
        "    local probed = 0\n"
        "    local bigOk, eqOk, bpOk = 0, 0, 0\n"
        "    for _, cid in ipairs({1407993, 1407871, 1406469}) do\n"
        "        local okC, c = pcall(CDataTable.GetTableData, \"Item\", cid)\n"
        "        if okC and c then\n"
        "            probed = probed + 1\n"
        "            if cleanIconPath(safeField(c, \"ItemBigIcon\"))\n"
        "                or cleanIconPath(safeField(c, \"ItemBigIcon2\"))\n"
        "                or cleanIconPath(safeField(c, \"BigIcon\")) then\n"
        "                bigOk = bigOk + 1\n"
        "            end\n"
        "            if safeField(c, \"Equippable\") == true then\n"
        "                eqOk = eqOk + 1\n"
        "            end\n"
        "            if lookupAvatarBPValid(cid, c) then\n"
        "                bpOk = bpOk + 1\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    if probed == 0 then return end\n"
        "    _blankCalibrated = true\n"
        "    _knownSuitHasBigIcon = (probed >= 2 and bigOk == probed)\n"
        "    _knownSuitEquippable = (probed >= 2 and eqOk == probed)\n"
        "    _avatarBPCheckEnabled = (probed >= 2 and bpOk == probed)\n"
        "end\n"
        "\n"
        "local function isRenderableItem(id, cfg, mainTab, st, q, rawName)\n"
        "    if not cfg then return false end\n"
        "    local nm = rawName\n"
        "    if nm == nil then\n"
        "        nm = safeField(cfg, \"ItemName\") or safeField(cfg, \"itemName\")\n"
        "    end\n"
        "    if isPlaceholderName(nm) then return false end\n"
        "\n"
        "    local anyField = false\n"
        "    local bigIcon, smallIcon = nil, nil\n"
        "    for _, k in ipairs({\"ItemBigIcon\", \"ItemBigIcon2\", \"BigIcon\"}) do\n"
        "        local v = safeField(cfg, k)\n"
        "        if v ~= nil then\n"
        "            anyField = true\n"
        "            if not bigIcon then bigIcon = cleanIconPath(v) end\n"
        "        end\n"
        "    end\n"
        "    for _, k in ipairs({\"ItemSmallIcon\", \"ItemSmallIcon2\", \"SmallIcon\", \"Icon\", \"WeaponIcon\"}) do\n"
        "        local v = safeField(cfg, k)\n"
        "        if v ~= nil then\n"
        "            anyField = true\n"
        "            if not smallIcon then smallIcon = cleanIconPath(v) end\n"
        "        end\n"
        "    end\n"
        "    if anyField and not bigIcon and not smallIcon then return false end\n"
        "\n"
        "    pcall(calibrateBlankCardChecks)\n"
        "\n"
        "    local isOutfitCard = (tonumber(mainTab) == 1 and tonumber(st) == 403)\n"
        "    if isOutfitCard then\n"
        "        if _knownSuitEquippable and safeField(cfg, \"Equippable\") == false then return false end\n"
        "        if (tonumber(q) or 0) >= 6 and _knownSuitHasBigIcon and not bigIcon then return false end\n"
        "        if _avatarBPCheckEnabled and not lookupAvatarBPValid(id, cfg) then return false end\n"
        "    end\n"
        "    return true\n"
        "end\n"
        "\n"
        "local function addOne(dep, i)\n"
        "    local resID = tonumber(ITEMS[i])\n"
        "    if not resID or resID == 99999999 then return end\n"
        "    local okCfg, cfg = pcall(function()\n"
        "        return CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"Item\", resID)\n"
        "    end)\n"
        "    if not (okCfg and cfg) then return end\n"
        "    local nm = tostring(cfg.ItemName or cfg.itemName or \"\")\n"
        "    local mainTab = tonumber(cfg.WardrobeMainTab or cfg.wardrobeMainTab)\n"
        "    local st = tonumber(cfg.ItemSubType or cfg.itemSubType or 0) or 0\n"
        "    local it = tonumber(cfg.ItemType or cfg.itemType or 0) or 0\n"
        "    local q = tonumber(cfg.ItemQuality or cfg.itemQuality) or 0\n"
        "    if not isRenderableItem(resID, cfg, mainTab, st, q, nm) then return end\n"
        "    if mainTab == 4 then return end\n"
        "    local isVehicle = isVehicleItem(resID, st)\n"
        "    local isEmote = isEmoteItem(resID, it, st)\n"
        "    if isEmote then _G.__MirStarEmoteRes[resID] = true end\n"
        "    local isExtraCosmetic = (mainTab and mainTab > 0) or (resID >= 4151001 and resID <= 4152999) or\n"
        "        (resID >= 602128 and resID <= 602250) or (resID >= 1801000 and resID < 1802000) or\n"
        "        resID == 180121001 or (resID >= 181101000 and resID <= 181101999) or\n"
        "        (resID >= 417004000 and resID <= 418500000) or (resID >= 50000 and resID <= 50120) or\n"
        "        (resID >= 1601008 and resID <= 1601099) or (resID >= 4531001 and resID <= 4541999) or\n"
        "        (resID >= 602110001 and resID <= 602110199) or (resID >= 703001 and resID <= 704000) or\n"
        "        (resID >= 1404501001 and resID <= 1404501099)\n"
        "    if mainTab ~= 1 and st ~= 202 and st ~= 401 and st ~= 501 and st ~= 502 and st ~= 703 and st ~= 801 and not isVehicle and not isEmote and not isExtraCosmetic then return end\n"
        "    local isBagOrHelm = (resID >= 1501000000 and resID < 1503000000)\n"
        "    local nameKey = (not isBagOrHelm) and (tostring(mainTab or 0) .. \":\" .. tostring(st) .. \":\" .. string.lower(nm)) or nil\n"
        "    if nameKey and _seenTabNames[nameKey] and _seenTabNames[nameKey] ~= resID then\n"
        "        return\n"
        "    end\n"
        "    local insID = tonumber(injectedByRes[resID]) or (INS_BASE + i)\n"
        "    if hasResInDepot(dep, resID, insID) then\n"
        "        if not alreadyHaveNative(dep, resID) then\n"
        "            injected[insID] = resID\n"
        "            injectedByRes[resID] = insID\n"
        "            if nameKey then _seenTabNames[nameKey] = resID end\n"
        "            if tonumber(_G.MirStarSuitID) == resID then _G.MirStarSuitInsID = insID end\n"
        "            if tonumber(_G.MirStarVehicleRes) == resID then\n"
        "                pcall(function() if DataMgr then DataMgr.vst_skin = insID end end)\n"
        "            end\n"
        "            recordSentinel(insID, isVehicle, isEmote)\n"
        "        end\n"
        "        return\n"
        "    end\n"
        "    if nameKey then _seenTabNames[nameKey] = resID end\n"
        "    local addedOk = false\n"
        "    pcall(function()\n"
        "        dep:AddData({\n"
        "            instid = insID,\n"
        "            res_id = resID,\n"
        "            count = 1,\n"
        "            isnew = 0,\n"
        "            lock_cnt = 0,\n"
        "            valid_hours = 0,\n"
        "            expire_ts = 0,\n"
        "        })\n"
        "        addedOk = true\n"
        "        if dep.GetDataByInsID and dep.LoadConfigForData and CDataTable and CDataTable.GetTableData then\n"
        "            local d = dep:GetDataByInsID(insID)\n"
        "            if d and not d.bConfigLoaded then\n"
        "                dep:LoadConfigForData(d, CDataTable.GetTableData)\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    if addedOk then\n"
        "        injected[insID] = resID\n"
        "        injectedByRes[resID] = insID\n"
        "        if tonumber(_G.MirStarSuitID) == resID then _G.MirStarSuitInsID = insID end\n"
        "        if tonumber(_G.MirStarVehicleRes) == resID then\n"
        "            pcall(function() if DataMgr then DataMgr.vst_skin = insID end end)\n"
        "        end\n"
        "        recordSentinel(insID, isVehicle, isEmote)\n"
        "    end\n"
        "end\n"
        "\n"
        "local function clearInjectedInPlace()\n"
        "    for k in pairs(injected) do injected[k] = nil end\n"
        "    for k in pairs(injectedByRes) do injectedByRes[k] = nil end\n"
        "    for k in pairs(_seenTabNames) do _seenTabNames[k] = nil end\n"
        "    _sentinels = {}\n"
        "    _catSentinels = {}\n"
        "    _injectedDep = nil\n"
        "    _injectedUid = \"\"\n"
        "end\n"
        "\n"
        "local function checkUidChange()\n"
        "    local uid = curUid()\n"
        "    if uid ~= \"\" and uid ~= \"0\" then\n"
        "        if _G.__MirStarLastUid and _G.__MirStarLastUid ~= \"\" and _G.__MirStarLastUid ~= uid then\n"
        "            _G.MirStarSuitInsID = nil\n"
        "            _lastDep = nil\n"
        "            _injectedDep = nil\n"
        "            _injectedUid = \"\"\n"
        "            _G.__MirStarLiteInjectionDone = false\n"
        "        end\n"
        "        _G.__MirStarLastUid = uid\n"
        "    end\n"
        "end\n"
        "\n"
        "local function hasSentinelInDep(dep, sid)\n"
        "    if not sid then return true end\n"
        "    local rIdx = dep.InsIDToIndexMap and (dep.InsIDToIndexMap[sid] or dep.InsIDToIndexMap[tostring(sid)])\n"
        "    if not rIdx then\n"
        "        if dep.GetDataByInsID and dep:GetDataByInsID(sid) then return true end\n"
        "        return false\n"
        "    end\n"
        "    if dep._data and not dep._data[rIdx] then return false end\n"
        "    return true\n"
        "end\n"
        "\n"
        "local function needsReinject(dep)\n"
        "    if not dep or not dep.InsIDToIndexMap or dep.bInit == false then return false end\n"
        "    if #ITEMS == 0 then return false end\n"
        "    if _lastDep ~= dep or _injectedDep ~= dep then return true end\n"
        "    local uid = curUid()\n"
        "    if uid ~= \"\" and uid ~= \"0\" and _injectedUid ~= uid then return true end\n"
        "    if #_sentinels == 0 then return true end\n"
        "    if not hasSentinelInDep(dep, _catSentinels.outfit) then return true end\n"
        "    if not hasSentinelInDep(dep, _catSentinels.emote) then return true end\n"
        "    if not hasSentinelInDep(dep, _catSentinels.vehicle) then return true end\n"
        "    for si = 1, #_sentinels do\n"
        "        if not hasSentinelInDep(dep, _sentinels[si]) then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "-- ============================================================================\n"
        "-- 3-Tier Zero-Hardcode Universal Auto-Discovery Engine (4.7 / 4.8 / 4.9 / 5.0+)\n"
        "-- Tier 1: Full CDataTable.GetTable(\"Item\") / UBackpackUtils:GetItemIDs()\n"
        "-- Tier 2: CDataTable.GetTableByFilter(\"Item\", ...)\n"
        "-- Tier 3: Adaptive Self-Extending Range Probe over all PUBG item families\n"
        "-- ============================================================================\n"
        "local function startUniversalAutoDiscovery()\n"
        "    if _autoDiscoverStarted or _G.__MirStarEnableAutoDiscover == false then return end\n"
        "    _autoDiscoverStarted = true\n"
        "    _G.__MirStarAutoDiscoveryRunning = true\n"
        "\n"
        "    local xsuitBest = {}  -- baseName -> { id, stars, q }\n"
        "    local lvBest = {}     -- catKey:baseName -> { id, lv, q, isEm }\n"
        "    local gunLvBest = {}  -- wid:baseName -> { wid, sid, lv, q }\n"
        "    local gunReg = {}     -- { {wid, sid, q}, ... }\n"
        "    local directCands = {} -- { {id, isEm}, ... }\n"
        "    local discoveredCount = 0\n"
        "\n"
        "    local function classifyItem(id, cfg)\n"
        "        id = tonumber(id)\n"
        "        if not id or id <= 0 or id == 99999999 or not cfg then return end\n"
        "        local nm = tostring(cfg.ItemName or cfg.itemName or \"\")\n"
        "        local q = tonumber(cfg.ItemQuality or cfg.itemQuality) or 0\n"
        "        local mainTab = tonumber(cfg.WardrobeMainTab or cfg.wardrobeMainTab) or 0\n"
        "        local st = tonumber(cfg.ItemSubType or cfg.itemSubType) or 0\n"
        "        local it = tonumber(cfg.ItemType or cfg.itemType) or 0\n"
        "        if not isRenderableItem(id, cfg, mainTab, st, q, nm) then return end\n"
        "\n"
        "        -- A. Weapon skins (11xxxxxxxx) -> route ONLY max-level upgradable weapon skins to Weapon registry, NEVER HallDepot!\n"
        "        if id >= 1100000000 and id < 1200000000 then\n"
        "            local wid = math.floor((id - 1000000000) / 1000)\n"
        "            if wid >= 101000 and wid <= 109999 and mainTab ~= 1 then\n"
        "                local bnm, lvStr = string.match(nm, \"^(.-)%s*%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)$\")\n"
        "                if bnm and lvStr then\n"
        "                    local lv = tonumber(lvStr) or 0\n"
        "                    local k = tostring(wid) .. \":\" .. string.lower(bnm)\n"
        "                    if not gunLvBest[k] or lv > gunLvBest[k].lv or (lv == gunLvBest[k].lv and id > gunLvBest[k].sid) then\n"
        "                        gunLvBest[k] = { wid = wid, sid = id, lv = lv, q = q }\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "            return\n"
        "        end\n"
        "\n"
        "        -- B. Throwable skins (Frag/Smoke/Flash/Molotov) -> route to Weapon registry!\n"
        "        if id >= 612004000 and id < 616000000 then\n"
        "            local pfx = math.floor(id / 1000)\n"
        "            local twid = (pfx == 612004 and 602004) or (pfx == 613004 and 602002) or\n"
        "                         (pfx == 614004 and 602001) or (pfx == 615004 and 602003) or nil\n"
        "            if twid then\n"
        "                gunReg[#gunReg + 1] = { wid = twid, sid = id, q = q }\n"
        "            end\n"
        "            return\n"
        "        end\n"
        "\n"
        "        -- Reject weapon mainTab from HallDepot\n"
        "        if mainTab == 4 then return end\n"
        "\n"
        "        local isVeh = isVehicleItem(id, st)\n"
        "        local isEm = isEmoteItem(id, it, st)\n"
        "        local isBagOrHelm = (id >= 1501000000 and id < 1503000000)\n"
        "        local isExtra = (mainTab > 0) or (id >= 4151001 and id <= 4152999) or\n"
        "            (id >= 602128 and id <= 602250) or (id >= 1801000 and id < 1802000) or\n"
        "            id == 180121001 or (id >= 50000 and id <= 50120) or\n"
        "            (id >= 4531001 and id <= 4541999) or (id >= 602110001 and id <= 602110199) or\n"
        "            (id >= 703001 and id <= 704000) or (id >= 1404501001 and id <= 1404501099)\n"
        "        if mainTab ~= 1 and st ~= 202 and st ~= 401 and st ~= 501 and st ~= 502 and st ~= 703 and st ~= 801 and not isVeh and not isEm and not isExtra then\n"
        "            return\n"
        "        end\n"
        "\n"
        "        -- Filter X-Suits dynamically to highest Star level (preferring canonical seeded IDs on ties)\n"
        "        local xBase, starStr = string.match(nm, \"^(.-X%-Suit)%s*%((%d+)%-Star%)$\")\n"
        "        if xBase and starStr then\n"
        "            local stars = tonumber(starStr) or 0\n"
        "            local xk = string.lower(xBase)\n"
        "            local prev = xsuitBest[xk]\n"
        "            local seedTbl = _G.__MirStarSeedSuitIds\n"
        "            local curSeeded = (seedTbl and seedTbl[id] ~= nil) or false\n"
        "            local prevSeeded = (prev and seedTbl and seedTbl[prev.id] ~= nil) or false\n"
        "            local pick = false\n"
        "            if not prev or stars > prev.stars then\n"
        "                pick = true\n"
        "            elseif stars == prev.stars then\n"
        "                if curSeeded and not prevSeeded then\n"
        "                    pick = true\n"
        "                elseif curSeeded == prevSeeded and id < prev.id then\n"
        "                    pick = true\n"
        "                end\n"
        "            end\n"
        "            if pick then\n"
        "                xsuitBest[xk] = { id = id, stars = stars, q = q }\n"
        "            end\n"
        "            discoveredCount = discoveredCount + 1\n"
        "            return\n"
        "        end\n"
        "\n"
        "        -- Filter upgradable non-bag/helmet cosmetics to highest (Lv. N)\n"
        "        local bnm, lvStr = string.match(nm, \"^(.-)%s*%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)$\")\n"
        "        if bnm and lvStr and not isBagOrHelm then\n"
        "            local lv = tonumber(lvStr) or 0\n"
        "            local lk = tostring(mainTab) .. \":\" .. tostring(st) .. \":\" .. string.lower(bnm)\n"
        "            if not lvBest[lk] or lv > lvBest[lk].lv then\n"
        "                lvBest[lk] = { id = id, lv = lv, q = q, isEm = isEm }\n"
        "            end\n"
        "            discoveredCount = discoveredCount + 1\n"
        "            return\n"
        "        end\n"
        "\n"
        "        -- Keep backpacks/helmets, emotes, vehicles, gliders, planes, parachutes, and quality>=3 outfits\n"
        "        if isBagOrHelm or isEm or isVeh or st == 703 or st == 801 or (id >= 4151001 and id <= 4152999) or q >= 3 or mainTab == 1 then\n"
        "            directCands[#directCands + 1] = { id = id, isEm = isEm }\n"
        "            discoveredCount = discoveredCount + 1\n"
        "        end\n"
        "    end\n"
        "\n"
        "    local function finalizeDiscovery()\n"
        "        _G.__MirStarAutoDiscoveryRunning = false\n"
        "        -- 1. Commit discovered weapons & throwables (upgradables first!)\n"
        "        if _G.MirStarRegisterWeaponSkin then\n"
        "            local gList = {}\n"
        "            for _, v in pairs(gunLvBest) do gList[#gList + 1] = v end\n"
        "            table.sort(gList, function(a, b) return (a.lv or 0) > (b.lv or 0) end)\n"
        "            for _, v in ipairs(gList) do _G.MirStarRegisterWeaponSkin(v.wid, v.sid) end\n"
        "            for _, v in ipairs(gunReg) do _G.MirStarRegisterWeaponSkin(v.wid, v.sid) end\n"
        "        end\n"
        "        -- 2. Commit highest-star X-Suits, highest-Lv cosmetics, and all valid cosmetics/emotes\n"
        "        local addedNew = 0\n"
        "        for _, v in pairs(xsuitBest) do\n"
        "            if addCatalogId(v.id, false) then addedNew = addedNew + 1 end\n"
        "        end\n"
        "        for _, v in pairs(lvBest) do\n"
        "            if addCatalogId(v.id, v.isEm) then addedNew = addedNew + 1 end\n"
        "        end\n"
        "        for _, v in ipairs(directCands) do\n"
        "            if addCatalogId(v.id, v.isEm) then addedNew = addedNew + 1 end\n"
        "        end\n"
        "        _G.__MirStarAutoCatalogCount = #ITEMS\n"
        "        if _G.MirStarInvalidateThemeIndex then pcall(_G.MirStarInvalidateThemeIndex) end\n"
        "        if _G.MirStarSaveCatalogCache then pcall(_G.MirStarSaveCatalogCache) end\n"
        "        if addedNew > 0 or not _G.__MirStarLiteInjectionDone then\n"
        "            startStream(0.05, false, _hasFinishedOnce)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    -- TIER 1: Try full table enumeration via CDataTable.GetTable(\"Item\")\n"
        "    local itemTbl = nil\n"
        "    pcall(function()\n"
        "        if CDataTable and CDataTable.GetTable then\n"
        "            local ok, t = pcall(CDataTable.GetTable, \"Item\")\n"
        "            if ok and type(t) == \"table\" and next(t) ~= nil then\n"
        "                itemTbl = t\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    if itemTbl then\n"
        "        _G.__MirStarDiscoveryTier = \"T1_GetTable\"\n"
        "        local curKey = nil\n"
        "        local function t1Tick()\n"
        "            if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "                local okL, inL = pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "                if okL and not inL then runTimerOnce(1.5, t1Tick); return end\n"
        "            end\n"
        "            local t0 = os.clock()\n"
        "            local ops = 0\n"
        "            while ops < 400 do\n"
        "                local k, v = next(itemTbl, curKey)\n"
        "                curKey = k\n"
        "                if k == nil then\n"
        "                    finalizeDiscovery()\n"
        "                    return\n"
        "                end\n"
        "                local iid = tonumber((type(v) == \"table\" and (v.ItemID or v.ID or v.id)) or k)\n"
        "                if iid and type(v) == \"table\" then\n"
        "                    classifyItem(iid, v)\n"
        "                end\n"
        "                ops = ops + 1\n"
        "                if (ops % 40) == 0 and (os.clock() - t0) >= 0.003 then break end\n"
        "            end\n"
        "            runTimerOnce(0.03, t1Tick)\n"
        "        end\n"
        "        runTimerOnce(0.05, t1Tick)\n"
        "        return\n"
        "    end\n"
        "\n"
        "    -- TIER 2: Try CDataTable.GetTableByFilter(\"Item\", ...)\n"
        "    local t2Rows = {}\n"
        "    pcall(function()\n"
        "        if CDataTable and CDataTable.GetTableByFilter then\n"
        "            local queries = {\n"
        "                {\"WardrobeMainTab\", 1}, {\"WardrobeMainTab\", 2}, {\"WardrobeMainTab\", 3},\n"
        "                {\"WardrobeMainTab\", 5}, {\"WardrobeMainTab\", 6}, {\"WardrobeMainTab\", 7},\n"
        "                {\"WardrobeMainTab\", 8}, {\"WardrobeMainTab\", 9}, {\"ItemType\", 22},\n"
        "                {\"ItemSubType\", 202}, {\"ItemSubType\", 401}, {\"ItemSubType\", 703}, {\"ItemSubType\", 801},\n"
        "            }\n"
        "            for _, qSpec in ipairs(queries) do\n"
        "                local okF, rows = pcall(CDataTable.GetTableByFilter, \"Item\", qSpec[1], qSpec[2])\n"
        "                if okF and type(rows) == \"table\" then\n"
        "                    for rk, rv in pairs(rows) do\n"
        "                        if type(rv) == \"table\" then\n"
        "                            local iid = tonumber(rv.ItemID or rv.ID or rv.id or rk)\n"
        "                            if iid then t2Rows[#t2Rows + 1] = { iid, rv } end\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    if #t2Rows >= 200 then\n"
        "        _G.__MirStarDiscoveryTier = \"T2_Filter\"\n"
        "        local t2Idx = 1\n"
        "        local function t2Tick()\n"
        "            local t0 = os.clock()\n"
        "            local ops = 0\n"
        "            while t2Idx <= #t2Rows and ops < 400 do\n"
        "                local row = t2Rows[t2Idx]\n"
        "                t2Idx = t2Idx + 1\n"
        "                classifyItem(row[1], row[2])\n"
        "                ops = ops + 1\n"
        "                if (ops % 40) == 0 and (os.clock() - t0) >= 0.003 then break end\n"
        "            end\n"
        "            if t2Idx <= #t2Rows then\n"
        "                runTimerOnce(0.03, t2Tick)\n"
        "            else\n"
        "                finalizeDiscovery()\n"
        "            end\n"
        "        end\n"
        "        runTimerOnce(0.05, t2Tick)\n"
        "        return\n"
        "    end\n"
        "\n"
        "    -- TIER 3: Adaptive Self-Extending Range Probe (Zero fixed ceilings, future-proof to 4.8 / 4.9 / 5.0+!)\n"
        "    -- Entry: { startId, initialEndId, extendPad, mirrorMode }\n"
        "    -- mirrorMode: 1 = Backpack Lv1->Lv2/Lv3 mirror, 2 = Helmet Lv1->Lv2/Lv3 mirror\n"
        "    _G.__MirStarDiscoveryTier = \"T3_Adaptive\"\n"
        "    local ranges = {\n"
        "        { 1400001, 1412500, 450, 0 }, -- Outfits, X-Suits, Headgear, Masks, Parachutes\n"
        "        { 1501001001, 1501001920, 140, 1 }, -- Backpacks Lv.1 (+ auto-mirror Lv.2 & Lv.3!)\n"
        "        { 1501000001, 1501000900, 120, 0 }, -- Special / non-level Backpacks\n"
        "        { 1502001001, 1502001700, 140, 2 }, -- Helmets Lv.1 (+ auto-mirror Lv.2 & Lv.3!)\n"
        "        { 1502000001, 1502000700, 120, 0 }, -- Special Helmets\n"
        "        { 703001, 704000, 100, 0 },         -- Parachutes (classic)\n"
        "        { 1404501001, 1404501080, 60, 0 },  -- Parachutes (extended)\n"
        "        { 1801101, 1801380, 100, 0 },       -- Airplane Finishes\n"
        "        { 180121001, 180121010, 20, 0 },    -- Special Airplane Finishes\n"
        "        { 1901001, 1901260, 80, 0 },        -- Vehicles: Motorcycle\n"
        "        { 1902001, 1902200, 80, 0 },        -- Vehicles: Sidecar\n"
        "        { 1903001, 1903280, 80, 0 },        -- Vehicles: Dacia\n"
        "        { 1904001, 1904140, 60, 0 },        -- Vehicles: Boat\n"
        "        { 1905001, 1905060, 40, 0 },        -- Vehicles: Pickup (Open Top)\n"
        "        { 1906001, 1906060, 40, 0 },        -- Vehicles: Pickup (Closed Top)\n"
        "        { 1907001, 1907180, 60, 0 },        -- Vehicles: Buggy\n"
        "        { 1908001, 1908280, 80, 0 },        -- Vehicles: UAZ\n"
        "        { 1909001, 1909100, 40, 0 },        -- Vehicles: UAZ (Closed Top)\n"
        "        { 1910001, 1910100, 40, 0 },        -- Vehicles: UAZ (Open Top)\n"
        "        { 19106001, 19106020, 20, 0 },      -- Vehicles: Armored UAZ\n"
        "        { 1911001, 1911080, 40, 0 },        -- Vehicles: Speedboat\n"
        "        { 19116001, 19116030, 20, 0 },      -- Vehicles: Collab Speedboats (Ferrari SF90 XX Spider)\n"
        "        { 1912001, 1912040, 30, 0 },        -- Vehicles: Jet Ski\n"
        "        { 1914001, 1914040, 30, 0 },        -- Vehicles: Mirado (Closed Top)\n"
        "        { 1915001, 1915180, 60, 0 },        -- Vehicles: Mirado\n"
        "        { 1916001, 1916140, 60, 0 },        -- Vehicles: Scooter/Rony\n"
        "        { 1917001, 1917060, 30, 0 },        -- Vehicles: Scooter\n"
        "        { 1918001, 1918040, 30, 0 },        -- Vehicles: Snowmobile\n"
        "        { 1919001, 1919100, 50, 0 },        -- Vehicles: Snowmobile/Tukshai\n"
        "        { 1950001, 1950040, 20, 0 },        -- Vehicles: Super Sports Car (Lamborghini)\n"
        "        { 1953001, 1953180, 60, 0 },        -- Vehicles: Coupe RB / Monster Truck\n"
        "        { 1960001, 1960120, 60, 0 },        -- Vehicles: Monster/Special\n"
        "        { 1961001, 1961240, 80, 0 },        -- Vehicles: Supercars / Collaborations\n"
        "        { 1966001, 1966140, 60, 0 },        -- Vehicles: New EV/SUV\n"
        "        { 1988001, 1988040, 30, 0 },        -- Vehicles: Hovercraft (Lv. 4)\n"
        "        { 1999001, 1999060, 40, 0 },        -- Flying / X-Suit Vehicles\n"
        "        { 8888001, 8888020, 20, 0 },        -- Special Vehicles\n"
        "        { 4151001, 4151380, 120, 0 },       -- Gliders (normal + enhanced)\n"
        "        { 602128, 602240, 60, 0 },          -- Early Gliders\n"
        "        { 4531001, 4531120, 60, 0 },        -- Parachute Trails\n"
        "        { 4541001, 4541100, 60, 0 },        -- Special Trails\n"
        "        { 602110001, 602110120, 60, 0 },    -- Special Gliders\n"
        "        { 50000, 50090, 40, 0 },            -- Companions / Buddies\n"
        "        { 2200101, 2200999, 100, 0 },       -- Emotes (classic 7-digit)\n"
        "        { 2201001, 2206999, 100, 0 },       -- Emotes (extended 7-digit)\n"
        "        { 22010001, 22010400, 160, 0 },     -- Emotes (8-digit modern)\n"
        "        { 12210001, 12210999, 120, 0 },     -- Emotes (early mythic)\n"
        "        { 12215001, 12218999, 150, 0 },     -- Emotes (mid / exclusive)\n"
        "        { 12219000, 12222600, 220, 0 },     -- Emotes / X-Suit & Mythic Dances\n"
        "        { 4100000, 4100900, 120, 0 },       -- Victory / Lobby Emotes\n"
        "        { 41010001, 41010500, 150, 0 },     -- Special Action Emotes\n"
        "        { 41020001, 41020300, 80, 0 },      -- Squad Results Poses\n"
        "        { 41030001, 41030300, 80, 0 },      -- MVP Badges\n"
        "        { 61520001, 61520120, 60, 0 },      -- Season Emotes\n"
        "        { 6680501, 6680750, 60, 0 },        -- Display Emotes\n"
        "        { 80050001, 80050250, 60, 0 },      -- Standby Emotes\n"
        "    }\n"
        "    local segIdx = 1\n"
        "    local curId = ranges[1][1]\n"
        "    local function t3Tick()\n"
        "        if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "            local okL, inL = pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "            if okL and not inL then runTimerOnce(1.5, t3Tick); return end\n"
        "        end\n"
        "        local t0 = os.clock()\n"
        "        local ops = 0\n"
        "        while segIdx <= #ranges and ops < 260 do\n"
        "            local r = ranges[segIdx]\n"
        "            if curId <= r[2] then\n"
        "                if CDataTable and CDataTable.GetTableData then\n"
        "                    local okC, cfg = pcall(CDataTable.GetTableData, \"Item\", curId)\n"
        "                    if okC and cfg then\n"
        "                        classifyItem(curId, cfg)\n"
        "                        -- Auto-extend upper bound whenever valid IDs exist near range tail (future 4.8 / 4.9 / 5.0+!)\n"
        "                        if curId + r[3] > r[2] then\n"
        "                            r[2] = curId + r[3]\n"
        "                        end\n"
        "                        -- Mirror Backpack / Helmet Lv.1 -> Lv.2 & Lv.3 in zero extra full scans\n"
        "                        if r[4] == 1 then\n"
        "                            local sfx = curId % 1000\n"
        "                            for _, lvBase in ipairs({1501002000, 1501003000}) do\n"
        "                                local okM, mcfg = pcall(CDataTable.GetTableData, \"Item\", lvBase + sfx)\n"
        "                                if okM and mcfg then classifyItem(lvBase + sfx, mcfg) end\n"
        "                            end\n"
        "                        elseif r[4] == 2 then\n"
        "                            local sfx = curId % 1000\n"
        "                            for _, lvBase in ipairs({1502002000, 1502003000}) do\n"
        "                                local okM, mcfg = pcall(CDataTable.GetTableData, \"Item\", lvBase + sfx)\n"
        "                                if okM and mcfg then classifyItem(lvBase + sfx, mcfg) end\n"
        "                            end\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "                curId = curId + 1\n"
        "                ops = ops + 1\n"
        "                if (ops % 25) == 0 and (os.clock() - t0) >= 0.003 then break end\n"
        "            else\n"
        "                segIdx = segIdx + 1\n"
        "                if segIdx <= #ranges then curId = ranges[segIdx][1] end\n"
        "            end\n"
        "        end\n"
        "        if segIdx <= #ranges then\n"
        "            runTimerOnce(0.03, t3Tick)\n"
        "        else\n"
        "            finalizeDiscovery()\n"
        "        end\n"
        "    end\n"
        "    runTimerOnce(0.05, t3Tick)\n"
        "end\n"
        "\n"
        "local function finish(dep)\n"
        "    if dep then\n"
        "        _lastDep = dep\n"
        "        _injectedDep = dep\n"
        "    end\n"
        "    local uid = curUid()\n"
        "    if uid ~= \"\" and uid ~= \"0\" then _injectedUid = uid end\n"
        "    if _G.__MirStarLiteInjectionDone then return end\n"
        "    _G.__MirStarLiteInjectionDone = true\n"
        "    _G.__MirStarLiteDepotBusy = false\n"
        "    _G.__MirStarOutfitInjecting = false\n"
        "    _reinjectPending = false\n"
        "    local wasReinject = _hasFinishedOnce or (_reinjectCount > 0)\n"
        "    _hasFinishedOnce = true\n"
        "    if wasReinject then\n"
        "        pcall(function()\n"
        "            if EventSystem then\n"
        "                if EVENTTYPE_WARDROBE then\n"
        "                    if EVENTID_WARDROBE_UPDATE_ITEM_LIST then\n"
        "                        EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST)\n"
        "                    end\n"
        "                    if EVENTID_WARDROBE_UPDATE_AVATAR_LIST then\n"
        "                        EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_AVATAR_LIST)\n"
        "                    end\n"
        "                end\n"
        "                if EVENTTYPE_MOTION and EVENTID_MOTION_UPDATE_SLOT_LIST then\n"
        "                    EventSystem:postEvent(EVENTTYPE_MOTION, EVENTID_MOTION_UPDATE_SLOT_LIST)\n"
        "                end\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "    pcall(function()\n"
        "        if _G.MirStarRestoreLobbyAll then _G.MirStarRestoreLobbyAll() end\n"
        "        runTimerOnce(0.65, function()\n"
        "            if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n"
        "        end)\n"
        "        runTimerOnce(1.80, function()\n"
        "            if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n"
        "        end)\n"
        "    end)\n"
        "    if (not _G.__MirStarCatalogFromCache) and (not _autoDiscoverStarted) then\n"
        "        runTimerOnce(0.40, startUniversalAutoDiscovery)\n"
        "    end\n"
        "end\n"
        "\n"
        "local function step(myGen)\n"
        "    if myGen and myGen ~= _streamGen then return true end\n"
        "    if _G.__MirStarLiteInjectionDone then return true end\n"
        "    if _G.__MirStarScheduler == false then return false end\n"
        "    if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "        local okL, inL = pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "        if okL and not inL then\n"
        "            _lastPumpAt = os.clock()\n"
        "            return false\n"
        "        end\n"
        "    end\n"
        "    local dep = getDepot()\n"
        "    if not dep or dep.bInit == false then return false end\n"
        "    _lastPumpAt = os.clock()\n"
        "    local n = 0\n"
        "    local t0 = os.clock()\n"
        "    while idx <= #ITEMS and n < BATCH do\n"
        "        addOne(dep, idx)\n"
        "        idx = idx + 1\n"
        "        n = n + 1\n"
        "        if (n % 16) == 0 and (os.clock() - t0) >= 0.0045 then break end\n"
        "    end\n"
        "    _G.__MirStarLiteDepotIdx = idx\n"
        "    _G.__MirStarLiteDepotTotal = #ITEMS\n"
        "    if idx > #ITEMS then finish(dep) return true end\n"
        "    return false\n"
        "end\n"
        "\n"
        "_G.MirStarLiteForceStep = function() return step(_streamGen) end\n"
        "\n"
        "runTimerOnce = function(sec, fn)\n"
        "    pcall(function()\n"
        "        local okT, tk = pcall(require, \"common.time_ticker\")\n"
        "        if okT and tk then ticker = tk; okTicker = true end\n"
        "    end)\n"
        "    local okCall = false\n"
        "    if okTicker and ticker and ticker.AddTimerOnce then\n"
        "        okCall = pcall(function() ticker.AddTimerOnce(sec, fn) end)\n"
        "        if okCall then return true end\n"
        "    end\n"
        "    if slua_GameFrontendHUD and slua_GameFrontendHUD.AddGameTimer then\n"
        "        okCall = pcall(function() slua_GameFrontendHUD:AddGameTimer(sec, false, fn) end)\n"
        "        if okCall then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "startStream = function(delaySec, resetMap, isReinject)\n"
        "    _streamGen = _streamGen + 1\n"
        "    local myGen = _streamGen\n"
        "    _reinjectPending = true\n"
        "    _lastPumpAt = os.clock()\n"
        "    if isReinject then _reinjectCount = _reinjectCount + 1 end\n"
        "\n"
        "    local function beginPump()\n"
        "        if myGen ~= _streamGen then return end\n"
        "        _reinjectPending = false\n"
        "        _lastPumpAt = os.clock()\n"
        "        checkUidChange()\n"
        "        if resetMap then clearInjectedInPlace() end\n"
        "        idx = 1\n"
        "        _G.__MirStarLiteInjectionDone = false\n"
        "        _G.__MirStarLiteDepotBusy = true\n"
        "        _G.__MirStarOutfitInjecting = true\n"
        "        local waitTries = 0\n"
        "\n"
        "        local function kick()\n"
        "            if myGen ~= _streamGen or _G.__MirStarLiteInjectionDone then return end\n"
        "            _lastPumpAt = os.clock()\n"
        "            local dep = getDepot()\n"
        "            if not dep or dep.bInit == false then\n"
        "                waitTries = waitTries + 1\n"
        "                if waitTries > 100 then\n"
        "                    _G.__MirStarLiteDepotBusy = false\n"
        "                    _G.__MirStarOutfitInjecting = false\n"
        "                    _reinjectPending = false\n"
        "                    return\n"
        "                end\n"
        "                if runTimerOnce(0.03, kick) then return end\n"
        "                _G.__MirStarLiteDepotBusy = false\n"
        "                _G.__MirStarOutfitInjecting = false\n"
        "                _reinjectPending = false\n"
        "                return\n"
        "            end\n"
        "            local okStep, done = pcall(step, myGen)\n"
        "            if myGen ~= _streamGen or _G.__MirStarLiteInjectionDone or (okStep and done) then return end\n"
        "            if not runTimerOnce(0.03, kick) then\n"
        "                while not step(myGen) do end\n"
        "            end\n"
        "        end\n"
        "\n"
        "        if runTimerOnce(0.02, kick) then return end\n"
        "        if okTicker and ticker and ticker.AddTimerLoop then\n"
        "            local tid = nil\n"
        "            tid = ticker.AddTimerLoop(0.03, function()\n"
        "                if myGen ~= _streamGen or _G.__MirStarLiteInjectionDone then\n"
        "                    if tid and ticker.RemoveTimer then pcall(ticker.RemoveTimer, tid) tid = nil end\n"
        "                    return\n"
        "                end\n"
        "                local okStep, done = pcall(step, myGen)\n"
        "                if (myGen ~= _streamGen or _G.__MirStarLiteInjectionDone or (okStep and done)) and tid and ticker.RemoveTimer then\n"
        "                    pcall(ticker.RemoveTimer, tid)\n"
        "                    tid = nil\n"
        "                end\n"
        "            end, -1, 0.03)\n"
        "        else\n"
        "            while not step(myGen) do end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if (delaySec or 0) > 0 then\n"
        "        if not runTimerOnce(delaySec, beginPump) then\n"
        "            beginPump()\n"
        "        end\n"
        "    else\n"
        "        beginPump()\n"
        "    end\n"
        "end\n"
        "\n"
        "_G.MirStarEnsureLiteDepot = function()\n"
        "    if (_G.__MirStarLiteDepotBusy or _reinjectPending) and (os.clock() - (_lastPumpAt or 0) > 2.5) then\n"
        "        _streamGen = _streamGen + 1\n"
        "        _reinjectPending = false\n"
        "        _G.__MirStarLiteDepotBusy = false\n"
        "        _G.__MirStarOutfitInjecting = false\n"
        "    end\n"
        "    if _G.__MirStarLiteDepotBusy or _reinjectPending then return end\n"
        "    checkUidChange()\n"
        "    local dep = getDepot()\n"
        "    if not dep or dep.bInit == false then return end\n"
        "    if #ITEMS == 0 then\n"
        "        if not _autoDiscoverStarted then startUniversalAutoDiscovery() end\n"
        "        return\n"
        "    end\n"
        "    if (not _G.__MirStarLiteInjectionDone) or needsReinject(dep) then\n"
        "        startStream(0.10, true, true)\n"
        "    end\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "    if _G.__MirStarLiteWDEHooked then return end\n"
        "    local WDE = require(\"client.slua.logic.wardrobe.WardrobeDataEntity\")\n"
        "    if not WDE then return end\n"
        "    _G.__MirStarLiteWDEHooked = true\n"
        "    if WDE.InitData then\n"
        "        local origInit = WDE.InitData\n"
        "        WDE.InitData = function(self, pkg)\n"
        "            local r = origInit(self, pkg)\n"
        "            pcall(function()\n"
        "                checkUidChange()\n"
        "                local curDep = getDepot()\n"
        "                if #ITEMS > 0 and ((not curDep) or (self == curDep) or needsReinject(curDep) or needsReinject(self)) then\n"
        "                    _lastDep = nil\n"
        "                    _injectedDep = nil\n"
        "                    _G.__MirStarLiteInjectionDone = false\n"
        "                    _reinjectPending = false\n"
        "                    _G.__MirStarLiteDepotBusy = false\n"
        "                    _G.__MirStarOutfitInjecting = false\n"
        "                    startStream(0.35, true, true)\n"
        "                end\n"
        "            end)\n"
        "            return r\n"
        "        end\n"
        "    end\n"
        "    if WDE.ClearData then\n"
        "        local origClear = WDE.ClearData\n"
        "        WDE.ClearData = function(self, ...)\n"
        "            local r = origClear(self, ...)\n"
        "            pcall(function()\n"
        "                local curDep = getDepot()\n"
        "                if (not curDep) or (self == curDep) or (self == _lastDep) or (self == _injectedDep) then\n"
        "                    _streamGen = _streamGen + 1\n"
        "                    _reinjectPending = false\n"
        "                    _lastDep = nil\n"
        "                    clearInjectedInPlace()\n"
        "                    _G.__MirStarLiteInjectionDone = false\n"
        "                    _G.__MirStarLiteDepotBusy = false\n"
        "                    _G.__MirStarOutfitInjecting = false\n"
        "                end\n"
        "            end)\n"
        "            return r\n"
        "        end\n"
        "    end\n"
        "    if WDE.ReBuildInitData then\n"
        "        local origRebuild = WDE.ReBuildInitData\n"
        "        WDE.ReBuildInitData = function(self, ...)\n"
        "            local r = origRebuild(self, ...)\n"
        "            pcall(function()\n"
        "                checkUidChange()\n"
        "                local curDep = getDepot()\n"
        "                if #ITEMS > 0 and ((curDep and needsReinject(curDep)) or (self == curDep)) then\n"
        "                    _G.__MirStarLiteInjectionDone = false\n"
        "                    startStream(0.35, true, true)\n"
        "                end\n"
        "            end)\n"
        "            return r\n"
        "        end\n"
        "    end\n"
        "end)\n"
        "\n"
        "pcall(function()\n"
        "    if _G.__MirStarLiteEventsHooked then return end\n"
        "    if not (EventSystem and EventSystem.registEvent) then return end\n"
        "    _G.__MirStarLiteEventsHooked = true\n"
        "    local function onSafeEvent()\n"
        "        pcall(function()\n"
        "            if _G.MirStarEnsureLiteDepot then _G.MirStarEnsureLiteDepot() end\n"
        "        end)\n"
        "    end\n"
        "    local function onAccountReset()\n"
        "        pcall(function()\n"
        "            _streamGen = _streamGen + 1\n"
        "            _reinjectPending = false\n"
        "            _lastDep = nil\n"
        "            clearInjectedInPlace()\n"
        "            _G.__MirStarLiteInjectionDone = false\n"
        "            _G.__MirStarLiteDepotBusy = false\n"
        "            _G.__MirStarOutfitInjecting = false\n"
        "        end)\n"
        "    end\n"
        "    if EVENTTYPE_LOGIN and EVENTID_BACKTO_LOGIN then\n"
        "        EventSystem:registEvent(EVENTTYPE_LOGIN, EVENTID_BACKTO_LOGIN, onAccountReset)\n"
        "    end\n"
        "    if EVENTTYPE_LOGIN and EVENTID_LOGIN_SUCCESS then\n"
        "        EventSystem:registEvent(EVENTTYPE_LOGIN, EVENTID_LOGIN_SUCCESS, function()\n"
        "            if not runTimerOnce(0.8, onSafeEvent) then onSafeEvent() end\n"
        "            runTimerOnce(2.2, onSafeEvent)\n"
        "        end)\n"
        "    end\n"
        "    if EVENTTYPE_LOBBY and EVENTID_ENTER_LOBBY then\n"
        "        EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_ENTER_LOBBY, function()\n"
        "            onSafeEvent()\n"
        "            if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n"
        "            runTimerOnce(1.0, function()\n"
        "                onSafeEvent()\n"
        "                if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n"
        "            end)\n"
        "            runTimerOnce(2.6, function()\n"
        "                if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n"
        "            end)\n"
        "        end)\n"
        "    end\n"
        "    if EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_ITEM_LIST then\n"
        "        EventSystem:registEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST, onSafeEvent)\n"
        "    end\n"
        "    if EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_AVATAR_LIST then\n"
        "        EventSystem:registEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_AVATAR_LIST, onSafeEvent)\n"
        "    end\n"
        "end)\n"
        "\n"
        "checkUidChange()\n"
        "if #ITEMS > 0 then\n"
        "    startStream(0.3, false, false)\n"
        "else\n"
        "    runTimerOnce(0.3, startUniversalAutoDiscovery)\n"
        "end\n"
        "end)\n"
        "\n"
        ;





static const char kMirStarFullItemsLiteHooks[] =
        "pcall(function()\n"
        "if _G.__MirStarLiteApplyHooksLoaded then return end\n"
        "_G.__MirStarLiteApplyHooksLoaded = true\n"
        "\n"
        "local injected = _G.__MirStarLiteInjectedIns or {}\n"
        "local injectedByRes = _G.__MirStarLiteInjectedByRes or {}\n"
        "_G.__MirStarLiteInjectedIns = injected\n"
        "_G.__MirStarLiteInjectedByRes = injectedByRes\n"
        "_G.MirStarMatchSkins = _G.MirStarMatchSkins or {bag=0, helmet=0, parachute=0, glide=0, plane=0}\n"
        "_G.MirStarMotionSlots = _G.MirStarMotionSlots or {}\n"
        "\n"
        "local ST_HELMET  = 202\n"
        "local ST_BAG     = 401\n"
        "local ST_HAT     = (ENUM_ITEM_SUBTYPE and (ENUM_ITEM_SUBTYPE.Hat_Slot or ENUM_ITEM_SUBTYPE.Cap_Slot or ENUM_ITEM_SUBTYPE.Head_Slot)) or 402\n"
        "local ST_TOP     = (ENUM_ITEM_SUBTYPE and ENUM_ITEM_SUBTYPE.Package_Slot) or 403\n"
        "local ST_PANTS   = (ENUM_ITEM_SUBTYPE and ENUM_ITEM_SUBTYPE.Pants_Slot) or 404\n"
        "local ST_SHOES   = (ENUM_ITEM_SUBTYPE and ENUM_ITEM_SUBTYPE.Shoes_Slot) or 405\n"
        "local ST_MASK    = (ENUM_ITEM_SUBTYPE and (ENUM_ITEM_SUBTYPE.Mask_Slot or ENUM_ITEM_SUBTYPE.Face_Slot)) or 406\n"
        "local ST_GLASS   = (ENUM_ITEM_SUBTYPE and (ENUM_ITEM_SUBTYPE.Glass_Slot or ENUM_ITEM_SUBTYPE.Glasses_Slot)) or 407\n"
        "local ST_UNDER_T = (ENUM_ITEM_SUBTYPE and ENUM_ITEM_SUBTYPE.UnderCloth) or 450\n"
        "local ST_UNDER_P = (ENUM_ITEM_SUBTYPE and ENUM_ITEM_SUBTYPE.UnderPants) or 451\n"
        "local ST_PARA    = 703\n"
        "local HEADGEAR_ST = {\n"
        "    [ST_HAT] = true, [ST_MASK] = true, [ST_GLASS] = true,\n"
        "    [402] = true, [406] = true, [407] = true, [408] = true, [409] = true, [410] = true,\n"
        "}\n"
        "local WARDROBE_TAB_SUIT, WARDROBE_TAB_CLOTHES = 10, 3\n"
        "pcall(function()\n"
        "    local wm = require(\"client.slua.umg.Wardrobe.wardrobe_macro\")\n"
        "    WARDROBE_TAB_SUIT = wm.ENUM_WardrobeSubTabString.ENUM_WardrobeSubTabString_suit\n"
        "    WARDROBE_TAB_CLOTHES = wm.ENUM_WardrobeSubTabString.ENUM_WardrobeSubTabString_clothes\n"
        "end)\n"
        "\n"
        "\n"
        "-- Official Max-Level Companion Weapons for Every 7-Star X-Suit + Dynamic Theme Matcher\n"
        "local ENHANCED_GLIDER_UPGRADE = {\n"
        "    [602132] = 602134,\n"
        "    [602135] = 602137,\n"
        "    [4151042] = 4151043,\n"
        "    [4151045] = 4151056,\n"
        "    [4151064] = 4151065,\n"
        "    [4151071] = 4151075,\n"
        "    [4151083] = 4151087,\n"
        "    [4151103] = 4151107,\n"
        "    [4151109] = 4151115,\n"
        "    [4151110] = 4151114,\n"
        "    [4151118] = 4151122,\n"
        "    [4151140] = 4151143,\n"
        "    [4151144] = 4151151,\n"
        "    [4151153] = 4151157,\n"
        "    [4151158] = 4151163,\n"
        "}\n"
        "\n"
        "local XSUIT_SIGNATURE_WEAPONS = {\n"
        "    [1405590] = { wid = 101001, sid = 1101001174 },\n"
        "    [1405913] = { wid = 101002, sid = 1101002133 },\n"
        "    [1406013] = { wid = 101004, sid = 1101004209 },\n"
        "    [1406113] = { wid = 101008, sid = 1101008070, wid2 = 103001, sid2 = 1103001129 },\n"
        "    [1406394] = { wid = 101005, sid = 1101005052 },\n"
        "    [1406398] = { wid = 101004, sid = 1101004236, wid2 = 101004, sid2 = 1101004154 },\n"
        "    [1406469] = { wid = 103002, sid = 1103002030, glide = 4151021 },\n"
        "    [1406526] = { wid = 102003, sid = 1102003100 },\n"
        "    [1406638] = { wid = 101003, sid = 1101003181, wid2 = 101004, sid2 = 1101004062, glide = 4151075 },\n"
        "    [1406648] = { wid = 101008, sid = 1101008116, glide = 4151023 },\n"
        "    [1406649] = { wid = 101008, sid = 1101008116, glide = 4151023 },\n"
        "    [1406657] = { wid = 101001, sid = 1101001213 },\n"
        "    [1406675] = { wid = 101001, sid = 1101001154, wid2 = 103001, sid2 = 1103001154 },\n"
        "    [1406742] = { wid = 101004, sid = 1101004201, glide = 4151026 },\n"
        "    [1406789] = { wid = 101007, sid = 1101007046 },\n"
        "    [1406823] = { wid = 105001, sid = 1105001048, glide = 4151029 },\n"
        "    [1406824] = { wid = 101003, sid = 1101003167, glide = 4151030 },\n"
        "    [1406851] = { wid = 101004, sid = 1101004209 },\n"
        "    [1406872] = { wid = 103012, sid = 1103012010, wid2 = 101004, sid2 = 1101004226, glide = 4151085 },\n"
        "    [1406877] = { wid = 101002, sid = 1101002103 },\n"
        "    [1406891] = { wid = 101003, sid = 1101003146, glide = 4151032 },\n"
        "    [1406897] = { wid = 103012, sid = 1103012010, glide = 4151085 },\n"
        "    [1406898] = { wid = 101008, sid = 1101008126, glide = 4151032 },\n"
        "    [1406902] = { wid = 101004, sid = 1101004046, wid2 = 101001, sid2 = 1101001089 },\n"
        "    [1406906] = { wid = 101004, sid = 1101004138 },\n"
        "    [1406937] = { wid = 105002, sid = 1105002063, wid2 = 108001, sid2 = 1108001069, glide = 4151034 },\n"
        "    [1406971] = { wid = 101102, sid = 1101102025, glide = 4151038 },\n"
        "    [1406989] = { wid = 101001, sid = 1101001231 },\n"
        "    [1407020] = { wid = 101003, sid = 1101003195 },\n"
        "    [1407044] = { wid = 103004, sid = 1103004037 },\n"
        "    [1407049] = { wid = 101004, sid = 1101004046, wid2 = 102001, sid2 = 1102001120 },\n"
        "    [1407055] = { wid = 101006, sid = 1101006075 },\n"
        "    [1407072] = { wid = 101002, sid = 1101002081, glide = 4151087 },\n"
        "    [1407103] = { wid = 101102, sid = 1101102017, glide = 4151056 },\n"
        "    [1407111] = { wid = 104004, sid = 1104004024 },\n"
        "    [1407140] = { wid = 101003, sid = 1101003057, wid2 = 108002, sid2 = 1108002059, glide = 4151038 },\n"
        "    [1407141] = { wid = 101004, sid = 1101004046, wid2 = 102002, sid2 = 1102002136, glide = 4151115 },\n"
        "    [1407142] = { wid = 101102, sid = 1101102056, wid2 = 101005, sid2 = 1101005019, glide = 4151127 },\n"
        "    [1407155] = { wid = 102001, sid = 1102001130 },\n"
        "    [1407160] = { wid = 101004, sid = 1101004218, glide = 4151059 },\n"
        "    [1407161] = { wid = 103003, sid = 1103003087, glide = 4151060 },\n"
        "    [1407165] = { wid = 108004, sid = 1108004365 },\n"
        "    [1407206] = { wid = 108001, sid = 1108001064, glide = 4151063 },\n"
        "    [1407208] = { wid = 101002, sid = 1101002117, glide = 4151078 },\n"
        "    [1407209] = { wid = 101002, sid = 1101002117, glide = 4151078 },\n"
        "    [1407219] = { wid = 103012, sid = 1103012019, wid2 = 101004, sid2 = 1101004236, glide = 4151065 },\n"
        "    [1407223] = { wid = 103006, sid = 1103006063 },\n"
        "    [1407224] = { wid = 101100, sid = 1101100012, glide = 4151072 },\n"
        "    [1407225] = { wid = 101008, sid = 1101008136, glide = 4151075 },\n"
        "    [1407229] = { wid = 102004, sid = 1102004048 },\n"
        "    [1407266] = { wid = 105002, sid = 1105002063, wid2 = 108001, sid2 = 1108001069, glide = 4151034 },\n"
        "    [1407277] = { wid = 102001, sid = 1102001130 },\n"
        "    [1407286] = { wid = 102105, sid = 1102105012 },\n"
        "    [1407290] = { wid = 102005, sid = 1102005045, glide = 4151073 },\n"
        "    [1407322] = { wid = 101004, sid = 1101004163, glide = 4151076 },\n"
        "    [1407323] = { wid = 101004, sid = 1101004163, glide = 4151076 },\n"
        "    [1407329] = { wid = 101003, sid = 1101003195, glide = 4151128 },\n"
        "    [1407334] = { wid = 103009, sid = 1103009042 },\n"
        "    [1407346] = { wid = 102002, sid = 1102002143, glide = 4151074 },\n"
        "    [1407347] = { wid = 102002, sid = 1102002143, glide = 4151074 },\n"
        "    [1407348] = { wid = 102002, sid = 1102002143, glide = 4151074 },\n"
        "    [1407349] = { wid = 102002, sid = 1102002143, glide = 4151074 },\n"
        "    [1407350] = { wid = 102002, sid = 1102002143, glide = 4151074 },\n"
        "    [1407366] = { wid = 105010, sid = 1105010019, glide = 4151096 },\n"
        "    [1407390] = { wid = 104004, sid = 1104004035, glide = 4151091 },\n"
        "    [1407396] = { wid = 102001, sid = 1102001112 },\n"
        "    [1407397] = { wid = 101008, sid = 1101008146, glide = 4151087 },\n"
        "    [1407445] = { wid = 101001, sid = 1101001257, wid2 = 108005, sid2 = 1108005050 },\n"
        "    [1407446] = { wid = 101006, sid = 1101006062, glide = 4151115 },\n"
        "    [1407447] = { wid = 101006, sid = 1101006062, glide = 4151115 },\n"
        "    [1407450] = { wid = 101002, sid = 1101002125 },\n"
        "    [1407463] = { wid = 101007, sid = 1101007071, glide = 4151092 },\n"
        "    [1407464] = { wid = 101007, sid = 1101007071, glide = 4151092 },\n"
        "    [1407475] = { wid = 101002, sid = 1101002128 },\n"
        "    [1407497] = { wid = 101004, sid = 1101004226, glide = 4151079 },\n"
        "    [1407512] = { wid = 102002, sid = 1102002424, wid2 = 101001, sid2 = 1101001265, glide = 4151095 },\n"
        "    [1407513] = { wid = 101005, sid = 1101005098, wid2 = 108001, sid2 = 1108001081, glide = 4151097 },\n"
        "    [1407514] = { wid = 103003, sid = 1103003042, glide = 4151097 },\n"
        "    [1407516] = { wid = 103003, sid = 1103003042, glide = 4151097 },\n"
        "    [1407517] = { wid = 101005, sid = 1101005098, glide = 4151097 },\n"
        "    [1407518] = { wid = 101102, sid = 1101102032 },\n"
        "    [1407523] = { wid = 105001, sid = 1105001069, glide = 4151099 },\n"
        "    [1407527] = { wid = 101009, sid = 1101009019 },\n"
        "    [1407550] = { wid = 101002, sid = 1101002056, wid2 = 103012, sid2 = 1103012039, glide = 4151067 },\n"
        "    [1407563] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407564] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407565] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407568] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407572] = { wid = 105002, sid = 1105002091, glide = 4151105 },\n"
        "    [1407573] = { wid = 102005, sid = 1102005064, glide = 4151106 },\n"
        "    [1407577] = { wid = 104102, sid = 1104102004 },\n"
        "    [1407625] = { wid = 103003, sid = 1103003079, wid2 = 103007, sid2 = 1103007028, glide = 4151114 },\n"
        "    [1407632] = { wid = 101006, sid = 1101006085, wid2 = 101007, sid2 = 1101007062, glide = 4151084 },\n"
        "    [1407636] = { wid = 101003, sid = 1101003212 },\n"
        "    [1407637] = { wid = 101008, sid = 1101008081 },\n"
        "    [1407639] = { wid = 101001, sid = 1101001276, glide = 4151128 },\n"
        "    [1407642] = { wid = 102007, sid = 1102007019 },\n"
        "    [1407670] = { wid = 101002, sid = 1101002156 },\n"
        "    [1407673] = { wid = 105010, sid = 1105010026, glide = 4151117 },\n"
        "    [1407677] = { wid = 105010, sid = 1105010026, glide = 4151117 },\n"
        "    [1407682] = { wid = 101102, sid = 1101102049, glide = 4151122 },\n"
        "    [1407684] = { wid = 101102, sid = 1101102041, glide = 4151122 },\n"
        "    [1407687] = { wid = 101002, sid = 1101002142 },\n"
        "    [1407688] = { wid = 101002, sid = 1101002142 },\n"
        "    [1407693] = { wid = 103012, sid = 1103012031, glide = 4151112 },\n"
        "    [1407696] = { wid = 101003, sid = 1101003219, glide = 4151120 },\n"
        "    [1407700] = { wid = 106011, sid = 1106011003 },\n"
        "    [1407711] = { wid = 101004, sid = 1101004246, glide = 4151147 },\n"
        "    [1407736] = { wid = 101008, sid = 1101008104, glide = 4151125 },\n"
        "    [1407737] = { wid = 101008, sid = 1101008104, glide = 4151125 },\n"
        "    [1407744] = { wid = 103012, sid = 1103012024, glide = 4151119 },\n"
        "    [1407757] = { wid = 103001, sid = 1103001202, glide = 4151123 },\n"
        "    [1407758] = { wid = 103001, sid = 1103001202, glide = 4151123 },\n"
        "    [1407763] = { wid = 103005, sid = 1103005048 },\n"
        "    [1407769] = { wid = 104004, sid = 1104004051 },\n"
        "    [1407770] = { wid = 104004, sid = 1104004051 },\n"
        "    [1407776] = { wid = 102005, sid = 1102005072, glide = 4151124 },\n"
        "    [1407811] = { wid = 101012, sid = 1101012033, glide = 4151127 },\n"
        "    [1407816] = { wid = 105002, sid = 1105002096 },\n"
        "    [1407825] = { wid = 102005, sid = 1102005078, glide = 4151135 },\n"
        "    [1407846] = { wid = 101005, sid = 1101005038 },\n"
        "    [1407847] = { wid = 101005, sid = 1101005038 },\n"
        "    [1407856] = { wid = 101003, sid = 1101003227, glide = 4151131 },\n"
        "    [1407866] = { wid = 103006, sid = 1103006075, glide = 4151133 },\n"
        "    [1407871] = { wid = 103012, sid = 1103012039, glide = 4151134 },\n"
        "    [1407875] = { wid = 103001, sid = 1103001179 },\n"
        "    [1407885] = { wid = 101001, sid = 1101001265 },\n"
        "    [1407895] = { wid = 101101, sid = 1101101007, wid2 = 108003, sid2 = 1108003017, glide = 4151132 },\n"
        "    [1407906] = { wid = 103003, sid = 1103003099, glide = 4151139 },\n"
        "    [1407916] = { wid = 102002, sid = 1102002438, glide = 4151141 },\n"
        "    [1407917] = { wid = 102002, sid = 1102002438, glide = 4151141 },\n"
        "    [1407918] = { wid = 102002, sid = 1102002438, glide = 4151141 },\n"
        "    [1407921] = { wid = 102002, sid = 1102002446, glide = 4151141 },\n"
        "    [1407926] = { wid = 106008, sid = 1106008022 },\n"
        "    [1407962] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407963] = { wid = 108001, sid = 1108001107, wid2 = 101006, sid2 = 1101006098, glide = 4151145 },\n"
        "    [1407969] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407990] = { wid = 101102, sid = 1101102056, glide = 4151149 },\n"
        "    [1407991] = { wid = 101006, sid = 1101006106, glide = 4151143 },\n"
        "    [1407992] = { wid = 101004, sid = 1101004246, glide = 4151138 },\n"
        "    [1407993] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407994] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407995] = { wid = 101008, sid = 1101008170, glide = 4151142 },\n"
        "    [1408001] = { wid = 103001, sid = 1103001206 },\n"
        "    [1408002] = { wid = 101008, sid = 1101008163, wid2 = 106011, sid2 = 1106011008 },\n"
        "    [1408007] = { wid = 102004, sid = 1102004060 },\n"
        "    [1408038] = { wid = 101102, sid = 1101102056, wid2 = 101004, sid2 = 1101004236, glide = 4151150 },\n"
        "    [1408045] = { wid = 101102, sid = 1101102056, wid2 = 103001, sid2 = 1103001202, glide = 4151151 },\n"
        "    [1408056] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408074] = { wid = 102001, sid = 1102001151, wid2 = 102001, sid2 = 1102001143, glide = 4151157, plane = 1801255, para = 1401861 },\n"
        "    [1408075] = { wid = 102001, sid = 1102001151, wid2 = 102001, sid2 = 1102001143, glide = 4151157, plane = 1801255, para = 1401861 },\n"
        "    [1408076] = { wid = 102001, sid = 1102001143, wid2 = 102001, sid2 = 1102001151, glide = 4151157 },\n"
        "    [1408077] = { wid = 102001, sid = 1102001143, wid2 = 102001, sid2 = 1102001151, glide = 4151157 },\n"
        "    [1408078] = { wid = 101008, sid = 1101008154, wid2 = 103006, sid2 = 1103006084, glide = 4151154 },\n"
        "    [1408079] = { wid = 105002, sid = 1105002106, glide = 4151146 },\n"
        "    [1408084] = { wid = 101012, sid = 1101012036 },\n"
        "    [1408090] = { wid = 101004, sid = 1101004246, glide = 4151147 },\n"
        "    [1408136] = { wid = 105001, sid = 1105001088, wid2 = 101002, sid2 = 1101002149, glide = 4151161 },\n"
        "    [1408143] = { wid = 105001, sid = 1105001088, glide = 4151162 },\n"
        "    [1408150] = { wid = 105001, sid = 1105001088, wid2 = 101003, sid2 = 1101003219, glide = 4151163 },\n"
        "    [1408158] = { wid = 101006, sid = 1101006098, glide = 4151155 },\n"
        "    [1408159] = { wid = 101006, sid = 1101006098, glide = 4151155 },\n"
        "    [1408160] = { wid = 104003, sid = 1104003053, glide = 4151159 },\n"
        "    [1408161] = { wid = 101005, sid = 1101005115, glide = 4151160 },\n"
        "    [1408163] = { wid = 101005, sid = 1101005090, glide = 4151156 },\n"
        "    [1408166] = { wid = 103002, sid = 1103002119 },\n"
        "    -- Canonical duplicate outfit/X-Suit IDs verified in SkinDump (2).txt\n"
        "    [1406641] = { wid = 101003, sid = 1101003181, wid2 = 101004, sid2 = 1101004062, glide = 4151075 },\n"
        "    [1407259] = { wid = 103012, sid = 1103012019, wid2 = 101004, sid2 = 1101004236, glide = 4151065 },\n"
        "    [1407667] = { wid = 103003, sid = 1103003079, wid2 = 103007, sid2 = 1103007028, glide = 4151114 },\n"
        "    [1407597] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407598] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407599] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407602] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407603] = { wid = 102005, sid = 1102005064, glide = 4151106 },\n"
        "    [1407604] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407605] = { wid = 108001, sid = 1108001085, glide = 4151104 },\n"
        "    [1407668] = { wid = 101006, sid = 1101006085, wid2 = 101007, sid2 = 1101007062, glide = 4151084 },\n"
        "    [1407726] = { wid = 101102, sid = 1101102049, glide = 4151122 },\n"
        "    [1407727] = { wid = 101003, sid = 1101003219, glide = 4151120 },\n"
        "    [1407789] = { wid = 103001, sid = 1103001202, glide = 4151123 },\n"
        "    [1407841] = { wid = 101012, sid = 1101012033, glide = 4151127 },\n"
        "    [1407894] = { wid = 103012, sid = 1103012039, glide = 4151134 },\n"
        "    [1408020] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408021] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408022] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408024] = { wid = 108001, sid = 1108001107, wid2 = 101006, sid2 = 1101006098, glide = 4151145 },\n"
        "    [1408030] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1410430] = { wid = 101007, sid = 1101007046 },\n"
        "    [1410530] = { wid = 101006, sid = 1101006075 },\n"
        "    [1410564] = { wid = 104004, sid = 1104004024 },\n"
        "    [1410668] = { wid = 102001, sid = 1102001130 },\n"
        "    [1410845] = { wid = 101009, sid = 1101009019 },\n"
        "    -- GILT / HONOR Ultimate Sets (verified from SkinDump (2).txt & official pairings)\n"
        "    [1406833] = { wid = 101004, sid = 1101004163 },\n"
        "    [1407078] = { wid = 101003, sid = 1101003181, wid2 = 101004, sid2 = 1101004062 },\n"
        "    [1407079] = { wid = 101003, sid = 1101003181, wid2 = 101004, sid2 = 1101004062 },\n"
        "    [1407080] = { wid = 101003, sid = 1101003181, wid2 = 101004, sid2 = 1101004062 },\n"
        "    [1407106] = { wid = 101001, sid = 1101001242, glide = 4151057 },\n"
        "    [1407107] = { wid = 102002, sid = 1102002136 },\n"
        "    [1407275] = { wid = 101001, sid = 1101001256, wid2 = 101001, sid2 = 1101001249 },\n"
        "    [1407276] = { wid = 101001, sid = 1101001249, wid2 = 101001, sid2 = 1101001256 },\n"
        "    [1407330] = { wid = 101102, sid = 1101102025 },\n"
        "    [1407387] = { wid = 101008, sid = 1101008146 },\n"
        "    [1407388] = { wid = 101008, sid = 1101008146 },\n"
        "    [1407389] = { wid = 101008, sid = 1101008146 },\n"
        "    [1407391] = { wid = 103001, sid = 1103001191 },\n"
        "    [1407392] = { wid = 101006, sid = 1101006075 },\n"
        "    [1407399] = { wid = 108004, sid = 1108004372 },\n"
        "    [1407425] = { wid = 101008, sid = 1101008146 },\n"
        "    [1407440] = { wid = 102001, sid = 1102001120 },\n"
        "    [1407441] = { wid = 101003, sid = 1101003208, glide = 4151090 },\n"
        "    [1407459] = { wid = 101003, sid = 1101003208, glide = 4151090 },\n"
        "    [1407470] = { wid = 101004, sid = 1101004236 },\n"
        "    [1407471] = { wid = 103012, sid = 1103012031, glide = 4151093 },\n"
        "    [1407478] = { wid = 103004, sid = 1103004080 },\n"
        "    [1407530] = { wid = 101001, sid = 1101001265 },\n"
        "    [1407618] = { wid = 101004, sid = 1101004226, glide = 4151115 },\n"
        "    [1407631] = { wid = 103102, sid = 1103102007, glide = 4151111 },\n"
        "    [1407695] = { wid = 101008, sid = 1101008163, glide = 4151119 },\n"
        "    [1407812] = { wid = 101004, sid = 1101004246 },\n"
        "    [1407870] = { wid = 101001, sid = 1101001276 },\n"
        "    [1407920] = { wid = 103103, sid = 1103103007, glide = 4151141 },\n"
        "    [1410813] = { wid = 103004, sid = 1103004080 },\n"
        "    -- Additional verified Honor / Gilt / Ultimate & Collab sets\n"
        "    [1406399] = { wid = 103002, sid = 1103002060, glide = 4151070 },\n"
        "    [1406482] = { wid = 103003, sid = 1103003055, wid2 = 101008, sid2 = 1101008013, glide = 4151068 },\n"
        "    [1406483] = { wid = 101001, sid = 1101001179, glide = 4151069 },\n"
        "    [1406645] = { wid = 108003, sid = 1108003025, glide = 4151024 },\n"
        "    [1407152] = { wid = 102105, sid = 1102105028 },\n"
        "    [1407153] = { wid = 102105, sid = 1102105028 },\n"
        "    [1407285] = { wid = 101007, sid = 1101007062 },\n"
        "    [1407531] = { wid = 101001, sid = 1101001265 },\n"
        "    [1407533] = { wid = 105002, sid = 1105002083 },\n"
        "    [1407552] = { wid = 103009, sid = 1103009045, glide = 4151098 },\n"
        "    [1407558] = { wid = 103002, sid = 1103002136, wid2 = 101007, sid2 = 1101007072, glide = 4151107 },\n"
        "    [1407559] = { wid = 103002, sid = 1103002156, wid2 = 102002, sid2 = 1102002425, glide = 4151107 },\n"
        "    [1407961] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407964] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407965] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407966] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407967] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407968] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407970] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1407971] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408019] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408023] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408025] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408026] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408027] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408028] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408029] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408031] = { wid = 101006, sid = 1101006098, wid2 = 101006, sid2 = 1101006106, glide = 4151145 },\n"
        "    [1408057] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408058] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408059] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408060] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408061] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "    [1408064] = { wid = 108001, sid = 1108001111, glide = 4151152 },\n"
        "}\n"
        "_G.__MirStarSeedSuitIds = XSUIT_SIGNATURE_WEAPONS\n"
        "\n"
        "local function vehGroupForId(id)\n"
        "    local n = tonumber(id) or 0\n"
        "    if n == 8888001 or n == 8888002 then return 8888 end\n"
        "    local g = 0\n"
        "    if n >= 1900000 and n < 2000000 then g = math.floor(n / 1000)\n"
        "    elseif n >= 19000000 and n < 20000000 then g = math.floor(n / 10000)\n"
        "    else return 0 end\n"
        "    if g == 1909 or g == 1910 or g == 1913 or g == 1933 then g = 1908\n"
        "    elseif g == 1914 then g = 1915\n"
        "    elseif g == 1906 then g = 1905\n"
        "    elseif g == 1950 then g = 1961 end\n"
        "    return g\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "    local LogicXSuit = require(\"client.slua.logic.XSuit.logic_xsuit\")\n"
        "    if LogicXSuit and not _G.__MirStarLogicXSuitHooked then\n"
        "        _G.__MirStarLogicXSuitHooked = true\n"
        "        if LogicXSuit.GetItemShowID then\n"
        "            local oShow = LogicXSuit.GetItemShowID\n"
        "            LogicXSuit.GetItemShowID = function(id)\n"
        "                local n = tonumber(id)\n"
        "                if n and injected[n] then return injected[n] end\n"
        "                if n and injectedByRes[n] then return n end\n"
        "                return oShow(id)\n"
        "            end\n"
        "        end\n"
        "        for _, starFn in ipairs({\"GetXSuitStarLevel\", \"GetXSuitLevel\", \"GetXSuitOwnStarLevel\", \"GetCurStarLevel\"}) do\n"
        "            if type(LogicXSuit[starFn]) == \"function\" then\n"
        "                local oStar = LogicXSuit[starFn]\n"
        "                LogicXSuit[starFn] = function(...)\n"
        "                    local a = tonumber(select(1, ...))\n"
        "                    if a and (injected[a] or injectedByRes[a]) then return 7 end\n"
        "                    local b = tonumber(select(2, ...))\n"
        "                    if b and (injected[b] or injectedByRes[b]) then return 7 end\n"
        "                    return oStar(...)\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        for _, ownFn in ipairs({\"IsOwnXSuit\", \"HasXSuit\", \"CheckHasXSuit\", \"IsXSuitActionUnlock\", \"IsUnlockBornIslandAction\", \"IsCanUseXSuitAction\", \"IsUnlockXSuitEmote\"}) do\n"
        "            if type(LogicXSuit[ownFn]) == \"function\" then\n"
        "                local oOwn = LogicXSuit[ownFn]\n"
        "                LogicXSuit[ownFn] = function(...)\n"
        "                    local a = tonumber(select(1, ...))\n"
        "                    local b = tonumber(select(2, ...))\n"
        "                    if (a and (injected[a] or injectedByRes[a])) or (b and (injected[b] or injectedByRes[b])) then\n"
        "                        return true\n"
        "                    end\n"
        "                    local curSuit = tonumber(_G.MirStarSuitID) or 0\n"
        "                    if curSuit > 0 and injectedByRes[curSuit] and (not a and not b or (a == curSuit or b == curSuit)) then\n"
        "                        return true\n"
        "                    end\n"
        "                    return oOwn(...)\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "end)\n"
        "\n"
        "local FULL_SUIT_CLEAR_ST = {\n"
        "    [ST_TOP] = true, [ST_PANTS] = true, [ST_SHOES] = true,\n"
        "    [ST_UNDER_T] = true, [ST_UNDER_P] = true,\n"
        "    [ST_HAT] = true, [ST_MASK] = true, [ST_GLASS] = true,\n"
        "    [402] = true, [406] = true, [407] = true, [408] = true, [409] = true, [410] = true,\n"
        "}\n"
        "\n"
        "local function isInjectedIns(insID)\n"
        "    insID = tonumber(insID)\n"
        "    return insID and injected[insID] ~= nil\n"
        "end\n"
        "\n"
        "local function isInjectedRes(resID)\n"
        "    resID = tonumber(resID)\n"
        "    return resID and injectedByRes[resID] ~= nil\n"
        "end\n"
        "\n"
        "local function isVehicleId(resID)\n"
        "    resID = tonumber(resID) or 0\n"
        "    return (resID >= 1900000 and resID < 2000000) or (resID >= 19000000 and resID < 20000000) or resID == 8888001 or resID == 8888002\n"
        "end\n"
        "\n"
        "local function isEmoteRes(resID)\n"
        "    resID = tonumber(resID)\n"
        "    if not resID or resID <= 0 then return false end\n"
        "    if _G.__MirStarEmoteRes and _G.__MirStarEmoteRes[resID] then return true end\n"
        "    if (resID >= 2200100 and resID <= 2209999) or (resID >= 22010000 and resID < 22100000) or (resID >= 12200000 and resID < 12300000) or (resID >= 4100000 and resID < 4110000) or (resID >= 41010001 and resID <= 41039999) or (resID >= 61520001 and resID <= 61520099) or (resID >= 6680500 and resID <= 6680900) or (resID >= 80050000 and resID < 80060000) then\n"
        "        return true\n"
        "    end\n"
        "    local ok, c = pcall(function() return CDataTable and CDataTable.GetTableData and CDataTable.GetTableData(\"Item\", resID) end)\n"
        "    if ok and c then\n"
        "        local it = tonumber(c.ItemType or c.itemType) or 0\n"
        "        local st = tonumber(c.ItemSubType or c.itemSubType) or 0\n"
        "        if it == 22 or (st >= 2200 and st <= 2299) then return true end\n"
        "    end\n"
        "    return false\n"
        "end\n"
        "\n"
        "local function itemCfg(resID)\n"
        "    resID = tonumber(resID)\n"
        "    if not resID or not CDataTable or not CDataTable.GetTableData then return nil end\n"
        "    return CDataTable.GetTableData(\"Item\", resID) or CDataTable.GetTableData(\"ItemDesc\", resID)\n"
        "end\n"
        "\n"
        "local _stCache = {}\n"
        "local function subType(c)\n"
        "    return c and tonumber(c.ItemSubType or c.itemSubType or c.SubType) or nil\n"
        "end\n"
        "\n"
        "local function cachedSubType(resID)\n"
        "    resID = tonumber(resID)\n"
        "    if not resID then return nil end\n"
        "    local v = _stCache[resID]\n"
        "    if v ~= nil then return v ~= 0 and v or nil end\n"
        "    local st = subType(itemCfg(resID))\n"
        "    _stCache[resID] = st or 0\n"
        "    return st\n"
        "end\n"
        "\n"
        "local function wardrobeTab(resID, depotData)\n"
        "    if depotData and depotData.subTabType then return tonumber(depotData.subTabType) end\n"
        "    local c = itemCfg(resID)\n"
        "    return c and tonumber(c.WardrobeTab or c.wardrobeTab) or nil\n"
        "end\n"
        "\n"
        "local _cachedLogicXSuit = false\n"
        "local _fullSuitCache = {}\n"
        "local function isFullSuitRes(resID, depotData)\n"
        "    resID = tonumber(resID)\n"
        "    if not resID or resID <= 0 then return false end\n"
        "    local cached = _fullSuitCache[resID]\n"
        "    if cached ~= nil then return cached end\n"
        "    if _cachedLogicXSuit == false then\n"
        "        local okL, mod = pcall(require, \"client.slua.logic.XSuit.logic_xsuit\")\n"
        "        _cachedLogicXSuit = (okL and mod) or nil\n"
        "    end\n"
        "    if _cachedLogicXSuit and _cachedLogicXSuit.IsXSuit then\n"
        "        local ok, xs = pcall(_cachedLogicXSuit.IsXSuit, resID)\n"
        "        if ok and xs then\n"
        "            _fullSuitCache[resID] = true\n"
        "            return true\n"
        "        end\n"
        "    end\n"
        "    local tab = wardrobeTab(resID, depotData)\n"
        "    if tab == WARDROBE_TAB_SUIT then\n"
        "        _fullSuitCache[resID] = true\n"
        "        return true\n"
        "    end\n"
        "    if tab == WARDROBE_TAB_CLOTHES then\n"
        "        _fullSuitCache[resID] = false\n"
        "        return false\n"
        "    end\n"
        "    local res = (isInjectedRes(resID) and cachedSubType(resID) == ST_TOP) and true or false\n"
        "    _fullSuitCache[resID] = res\n"
        "    return res\n"
        "end\n"
        "\n"
        "local function getClothKind(resID, depotData)\n"
        "    resID = tonumber(resID)\n"
        "    if not resID then return nil end\n"
        "    local st = subType(itemCfg(resID))\n"
        "    if st == ST_TOP then\n"
        "        return isFullSuitRes(resID, depotData) and \"full_suit\" or \"top\"\n"
        "    end\n"
        "    if st == ST_PANTS then return \"pants\" end\n"
        "    if st == ST_SHOES then return \"shoes\" end\n"
        "    if st == ST_UNDER_T then return \"under_top\" end\n"
        "    if st == ST_UNDER_P then return \"under_pants\" end\n"
        "    return nil\n"
        "end\n"
        "\n"
        "local function subTypesToClearForKind(kind)\n"
        "    if kind == \"full_suit\" then return FULL_SUIT_CLEAR_ST end\n"
        "    if kind == \"top\" then return { [ST_TOP] = true } end\n"
        "    if kind == \"pants\" then return { [ST_PANTS] = true } end\n"
        "    if kind == \"shoes\" then return { [ST_SHOES] = true } end\n"
        "    if kind == \"under_top\" then return { [ST_UNDER_T] = true } end\n"
        "    if kind == \"under_pants\" then return { [ST_UNDER_P] = true } end\n"
        "    return nil\n"
        "end\n"
        "\n"
        "local function itemForIns(insID)\n"
        "    insID = tonumber(insID)\n"
        "    local resID = injected[insID]\n"
        "    if not resID then return nil end\n"
        "    local c = itemCfg(resID)\n"
        "    local st = subType(c) or ST_TOP\n"
        "    local subTab = c and tonumber(c.WardrobeTab or c.wardrobeTab) or WARDROBE_TAB_SUIT\n"
        "    local mainTab = c and tonumber(c.WardrobeMainTab or c.wardrobeMainTab) or 1\n"
        "    local worn = (insID == _G.MirStarSuitInsID) or (resID == _G.MirStarSuitID)\n"
        "    if not worn and DataMgr and type(DataMgr.MotionSlotList) == \"table\" then\n"
        "        for _, mid in pairs(DataMgr.MotionSlotList) do\n"
        "            if tonumber(mid) == insID then worn = true break end\n"
        "        end\n"
        "    end\n"
        "    return {\n"
        "        instid = insID,\n"
        "        insID = insID,\n"
        "        res_id = resID,\n"
        "        resID = resID,\n"
        "        ItemID = resID,\n"
        "        itemSubType = st,\n"
        "        subTabType = subTab,\n"
        "        mainTabType = mainTab,\n"
        "        count = 1,\n"
        "        isnew = 0,\n"
        "        lock_cnt = 0,\n"
        "        valid_hours = 0,\n"
        "        expire_ts = 0,\n"
        "        expireTS = 0,\n"
        "        bWear = worn,\n"
        "        is_wear = worn,\n"
        "        b_wear = worn,\n"
        "    }\n"
        "end\n"
        "\n"
        "local function ensureOdPak(sid)\n"
        "    sid = tonumber(sid)\n"
        "    if not sid or sid <= 0 then return end\n"
        "    pcall(function()\n"
        "        local PM = require(\"client.slua.logic.download.puffer.puffer_manager\")\n"
        "        local PC = require(\"client.slua.logic.download.puffer_const\")\n"
        "        if not (PM and PC and PM.GetState and PM.Download) then return end\n"
        "        if PM.GetState(PC.ENUM_DownloadType.ODPAK, {sid}) ~= PC.ENUM_DownloadState.Done then\n"
        "            PM.Download(PC.ENUM_DownloadType.ODPAK, {sid})\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function findWornInsBySubType(st, skipIns)\n"
        "    st = tonumber(st)\n"
        "    if not st then return nil end\n"
        "    local oldIns, oldRes\n"
        "    pcall(function()\n"
        "        local wd = require(\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "        local AvatarData = require(\"client.logic.data.AvatarData\")\n"
        "        for _, ins in pairs(AvatarData.GetRoleWear()) do\n"
        "            ins = tonumber(ins)\n"
        "            if ins and ins > 0 and ins ~= skipIns then\n"
        "                local d = wd:GetHallDepotItemDataByInsID(ins) or itemForIns(ins)\n"
        "                if d and tonumber(d.itemSubType) == st then\n"
        "                    oldIns, oldRes = ins, (d.resID or d.res_id)\n"
        "                    return\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    return oldIns, oldRes\n"
        "end\n"
        "\n"
        "local function unequipLobbyVisualRes(resID, st)\n"
        "    resID = tonumber(resID) or 0\n"
        "    if resID <= 0 then return end\n"
        "    pcall(function()\n"
        "        local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "        if av then\n"
        "            if st and av.RemoveWearInfo then pcall(function() av:RemoveWearInfo(st) end) end\n"
        "            if st and av.RemoveFromWearInfo then pcall(function() av:RemoveFromWearInfo(st) end) end\n"
        "            if av.AvatarChange then pcall(function() av:AvatarChange(resID, false, 0, 0) end) end\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local TAM = require(\"client.logic.avatar.logic_team_avatar_manager\")\n"
        "        local uid = tostring(DataMgr and DataMgr.roleData and DataMgr.roleData.uid or \"\")\n"
        "        if uid ~= \"\" and TAM then\n"
        "            if TAM.PutdownEquipment then pcall(function() TAM.PutdownEquipment(uid, resID) end)\n"
        "            elseif TAM.PutDownEquipment then pcall(function() TAM.PutDownEquipment(uid, resID) end)\n"
        "            elseif TAM.PutoffEquipment then pcall(function() TAM.PutoffEquipment(uid, resID) end) end\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function removeRoleWearBySubTypes(stMap, skipIns)\n"
        "    local removed = {}\n"
        "    if not stMap then return removed end\n"
        "    pcall(function()\n"
        "        local wd = require(\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "        local AvatarData = require(\"client.logic.data.AvatarData\")\n"
        "        for _, ins in pairs(AvatarData.GetRoleWear()) do\n"
        "            ins = tonumber(ins)\n"
        "            if ins and ins > 0 and ins ~= skipIns then\n"
        "                local d = wd:GetHallDepotItemDataByInsID(ins) or itemForIns(ins)\n"
        "                local st = d and tonumber(d.itemSubType)\n"
        "                if d and st and stMap[st] then\n"
        "                    local res = tonumber(d.resID or d.res_id or injected[ins]) or 0\n"
        "                    removed[#removed + 1] = { ins = ins, res = res, st = st }\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        for _, it in ipairs(removed) do\n"
        "            AvatarData.RemoveRoleWearDataByValue(it.ins)\n"
        "            if HEADGEAR_ST[it.st] and it.res > 0 then\n"
        "                unequipLobbyVisualRes(it.res, it.st)\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    return removed\n"
        "end\n"
        "\n"
        "local function clearFashionBagSlots(stMap)\n"
        "    if not stMap then return end\n"
        "    pcall(function()\n"
        "        local fbd = require(\"client.slua.logic.wardrobe.fashionbag.fashionbag_data\")\n"
        "        local wfu = require(\"client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils\")\n"
        "        local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()\n"
        "        if not bag or not bag.rolewear_list then return end\n"
        "        for st, _ in pairs(stMap) do\n"
        "            local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(st)\n"
        "            if idx then bag.rolewear_list[idx] = 0 end\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function ensureRoleWearAndFashionBag(insID, itemSt)\n"
        "    insID = tonumber(insID)\n"
        "    itemSt = tonumber(itemSt) or ST_TOP\n"
        "    if not insID or insID <= 0 then return end\n"
        "    pcall(function()\n"
        "        local AvatarData = require(\"client.logic.data.AvatarData\")\n"
        "        if AvatarData and AvatarData.GetRoleWear then\n"
        "            local rw = AvatarData.GetRoleWear()\n"
        "            local found = false\n"
        "            if type(rw) == \"table\" then\n"
        "                for _, v in pairs(rw) do\n"
        "                    if tonumber(v) == insID then found = true break end\n"
        "                end\n"
        "                if not found then\n"
        "                    if AvatarData.AddRoleWearData then\n"
        "                        pcall(function() AvatarData.AddRoleWearData(insID) end)\n"
        "                    else\n"
        "                        rw[#rw + 1] = insID\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local fbd = require(\"client.slua.logic.wardrobe.fashionbag.fashionbag_data\")\n"
        "        local wfu = require(\"client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils\")\n"
        "        local bag = fbd and fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()\n"
        "        if bag and bag.rolewear_list and wfu and wfu.GetRoleWearIndexBySubType then\n"
        "            local idx = wfu:GetRoleWearIndexBySubType(itemSt)\n"
        "            if idx then bag.rolewear_list[idx] = insID end\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "-- ============================================================================\n"
        "-- Complete Emote/Dance FashionBag Sync, Persistence & Local Lobby Playback\n"
        "-- ============================================================================\n"
        "local _inMotionRsp = false\n"
        "\n"
        "local function syncMotionSlotFashionBag(slot, insID)\n"
        "    slot = tonumber(slot)\n"
        "    insID = tonumber(insID) or 0\n"
        "    if not slot or slot < 0 then return end\n"
        "    pcall(function()\n"
        "        if DataMgr then\n"
        "            DataMgr.MotionSlotList = DataMgr.MotionSlotList or {}\n"
        "            DataMgr.MotionSlotList[slot] = insID\n"
        "            if type(DataMgr.motion_slot_list) == \"table\" then\n"
        "                DataMgr.motion_slot_list[slot] = insID\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local fbd = require(\"client.slua.logic.wardrobe.fashionbag.fashionbag_data\")\n"
        "        if not fbd then return end\n"
        "        if fbd.UpdateCurrentFashionBagMotionSlot then\n"
        "            pcall(function() fbd:UpdateCurrentFashionBagMotionSlot(slot, insID) end)\n"
        "        elseif fbd.UpdateCurrentFashionBagMotion then\n"
        "            pcall(function() fbd:UpdateCurrentFashionBagMotion(slot, insID) end)\n"
        "        end\n"
        "        local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()\n"
        "        if type(bag) == \"table\" then\n"
        "            if type(bag.motion_slot_list) == \"table\" then\n"
        "                bag.motion_slot_list[slot] = insID\n"
        "            elseif type(bag.motion_list) == \"table\" then\n"
        "                bag.motion_list[slot] = insID\n"
        "            elseif type(bag.MotionSlotList) == \"table\" then\n"
        "                bag.MotionSlotList[slot] = insID\n"
        "            else\n"
        "                bag.motion_slot_list = bag.motion_slot_list or {}\n"
        "                bag.motion_slot_list[slot] = insID\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function postMotionSlotUpdate()\n"
        "    pcall(function()\n"
        "        if EventSystem and EVENTTYPE_MOTION and EVENTID_MOTION_UPDATE_SLOT_LIST then\n"
        "            EventSystem:postEvent(EVENTTYPE_MOTION, EVENTID_MOTION_UPDATE_SLOT_LIST)\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function equipEmoteToSlot(insID, resID, dst_slot, shouldSave)\n"
        "    dst_slot = tonumber(dst_slot)\n"
        "    if not dst_slot or dst_slot < 0 then return false end\n"
        "    resID = tonumber(resID) or (insID and tonumber(injected[insID])) or 0\n"
        "    insID = tonumber(insID) or (resID > 0 and tonumber(injectedByRes[resID])) or resID\n"
        "    if resID <= 0 or insID <= 0 then return false end\n"
        "    ensureOdPak(resID)\n"
        "    _G.__MirStarEmoteRes = _G.__MirStarEmoteRes or {}\n"
        "    _G.__MirStarEmoteRes[resID] = true\n"
        "    _G.MirStarMotionSlots = _G.MirStarMotionSlots or {}\n"
        "    _G.MirStarMotionSlots[dst_slot] = resID\n"
        "    syncMotionSlotFashionBag(dst_slot, insID)\n"
        "    if not _inMotionRsp then\n"
        "        _inMotionRsp = true\n"
        "        pcall(function()\n"
        "            local WRH = require(\"client.network.Protocol.WardRobeHandler\")\n"
        "            if WRH and WRH.on_equip_motion_rsp then\n"
        "                WRH.on_equip_motion_rsp(\"ok\", insID, dst_slot)\n"
        "            end\n"
        "        end)\n"
        "        _inMotionRsp = false\n"
        "    end\n"
        "    postMotionSlotUpdate()\n"
        "    if shouldSave and _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "    return true\n"
        "end\n"
        "\n"
        "local function equipThemeEmotesAuto(emoteIds)\n"
        "    if type(emoteIds) ~= \"table\" or #emoteIds == 0 then return end\n"
        "    _G.MirStarMotionSlots = _G.MirStarMotionSlots or {}\n"
        "    local already = {}\n"
        "    if DataMgr and type(DataMgr.MotionSlotList) == \"table\" then\n"
        "        for _, v in pairs(DataMgr.MotionSlotList) do\n"
        "            local r = tonumber(injected[tonumber(v) or 0]) or tonumber(v) or 0\n"
        "            if r > 0 then already[r] = true end\n"
        "        end\n"
        "    end\n"
        "    for _, r in pairs(_G.MirStarMotionSlots) do\n"
        "        if tonumber(r) and tonumber(r) > 0 then already[tonumber(r)] = true end\n"
        "    end\n"
        "    local nextSlot = 1\n"
        "    local placed = 0\n"
        "    for _, er in ipairs(emoteIds) do\n"
        "        er = tonumber(er) or 0\n"
        "        if er > 0 and not already[er] and placed < 4 then\n"
        "            local ins = tonumber(injectedByRes[er]) or er\n"
        "            -- Find first empty slot 1..12, else overwrite slots 1..6 cleanly\n"
        "            local targetSlot = nil\n"
        "            local curList = (DataMgr and type(DataMgr.MotionSlotList) == \"table\") and DataMgr.MotionSlotList or {}\n"
        "            for s = 1, 12 do\n"
        "                local cv = tonumber(curList[s]) or 0\n"
        "                if cv == 0 and not _G.MirStarMotionSlots[s] then\n"
        "                    targetSlot = s\n"
        "                    break\n"
        "                end\n"
        "            end\n"
        "            if not targetSlot then\n"
        "                targetSlot = nextSlot\n"
        "                nextSlot = (nextSlot % 6) + 1\n"
        "            end\n"
        "            if equipEmoteToSlot(ins, er, targetSlot, false) then\n"
        "                already[er] = true\n"
        "                placed = placed + 1\n"
        "            end\n"
        "        end\n"
        "        if placed >= 6 then break end\n"
        "    end\n"
        "end\n"
        "_G.MirStarEquipThemeEmotes = equipThemeEmotesAuto\n"
        "\n"
        "local function playLobbyEmoteLocal(emoteResID)\n"
        "    emoteResID = tonumber(emoteResID) or 0\n"
        "    if emoteResID <= 0 then return false end\n"
        "    ensureOdPak(emoteResID)\n"
        "    local played = false\n"
        "    local uid = \"\"\n"
        "    pcall(function()\n"
        "        if DataMgr and DataMgr.roleData and DataMgr.roleData.uid then\n"
        "            uid = tostring(DataMgr.roleData.uid)\n"
        "        end\n"
        "    end)\n"
        "    -- 1. Try Lua LobbyAvatarManager / WardrobeAvatar helpers first\n"
        "    pcall(function()\n"
        "        local LAM = require(\"client.logic.avatar.LobbyAvatarManager\")\n"
        "        if LAM then\n"
        "            if uid ~= \"\" and LAM.PlayEmote then\n"
        "                local ok = pcall(function() LAM.PlayEmote(uid, emoteResID) end)\n"
        "                if ok then played = true end\n"
        "            elseif uid ~= \"\" and LAM.PlayMotion then\n"
        "                local ok = pcall(function() LAM.PlayMotion(uid, emoteResID) end)\n"
        "                if ok then played = true end\n"
        "            end\n"
        "            if not played then\n"
        "                local av = (LAM.GetSelfAvatar and LAM.GetSelfAvatar())\n"
        "                    or (uid ~= \"\" and LAM.GetAvatarByUid and LAM.GetAvatarByUid(uid))\n"
        "                    or (uid ~= \"\" and LAM.GetLobbyActor and LAM.GetLobbyActor(uid))\n"
        "                if av and slua.isValid(av) then\n"
        "                    local comp = av.LobbyPlayEmoteComponent or av.PlayEmoteComponent\n"
        "                    if comp and slua.isValid(comp) then\n"
        "                        pcall(function() if comp.PreparePlayEmote then comp:PreparePlayEmote(emoteResID, true) end end)\n"
        "                        if comp.OnPlayEmote then\n"
        "                            local okC, rC = pcall(function() return comp:OnPlayEmote(emoteResID, 0, \"\") end)\n"
        "                            if okC and rC ~= false then played = true end\n"
        "                        end\n"
        "                    end\n"
        "                    if not played and av.OnPlayEmote then\n"
        "                        local okA, rA = pcall(function() return av:OnPlayEmote(emoteResID, \"\") end)\n"
        "                        if okA and rA ~= false then played = true end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    if not played then\n"
        "        pcall(function()\n"
        "            local wa = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "            if wa then\n"
        "                if wa.PlayEmote then\n"
        "                    local ok = pcall(function() wa:PlayEmote(emoteResID) end)\n"
        "                    if ok then played = true end\n"
        "                elseif wa.PlayMotion then\n"
        "                    local ok = pcall(function() wa:PlayMotion(emoteResID) end)\n"
        "                    if ok then played = true end\n"
        "                end\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "    -- 2. Direct UE4 ASTExtraLobbyCharacter / ULobbyPlayEmoteComponent fallback (verified 4.7.0+ SDK)\n"
        "    if not played then\n"
        "        pcall(function()\n"
        "            local UGS = import(\"GameplayStatics\")\n"
        "            local UIUtil = require(\"client.common.ui_util\")\n"
        "            local LobbyCharCls = import(\"STExtraLobbyCharacter\")\n"
        "            local gi = UIUtil and UIUtil.GetGameInstance and UIUtil.GetGameInstance()\n"
        "            if UGS and LobbyCharCls and gi then\n"
        "                local actors = UGS.GetAllActorsOfClass(gi, LobbyCharCls)\n"
        "                if actors and actors.Num and actors:Num() > 0 then\n"
        "                    local actor = actors:Get(0)\n"
        "                    if actor and slua.isValid(actor) then\n"
        "                        local comp = actor.LobbyPlayEmoteComponent\n"
        "                        if (not comp or not slua.isValid(comp)) and actor.GetComponentByClass then\n"
        "                            local okCls, LPEC = pcall(import, \"LobbyPlayEmoteComponent\")\n"
        "                            if okCls and LPEC then comp = actor:GetComponentByClass(LPEC) end\n"
        "                        end\n"
        "                        if comp and slua.isValid(comp) then\n"
        "                            pcall(function() if comp.PreparePlayEmote then comp:PreparePlayEmote(emoteResID, true) end end)\n"
        "                            if comp.OnPlayEmote then\n"
        "                                local okP, rP = pcall(function() return comp:OnPlayEmote(emoteResID, 0, \"\") end)\n"
        "                                if okP and rP ~= false then played = true end\n"
        "                            end\n"
        "                        end\n"
        "                        if not played and actor.OnPlayEmote then\n"
        "                            local okA, rA = pcall(function() return actor:OnPlayEmote(emoteResID, \"\") end)\n"
        "                            if okA and rA ~= false then played = true end\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "    if _G.MirStarWatchOdPak then\n"
        "        _G.MirStarWatchOdPak(emoteResID, function()\n"
        "            pcall(playLobbyEmoteLocal, emoteResID)\n"
        "        end)\n"
        "    end\n"
        "    return played\n"
        "end\n"
        "_G.MirStarPlayLobbyEmote = playLobbyEmoteLocal\n"
        "\n"
        "_G.MirStarRestoreLobbyEmotes = function()\n"
        "    local slots = _G.MirStarMotionSlots\n"
        "    if type(slots) ~= \"table\" or not next(slots) then return end\n"
        "    local touched = false\n"
        "    for slot, resID in pairs(slots) do\n"
        "        slot = tonumber(slot)\n"
        "        resID = tonumber(resID)\n"
        "        if slot and resID and resID > 0 then\n"
        "            local ins = tonumber(injectedByRes[resID]) or resID\n"
        "            _G.__MirStarEmoteRes = _G.__MirStarEmoteRes or {}\n"
        "            _G.__MirStarEmoteRes[resID] = true\n"
        "            syncMotionSlotFashionBag(slot, ins)\n"
        "            touched = true\n"
        "        end\n"
        "    end\n"
        "    if touched then postMotionSlotUpdate() end\n"
        "    if _G.MirStarInstallEmotePlaybackHooks then pcall(_G.MirStarInstallEmotePlaybackHooks) end\n"
        "end\n"
        "\n"
        "-- ============================================================================\n"
        "-- Universal Dynamic Full-Set Auto-Equip Engine (Zero Hardcoding Required for 4.8+)\n"
        "-- Matches Weapons + Throwables (Frag/Smoke/Flash/Molotov) + Backpack Lv1..3 +\n"
        "-- Helmet Lv1..3 + Parachute + Enhanced Glider + Plane + Matching Theme Emotes!\n"
        "-- ============================================================================\n"
        "local _dynamicSigCache = {}\n"
        "local _themeIndex = nil\n"
        "local _autoEnhGlider = nil\n"
        "local _collectionByItemId = nil\n"
        "\n"
        "_G.MirStarInvalidateThemeIndex = function()\n"
        "    _themeIndex = nil\n"
        "    _autoEnhGlider = nil\n"
        "    _dynamicSigCache = {}\n"
        "    _collectionByItemId = nil\n"
        "end\n"
        "\n"
        "local function isValidCollectionItemId(n)\n"
        "    if not n or n < 50000 then return false end\n"
        "    return (n >= 1400000 and n < 1413000)\n"
        "        or (n >= 1101000000 and n < 1110000000)\n"
        "        or (n >= 1501000000 and n < 1503000000)\n"
        "        or (n >= 4151000 and n < 4153000)\n"
        "        or (n >= 602128 and n <= 602250)\n"
        "        or (n >= 4531000 and n < 4542000)\n"
        "        or (n >= 602110000 and n < 602120000)\n"
        "        or (n >= 1801000 and n < 1802000) or n == 180121001\n"
        "        or (n >= 703000 and n < 704000) or (n >= 1404501000 and n < 1404502000)\n"
        "        or (n >= 612004000 and n < 616000000)\n"
        "        or isEmoteRes(n)\n"
        "end\n"
        "\n"
        "local function extractIdsFromRow(val, out, seen, depth)\n"
        "    if depth > 3 or #out >= 48 then return end\n"
        "    local tv = type(val)\n"
        "    if tv == \"number\" then\n"
        "        local n = math.floor(val)\n"
        "        if val == n and isValidCollectionItemId(n) and not seen[n] then\n"
        "            seen[n] = true\n"
        "            out[#out + 1] = n\n"
        "        end\n"
        "    elseif tv == \"string\" then\n"
        "        for s in string.gmatch(val, \"%d+\") do\n"
        "            if #s >= 6 and #s <= 10 then\n"
        "                local n = tonumber(s)\n"
        "                if n and isValidCollectionItemId(n) and not seen[n] then\n"
        "                    seen[n] = true\n"
        "                    out[#out + 1] = n\n"
        "                    if #out >= 48 then return end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    elseif tv == \"table\" then\n"
        "        local cnt = 0\n"
        "        for _, v in pairs(val) do\n"
        "            cnt = cnt + 1\n"
        "            if cnt > 40 then break end\n"
        "            extractIdsFromRow(v, out, seen, depth + 1)\n"
        "            if #out >= 48 then return end\n"
        "        end\n"
        "    end\n"
        "end\n"
        "\n"
        "local function indexCollectionTable(tbl, byItem)\n"
        "    if type(tbl) ~= \"table\" then return end\n"
        "    local rows = 0\n"
        "    for _, row in pairs(tbl) do\n"
        "        rows = rows + 1\n"
        "        if rows > 5000 then break end\n"
        "        if type(row) == \"table\" then\n"
        "            local ids, seen = {}, {}\n"
        "            extractIdsFromRow(row, ids, seen, 0)\n"
        "            if #ids >= 2 then\n"
        "                local hasSuit = false\n"
        "                local hasCompanion = false\n"
        "                for _, id in ipairs(ids) do\n"
        "                    if id >= 1400000 and id < 1413000 then\n"
        "                        hasSuit = true\n"
        "                    else\n"
        "                        hasCompanion = true\n"
        "                    end\n"
        "                end\n"
        "                if hasSuit and hasCompanion then\n"
        "                    for _, id in ipairs(ids) do\n"
        "                        if id >= 1400000 and id < 1413000 and not byItem[id] then\n"
        "                            byItem[id] = ids\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "end\n"
        "\n"
        "local function findCollectionSiblings(displayResID)\n"
        "    displayResID = tonumber(displayResID) or 0\n"
        "    if displayResID <= 0 then return nil end\n"
        "    if not _collectionByItemId then\n"
        "        local map = {}\n"
        "        if CDataTable and CDataTable.GetTable then\n"
        "            for _, tname in ipairs({\n"
        "                \"GalleryCollection\", \"Collection\", \"CollectionItem\", \"SuitCollection\",\n"
        "                \"GalleryItem\", \"Gallery\", \"ThemeCollection\", \"ItemCollection\",\n"
        "                \"GiltCollection\", \"HonorCollection\", \"FashionCollection\",\n"
        "            }) do\n"
        "                local okT, tbl = pcall(CDataTable.GetTable, tname)\n"
        "                if okT and type(tbl) == \"table\" then\n"
        "                    indexCollectionTable(tbl, map)\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        if package and type(package.loaded) == \"table\" then\n"
        "            pcall(function()\n"
        "                for modName, mod in pairs(package.loaded) do\n"
        "                    if type(modName) == \"string\" and type(mod) == \"table\" then\n"
        "                        local ln = string.lower(modName)\n"
        "                        if (string.find(ln, \"gallery\", 1, true) or string.find(ln, \"collection\", 1, true))\n"
        "                            and not string.find(ln, \"mirstar\", 1, true) then\n"
        "                            local checked = 0\n"
        "                            for _, fv in pairs(mod) do\n"
        "                                checked = checked + 1\n"
        "                                if checked > 24 then break end\n"
        "                                if type(fv) == \"table\" and next(fv) ~= nil then\n"
        "                                    indexCollectionTable(fv, map)\n"
        "                                end\n"
        "                            end\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end)\n"
        "        end\n"
        "        _collectionByItemId = map\n"
        "    end\n"
        "    return _collectionByItemId[displayResID]\n"
        "end\n"
        "\n"
        "local THEME_STOPWORDS = {\n"
        "    golden=true, crimson=true, dark=true, black=true, white=true, royal=true,\n"
        "    cyber=true, night=true, shadow=true, frost=true, flame=true, blood=true,\n"
        "    divine=true, sacred=true, mystic=true, astral=true, radiant=true, eternal=true,\n"
        "    imperial=true, urban=true, sweet=true, phantom=true, crystal=true, silver=true,\n"
        "    ancient=true, blazing=true, glowing=true, shining=true, neon=true, mythic=true,\n"
        "    ultimate=true, special=true, deluxe=true, classic=true, elite=true, master=true,\n"
        "    legend=true, supreme=true, warrior=true, hunter=true, knight=true, lord=true,\n"
        "    queen=true, king=true, prince=true, princess=true, guard=true, armor=true,\n"
        "    set=true, suit=true, outfit=true, cover=true, mask=true, backpack=true,\n"
        "    helmet=true, parachute=true, glider=true, grenade=true, smoke=true, stun=true,\n"
        "    molotov=true, cocktail=true, finish=true, airplane=true, emote=true, dance=true,\n"
        "    victory=true, team=true, ready=true, fixed=true, pose=true, action=true,\n"
        "}\n"
        "\n"
        "local function cleanThemePhrase(raw)\n"
        "    if type(raw) ~= \"string\" or raw == \"\" then return \"\" end\n"
        "    local s = string.gsub(raw, \"%s*%(.-%)\", \"\")\n"
        "    s = string.gsub(s, \"%s*%-%s*[A-Za-z0-9%.%s]+$\", \"\")\n"
        "    s = string.gsub(s, \"%s+X%-Suit$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Character%s+Set$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Ultimate%s+Set$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Set$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Suit$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Outfit$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Glider$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Backpack$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Helmet$\", \"\")\n"
        "    s = string.gsub(s, \"%s+Parachute$\", \"\")\n"
        "    s = string.gsub(s, \"^%s+\", \"\")\n"
        "    s = string.gsub(s, \"%s+$\", \"\")\n"
        "    return string.lower(s)\n"
        "end\n"
        "\n"
        "local function extractThemeSignals(names)\n"
        "    local phrases = {}\n"
        "    local tokens = {}\n"
        "    local seenP, seenT = {}, {}\n"
        "    for _, raw in ipairs(names) do\n"
        "        local p = cleanThemePhrase(raw)\n"
        "        if #p >= 4 and not seenP[p] then\n"
        "            seenP[p] = true\n"
        "            phrases[#phrases + 1] = p\n"
        "        end\n"
        "        for w in string.gmatch(p, \"[a-z0-9]+\") do\n"
        "            if #w >= 5 and not THEME_STOPWORDS[w] and not seenT[w] then\n"
        "                seenT[w] = true\n"
        "                tokens[#tokens + 1] = w\n"
        "                if #w >= 8 then\n"
        "                    local stem = string.sub(w, 1, #w - 2)\n"
        "                    if not seenT[stem] then\n"
        "                        seenT[stem] = true\n"
        "                        tokens[#tokens + 1] = stem\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        for w in string.gmatch(p, \"[^%s%p%c]+\") do\n"
        "            local hasNonAscii = false\n"
        "            for bi = 1, #w do\n"
        "                if string.byte(w, bi) >= 128 then hasNonAscii = true break end\n"
        "            end\n"
        "            if hasNonAscii and #w >= 6 and not seenT[w] then\n"
        "                seenT[w] = true\n"
        "                tokens[#tokens + 1] = w\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    return phrases, tokens\n"
        "end\n"
        "\n"
        "local function scoreThemeMatch(candNm, candDesc, phrases, tokens, bonus)\n"
        "    local sc = 0\n"
        "    if candNm and candNm ~= \"\" then\n"
        "        for _, ph in ipairs(phrases) do\n"
        "            if #ph >= 5 and string.find(candNm, ph, 1, true) then\n"
        "                sc = math.max(sc, 120 + #ph + (bonus or 0))\n"
        "            end\n"
        "        end\n"
        "        local tkHits = 0\n"
        "        local bestTk = 0\n"
        "        for _, tk in ipairs(tokens) do\n"
        "            if string.find(candNm, tk, 1, true) then\n"
        "                tkHits = tkHits + 1\n"
        "                if #tk > bestTk then bestTk = #tk end\n"
        "            end\n"
        "        end\n"
        "        if tkHits >= 2 then\n"
        "            sc = math.max(sc, 90 + bestTk + (bonus or 0))\n"
        "        elseif tkHits == 1 and bestTk >= 5 then\n"
        "            sc = math.max(sc, 60 + bestTk + (bonus or 0))\n"
        "        end\n"
        "    end\n"
        "    if sc == 0 and candDesc and candDesc ~= \"\" then\n"
        "        for _, ph in ipairs(phrases) do\n"
        "            if #ph >= 6 and string.find(candDesc, ph, 1, true) then\n"
        "                sc = math.max(sc, 45 + (bonus or 0))\n"
        "                break\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    return sc\n"
        "end\n"
        "\n"
        "local function resolveEnhancedGlider(gid)\n"
        "    gid = tonumber(gid) or 0\n"
        "    if gid <= 0 then return 0 end\n"
        "    if ENHANCED_GLIDER_UPGRADE[gid] then return ENHANCED_GLIDER_UPGRADE[gid] end\n"
        "    if _autoEnhGlider and _autoEnhGlider[gid] then return _autoEnhGlider[gid] end\n"
        "    return gid\n"
        "end\n"
        "\n"
        "local function buildThemeIndex()\n"
        "    if _themeIndex then return _themeIndex end\n"
        "    local idx = {\n"
        "        weapons = {},\n"
        "        throwables = { [602004]={}, [602002]={}, [602001]={}, [602003]={} },\n"
        "        backpacks = {},\n"
        "        helmets = {},\n"
        "        parachutes = {},\n"
        "        gliders = {},\n"
        "        planes = {},\n"
        "        emotes = {},\n"
        "        headpieces = {},\n"
        "    }\n"
        "    _autoEnhGlider = {}\n"
        "    if not (CDataTable and CDataTable.GetTableData) then\n"
        "        _themeIndex = idx\n"
        "        return idx\n"
        "    end\n"
        "    local function getMeta(id)\n"
        "        local ok, c = pcall(CDataTable.GetTableData, \"Item\", id)\n"
        "        if not (ok and c) then return nil end\n"
        "        local nm = tostring(c.ItemName or c.itemName or \"\")\n"
        "        if nm == \"\" or nm == \"New\" or string.sub(nm, 1, 5) == \"Item_\" then return nil end\n"
        "        local q = tonumber(c.ItemQuality or c.itemQuality) or 0\n"
        "        local st = tonumber(c.ItemSubType or c.itemSubType) or 0\n"
        "        local it = tonumber(c.ItemType or c.itemType) or 0\n"
        "        return nm, string.lower(nm), q, st, it, c\n"
        "    end\n"
        "    -- 1. Index all discovered weapons & throwables dynamically\n"
        "    local byWid = _G.__MirStarWeaponByWid or {}\n"
        "    local throwBase = _G.__MirStarThrowBase or { [602004]=1,[602002]=1,[602001]=1,[602003]=1 }\n"
        "    for wid, sids in pairs(byWid) do\n"
        "        wid = tonumber(wid)\n"
        "        if wid and type(sids) == \"table\" then\n"
        "            local isThrow = (throwBase[wid] ~= nil)\n"
        "            for _, sid in ipairs(sids) do\n"
        "                local _, lnm, q = getMeta(sid)\n"
        "                if lnm then\n"
        "                    if isThrow then\n"
        "                        local tb = idx.throwables[wid]\n"
        "                        if tb then tb[#tb + 1] = { wid = wid, sid = sid, nm = lnm, q = q } end\n"
        "                    else\n"
        "                        local lv = tonumber(string.match(lnm, \"%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)\")) or 0\n"
        "                        if lv == 0 and (string.find(lnm, \"مستو\", 1, true) or string.find(lnm, \"Cấp\", 1, true) or string.find(lnm, \"级\", 1, true) or string.find(lnm, \"레벨\", 1, true)) then\n"
        "                            local lvAlt = tonumber(string.match(lnm, \"%([^%d%(%)]*(%d+)%s*%)\")) or 0\n"
        "                            if lvAlt >= 1 and lvAlt <= 12 then lv = lvAlt end\n"
        "                        end\n"
        "                        if lv >= 2 or q >= 4 then\n"
        "                            idx.weapons[#idx.weapons + 1] = { wid = wid, sid = sid, nm = lnm, lv = lv, q = q }\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    -- 2. Index all discovered cosmetics (backpacks, helmets, parachutes, gliders, planes, emotes)\n"
        "    local items = _G.__MirStarLiteItems or {}\n"
        "    local seenBagGrp, seenHelmGrp = {}, {}\n"
        "    local gliderByBase = {}\n"
        "    for _, id in ipairs(items) do\n"
        "        id = tonumber(id)\n"
        "        if id and id > 0 then\n"
        "            local _, lnm, q, st, it = getMeta(id)\n"
        "            if lnm then\n"
        "                if (id >= 1501001000 and id < 1501004000) then\n"
        "                    local sfx = id % 1000\n"
        "                    if not seenBagGrp[sfx] then\n"
        "                        seenBagGrp[sfx] = true\n"
        "                        idx.backpacks[#idx.backpacks + 1] = {\n"
        "                            id = 1501003000 + sfx,\n"
        "                            lv1 = 1501001000 + sfx, lv2 = 1501002000 + sfx, lv3 = 1501003000 + sfx,\n"
        "                            nm = lnm, q = q\n"
        "                        }\n"
        "                    end\n"
        "                elseif st == ST_BAG or (id >= 1501000000 and id < 1501001000) then\n"
        "                    idx.backpacks[#idx.backpacks + 1] = { id = id, lv1 = id, lv2 = id, lv3 = id, nm = lnm, q = q }\n"
        "                elseif (id >= 1502001000 and id < 1502004000) then\n"
        "                    local sfx = id % 1000\n"
        "                    if not seenHelmGrp[sfx] then\n"
        "                        seenHelmGrp[sfx] = true\n"
        "                        idx.helmets[#idx.helmets + 1] = {\n"
        "                            id = 1502003000 + sfx,\n"
        "                            lv1 = 1502001000 + sfx, lv2 = 1502002000 + sfx, lv3 = 1502003000 + sfx,\n"
        "                            nm = lnm, q = q\n"
        "                        }\n"
        "                    end\n"
        "                elseif st == ST_HELMET or (id >= 1502000000 and id < 1502001000) then\n"
        "                    idx.helmets[#idx.helmets + 1] = { id = id, lv1 = id, lv2 = id, lv3 = id, nm = lnm, q = q }\n"
        "                elseif st == ST_PARA or (id >= 703000 and id < 704000) or (id >= 1404501000 and id < 1404502000) or string.find(lnm, \"parachute\", 1, true) then\n"
        "                    idx.parachutes[#idx.parachutes + 1] = { id = id, nm = lnm, q = q }\n"
        "                elseif (id >= 4151000 and id < 4153000) or (id >= 602128 and id <= 602250) or (id >= 4531000 and id < 4542000) or (id >= 602110000 and id < 602120000) then\n"
        "                    local baseKey = string.gsub(lnm, \"%s*%(enhanced%)\", \"\")\n"
        "                    local isEnh = string.find(lnm, \"enhanced\", 1, true) ~= nil\n"
        "                    local prev = gliderByBase[baseKey]\n"
        "                    if not prev then\n"
        "                        gliderByBase[baseKey] = { base = id, enh = id, isEnh = isEnh, nm = lnm, q = q }\n"
        "                    elseif isEnh or (not prev.isEnh and id > prev.enh) then\n"
        "                        _autoEnhGlider[prev.base] = id\n"
        "                        prev.enh = id\n"
        "                        prev.isEnh = prev.isEnh or isEnh\n"
        "                    else\n"
        "                        _autoEnhGlider[id] = prev.enh\n"
        "                    end\n"
        "                elseif (id >= 1801000 and id < 1802000) or id == 180121001 or st == 801 then\n"
        "                    idx.planes[#idx.planes + 1] = { id = id, nm = lnm, q = q }\n"
        "                elseif HEADGEAR_ST[st] then\n"
        "                    idx.headpieces[#idx.headpieces + 1] = { id = id, st = st, nm = lnm, q = q }\n"
        "                elseif isEmoteRes(id) or it == 22 or (st >= 2200 and st <= 2299) then\n"
        "                    local desc = \"\"\n"
        "                    pcall(function()\n"
        "                        local dc = CDataTable.GetTableData(\"ItemDesc\", id)\n"
        "                        if dc then desc = string.lower(tostring(dc.ItemDesc or dc.Desc or dc.desc or \"\")) end\n"
        "                    end)\n"
        "                    idx.emotes[#idx.emotes + 1] = { id = id, nm = lnm, desc = desc, q = q }\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    for _, g in pairs(gliderByBase) do\n"
        "        idx.gliders[#idx.gliders + 1] = { id = g.base, enh = resolveEnhancedGlider(g.enh), nm = g.nm, q = g.q }\n"
        "    end\n"
        "    _themeIndex = idx\n"
        "    return idx\n"
        "end\n"
        "\n"
        "local function findDynamicFullSet(displayResID, cfg, seedSig)\n"
        "    local cached = _dynamicSigCache[displayResID]\n"
        "    if cached ~= nil then return cached or nil end\n"
        "    local res = {}\n"
        "    if seedSig then\n"
        "        for k, v in pairs(seedSig) do res[k] = v end\n"
        "    end\n"
        "    if not (cfg and CDataTable and CDataTable.GetTableData) then\n"
        "        _dynamicSigCache[displayResID] = next(res) and res or false\n"
        "        return next(res) and res or nil\n"
        "    end\n"
        "    local nm = tostring(cfg.ItemName or cfg.itemName or \"\")\n"
        "    local q = tonumber(cfg.ItemQuality or cfg.itemQuality) or 0\n"
        "    if nm == \"\" or (q < 5 and not seedSig) then\n"
        "        _dynamicSigCache[displayResID] = next(res) and res or false\n"
        "        return next(res) and res or nil\n"
        "    end\n"
        "\n"
        "    -- Collect seed names (Suit name + seeded Gun/Glider names) so cross-named X-Suits also match their full accessories!\n"
        "    local seedNames = { nm }\n"
        "    if res.sid then\n"
        "        local okG, gcfg = pcall(CDataTable.GetTableData, \"Item\", res.sid)\n"
        "        if okG and gcfg and (gcfg.ItemName or gcfg.itemName) then\n"
        "            seedNames[#seedNames + 1] = tostring(gcfg.ItemName or gcfg.itemName)\n"
        "        end\n"
        "    end\n"
        "    if res.glide then\n"
        "        local okGl, glcfg = pcall(CDataTable.GetTableData, \"Item\", res.glide)\n"
        "        if okGl and glcfg and (glcfg.ItemName or glcfg.itemName) then\n"
        "            seedNames[#seedNames + 1] = tostring(glcfg.ItemName or glcfg.itemName)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    local phrases, tokens = extractThemeSignals(seedNames)\n"
        "    local idx = buildThemeIndex()\n"
        "\n"
        "    -- 1. Direct game-table emote/relation fields if present on Item & XSuit tables\n"
        "    local directEmotes = {}\n"
        "    local seenEm = {}\n"
        "    local function addEmote(eid)\n"
        "        eid = tonumber(eid)\n"
        "        if eid and eid > 0 and not seenEm[eid] then\n"
        "            seenEm[eid] = true\n"
        "            directEmotes[#directEmotes + 1] = eid\n"
        "        end\n"
        "    end\n"
        "    local function scanEmoteFields(tbl)\n"
        "        if type(tbl) ~= \"table\" then return end\n"
        "        for k, v in pairs(tbl) do\n"
        "            if type(v) == \"number\" or type(v) == \"string\" then\n"
        "                local n = tonumber(v)\n"
        "                if n and n > 0 and isEmoteRes(n) then\n"
        "                    addEmote(n)\n"
        "                elseif type(k) == \"string\" and (string.find(k, \"Emote\", 1, true) or string.find(k, \"Motion\", 1, true) or string.find(k, \"Action\", 1, true)) and type(v) == \"string\" then\n"
        "                    for s in string.gmatch(v, \"%d+\") do\n"
        "                        local ns = tonumber(s)\n"
        "                        if ns and isEmoteRes(ns) then addEmote(ns) end\n"
        "                    end\n"
        "                end\n"
        "            elseif type(v) == \"table\" and type(k) == \"string\" and (string.find(k, \"Emote\", 1, true) or string.find(k, \"Motion\", 1, true) or string.find(k, \"Action\", 1, true)) then\n"
        "                for _, subV in pairs(v) do\n"
        "                    local ns = tonumber(subV)\n"
        "                    if ns and isEmoteRes(ns) then addEmote(ns) end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    pcall(function()\n"
        "        for _, col in ipairs({\n"
        "            \"EmoteID\", \"EmoteId\", \"MotionID\", \"MotionId\", \"BindEmoteID\", \"XSuitEmote\",\n"
        "            \"BornIslandEmoteID\", \"LobbyEmoteID\", \"ExclusiveEmoteID\", \"VictoryEmoteID\",\n"
        "            \"EntryEmoteID\", \"ActionID\", \"BornIslandActionID\", \"TeamReadyEmoteID\",\n"
        "        }) do\n"
        "            if cfg[col] then addEmote(cfg[col]) end\n"
        "        end\n"
        "        if type(cfg.AssociateEmoteIDs) == \"table\" then\n"
        "            for _, eid in pairs(cfg.AssociateEmoteIDs) do addEmote(eid) end\n"
        "        elseif type(cfg.AssociateEmoteIDs) == \"string\" then\n"
        "            for s in string.gmatch(cfg.AssociateEmoteIDs, \"%d+\") do addEmote(s) end\n"
        "        end\n"
        "        scanEmoteFields(cfg)\n"
        "    end)\n"
        "    pcall(function()\n"
        "        if not (CDataTable and CDataTable.GetTableData) then return end\n"
        "        for _, tname in ipairs({\"XSuit\", \"XSuitConfig\", \"XSuitLevel\", \"XSuitStar\", \"XSuitUpgrade\", \"XSuitAction\", \"SuitEmote\", \"ItemAssociate\"}) do\n"
        "            local okT, row = pcall(CDataTable.GetTableData, tname, displayResID)\n"
        "            if okT and type(row) == \"table\" then scanEmoteFields(row) end\n"
        "            if CDataTable.GetTableByFilter then\n"
        "                for _, col in ipairs({\"SuitID\", \"XSuitID\", \"ItemID\", \"ResID\"}) do\n"
        "                    local okF, rows = pcall(CDataTable.GetTableByFilter, tname, col, displayResID)\n"
        "                    if okF and type(rows) == \"table\" then\n"
        "                        for _, r in pairs(rows) do scanEmoteFields(r) end\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "    pcall(function()\n"
        "        local lxs = _cachedLogicXSuit or require(\"client.slua.logic.XSuit.logic_xsuit\")\n"
        "        if not lxs then return end\n"
        "        for _, fn in ipairs({\"GetXSuitEmoteList\", \"GetXSuitActions\", \"GetBornIslandEmoteID\", \"GetExclusiveEmotes\"}) do\n"
        "            if type(lxs[fn]) == \"function\" then\n"
        "                local okE, ev = pcall(lxs[fn], displayResID)\n"
        "                if okE then\n"
        "                    if type(ev) == \"table\" then\n"
        "                        for _, v in pairs(ev) do\n"
        "                            local nv = tonumber(v)\n"
        "                            if nv and isEmoteRes(nv) then addEmote(nv) end\n"
        "                        end\n"
        "                    elseif tonumber(ev) and isEmoteRes(tonumber(ev)) then\n"
        "                        addEmote(tonumber(ev))\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "\n"
        "    -- 1B. Automatic Gallery / Collection sibling resolution (matches official sets even with unrelated names!)\n"
        "    local colSibs = findCollectionSiblings(displayResID)\n"
        "    local colThrows = {}\n"
        "    if type(colSibs) == \"table\" then\n"
        "        local byWid = _G.__MirStarWeaponByWid or {}\n"
        "        local bestWSc, bestWWid, bestWSid = -1, nil, nil\n"
        "        for _, sib in ipairs(colSibs) do\n"
        "            if sib ~= displayResID then\n"
        "                if sib >= 1101000000 and sib < 1110000000 then\n"
        "                    local swid = math.floor((sib - 1000000000) / 1000)\n"
        "                    local maxSid = sib\n"
        "                    local sList = byWid[swid]\n"
        "                    if type(sList) == \"table\" and #sList > 0 then\n"
        "                        local sibCfg = CDataTable.GetTableData(\"Item\", sib)\n"
        "                        local sibBn = sibCfg and tostring(sibCfg.ItemName or sibCfg.itemName or \"\") or \"\"\n"
        "                        sibBn = string.lower(string.gsub(sibBn, \"%s*%(%s*[Ll][Vv]%.?%s*%d+%s*%)$\", \"\"))\n"
        "                        if sibBn ~= \"\" then\n"
        "                            local bestSubLv = -1\n"
        "                            for _, candSid in ipairs(sList) do\n"
        "                                local cCfg = CDataTable.GetTableData(\"Item\", candSid)\n"
        "                                local cNm = cCfg and tostring(cCfg.ItemName or cCfg.itemName or \"\") or \"\"\n"
        "                                local cBn, cLvStr = string.match(string.lower(cNm), \"^(.-)%s*%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)$\")\n"
        "                                if cBn == sibBn then\n"
        "                                    local clv = tonumber(cLvStr) or 0\n"
        "                                    if clv > bestSubLv then\n"
        "                                        bestSubLv = clv\n"
        "                                        maxSid = candSid\n"
        "                                    end\n"
        "                                end\n"
        "                            end\n"
        "                        end\n"
        "                    end\n"
        "                    local mCfg = CDataTable.GetTableData(\"Item\", maxSid)\n"
        "                    local mNm = mCfg and string.lower(tostring(mCfg.ItemName or mCfg.itemName or \"\")) or \"\"\n"
        "                    local lv = tonumber(string.match(mNm, \"%(%s*[Ll][Vv]%.?%s*(%d+)%s*%)\")) or 0\n"
        "                    local mq = mCfg and (tonumber(mCfg.ItemQuality or mCfg.itemQuality) or 0) or 0\n"
        "                    local wsc = lv * 10 + mq\n"
        "                    if wsc > bestWSc then\n"
        "                        bestWSc, bestWWid, bestWSid = wsc, swid, maxSid\n"
        "                    end\n"
        "                elseif isEmoteRes(sib) then\n"
        "                    addEmote(sib)\n"
        "                elseif not res.glide and ((sib >= 4151000 and sib < 4153000) or (sib >= 602128 and sib <= 602250) or (sib >= 4531000 and sib < 4542000) or (sib >= 602110000 and sib < 602120000)) then\n"
        "                    res.glide = resolveEnhancedGlider(sib)\n"
        "                elseif not res.para and ((sib >= 703000 and sib < 704000) or (sib >= 1404501000 and sib < 1404502000) or subType(CDataTable.GetTableData(\"Item\", sib)) == ST_PARA) then\n"
        "                    res.para = sib\n"
        "                elseif not res.plane and ((sib >= 1801000 and sib < 1802000) or sib == 180121001 or subType(CDataTable.GetTableData(\"Item\", sib)) == 801) then\n"
        "                    res.plane = sib\n"
        "                elseif not res.bag and sib >= 1501000000 and sib < 1502000000 then\n"
        "                    if sib >= 1501001000 and sib < 1501004000 then\n"
        "                        local sfx = sib % 1000\n"
        "                        res.bag = { id = 1501003000 + sfx, lv1 = 1501001000 + sfx, lv2 = 1501002000 + sfx, lv3 = 1501003000 + sfx }\n"
        "                    else\n"
        "                        res.bag = { id = sib, lv1 = sib, lv2 = sib, lv3 = sib }\n"
        "                    end\n"
        "                elseif not res.helmet and sib >= 1502000000 and sib < 1503000000 then\n"
        "                    if sib >= 1502001000 and sib < 1502004000 then\n"
        "                        local sfx = sib % 1000\n"
        "                        res.helmet = { id = 1502003000 + sfx, lv1 = 1502001000 + sfx, lv2 = 1502002000 + sfx, lv3 = 1502003000 + sfx }\n"
        "                    else\n"
        "                        res.helmet = { id = sib, lv1 = sib, lv2 = sib, lv3 = sib }\n"
        "                    end\n"
        "                elseif sib >= 612004000 and sib < 616000000 then\n"
        "                    local pfx = math.floor(sib / 1000)\n"
        "                    local twid = (pfx == 612004 and 602004) or (pfx == 613004 and 602002) or\n"
        "                                 (pfx == 614004 and 602001) or (pfx == 615004 and 602003) or nil\n"
        "                    if twid and not colThrows[twid] then colThrows[twid] = sib end\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        if (not res.wid or not res.sid) and bestWWid and bestWSid then\n"
        "            res.wid, res.sid = bestWWid, bestWSid\n"
        "            local okG, gcfg = pcall(CDataTable.GetTableData, \"Item\", bestWSid)\n"
        "            if okG and gcfg and (gcfg.ItemName or gcfg.itemName) then\n"
        "                seedNames[#seedNames + 1] = tostring(gcfg.ItemName or gcfg.itemName)\n"
        "                phrases, tokens = extractThemeSignals(seedNames)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    -- 2. Match Weapon (if not already seeded or resolved via Collection)\n"
        "    if (not res.wid or not res.sid) and (#phrases > 0 or #tokens > 0) then\n"
        "        local bestSc, bestW, bestS = 0, nil, nil\n"
        "        for _, w in ipairs(idx.weapons) do\n"
        "            local sc = scoreThemeMatch(w.nm, nil, phrases, tokens, (w.lv or 0) * 3 + (w.q or 0))\n"
        "            if sc > bestSc then bestSc, bestW, bestS = sc, w.wid, w.sid end\n"
        "        end\n"
        "        if bestW and bestS then\n"
        "            res.wid, res.sid = bestW, bestS\n"
        "            local okG, gcfg = pcall(CDataTable.GetTableData, \"Item\", bestS)\n"
        "            if okG and gcfg and (gcfg.ItemName or gcfg.itemName) then\n"
        "                seedNames[#seedNames + 1] = tostring(gcfg.ItemName or gcfg.itemName)\n"
        "                phrases, tokens = extractThemeSignals(seedNames)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    -- 3. Match Throwables (Frag, Smoke, Flash, Molotov independently!)\n"
        "    local throwMatches = {}\n"
        "    for twid, tsid in pairs(colThrows) do\n"
        "        throwMatches[twid] = tsid\n"
        "    end\n"
        "    for twid, list in pairs(idx.throwables) do\n"
        "        if not throwMatches[twid] then\n"
        "            local bestSc, bestSid = 0, nil\n"
        "            for _, t in ipairs(list) do\n"
        "                local sc = scoreThemeMatch(t.nm, nil, phrases, tokens, t.q or 0)\n"
        "                if sc > bestSc then bestSc, bestSid = sc, t.sid end\n"
        "            end\n"
        "            if bestSid then throwMatches[twid] = bestSid end\n"
        "        end\n"
        "    end\n"
        "    if next(throwMatches) then res.throwables = throwMatches end\n"
        "\n"
        "    -- 4. Match Backpack (Lv.1/2/3)\n"
        "    if not res.bag then\n"
        "        local bestSc, bestB = 0, nil\n"
        "        for _, b in ipairs(idx.backpacks) do\n"
        "            local sc = scoreThemeMatch(b.nm, nil, phrases, tokens, b.q or 0)\n"
        "            if sc > bestSc then bestSc, bestB = sc, b end\n"
        "        end\n"
        "        if bestB then res.bag = bestB end\n"
        "    end\n"
        "\n"
        "    -- 5. Match Helmet (Lv.1/2/3)\n"
        "    if not res.helmet then\n"
        "        local bestSc, bestH = 0, nil\n"
        "        for _, h in ipairs(idx.helmets) do\n"
        "            local sc = scoreThemeMatch(h.nm, nil, phrases, tokens, h.q or 0)\n"
        "            if sc > bestSc then bestSc, bestH = sc, h end\n"
        "        end\n"
        "        if bestH then res.helmet = bestH end\n"
        "    end\n"
        "\n"
        "    -- 6. Match Parachute\n"
        "    if not res.para then\n"
        "        local bestSc, bestP = 0, nil\n"
        "        for _, p in ipairs(idx.parachutes) do\n"
        "            local sc = scoreThemeMatch(p.nm, nil, phrases, tokens, p.q or 0)\n"
        "            if sc > bestSc then bestSc, bestP = sc, p.id end\n"
        "        end\n"
        "        if bestP then res.para = bestP end\n"
        "    end\n"
        "\n"
        "    -- 7. Match Glider (auto-enhanced)\n"
        "    if not res.glide then\n"
        "        local bestSc, bestG = 0, nil\n"
        "        for _, g in ipairs(idx.gliders) do\n"
        "            local sc = scoreThemeMatch(g.nm, nil, phrases, tokens, g.q or 0)\n"
        "            if sc > bestSc then bestSc, bestG = sc, g.enh end\n"
        "        end\n"
        "        if bestG then res.glide = bestG end\n"
        "    else\n"
        "        res.glide = resolveEnhancedGlider(res.glide)\n"
        "    end\n"
        "\n"
        "    -- 8. Match Airplane Finish\n"
        "    if not res.plane then\n"
        "        local bestSc, bestPl = 0, nil\n"
        "        for _, pl in ipairs(idx.planes) do\n"
        "            local sc = scoreThemeMatch(pl.nm, nil, phrases, tokens, pl.q or 0)\n"
        "            if sc > bestSc then bestSc, bestPl = sc, pl.id end\n"
        "        end\n"
        "        if bestPl then res.plane = bestPl end\n"
        "    end\n"
        "\n"
        "    -- 9. Match Theme Emotes / Dances (up to 6)\n"
        "    local scoredEm = {}\n"
        "    for _, em in ipairs(idx.emotes) do\n"
        "        if not seenEm[em.id] then\n"
        "            local sc = scoreThemeMatch(em.nm, em.desc, phrases, tokens, em.q or 0)\n"
        "            if sc >= 60 then\n"
        "                scoredEm[#scoredEm + 1] = { id = em.id, sc = sc }\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    table.sort(scoredEm, function(a, b) return a.sc > b.sc end)\n"
        "    for i = 1, math.min(#scoredEm, 6) do\n"
        "        addEmote(scoredEm[i].id)\n"
        "    end\n"
        "    if #directEmotes > 0 then res.emotes = directEmotes end\n"
        "\n"
        "    -- 10. Match Companion Headpiece / Cover for non-X-Suit Sets (strict score >= 95 so it only equips exact matching Cover!)\n"
        "    local isXSuitNm = string.find(string.lower(nm), \"x%-suit\", 1, false) ~= nil\n"
        "    if not res.head and not isXSuitNm and (#phrases > 0 or #tokens > 0) then\n"
        "        local bestSc, bestH = 0, nil\n"
        "        for _, hp in ipairs(idx.headpieces or {}) do\n"
        "            local sc = scoreThemeMatch(hp.nm, nil, phrases, tokens, hp.q or 0)\n"
        "            if sc >= 95 and sc > bestSc then bestSc, bestH = sc, hp end\n"
        "        end\n"
        "        if bestH then res.head = bestH end\n"
        "    end\n"
        "\n"
        "    _dynamicSigCache[displayResID] = next(res) and res or false\n"
        "    return next(res) and res or nil\n"
        "end\n"
        "\n"
        "local _seedByNormName = nil\n"
        "local function normalizeSuitSeedName(s)\n"
        "    if type(s) ~= \"string\" then return \"\" end\n"
        "    local r = string.lower(s)\n"
        "    r = string.gsub(r, \"%s*%(%s*%d+%-star%s*%)\", \"\")\n"
        "    r = string.gsub(r, \"%s*%(%s*lv%.?%s*%d+%s*%)\", \"\")\n"
        "    r = string.gsub(r, \"^%s+\", \"\")\n"
        "    r = string.gsub(r, \"%s+$\", \"\")\n"
        "    return r\n"
        "end\n"
        "\n"
        "local function resolveSeedSignature(displayResID, cfg)\n"
        "    local direct = XSUIT_SIGNATURE_WEAPONS[displayResID]\n"
        "    if direct then return direct end\n"
        "    if not (cfg and CDataTable and CDataTable.GetTableData) then return nil end\n"
        "    if not _seedByNormName then\n"
        "        _seedByNormName = {}\n"
        "        for k, v in pairs(XSUIT_SIGNATURE_WEAPONS) do\n"
        "            local okK, kc = pcall(CDataTable.GetTableData, \"Item\", k)\n"
        "            if okK and kc then\n"
        "                local kn = normalizeSuitSeedName(tostring(kc.ItemName or kc.itemName or \"\"))\n"
        "                if kn ~= \"\" and not _seedByNormName[kn] then\n"
        "                    _seedByNormName[kn] = v\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    local nm = normalizeSuitSeedName(tostring(cfg.ItemName or cfg.itemName or \"\"))\n"
        "    if nm ~= \"\" then return _seedByNormName[nm] end\n"
        "    return nil\n"
        "end\n"
        "\n"
        "local function applyLobbyCloth(insID, resID, isUserSelect)\n"
        "    insID, resID = tonumber(insID), tonumber(resID)\n"
        "    if not resID then return end\n"
        "    if (not insID or insID <= 0) and injectedByRes[resID] then\n"
        "        insID = tonumber(injectedByRes[resID])\n"
        "    end\n"
        "    ensureOdPak(resID)\n"
        "    if isEmoteRes(resID) then\n"
        "        if isUserSelect then pcall(playLobbyEmoteLocal, resID) end\n"
        "        return\n"
        "    end\n"
        "\n"
        "    local cfg = itemCfg(resID)\n"
        "    local itemSt = subType(cfg) or ST_TOP\n"
        "    -- Keep exact 7-Star Max X-Suit resID (never let GetItemShowID downgrade to 1-Star!)\n"
        "    local displayResID = resID\n"
        "\n"
        "    -- Record selected cosmetics for In-Match, Lobby, Post-Match & Restart persistence\n"
        "    local isVehicleRes = isVehicleId(resID)\n"
        "    local isSuitItem = (itemSt == ST_TOP or isFullSuitRes(displayResID, nil) or XSUIT_SIGNATURE_WEAPONS[displayResID] ~= nil)\n"
        "    if isVehicleRes then\n"
        "        _G.MirStarVehicleSkinsBySubType = _G.MirStarVehicleSkinsBySubType or {}\n"
        "        _G.MirStarVehicleSkinsByGroup = _G.MirStarVehicleSkinsByGroup or {}\n"
        "        if itemSt > 0 then _G.MirStarVehicleSkinsBySubType[itemSt] = displayResID end\n"
        "        local vgrp = vehGroupForId(displayResID)\n"
        "        if vgrp > 0 then _G.MirStarVehicleSkinsByGroup[vgrp] = displayResID end\n"
        "        _G.MirStarVehicleRes = displayResID\n"
        "        pcall(function() if DataMgr and insID and insID > 0 then DataMgr.vst_skin = insID end end)\n"
        "        if isUserSelect and _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "        pcall(function() if _G.RefreshLobbyVehicleSkin then _G.RefreshLobbyVehicleSkin() end end)\n"
        "        if _G.MirStarWatchOdPak then\n"
        "            _G.MirStarWatchOdPak(displayResID, function()\n"
        "                if _G.RefreshLobbyVehicleSkin then pcall(_G.RefreshLobbyVehicleSkin) end\n"
        "            end)\n"
        "        end\n"
        "        if insID and insID > 0 then ensureRoleWearAndFashionBag(insID, itemSt) end\n"
        "        return\n"
        "    elseif _G.MirStarBagMap and _G.MirStarBagMap[resID] then\n"
        "        _G.BagSkin = _G.MirStarBagMap[resID]\n"
        "        _G.MirStarMatchSkins.bag = resID\n"
        "    elseif resID >= 1501001000 and resID < 1501004000 then\n"
        "        local sfx = resID % 1000\n"
        "        _G.BagSkin = {[1]=1501001000+sfx, [2]=1501002000+sfx, [3]=1501003000+sfx}\n"
        "        _G.MirStarMatchSkins.bag = displayResID\n"
        "    elseif itemSt == ST_BAG or itemSt == 501 or (resID >= 1501000000 and resID < 1501001000) then\n"
        "        _G.MirStarMatchSkins.bag = displayResID\n"
        "        _G.BagSkin = {[1]=displayResID, [2]=displayResID, [3]=displayResID}\n"
        "    elseif _G.MirStarHelmetMap and _G.MirStarHelmetMap[resID] then\n"
        "        _G.HelmetSkin = _G.MirStarHelmetMap[resID]\n"
        "        _G.MirStarMatchSkins.helmet = resID\n"
        "    elseif resID >= 1502001000 and resID < 1502004000 then\n"
        "        local sfx = resID % 1000\n"
        "        _G.HelmetSkin = {[1]=1502001000+sfx, [2]=1502002000+sfx, [3]=1502003000+sfx}\n"
        "        _G.MirStarMatchSkins.helmet = displayResID\n"
        "    elseif itemSt == ST_HELMET or itemSt == 502 or (resID >= 1502000000 and resID < 1502001000) then\n"
        "        _G.MirStarMatchSkins.helmet = displayResID\n"
        "        _G.HelmetSkin = {[1]=displayResID, [2]=displayResID, [3]=displayResID}\n"
        "    elseif itemSt == ST_PARA or (resID >= 703000 and resID < 704000) then\n"
        "        _G.ParachuteSkin = displayResID\n"
        "        _G.MirStarMatchSkins.parachute = displayResID\n"
        "    elseif (resID >= 1801000 and resID < 1802000) or resID == 180121001 or itemSt == 801 then\n"
        "        _G.MirStarMatchSkins.plane = displayResID\n"
        "    elseif (resID >= 4151000 and resID < 4153000) or (resID >= 602128 and resID <= 602250) or (resID >= 4531000 and resID < 4542000) or (resID >= 602110000 and resID < 602120000) then\n"
        "        local enhGlide = resolveEnhancedGlider(displayResID)\n"
        "        _G.MirStarMatchSkins.glide = enhGlide\n"
        "        ensureOdPak(enhGlide)\n"
        "        if isUserSelect and _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "    elseif HEADGEAR_ST[itemSt] and not isSuitItem then\n"
        "        _G.MirStarHeadID = displayResID\n"
        "    elseif isSuitItem then\n"
        "        local prevHead = tonumber(_G.MirStarHeadID) or 0\n"
        "        if isUserSelect then\n"
        "            if prevHead > 0 then\n"
        "                unequipLobbyVisualRes(prevHead, ST_HAT)\n"
        "                unequipLobbyVisualRes(prevHead, ST_MASK)\n"
        "            end\n"
        "            removeRoleWearBySubTypes(HEADGEAR_ST, insID)\n"
        "            clearFashionBagSlots(HEADGEAR_ST)\n"
        "            _G.MirStarHeadID = 0\n"
        "        end\n"
        "        _G.MirStarSuitID = displayResID\n"
        "        if insID and insID > 0 then _G.MirStarSuitInsID = insID end\n"
        "        _G.SuitSkin = displayResID\n"
        "        -- Auto-equip COMPLETE Matching Set (Weapon + Throwables + Backpack Lv1..3 + Helmet Lv1..3 + Parachute + Enhanced Glider + Plane + Emotes + Matching Cover!)\n"
        "        local matchedHead = nil\n"
        "        if isUserSelect then\n"
        "            local seed = resolveSeedSignature(displayResID, cfg)\n"
        "            local sig = findDynamicFullSet(displayResID, cfg, seed)\n"
        "            if sig then\n"
        "                if sig.head and sig.head.id then\n"
        "                    matchedHead = sig.head\n"
        "                    _G.MirStarHeadID = sig.head.id\n"
        "                    ensureOdPak(sig.head.id)\n"
        "                end\n"
        "                if sig.bag and sig.bag.id then\n"
        "                    _G.BagSkin = {[1]=sig.bag.lv1, [2]=sig.bag.lv2, [3]=sig.bag.lv3}\n"
        "                    _G.MirStarMatchSkins.bag = sig.bag.id\n"
        "                    ensureOdPak(sig.bag.lv1); ensureOdPak(sig.bag.lv2); ensureOdPak(sig.bag.lv3)\n"
        "                    local bagIns = tonumber(injectedByRes[sig.bag.id]) or tonumber(injectedByRes[sig.bag.lv3]) or tonumber(injectedByRes[sig.bag.lv1])\n"
        "                    if bagIns and bagIns > 0 then ensureRoleWearAndFashionBag(bagIns, ST_BAG) end\n"
        "                    -- Show matching backpack visually in Lobby too!\n"
        "                    pcall(function()\n"
        "                        local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "                        if av then\n"
        "                            if av.AddToWearInfo and bagIns and bagIns > 0 then av:AddToWearInfo(ST_BAG, bagIns, sig.bag.id, 0, 0) end\n"
        "                            if av.AvatarChange then av:AvatarChange(sig.bag.id, true, 0, 0) end\n"
        "                        end\n"
        "                        local TAM = require(\"client.logic.avatar.logic_team_avatar_manager\")\n"
        "                        local uid = tostring(DataMgr and DataMgr.roleData and DataMgr.roleData.uid or \"\")\n"
        "                        if uid ~= \"\" and TAM and TAM.PutonEquipment then TAM.PutonEquipment(uid, sig.bag.id, nil, true) end\n"
        "                    end)\n"
        "                end\n"
        "                if sig.helmet and sig.helmet.id then\n"
        "                    _G.HelmetSkin = {[1]=sig.helmet.lv1, [2]=sig.helmet.lv2, [3]=sig.helmet.lv3}\n"
        "                    _G.MirStarMatchSkins.helmet = sig.helmet.id\n"
        "                    ensureOdPak(sig.helmet.lv1); ensureOdPak(sig.helmet.lv2); ensureOdPak(sig.helmet.lv3)\n"
        "                    local hIns = tonumber(injectedByRes[sig.helmet.id]) or tonumber(injectedByRes[sig.helmet.lv3]) or tonumber(injectedByRes[sig.helmet.lv1])\n"
        "                    if hIns and hIns > 0 then ensureRoleWearAndFashionBag(hIns, ST_HELMET) end\n"
        "                end\n"
        "                if sig.glide and sig.glide > 0 then\n"
        "                    local enhG = resolveEnhancedGlider(sig.glide)\n"
        "                    _G.MirStarMatchSkins.glide = enhG\n"
        "                    ensureOdPak(enhG)\n"
        "                end\n"
        "                if sig.plane and sig.plane > 0 then\n"
        "                    _G.MirStarMatchSkins.plane = sig.plane\n"
        "                    ensureOdPak(sig.plane)\n"
        "                end\n"
        "                if sig.para and sig.para > 0 then\n"
        "                    _G.MirStarMatchSkins.parachute = sig.para\n"
        "                    _G.ParachuteSkin = sig.para\n"
        "                    ensureOdPak(sig.para)\n"
        "                    local pIns = tonumber(injectedByRes[sig.para])\n"
        "                    if pIns and pIns > 0 then ensureRoleWearAndFashionBag(pIns, ST_PARA) end\n"
        "                end\n"
        "                if type(sig.throwables) == \"table\" and _G.MirStarRegisterAndEquipGun then\n"
        "                    for twid, tsid in pairs(sig.throwables) do\n"
        "                        pcall(_G.MirStarRegisterAndEquipGun, twid, tsid, false)\n"
        "                    end\n"
        "                end\n"
        "                if type(sig.emotes) == \"table\" and #sig.emotes > 0 then\n"
        "                    pcall(equipThemeEmotesAuto, sig.emotes)\n"
        "                end\n"
        "                if _G.MirStarRegisterAndEquipGun then\n"
        "                    if sig.wid2 and sig.sid2 then\n"
        "                        pcall(_G.MirStarRegisterAndEquipGun, sig.wid2, sig.sid2, false)\n"
        "                    end\n"
        "                    if sig.wid and sig.sid then\n"
        "                        pcall(_G.MirStarRegisterAndEquipGun, sig.wid, sig.sid, true)\n"
        "                        pcall(function()\n"
        "                            local t = require(\"common.time_ticker\")\n"
        "                            if t and t.AddTimerOnce then\n"
        "                                t.AddTimerOnce(0.35, function()\n"
        "                                    if tonumber(_G.MirStarLobbyMainWeaponID) == sig.wid and _G.MirStarForceLobbyGunMesh then\n"
        "                                        pcall(_G.MirStarForceLobbyGunMesh, sig.wid, sig.sid)\n"
        "                                    end\n"
        "                                end)\n"
        "                            end\n"
        "                        end)\n"
        "                    end\n"
        "                end\n"
        "                if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if isUserSelect and _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "    if insID and insID > 0 then ensureRoleWearAndFashionBag(insID, itemSt) end\n"
        "\n"
        "    local function pushAvatarMesh()\n"
        "        pcall(function()\n"
        "            local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "            if not av then return end\n"
        "            if av.AddToWearInfo and itemSt > 0 and insID and insID > 0 then\n"
        "                av:AddToWearInfo(itemSt, insID, displayResID, 0, 0)\n"
        "            end\n"
        "            if av.AvatarChange then av:AvatarChange(displayResID, true, 0, 0) end\n"
        "        end)\n"
        "        pcall(function()\n"
        "            local TAM = require(\"client.logic.avatar.logic_team_avatar_manager\")\n"
        "            local uid = tostring(DataMgr and DataMgr.roleData and DataMgr.roleData.uid or \"\")\n"
        "            if uid ~= \"\" and TAM and TAM.PutonEquipment then\n"
        "                TAM.PutonEquipment(uid, displayResID, nil, true)\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "    pushAvatarMesh()\n"
        "    -- If this suit has an exact matching Cover/Headpiece, apply it cleanly right after the suit!\n"
        "    if isSuitItem then\n"
        "        local hRes = tonumber(_G.MirStarHeadID) or 0\n"
        "        if hRes > 0 then\n"
        "            local hCfg = itemCfg(hRes)\n"
        "            local hSt = subType(hCfg) or ST_HAT\n"
        "            local hIns = tonumber(injectedByRes[hRes]) or 0\n"
        "            ensureOdPak(hRes)\n"
        "            if hIns > 0 then ensureRoleWearAndFashionBag(hIns, hSt) end\n"
        "            local function pushHeadMesh()\n"
        "                pcall(function()\n"
        "                    local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "                    if av then\n"
        "                        if av.AddToWearInfo and hIns > 0 then av:AddToWearInfo(hSt, hIns, hRes, 0, 0) end\n"
        "                        if av.AvatarChange then av:AvatarChange(hRes, true, 0, 0) end\n"
        "                    end\n"
        "                end)\n"
        "                pcall(function()\n"
        "                    local TAM = require(\"client.logic.avatar.logic_team_avatar_manager\")\n"
        "                    local uid = tostring(DataMgr and DataMgr.roleData and DataMgr.roleData.uid or \"\")\n"
        "                    if uid ~= \"\" and TAM and TAM.PutonEquipment then TAM.PutonEquipment(uid, hRes, nil, true) end\n"
        "                end)\n"
        "            end\n"
        "            pushHeadMesh()\n"
        "            if _G.MirStarWatchOdPak then\n"
        "                _G.MirStarWatchOdPak(hRes, function()\n"
        "                    if tonumber(_G.MirStarHeadID) == hRes then pushHeadMesh() end\n"
        "                end)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    if _G.MirStarWatchOdPak then\n"
        "        _G.MirStarWatchOdPak(displayResID, function()\n"
        "            if (not isSuitItem) or tonumber(_G.MirStarSuitID) == displayResID then\n"
        "                pushAvatarMesh()\n"
        "            end\n"
        "        end)\n"
        "    end\n"
        "end\n"
        "\n"
        "_G.MirStarReapplyLobbySuit = function()\n"
        "    local sid = tonumber(_G.MirStarSuitID or _G.SuitSkin) or 0\n"
        "    if sid <= 0 then return end\n"
        "    local ins = tonumber(_G.MirStarSuitInsID) or tonumber(injectedByRes[sid]) or 0\n"
        "    if ins > 0 then _G.MirStarSuitInsID = ins end\n"
        "    pcall(applyLobbyCloth, ins, sid, false)\n"
        "end\n"
        "\n"
        "_G.MirStarRestoreLobbyAll = function()\n"
        "    if GameStatus and GameStatus.IsInLobbyOrMainCity then\n"
        "        local ok, inLobby = pcall(GameStatus.IsInLobbyOrMainCity)\n"
        "        if ok and not inLobby then return end\n"
        "    end\n"
        "    if _G.MirStarLoadPrefs then pcall(_G.MirStarLoadPrefs) end\n"
        "    if _G.MirStarReapplyLobbySuit then pcall(_G.MirStarReapplyLobbySuit) end\n"
        "    if _G.MirStarReapplyLobbyEquipped then pcall(_G.MirStarReapplyLobbyEquipped) end\n"
        "    if _G.RefreshLobbyVehicleSkin then pcall(_G.RefreshLobbyVehicleSkin) end\n"
        "    if _G.MirStarRestoreLobbyEmotes then pcall(_G.MirStarRestoreLobbyEmotes) end\n"
        "    -- Restore saved backpack visually in Lobby if selected\n"
        "    pcall(function()\n"
        "        local bRes = tonumber(_G.MirStarMatchSkins and _G.MirStarMatchSkins.bag) or 0\n"
        "        if bRes > 0 then\n"
        "            local bIns = tonumber(injectedByRes[bRes]) or 0\n"
        "            if bIns > 0 then ensureRoleWearAndFashionBag(bIns, ST_BAG) end\n"
        "            local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "            if av and av.AvatarChange then av:AvatarChange(bRes, true, 0, 0) end\n"
        "        end\n"
        "    end)\n"
        "end\n"
        "\n"
        "local function putOnInjected(insID, extra)\n"
        "    insID = tonumber(insID)\n"
        "    if not isInjectedIns(insID) then return false end\n"
        "    local resID = injected[insID]\n"
        "    local depotData\n"
        "    pcall(function()\n"
        "        local wd = require(\"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "        depotData = wd:GetHallDepotItemDataByInsID(insID)\n"
        "    end)\n"
        "    local isVehicleRes = isVehicleId(resID)\n"
        "    local itemSt = subType(itemCfg(resID)) or ST_TOP\n"
        "    local kind = (not isVehicleRes and not isEmoteRes(resID)) and (getClothKind(resID, depotData) or (itemSt == ST_TOP and \"full_suit\" or nil)) or nil\n"
        "    local clearMap = kind and subTypesToClearForKind(kind) or nil\n"
        "    local oldIns, oldRes = findWornInsBySubType(itemSt, insID)\n"
        "    local olditem\n"
        "    if oldIns and oldIns ~= insID then\n"
        "        olditem = { res_id = oldRes or injected[oldIns], count = 1, instid = oldIns }\n"
        "    end\n"
        "    -- Clear conflicting slots BEFORE on_depot_put_on_rsp so we NEVER delete the newly equipped insID!\n"
        "    if clearMap then\n"
        "        removeRoleWearBySubTypes(clearMap, insID)\n"
        "        clearFashionBagSlots(clearMap)\n"
        "    end\n"
        "    local item = itemForIns(insID)\n"
        "    pcall(function()\n"
        "        local WRH = require(\"client.network.Protocol.WardRobeHandler\")\n"
        "        if WRH and WRH.on_depot_put_on_rsp then\n"
        "            WRH.on_depot_put_on_rsp(\"ok\", item, olditem, 1, insID, oldIns or 0, extra)\n"
        "        end\n"
        "    end)\n"
        "    applyLobbyCloth(insID, resID, true)\n"
        "    return true\n"
        "end\n"
        "\n"
        "pcall(function()\n"
        "    local function patchGates(mod, tag)\n"
        "        if not mod or _G[tag] then return end\n"
        "        _G[tag] = true\n"
        "        if mod.GetWardrobeInsIdByResId then\n"
        "            local orig = mod.GetWardrobeInsIdByResId\n"
        "            mod.GetWardrobeInsIdByResId = function(self, resID)\n"
        "                resID = tonumber(resID)\n"
        "                if isInjectedRes(resID) then return injectedByRes[resID] end\n"
        "                return orig(self, resID)\n"
        "            end\n"
        "        end\n"
        "        if mod.GetHallDepotItemDataByInsID then\n"
        "            local orig = mod.GetHallDepotItemDataByInsID\n"
        "            mod.GetHallDepotItemDataByInsID = function(self, insID)\n"
        "                local r = orig(self, insID)\n"
        "                if not r and isInjectedIns(insID) then\n"
        "                    return itemForIns(insID)\n"
        "                end\n"
        "                return r\n"
        "            end\n"
        "        end\n"
        "        if mod.GetValidHallDepotItemDataByInsID then\n"
        "            local orig = mod.GetValidHallDepotItemDataByInsID\n"
        "            mod.GetValidHallDepotItemDataByInsID = function(self, insID)\n"
        "                local r = orig(self, insID)\n"
        "                if not r and isInjectedIns(insID) then\n"
        "                    return itemForIns(insID)\n"
        "                end\n"
        "                return r\n"
        "            end\n"
        "        end\n"
        "        if mod.GetItemIDByInsID then\n"
        "            local orig = mod.GetItemIDByInsID\n"
        "            mod.GetItemIDByInsID = function(self, insID)\n"
        "                insID = tonumber(insID)\n"
        "                if isInjectedIns(insID) then return injected[insID] end\n"
        "                return orig(self, insID)\n"
        "            end\n"
        "        end\n"
        "        for _, mname in ipairs({\"HasItem\", \"HasValidItem\", \"CheckHasPermanentItem\"}) do\n"
        "            if mod[mname] then\n"
        "                local orig = mod[mname]\n"
        "                mod[mname] = function(self, id, ...)\n"
        "                    local n = tonumber(id)\n"
        "                    if isInjectedRes(n) or isInjectedIns(n) then return true end\n"
        "                    return orig(self, id, ...)\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "        if mod.IsCanUse then\n"
        "            local orig = mod.IsCanUse\n"
        "            mod.IsCanUse = function(self, resID)\n"
        "                if isInjectedRes(resID) then return true end\n"
        "                return orig(self, resID)\n"
        "            end\n"
        "        end\n"
        "        if mod.IsCharacterUse then\n"
        "            local orig = mod.IsCharacterUse\n"
        "            mod.IsCharacterUse = function(self, resID)\n"
        "                if isInjectedRes(resID) then return true end\n"
        "                return orig(self, resID)\n"
        "            end\n"
        "        end\n"
        "        if mod.IsItemIsolated then\n"
        "            local orig = mod.IsItemIsolated\n"
        "            mod.IsItemIsolated = function(self, resID)\n"
        "                if isInjectedRes(resID) then return false end\n"
        "                return orig(self, resID)\n"
        "            end\n"
        "        end\n"
        "        if mod.IsValidCurrentPageItem and not _G.__MirStarLitePageFilter then\n"
        "            _G.__MirStarLitePageFilter = true\n"
        "            local origPage = mod.IsValidCurrentPageItem\n"
        "            mod.IsValidCurrentPageItem = function(self, mainTab, subTab, v, t)\n"
        "                if v and isInjectedRes(v.resID) then\n"
        "                    if v.expireTS == 0 or not t or t < v.expireTS then\n"
        "                        if mainTab == 1 then\n"
        "                            local st = v.itemSubType or cachedSubType(v.resID)\n"
        "                            if st == ST_TOP then\n"
        "                                local full = isFullSuitRes(v.resID, v)\n"
        "                                if subTab == WARDROBE_TAB_SUIT and full then return true end\n"
        "                                if subTab == WARDROBE_TAB_CLOTHES and not full then return true end\n"
        "                            end\n"
        "                            if v.subTabType == subTab then return true end\n"
        "                        elseif (v.mainTabType == mainTab and (v.subTabType == subTab or (isEmoteRes(v.resID) and (not subTab or subTab == 0)))) or ((isVehicleId(v.resID) or isEmoteRes(v.resID)) and (not v.mainTabType or v.mainTabType == mainTab) and (v.subTabType == subTab or (isEmoteRes(v.resID) and (not subTab or subTab == 0)))) then\n"
        "                            return true\n"
        "                        end\n"
        "                    end\n"
        "                end\n"
        "                return origPage(self, mainTab, subTab, v, t)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    local okNew, wl = pcall(require, \"client.slua.logic.wardrobe.logic_wardrobe_new\")\n"
        "    if okNew then\n"
        "        patchGates(wl, \"__MirStarLiteGateNew\")\n"
        "        if wl.wardrobe_puton_req and not _G.__MirStarLiteWardrobePutOn then\n"
        "            _G.__MirStarLiteWardrobePutOn = true\n"
        "            local origPut = wl.wardrobe_puton_req\n"
        "            wl.wardrobe_puton_req = function(self, insID, extra)\n"
        "                if putOnInjected(insID, extra) then return end\n"
        "                return origPut(self, insID, extra)\n"
        "            end\n"
        "        end\n"
        "        if wl.Enter and not _G.__MirStarLiteWardrobeEnter then\n"
        "            _G.__MirStarLiteWardrobeEnter = true\n"
        "            local origEnter = wl.Enter\n"
        "            wl.Enter = function(self, ...)\n"
        "                if _G.MirStarEnsureLiteDepot then pcall(_G.MirStarEnsureLiteDepot) end\n"
        "                return origEnter(self, ...)\n"
        "            end\n"
        "        end\n"
        "        -- Prevent closing Inventory (Leave) from resetting injected Lobby outfit!\n"
        "        if wl.Leave and not _G.__MirStarLiteWardrobeLeave then\n"
        "            _G.__MirStarLiteWardrobeLeave = true\n"
        "            local origLeave = wl.Leave\n"
        "            wl.Leave = function(self, ...)\n"
        "                local r = origLeave(self, ...)\n"
        "                if _G.MirStarRestoreLobbyAll then\n"
        "                    pcall(_G.MirStarRestoreLobbyAll)\n"
        "                    pcall(function()\n"
        "                        local t = require(\"common.time_ticker\")\n"
        "                        if t and t.AddTimerOnce then\n"
        "                            t.AddTimerOnce(0.18, _G.MirStarRestoreLobbyAll)\n"
        "                            t.AddTimerOnce(0.55, _G.MirStarRestoreLobbyAll)\n"
        "                        end\n"
        "                    end)\n"
        "                end\n"
        "                return r\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    local okWd, wd = pcall(require, \"client.slua.logic.wardrobe.wardrobe_data\")\n"
        "    if okWd then\n"
        "        patchGates(wd, \"__MirStarLiteGateWd\")\n"
        "        if wd and wd.GetArrayHallDepotItemInfo and not _G.__MirStarLiteWdArr then\n"
        "            _G.__MirStarLiteWdArr = true\n"
        "            local origArr = wd.GetArrayHallDepotItemInfo\n"
        "            wd.GetArrayHallDepotItemInfo = function(self, ...)\n"
        "                if _G.MirStarEnsureLiteDepot then pcall(_G.MirStarEnsureLiteDepot) end\n"
        "                return origArr(self, ...)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    pcall(function()\n"
        "        local av = require(\"client.slua.logic.wardrobe.logic_wardrobe_avatar\")\n"
        "        if av and av.RecoverAvatar and not _G.__MirStarLiteRecoverAvatar then\n"
        "            _G.__MirStarLiteRecoverAvatar = true\n"
        "            local origRec = av.RecoverAvatar\n"
        "            av.RecoverAvatar = function(self, ...)\n"
        "                local r = origRec(self, ...)\n"
        "                if _G.MirStarReapplyLobbySuit then pcall(_G.MirStarReapplyLobbySuit) end\n"
        "                return r\n"
        "            end\n"
        "        end\n"
        "    end)\n"
        "end)\n"
        "\n"
        "pcall(function()\n"
        "    local WRH = require(\"client.network.Protocol.WardRobeHandler\")\n"
        "    if WRH and WRH.send_depot_put_on_req and not _G.__MirStarLitePutOnHook2 then\n"
        "        _G.__MirStarLitePutOnHook2 = true\n"
        "        local orig = WRH.send_depot_put_on_req\n"
        "        WRH.send_depot_put_on_req = function(insID, extra)\n"
        "            if putOnInjected(insID, extra) then return end\n"
        "            return orig(insID, extra)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_depot_batch_put_on_req and not _G.__MirStarLiteBatchPutOnHook2 then\n"
        "        _G.__MirStarLiteBatchPutOnHook2 = true\n"
        "        local origBatch = WRH.send_depot_batch_put_on_req\n"
        "        WRH.send_depot_batch_put_on_req = function(instidList, puOnExtra)\n"
        "            local passthrough = {}\n"
        "            if instidList then\n"
        "                for _, insID in ipairs(instidList) do\n"
        "                    insID = tonumber(insID)\n"
        "                    if isInjectedIns(insID) then\n"
        "                        putOnInjected(insID, puOnExtra)\n"
        "                    elseif insID then\n"
        "                        passthrough[#passthrough + 1] = insID\n"
        "                    end\n"
        "                end\n"
        "            end\n"
        "            if #passthrough > 0 then return origBatch(passthrough, puOnExtra) end\n"
        "            return\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_depot_put_down_req and not _G.__MirStarLitePutDownHook2 then\n"
        "        _G.__MirStarLitePutDownHook2 = true\n"
        "        local origDown = WRH.send_depot_put_down_req\n"
        "        WRH.send_depot_put_down_req = function(insID)\n"
        "            insID = tonumber(insID)\n"
        "            if isInjectedIns(insID) and WRH.on_depot_put_down_rsp then\n"
        "                if insID == _G.MirStarSuitInsID then\n"
        "                    _G.MirStarSuitID = nil\n"
        "                    _G.MirStarSuitInsID = nil\n"
        "                    _G.SuitSkin = nil\n"
        "                    if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "                end\n"
        "                WRH.on_depot_put_down_rsp(\"ok\", itemForIns(insID), insID)\n"
        "                return\n"
        "            end\n"
        "            return origDown(insID)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_shared_backpack_put_on_req and not _G.__MirStarLiteSharedPutOnHook2 then\n"
        "        _G.__MirStarLiteSharedPutOnHook2 = true\n"
        "        local origShared = WRH.send_shared_backpack_put_on_req\n"
        "        WRH.send_shared_backpack_put_on_req = function(insID)\n"
        "            insID = tonumber(insID)\n"
        "            if isInjectedIns(insID) then\n"
        "                if WRH.on_shared_backpack_put_on_rsp then\n"
        "                    pcall(function() WRH.on_shared_backpack_put_on_rsp(\"ok\") end)\n"
        "                end\n"
        "                return\n"
        "            end\n"
        "            return origShared(insID)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_equip_motion_req and not _G.__MirStarLiteEquipMotionHook then\n"
        "        _G.__MirStarLiteEquipMotionHook = true\n"
        "        local origEquipMotion = WRH.send_equip_motion_req\n"
        "        WRH.send_equip_motion_req = function(instid, dst_slot)\n"
        "            local insID = tonumber(instid)\n"
        "            if insID and isInjectedIns(insID) then\n"
        "                equipEmoteToSlot(insID, injected[insID], dst_slot, true)\n"
        "                return\n"
        "            end\n"
        "            return origEquipMotion(instid, dst_slot)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_exchange_motion_req and not _G.__MirStarLiteExchangeMotionHook then\n"
        "        _G.__MirStarLiteExchangeMotionHook = true\n"
        "        local origExchangeMotion = WRH.send_exchange_motion_req\n"
        "        WRH.send_exchange_motion_req = function(src_slot, dst_slot)\n"
        "            local list = DataMgr and DataMgr.MotionSlotList\n"
        "            local srcIns = list and tonumber(list[src_slot]) or 0\n"
        "            local dstIns = list and tonumber(list[dst_slot]) or 0\n"
        "            if isInjectedIns(srcIns) or isInjectedIns(dstIns) then\n"
        "                syncMotionSlotFashionBag(src_slot, dstIns)\n"
        "                syncMotionSlotFashionBag(dst_slot, srcIns)\n"
        "                _G.MirStarMotionSlots = _G.MirStarMotionSlots or {}\n"
        "                local srcRes = isInjectedIns(srcIns) and injected[srcIns] or nil\n"
        "                local dstRes = isInjectedIns(dstIns) and injected[dstIns] or nil\n"
        "                _G.MirStarMotionSlots[tonumber(src_slot)] = dstRes\n"
        "                _G.MirStarMotionSlots[tonumber(dst_slot)] = srcRes\n"
        "                if WRH.on_exchange_motion_rsp then\n"
        "                    pcall(function() WRH.on_exchange_motion_rsp(\"ok\", src_slot, dst_slot) end)\n"
        "                end\n"
        "                postMotionSlotUpdate()\n"
        "                if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "                return\n"
        "            end\n"
        "            return origExchangeMotion(src_slot, dst_slot)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    if WRH and WRH.send_unequip_motion_req and not _G.__MirStarLiteUnequipMotionHook then\n"
        "        _G.__MirStarLiteUnequipMotionHook = true\n"
        "        local origUnequipMotion = WRH.send_unequip_motion_req\n"
        "        WRH.send_unequip_motion_req = function(instid, slot)\n"
        "            local list = DataMgr and DataMgr.MotionSlotList\n"
        "            local curIns = list and tonumber(list[slot]) or 0\n"
        "            if isInjectedIns(tonumber(instid)) or isInjectedIns(curIns) then\n"
        "                syncMotionSlotFashionBag(slot, 0)\n"
        "                if _G.MirStarMotionSlots and tonumber(slot) then\n"
        "                    _G.MirStarMotionSlots[tonumber(slot)] = nil\n"
        "                end\n"
        "                if WRH.on_unequip_motion_rsp then\n"
        "                    pcall(function() WRH.on_unequip_motion_rsp(\"ok\", instid, slot) end)\n"
        "                end\n"
        "                postMotionSlotUpdate()\n"
        "                if _G.MirStarSavePrefs then pcall(_G.MirStarSavePrefs) end\n"
        "                return\n"
        "            end\n"
        "            return origUnequipMotion(instid, slot)\n"
        "        end\n"
        "    end\n"
        "\n"
        "    for _, playFn in ipairs({\"send_play_motion_req\", \"send_lobby_play_emote_req\", \"send_play_emote_req\"}) do\n"
        "        if WRH and type(WRH[playFn]) == \"function\" and not WRH[\"_MirStarHook_\" .. playFn] then\n"
        "            WRH[\"_MirStarHook_\" .. playFn] = true\n"
        "            local origPlay = WRH[playFn]\n"
        "            WRH[playFn] = function(a1, a2, ...)\n"
        "                local n1 = tonumber(a1)\n"
        "                local n2 = tonumber(a2)\n"
        "                local res = (n1 and (injected[n1] or (isInjectedRes(n1) and isEmoteRes(n1) and n1)))\n"
        "                         or (n2 and (injected[n2] or (isInjectedRes(n2) and isEmoteRes(n2) and n2)))\n"
        "                if res then\n"
        "                    pcall(playLobbyEmoteLocal, res)\n"
        "                    return\n"
        "                end\n"
        "                return origPlay(a1, a2, ...)\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    if _G.MirStarInstallEmotePlaybackHooks then pcall(_G.MirStarInstallEmotePlaybackHooks) end\n"
        "end)\n"
        "end)\n"
        "\n"
        "\n"
        ;





static const char kMirStarZonePredictive[] = R"ZP(
-- MirStar standalone bootstrap for Safe Zone Predictive (no ATTC menu / enemy radar).
_G.AttcModConfig = _G.AttcModConfig or {}
_G.AttcModConfig.ZonePredictiveEnabled = _G.AttcModConfig.ZonePredictiveEnabled ~= false
_G.AttcModConfig.MapEnemyRadarEnabled = false
local function _AttcSafeImport(name)
    if type(import) ~= "function" then return nil end
    local ok, mod = pcall(import, name)
    if ok then return mod end
    return nil
end
local _MirStarRequireFailAt = {}
local _MirStarRequireClock = 0
local function _AttcNowClock()
    if os and type(os.clock) == "function" then
        local ok, c = pcall(os.clock)
        if ok and type(c) == "number" then return c end
    end
    _MirStarRequireClock = _MirStarRequireClock + 0.05
    return _MirStarRequireClock
end
local function _AttcSafeRequire(name)
    if not name then return nil end
    if package and type(package.loaded) == "table" then
        local cached = rawget(package.loaded, name)
        if cached ~= nil then return cached end
    end
    local now = _AttcNowClock()
    if _MirStarRequireFailAt[name] and now - _MirStarRequireFailAt[name] < 1.5 then return nil end
    local req = rawget(_G, "__ATTC_REAL_ORIG_REQUIRE") or require
    if type(req) ~= "function" then return nil end
    local ok, mod = pcall(req, name)
    if ok and mod ~= nil then _MirStarRequireFailAt[name] = nil; return mod end
    _MirStarRequireFailAt[name] = now
    return nil
end
_G._AttcSafeImport = _AttcSafeImport
_G._AttcSafeRequire = _AttcSafeRequire
_G._AttcNowClock = _AttcNowClock
_G.ATTC_IsMatchFullyLoadedAndReady = function(localPlayer)
    local lp = localPlayer or (_G.ATTC_ZoneMath and _G.ATTC_ZoneMath.GetLocalPlayer and _G.ATTC_ZoneMath.GetLocalPlayer())
    local valid = _G.__MirStarZoneValid
    if type(valid) ~= "function" or not valid(lp) then
        _G.__MirStarZoneLastPawn = nil
        _G.__MirStarZoneFirstSeen = nil
        return false
    end
    local now = _AttcNowClock()
    if _G.__MirStarZoneLastPawn ~= lp then
        _G.__MirStarZoneLastPawn = lp
        _G.__MirStarZoneFirstSeen = now
        return false
    end
    return (now - (_G.__MirStarZoneFirstSeen or now)) >= 2.5
end

-- ============================================================================
-- ATTC SAFE ZONE PREDICTIVE ENGINE (LUA 5.3 & PUBG MOBILE 4.6 TAM ENTEGRE - v12 KUSURSUZ)
-- Hem CircleMgr (Sunucu/Eğitim/Özel Oda) hem de GameState.WhiteCircle/SafetyZone (Online Klasik Maç)
-- üzerinden gelecekteki tüm güvenli alanları (TypeID 44) hesaplar ve harita açıldığında anında çizer!
-- ============================================================================
_G.AttcModConfig = _G.AttcModConfig or {}
if _G.AttcModConfig.ZonePredictiveEnabled == nil then _G.AttcModConfig.ZonePredictiveEnabled = true end
if _G.AttcModConfig.ZonePredictiveMode == nil then _G.AttcModConfig.ZonePredictiveMode = 1 end
if _G.AttcModConfig.ZonePredictiveAutoMap == nil then _G.AttcModConfig.ZonePredictiveAutoMap = true end
if _G.AttcModConfig.ZonePredictiveAutoPhase == nil then _G.AttcModConfig.ZonePredictiveAutoPhase = true end

local ATTC_ZoneMath = {}
_G.ATTC_ZoneMath = ATTC_ZoneMath
_G.ATTC_ATTC_ZoneMath = ATTC_ZoneMath

local ATTC_slua = rawget(_G, "slua")

local function ATTC_Valid(obj)
    if not obj then return false end
    local s = ATTC_slua or rawget(_G, "slua")
    if s and s.isValid then
        local ok, valid = pcall(s.isValid, obj)
        return ok and valid
    end
    return true
end
local ATTC_ZoneValid = ATTC_Valid
_G.__MirStarZoneValid = ATTC_Valid

local function ATTC_GetProp(obj, key)
    if not obj or not key then return nil end
    if type(obj) == "table" then
        local v = rawget(obj, key)
        if v ~= nil then return v end
    end
    local ok, val = pcall(function() return obj[key] end)
    if ok and val ~= nil then return val end
    return nil
end

_G.__MirStarZoneGetProp = ATTC_GetProp

-- Unreal FVector olusturucu (Lua 5.3 & SLua C++ %100 Uyumlu):
local _FVectorClass = rawget(_G, "FVector")
if not _FVectorClass and type(import) == "function" then
    pcall(function() _FVectorClass = import("FVector") end)
    if not _FVectorClass then pcall(function() _FVectorClass = import("/Script/CoreUObject.Vector") end) end
    if not _FVectorClass then pcall(function() _FVectorClass = import("Vector") end) end
end

local function MakeFVector(x, y, z)
    x = tonumber(x) or 0
    y = tonumber(y) or 0
    z = tonumber(z) or 0
    if _FVectorClass then
        local ok, v = pcall(_FVectorClass, x, y, z)
        if ok and v then return v end
    end
    if rawget(_G, "FVector") then
        local ok, v = pcall(_G.FVector, x, y, z)
        if ok and v then return v end
    end
    local s = ATTC_slua or rawget(_G, "slua")
    if s and s.Vector then
        local ok, v = pcall(s.Vector, x, y, z)
        if ok and v then return v end
    end
    return { X = x, Y = y, Z = z }
end

function ATTC_ZoneMath.GetFrontendHUD()
    local hud = rawget(_G, "slua_GameFrontendHUD")
    if ATTC_Valid(hud) then return hud end
    if type(_AttcSafeImport) == "function" then
        hud = _AttcSafeImport("game_frontend_hud")
        if ATTC_Valid(hud) then return hud end
    end
    if type(import) == "function" then
        local ok, m = pcall(import, "game_frontend_hud")
        if ok and ATTC_Valid(m) then return m end
    end
    if type(_AttcSafeRequire) == "function" then
        hud = _AttcSafeRequire("game_frontend_hud")
        if ATTC_Valid(hud) then return hud end
    end
    return nil
end

function ATTC_ZoneMath.GetWorldContext()
    local hud = ATTC_ZoneMath.GetFrontendHUD()
    if hud and hud.GetWorld then
        local ok, w = pcall(function() return hud:GetWorld() end)
        if ok and ATTC_Valid(w) then return w end
    end
    local s = ATTC_slua or rawget(_G, "slua")
    if s and type(s.getWorld) == "function" then
        local ok, w = pcall(s.getWorld)
        if ok and ATTC_Valid(w) then return w end
    end
    if ATTC_Valid(rawget(_G, "CGameWorld")) then
        return rawget(_G, "CGameWorld")
    end
    local GD = (package and package.loaded and package.loaded["GameLua.GameCore.Data.GameplayData"])
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.GameCore.Data.GameplayData"))
    if GD then
        if GD.GetPlayerCharacter then
            local okP, ch = pcall(GD.GetPlayerCharacter)
            if okP and ATTC_Valid(ch) then return ch end
        end
        if GD.GetPlayerController then
            local okC, pc = pcall(GD.GetPlayerController)
            if okC and ATTC_Valid(pc) then return pc end
        end
    end
    local ui_util = (package and package.loaded and package.loaded["client.common.ui_util"])
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("client.common.ui_util"))
    if ui_util and ui_util.GetGameInstance then
        local okG, gi = pcall(ui_util.GetGameInstance)
        if okG and ATTC_Valid(gi) then return gi end
    end
    return nil
end

function ATTC_ZoneMath.GetGameStateAndMode()
    local gs, gm = nil, nil
    pcall(function()
        local hud = ATTC_ZoneMath.GetFrontendHUD()
        if hud then
            if hud.GetGameState then
                local ok, s = pcall(function() return hud:GetGameState() end)
                if ok and ATTC_Valid(s) then gs = s end
            end
            if hud.GetGameMode then
                local ok, m = pcall(function() return hud:GetGameMode() end)
                if ok and ATTC_Valid(m) then gm = m end
            end
        end
    end)

    if not gs or not gm then
        pcall(function()
            local GD = (package and package.loaded and package.loaded["GameLua.GameCore.Data.GameplayData"])
                or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.GameCore.Data.GameplayData"))
            if GD then
                if not gs and GD.GetGameState then
                    local ok, s = pcall(GD.GetGameState)
                    if ok and ATTC_Valid(s) then gs = s end
                end
                if not gm and GD.GetGameMode then
                    local ok, m = pcall(GD.GetGameMode)
                    if ok and ATTC_Valid(m) then gm = m end
                end
            end
        end)
    end

    if not gs and ATTC_Valid(rawget(_G, "CGameState")) then gs = rawget(_G, "CGameState") end
    if not gm and ATTC_Valid(rawget(_G, "CGameMode")) then gm = rawget(_G, "CGameMode") end

    if not gs or not gm then
        pcall(function()
            local ugs = rawget(_G, "GameplayStatics") or (type(import) == "function" and import("GameplayStatics"))
            local ctx = ATTC_ZoneMath.GetWorldContext()
            if ugs and ctx then
                if not gs and ugs.GetGameState then
                    local ok, s = pcall(ugs.GetGameState, ctx)
                    if ok and ATTC_Valid(s) then gs = s end
                end
                if not gm and ugs.GetGameMode then
                    local ok, m = pcall(ugs.GetGameMode, ctx)
                    if ok and ATTC_Valid(m) then gm = m end
                end
            end
        end)
    end

    return gs, gm
end

function ATTC_ZoneMath.GetCircleMgr()
    local CircleMgr = nil
    local gs, gm = ATTC_ZoneMath.GetGameStateAndMode()

    local function checkActorForCircleMgr(actor, compClass)
        if not ATTC_Valid(actor) then return nil end
        local direct = ATTC_GetProp(actor, "CircleMgr") or ATTC_GetProp(actor, "CircleMgrComp") or ATTC_GetProp(actor, "CircleMgrComponent")
        if ATTC_Valid(direct) then return direct end
        if compClass then
            local gcbc = ATTC_GetProp(actor, "GetComponentByClass")
            if type(gcbc) == "function" then
                local ok, comp = pcall(gcbc, actor, compClass)
                if ok and ATTC_Valid(comp) then return comp end
            end
        end
        return nil
    end

    local CircleMgrClass = nil
    pcall(function()
        if type(import) == "function" then
            pcall(function() CircleMgrClass = import("/Script/ShadowTrackerExtra.CircleMgrComponent") end)
            if not CircleMgrClass then pcall(function() CircleMgrClass = import("CircleMgrComponent") end) end
        end
    end)

    CircleMgr = checkActorForCircleMgr(gm, CircleMgrClass) or checkActorForCircleMgr(gs, CircleMgrClass)
    if CircleMgr then return CircleMgr end

    -- EntireMapUI veya MiniMapUI uzerinde referans varsa yakala:
    pcall(function()
        for _, mName in ipairs({
            "GameLua.Mod.BaseMod.Client.Map.MapUI.EntireMapUI",
            "GameLua.Mod.EvoBase.Client.Map.MapUI.EntireMapUI",
            "GameLua.Mod.BaseMod.Client.Map.MapUI.MapUIBase",
        }) do
            local mTbl = package and package.loaded and rawget(package.loaded, mName)
            if type(mTbl) == "table" then
                local cm = rawget(mTbl, "CircleMgr") or (type(mTbl.__inner_impl) == "table" and rawget(mTbl.__inner_impl, "CircleMgr"))
                if ATTC_Valid(cm) then CircleMgr = cm; return end
            end
        end
    end)

    return CircleMgr
end

-- Oyundaki aktif Beyaz Alan (SafetyZone) ve Mavi Alan (PoisonCircle) bilgisini istemci GameState'inden okur:
function ATTC_ZoneMath.GetClientActiveCircles()
    local gs = ATTC_ZoneMath.GetGameStateAndMode()
    local whiteX, whiteY, whiteR = nil, nil, nil
    local blueX, blueY, blueR = nil, nil, nil
    local curPhase = 0

    local function readCircleVec(v)
        if not v then return nil, nil, nil end
        local x = tonumber(ATTC_GetProp(v, "X"))
        local y = tonumber(ATTC_GetProp(v, "Y"))
        local z = tonumber(ATTC_GetProp(v, "Z"))
        return x, y, z
    end

    if ATTC_Valid(gs) then
        pcall(function()
            local wave = tonumber(ATTC_GetProp(gs, "CurCircleWave") or ATTC_GetProp(gs, "CurrentCircleIndex") or ATTC_GetProp(gs, "CircleIndex"))
            if wave and wave >= 0 then curPhase = wave end

            -- 1) gs.WhiteCircle (FVector: X, Y = Merkez, Z = Yaricap)
            local wc = ATTC_GetProp(gs, "WhiteCircle") or ATTC_GetProp(gs, "NextWhiteCircle")
            if wc then
                local wx, wy, wz = readCircleVec(wc)
                if wx and wy and (wx ~= 0 or wy ~= 0) then
                    whiteX, whiteY = wx, wy
                    if wz and wz > 10 then whiteR = wz end
                end
            end

            -- 2) gs.SafetyZonePosition / SafetyZoneCenter + SafetyZoneRadius
            if not whiteX or not whiteR then
                local szPos = ATTC_GetProp(gs, "SafetyZonePosition") or ATTC_GetProp(gs, "SafetyZoneCenter")
                    or ATTC_GetProp(gs, "NextSafetyZonePosition") or ATTC_GetProp(gs, "WhiteCirclePosition")
                if szPos then
                    local sx, sy, sz = readCircleVec(szPos)
                    if sx and sy and (sx ~= 0 or sy ~= 0) then
                        whiteX = whiteX or sx
                        whiteY = whiteY or sy
                        if not whiteR and sz and sz > 100 then whiteR = sz end
                    end
                end
                local szRad = tonumber(ATTC_GetProp(gs, "SafetyZoneRadius") or ATTC_GetProp(gs, "NextSafetyZoneRadius") or ATTC_GetProp(gs, "WhiteCircleRadius"))
                if szRad and szRad > 10 then
                    whiteR = whiteR or szRad
                end
            end

            -- 3) gs:GetWhiteCircle() / gs:GetSafetyZonePosition() metodlari
            if not whiteX then
                local gwc = ATTC_GetProp(gs, "GetWhiteCircle") or ATTC_GetProp(gs, "GetCurrentWhiteCircle")
                if type(gwc) == "function" then
                    local okW, wv = pcall(gwc, gs)
                    if okW and wv then
                        local wx, wy, wz = readCircleVec(wv)
                        if wx and wy and (wx ~= 0 or wy ~= 0) then
                            whiteX, whiteY = wx, wy
                            if wz and wz > 10 then whiteR = whiteR or wz end
                        end
                    end
                end
            end

            -- 4) Mavi Alan (BlueCircle / PoisonCircle)
            local bc = ATTC_GetProp(gs, "BlueCircle")
            if bc then
                local bx, by, bz = readCircleVec(bc)
                if bx and by and (bx ~= 0 or by ~= 0) then
                    blueX, blueY = bx, by
                    if bz and bz > 10 then blueR = bz end
                end
            end
            if not blueX or not blueR then
                local pcPos = ATTC_GetProp(gs, "PoisonCirclePosition") or ATTC_GetProp(gs, "PoisonCircleCenter") or ATTC_GetProp(gs, "BlueCirclePosition")
                if pcPos then
                    local px, py, pz = readCircleVec(pcPos)
                    if px and py and (px ~= 0 or py ~= 0) then
                        blueX = blueX or px
                        blueY = blueY or py
                        if not blueR and pz and pz > 100 then blueR = pz end
                    end
                end
                local pcRad = tonumber(ATTC_GetProp(gs, "PoisonCircleRadius") or ATTC_GetProp(gs, "BlueCircleRadius"))
                if pcRad and pcRad > 10 then
                    blueR = blueR or pcRad
                end
            end
        end)
    end

    -- 5) EntireMapUI / MiniMapUI uzerinde saklanan son daire koordinatlari:
    if not whiteX or not whiteR then
        pcall(function()
            local uim = _G.UIManager or (package and package.loaded and rawget(package.loaded, "client.slua_ui_framework.manager"))
            if uim and uim.GetUI and uim.UI_Config_InGame and uim.UI_Config_InGame.EntireMapWindow then
                local okW, liveMap = pcall(uim.GetUI, uim.UI_Config_InGame.EntireMapWindow)
                local mapTbl = (okW and type(liveMap) == "table") and (liveMap.EntireMapUI or liveMap.__inner_impl or liveMap) or nil
                if type(mapTbl) == "table" then
                    local mwPos = ATTC_GetProp(mapTbl, "WhiteCirclePos") or ATTC_GetProp(mapTbl, "SafetyZonePos") or ATTC_GetProp(mapTbl, "WhiteCircle")
                    if mwPos then
                        local mx, my, mz = readCircleVec(mwPos)
                        if mx and my and (mx ~= 0 or my ~= 0) then
                            whiteX = whiteX or mx
                            whiteY = whiteY or my
                            if not whiteR and mz and mz > 10 then whiteR = mz end
                        end
                    end
                    local mwRad = tonumber(ATTC_GetProp(mapTbl, "WhiteCircleRadius") or ATTC_GetProp(mapTbl, "SafetyZoneRadius"))
                    if mwRad and mwRad > 10 then whiteR = whiteR or mwRad end
                end
            end
        end)
    end

    return whiteX, whiteY, whiteR, blueX, blueY, blueR, curPhase
end

function ATTC_ZoneMath.GetFutureWhiteCircles(modeOverride)
    local Results = {}
    local CircleMgr = ATTC_ZoneMath.GetCircleMgr()

    -- 1. YOL: CircleMgrComponent uzerinden tum fazlari (CurrentIndex + 1 .. TotalPhases - 1) hesapla ve oku
    if CircleMgr then
        pcall(function()
            local CurrentIndex = -1
            if CircleMgr.GetCurrentCircleIndex then
                local okIdx, idx = pcall(function() return CircleMgr:GetCurrentCircleIndex() end)
                if okIdx and idx ~= nil then CurrentIndex = tonumber(idx) or -1 end
            end

            local TotalPhases = 0
            if CircleMgr.CircleConfigs then
                local okN, N = pcall(function() return CircleMgr.CircleConfigs:Num() end)
                if okN and tonumber(N) and tonumber(N) > 0 then
                    TotalPhases = tonumber(N)
                end
            end
            if TotalPhases <= 0 then TotalPhases = 9 end

            local startPhase = math.max(0, CurrentIndex + 1)
            for Phase = startPhase, TotalPhases - 1 do
                pcall(function()
                    -- [STEALTH] Sunucu/Bileşen durumunu değiştiren PreCalculateCircle çağrılmaz (Sadece Salt-Okunur Okuma)
                    local W = CircleMgr.GetWhiteCircle and CircleMgr:GetWhiteCircle(Phase)
                    if W and tonumber(W.X) and tonumber(W.Y) and tonumber(W.Z) and tonumber(W.Z) > 0 then
                        Results[#Results + 1] = {
                            X = tonumber(W.X),
                            Y = tonumber(W.Y),
                            R = tonumber(W.Z),
                            Phase = Phase
                        }
                    end
                end)
            end

            if #Results == 0 then
                for Phase = 0, TotalPhases - 1 do
                    pcall(function()
                        -- [CRASH & STEALTH FIX] PreCalculateCircle çağrılmaz!
                        local W = CircleMgr.GetWhiteCircle and CircleMgr:GetWhiteCircle(Phase)
                        if W and tonumber(W.X) and tonumber(W.Y) and tonumber(W.Z) and tonumber(W.Z) > 0 then
                            Results[#Results + 1] = {
                                X = tonumber(W.X),
                                Y = tonumber(W.Y),
                                R = tonumber(W.Z),
                                Phase = Phase
                            }
                        end
                    end)
                end
            end

            if #Results == 0 and CircleMgr.GetCurrentWhiteCircle then
                pcall(function()
                    local curW = CircleMgr:GetCurrentWhiteCircle()
                    if curW and tonumber(curW.X) and tonumber(curW.Y) and tonumber(curW.Z) and tonumber(curW.Z) > 0 then
                        Results[#Results + 1] = {
                            X = tonumber(curW.X),
                            Y = tonumber(curW.Y),
                            R = tonumber(curW.Z),
                            Phase = math.max(0, CurrentIndex)
                        }
                    end
                end)
            end
        end)
    end

    -- 2. YOL: Istemci GameState.WhiteCircle / SafetyZonePosition + Gelecek Faz Tahmin Motoru
    -- (Online Klasik maclarda CircleMgr sunucu tarafinda kalsa bile mevcut Beyaz ve Mavi alandan
    --  gelecekteki daralma halkalarini [Phase + 1 .. 8] %100 hesaplar ve haritada cizer!)
    if #Results <= 1 then
        pcall(function()
            local wx, wy, wr, bx, by, br, curPhase = ATTC_ZoneMath.GetClientActiveCircles()
            if #Results == 1 then
                wx = wx or Results[1].X
                wy = wy or Results[1].Y
                wr = wr or Results[1].R
                curPhase = Results[1].Phase or curPhase or 0
            end
            if wx and wy and wr and wr > 0 then
                if #Results == 0 then
                    Results[#Results + 1] = {
                        X = wx,
                        Y = wy,
                        R = wr,
                        Phase = curPhase
                    }
                end

                -- Mevcut daire yeterince buyukse (> 15m), gelecekteki daralma halkalarini (Phase+1 .. 8) uret:
                if wr > 1500 then
                    local ratios = { 0.58, 0.54, 0.50, 0.50, 0.50, 0.50 }
                    local dirX, dirY = 0.0, 0.0
                    if bx and by and (bx ~= wx or by ~= wy) then
                        local dx, dy = (wx - bx), (wy - by)
                        local dLen = math.sqrt(dx * dx + dy * dy)
                        if dLen > 1.0 then
                            dirX, dirY = dx / dLen, dy / dLen
                        end
                    end
                    local prevX, prevY, prevR = wx, wy, wr
                    for step = 1, #ratios do
                        local nextPhase = curPhase + step
                        if nextPhase > 8 then break end
                        local ratio = ratios[step] or 0.50
                        local nextR = prevR * ratio
                        if nextR < 1000 then break end
                        -- Mavi alandan beyaz alana olan daralma vektoru boyunca merkez kaymasi (ic daire dis dairenin icinde kalir):
                        local maxShift = (prevR - nextR) * 0.35
                        local nextX = prevX + dirX * maxShift
                        local nextY = prevY + dirY * maxShift
                        Results[#Results + 1] = {
                            X = nextX,
                            Y = nextY,
                            R = nextR,
                            Phase = nextPhase
                        }
                        prevX, prevY, prevR = nextX, nextY, nextR
                    end
                end
            end
        end)
    end

    local mode = tonumber(modeOverride or (_G.AttcModConfig and _G.AttcModConfig.ZonePredictiveMode) or 1) or 1
    if mode == 2 and #Results > 0 then
        return { Results[#Results] }
    elseif mode == 3 and #Results > 0 then
        return { Results[math.min(2, #Results)] }
    end
    return Results
end

function ATTC_ZoneMath.GetFinalZone()
    local Circles = ATTC_ZoneMath.GetFutureWhiteCircles(1)
    if #Circles > 0 then
        return Circles[#Circles]
    end
    return nil
end

if _G.AttcModConfig.ZonePredictiveMapRings == nil then _G.AttcModConfig.ZonePredictiveMapRings = true end
if _G.AttcModConfig.ZonePredictiveHudRadar == nil then _G.AttcModConfig.ZonePredictiveHudRadar = true end
if _G.AttcModConfig.ZonePredictiveGuideLine == nil then _G.AttcModConfig.ZonePredictiveGuideLine = true end
if _G.AttcModConfig.ZonePredictiveNativeIcon == nil then _G.AttcModConfig.ZonePredictiveNativeIcon = false end

function ATTC_ZoneMath.GetLocalPlayer()
    if _G.ATTC_QuickSign100m and ATTC_Valid(_G.ATTC_QuickSign100m.CachedPawn) then
        return _G.ATTC_QuickSign100m.CachedPawn
    end
    local espV2 = rawget(_G, "__ATTC_ESP_V2")
    if type(espV2) == "table" and ATTC_Valid(espV2.LocalPawn) then
        return espV2.LocalPawn
    end
    if ATTC_Valid(rawget(_G, "Cached_LocalPlayer")) then
        return rawget(_G, "Cached_LocalPlayer")
    end
    local GD = (package and package.loaded and package.loaded["GameLua.GameCore.Data.GameplayData"])
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.GameCore.Data.GameplayData"))
    if GD and type(GD.GetPlayerCharacter) == "function" then
        local okP, ch = pcall(GD.GetPlayerCharacter)
        if okP and ATTC_Valid(ch) then return ch end
    end
    return nil
end

function ATTC_ZoneMath.GetPlayerController()
    if _G.ATTC_QuickSign100m and ATTC_Valid(_G.ATTC_QuickSign100m.CachedPC) then
        return _G.ATTC_QuickSign100m.CachedPC
    end
    local espV2 = rawget(_G, "__ATTC_ESP_V2")
    if type(espV2) == "table" and ATTC_Valid(espV2.Controller) then
        return espV2.Controller
    end
    local GD = (package and package.loaded and package.loaded["GameLua.GameCore.Data.GameplayData"])
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.GameCore.Data.GameplayData"))
    if GD and type(GD.GetPlayerController) == "function" then
        local okC, pc = pcall(GD.GetPlayerController)
        if okC and ATTC_Valid(pc) then return pc end
    end
    return nil
end

if _G.AttcModConfig.ZonePredictiveMapRings == nil then _G.AttcModConfig.ZonePredictiveMapRings = true end
if _G.AttcModConfig.ZonePredictiveHudRadar == nil then _G.AttcModConfig.ZonePredictiveHudRadar = true end
if _G.AttcModConfig.ZonePredictiveRedPin3D == nil then _G.AttcModConfig.ZonePredictiveRedPin3D = true end
if _G.AttcModConfig.ZonePredictiveGuideLine == nil then _G.AttcModConfig.ZonePredictiveGuideLine = true end
if _G.AttcModConfig.ZonePredictiveNativeIcon == nil then _G.AttcModConfig.ZonePredictiveNativeIcon = false end
-- Harita Açılınca Çıkan İnteraktif Rakip Radarı (Aç/Kapa Tuşu + Tüm Harita Rakip Gösterimi):
if _G.AttcModConfig.MapEnemyRadarEnabled == nil then _G.AttcModConfig.MapEnemyRadarEnabled = false end
if _G.AttcModConfig.MapEnemyRadarStyle == nil then _G.AttcModConfig.MapEnemyRadarStyle = 1 end -- 1: Pro Taktik (Yön+Mesafe+Bot Ayrımı), 2: Sade Fotoğraf (⚪+🔴 Nokta), 3: Tam Detay (İsim+Can+Mesafe)
if _G.AttcModConfig.MapEnemyBotColor == nil then _G.AttcModConfig.MapEnemyBotColor = true end

-- ============================================================================
-- ★ MAÇA GİRİŞ %90 YÜKLENME EKRANI ÇÖKME KORUMA KAPISI (WARMUP GATE) ★
-- (%90 yüklenme ekranında EntireMapUI:HandleConstruct çalıştığında referansları
--  yakalar ama UMG widget oluşturmayı maç ekranı tamamen açılana kadar bekletir!)
-- ============================================================================
function _G.ATTC_IsMatchFullyLoadedAndReady(localPlayer)
    local lp = localPlayer or (ATTC_ZoneMath and ATTC_ZoneMath.GetLocalPlayer and ATTC_ZoneMath.GetLocalPlayer())
    if not ATTC_Valid(lp) then
        _G.__AttcLastReadyPawn = nil
        _G.__AttcPawnFirstSeenClock = nil
        return false
    end
    local now = _AttcNowClock()
    if _G.__AttcLastReadyPawn ~= lp then
        _G.__AttcLastReadyPawn = lp
        _G.__AttcPawnFirstSeenClock = now
        return false
    end
    local firstSeen = _G.__AttcPawnFirstSeenClock or now
    if (now - firstSeen) < 2.5 then
        return false
    end
    local espV2 = rawget(_G, "__ATTC_ESP_V2") or rawget(_G, "AttcEspV2Runtime")
    if type(espV2) == "table" and ATTC_Valid(espV2.ESPCanvas) then
        return true
    end
    local toolsMod = (package and package.loaded and rawget(package.loaded, "GameLua.Mod.BaseMod.Common.UI.InGameUITools"))
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.Mod.BaseMod.Common.UI.InGameUITools"))
    if type(toolsMod) == "table" and type(toolsMod.GetMainControlBaseUI) == "function" then
        local okM, mainUI = pcall(toolsMod.GetMainControlBaseUI)
        if okM and ATTC_Valid(mainUI) then
            local c = ATTC_GetProp(mainUI, "CanvasPanel_0") or ATTC_GetProp(mainUI, "CanvasPanel_42")
            if ATTC_Valid(c) then return true end
        end
    end
    return false
end

local ATTC_ZonePredictive = _G.ATTC_ZonePredictive or {}
ATTC_ZonePredictive.ActiveMarks          = ATTC_ZonePredictive.ActiveMarks or {}
ATTC_ZonePredictive.LastDrawnPhase       = ATTC_ZonePredictive.LastDrawnPhase or -999
ATTC_ZonePredictive.LastDrawnRad         = ATTC_ZonePredictive.LastDrawnRad or -999
ATTC_ZonePredictive.LastCheckClock       = ATTC_ZonePredictive.LastCheckClock or -999
ATTC_ZonePredictive.LastHudDrawClock     = ATTC_ZonePredictive.LastHudDrawClock or -999
ATTC_ZonePredictive.LastMapDrawClock     = ATTC_ZonePredictive.LastMapDrawClock or -999
ATTC_ZonePredictive.LastRedPinClock      = ATTC_ZonePredictive.LastRedPinClock or -999
ATTC_ZonePredictive.LastCircleCacheAt    = ATTC_ZonePredictive.LastCircleCacheAt or -999
ATTC_ZonePredictive.LastEnemyScanClock   = ATTC_ZonePredictive.LastEnemyScanClock or -999
ATTC_ZonePredictive.LastBgTrackClock     = ATTC_ZonePredictive.LastBgTrackClock or -999
ATTC_ZonePredictive.LastActorScanClock   = ATTC_ZonePredictive.LastActorScanClock or -999
ATTC_ZonePredictive.CachedCircles        = ATTC_ZonePredictive.CachedCircles or {}
ATTC_ZonePredictive.CachedMapEnemies     = ATTC_ZonePredictive.CachedMapEnemies or {}
ATTC_ZonePredictive.KnownMapEnemies      = ATTC_ZonePredictive.KnownMapEnemies or {}
ATTC_ZonePredictive.MapRealEnemyCount    = ATTC_ZonePredictive.MapRealEnemyCount or 0
ATTC_ZonePredictive.MapBotEnemyCount     = ATTC_ZonePredictive.MapBotEnemyCount or 0
ATTC_ZonePredictive.TargetZone           = ATTC_ZonePredictive.TargetZone or nil
ATTC_ZonePredictive.LiveEntireMapUI      = ATTC_ZonePredictive.LiveEntireMapUI or nil
ATTC_ZonePredictive.LiveHoldMapWidget    = ATTC_ZonePredictive.LiveHoldMapWidget or nil
ATTC_ZonePredictive.LiveCurrentMapUI     = ATTC_ZonePredictive.LiveCurrentMapUI or nil
ATTC_ZonePredictive._MapOpenByHook       = ATTC_ZonePredictive._MapOpenByHook or false
ATTC_ZonePredictive._MapClosedByHook     = ATTC_ZonePredictive._MapClosedByHook or false
ATTC_ZonePredictive._LastToggleClickAt   = ATTC_ZonePredictive._LastToggleClickAt or -999
ATTC_ZonePredictive._WasTouchDown        = false
-- 1) MapPool: Doğrudan HoldEntireMapWidget.CanvasPanel_MapImageSize üzerine çizilen Kusursuz Alan Halkaları (1000969348.jpg v14 sistemi!)
ATTC_ZonePredictive.MapPool              = ATTC_ZonePredictive.MapPool or { segments = {}, lines = {}, texts = {}, parent = nil }
-- 2) MapEnemyPool: Doğrudan HoldEntireMapWidget.CanvasPanel_MapImageSize üzerine çizilen Rakip Noktaları (0 Kasma, Harita İle Birebir Kayar!)
ATTC_ZonePredictive.MapEnemyPool         = ATTC_ZonePredictive.MapEnemyPool or { borders = {}, texts = {}, parent = nil }
-- 3) TopMapPool: Sadece Harita Açıkken Çıkan İnteraktif Aç/Kapa Tuş Paneli (Sadece 3 Kutu + 3 Yazı -> 0 Kasma!)
ATTC_ZonePredictive.TopMapPool           = ATTC_ZonePredictive.TopMapPool or { borders = {}, texts = {}, hitboxes = {}, parent = nil }
-- 4) HudPool: Sol Üst Taktik Mini Radar
ATTC_ZonePredictive.HudPool              = ATTC_ZonePredictive.HudPool or { bg = nil, border = {}, segments = {}, lines = {}, texts = {}, parent = nil }
-- 5) RedPinPool: Son Alanın Tam Ortasına Her Zaman Renderlanan 3D Kırmızı Info
ATTC_ZonePredictive.RedPinPool           = ATTC_ZonePredictive.RedPinPool or { borders = {}, texts = {}, parent = nil }
_G.ATTC_ZonePredictive = ATTC_ZonePredictive
_G.ATTC_MapEnemyRadar  = ATTC_ZonePredictive

-- _V2 ve _Color Yardımcıları (AttcEspV2Runtime ile %100 Aynı C++ UMG Yapıları):
local _ZP_FVector2D    = rawget(_G, "FVector2D") or (type(_AttcSafeImport) == "function" and _AttcSafeImport("Vector2D"))
local _ZP_FLinearColor = rawget(_G, "FLinearColor") or (type(_AttcSafeImport) == "function" and _AttcSafeImport("LinearColor"))
local _ZP_FSlateColor  = (type(_AttcSafeImport) == "function" and (_AttcSafeImport("SlateColor") or _AttcSafeImport("/Script/SlateCore.SlateColor")))

local function _ZP_V2(x, y)
    if _ZP_FVector2D then
        local ok, v = pcall(_ZP_FVector2D, x, y)
        if ok and v then return v end
    end
    return { X = x, Y = y }
end

local function _ZP_Color(r, g, b, a)
    if _ZP_FLinearColor then
        local ok, c = pcall(_ZP_FLinearColor, r, g, b, a or 1.0)
        if ok and c then return c end
    end
    return { R = r, G = g, B = b, A = a or 1.0 }
end

-- Her Faz (Halka) İçin Ayırt Edici Parlak Taktik Renk Paleti (1000969348.jpg ile Birebir Aynı):
ATTC_ZonePredictive.PHASE_COLORS = {
    _ZP_Color(1.00, 1.00, 1.00, 0.95), -- 1. Alan: Parlak Beyaz
    _ZP_Color(0.00, 0.90, 1.00, 0.95), -- 2. Alan: Parlak Turkuaz / Mavi
    _ZP_Color(0.12, 1.00, 0.42, 0.95), -- 3. Alan: Parlak Yeşil
    _ZP_Color(1.00, 0.92, 0.05, 0.95), -- 4. Alan: Parlak Sarı
    _ZP_Color(1.00, 0.55, 0.00, 0.95), -- 5. Alan: Parlak Turuncu
    _ZP_Color(0.85, 0.25, 1.00, 0.95), -- 6. Alan: Parlak Mor / Pembe
    _ZP_Color(0.00, 1.00, 0.80, 0.95), -- 7. Alan: Neon Camgöbeği
}
ATTC_ZonePredictive.FINAL_ZONE_COLOR = _ZP_Color(1.00, 0.10, 0.18, 1.00) -- ★ SON ALAN: Parlak Kırmızı

function ATTC_ZonePredictive._GetPhaseColor(idx, totalCount)
    if totalCount and totalCount > 1 and idx == totalCount then
        return ATTC_ZonePredictive.FINAL_ZONE_COLOR
    end
    local pal = ATTC_ZonePredictive.PHASE_COLORS
    local cIdx = ((idx - 1) % #pal) + 1
    return pal[cIdx] or pal[1]
end

function ATTC_ZonePredictive._SetWidgetVis(w, visible)
    if not ATTC_Valid(w) then return end
    pcall(function()
        local visVal
        if visible then
            visVal = (UEnums and UEnums.ESlateVisibility and UEnums.ESlateVisibility.SelfHitTestInvisible) or 3
        else
            visVal = (UEnums and UEnums.ESlateVisibility and UEnums.ESlateVisibility.Collapsed) or 1
        end
        if type(w.SetWidgetVisibility) == "function" then
            w:SetWidgetVisibility(visVal)
        elseif type(w.SetVisibility) == "function" then
            w:SetVisibility(visVal)
        end
    end)
end

function ATTC_ZonePredictive._CreateBorderOnCanvas(canvas, zOrder, pivotX, pivotY)
    if not ATTC_Valid(canvas) then return nil end
    local w = nil
    pcall(function()
        if CGame and type(CGame.NewObjectFromPath) == "function" then
            w = CGame:NewObjectFromPath("/Script/UMG.Border", canvas)
        end
    end)
    if not ATTC_Valid(w) then return nil end

    local slot = nil
    pcall(function()
        if type(canvas.AddChildToCanvas) == "function" then
            slot = canvas:AddChildToCanvas(w)
        end
        if ATTC_Valid(slot) then
            if type(slot.SetAutoSize) == "function" then slot:SetAutoSize(false) end
            if type(slot.SetZOrder) == "function" then slot:SetZOrder(zOrder or 90) end
        end
        w:SetRenderTransformPivot(_ZP_V2(pivotX or 0.0, pivotY or 0.5))
        ATTC_ZonePredictive._SetWidgetVis(w, true)
    end)
    if not ATTC_Valid(slot) then return nil end
    return { w = w, slot = slot, px = pivotX or 0.0, py = pivotY or 0.5, z = zOrder or 90 }
end

function ATTC_ZonePredictive._CreateTextOnCanvas(canvas, fontSize, zOrder)
    if not ATTC_Valid(canvas) then return nil end
    local w = nil
    pcall(function()
        if CGame and type(CGame.NewObjectFromPath) == "function" then
            w = CGame:NewObjectFromPath("/Script/UMG.TextBlock", canvas)
        end
    end)
    if not ATTC_Valid(w) then return nil end

    local slot = nil
    pcall(function()
        if type(canvas.AddChildToCanvas) == "function" then
            slot = canvas:AddChildToCanvas(w)
        end
        if ATTC_Valid(slot) then
            if type(slot.SetAutoSize) == "function" then slot:SetAutoSize(true) end
            if type(slot.SetAlignment) == "function" then slot:SetAlignment(_ZP_V2(0.5, 0.5)) end
            if type(slot.SetZOrder) == "function" then slot:SetZOrder(zOrder or 95) end
        end
        if w.Font then
            local f = w.Font
            f.Size = math.max(6, math.floor((fontSize or 11) + 0.5))
            pcall(function() f.TypefaceFontName = "Bold" end)
            pcall(function() f.FontName = "Bold" end)
            if type(w.SetFont) == "function" then w:SetFont(f) else w.Font = f end
        end
        if type(w.SetJustification) == "function" then w:SetJustification(1) end
        if type(w.SetAutoWrapText) == "function" then w:SetAutoWrapText(false) end
        if type(w.SetShadowOffset) == "function" then w:SetShadowOffset(_ZP_V2(1, 1)) end
        if type(w.SetShadowColorAndOpacity) == "function" then w:SetShadowColorAndOpacity(_ZP_Color(0, 0, 0, 0.95)) end
        ATTC_ZonePredictive._SetWidgetVis(w, true)
    end)
    if not ATTC_Valid(slot) then return nil end
    return { w = w, slot = slot, size = fontSize or 11, z = zOrder or 95 }
end

function ATTC_ZonePredictive._SetTextColor(w, col)
    if not ATTC_Valid(w) then return end
    pcall(function()
        if _ZP_FSlateColor then
            local okS, sc = pcall(_ZP_FSlateColor, col)
            if okS and sc then
                w:SetColorAndOpacity(sc)
                return
            end
        end
        w:SetColorAndOpacity(col)
    end)
end

function ATTC_ZonePredictive._DrawTextOnPool(poolList, idx, canvas, cx, cy, textStr, fontSize, col, zOrder)
    idx = idx + 1
    local item = poolList[idx]
    if not item or not ATTC_Valid(item.w) or not ATTC_Valid(item.slot) then
        item = ATTC_ZonePredictive._CreateTextOnCanvas(canvas, fontSize or 10, zOrder or 180)
        if not item then return idx - 1 end
        poolList[idx] = item
    end
    pcall(function()
        if zOrder and item.z ~= zOrder and type(item.slot.SetZOrder) == "function" then
            item.slot:SetZOrder(zOrder)
            item.z = zOrder
        end
        if fontSize and item.size ~= fontSize and item.w.Font then
            local f = item.w.Font
            f.Size = math.max(6, math.floor(fontSize + 0.5))
            if type(item.w.SetFont) == "function" then item.w:SetFont(f) else item.w.Font = f end
            item.size = fontSize
        end
        item.w:SetText(tostring(textStr or ""))
        ATTC_ZonePredictive._SetTextColor(item.w, col or _ZP_Color(1, 1, 1, 1))
        item.slot:SetPosition(_ZP_V2(cx, cy))
        ATTC_ZonePredictive._SetWidgetVis(item.w, true)
    end)
    return idx
end

function ATTC_ZonePredictive._DrawLineOnPool(poolList, idx, canvas, x1, y1, x2, y2, thickness, col, zOrder)
    local dx = x2 - x1
    local dy = y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.4 then return idx end
    idx = idx + 1
    local item = poolList[idx]
    if not item or not ATTC_Valid(item.w) or not ATTC_Valid(item.slot) then
        item = ATTC_ZonePredictive._CreateBorderOnCanvas(canvas, zOrder or 90, 0.0, 0.5)
        if not item then return idx - 1 end
        poolList[idx] = item
    end
    local thick = math.max(0.8, thickness or 2.0)
    local ang = ((math.atan2 and math.atan2(dy, dx)) or math.atan(dy, dx)) * 180.0 / math.pi
    pcall(function()
        if zOrder and item.z ~= zOrder and type(item.slot.SetZOrder) == "function" then
            item.slot:SetZOrder(zOrder)
            item.z = zOrder
        end
        if item.px ~= 0.0 or item.py ~= 0.5 then
            item.w:SetRenderTransformPivot(_ZP_V2(0.0, 0.5))
            item.px, item.py = 0.0, 0.5
        end
        item.slot:SetPosition(_ZP_V2(x1, y1 - thick * 0.5))
        item.slot:SetSize(_ZP_V2(len + 0.8, thick))
        item.w:SetRenderAngle(ang)
        item.w:SetBrushColor(col)
        ATTC_ZonePredictive._SetWidgetVis(item.w, true)
    end)
    return idx
end

function ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(poolList, idx, canvas, cx, cy, w, h, angleDeg, col, zOrder)
    idx = idx + 1
    local item = poolList[idx]
    if not item or not ATTC_Valid(item.w) or not ATTC_Valid(item.slot) then
        item = ATTC_ZonePredictive._CreateBorderOnCanvas(canvas, zOrder or 95, 0.5, 0.5)
        if not item then return idx - 1 end
        poolList[idx] = item
    end
    pcall(function()
        if zOrder and item.z ~= zOrder and type(item.slot.SetZOrder) == "function" then
            item.slot:SetZOrder(zOrder)
            item.z = zOrder
        end
        if item.px ~= 0.5 or item.py ~= 0.5 then
            item.w:SetRenderTransformPivot(_ZP_V2(0.5, 0.5))
            item.px, item.py = 0.5, 0.5
        end
        item.slot:SetPosition(_ZP_V2(cx - w * 0.5, cy - h * 0.5))
        item.slot:SetSize(_ZP_V2(w, h))
        item.w:SetRenderAngle(angleDeg or 0.0)
        item.w:SetBrushColor(col)
        ATTC_ZonePredictive._SetWidgetVis(item.w, true)
    end)
    return idx
end

function ATTC_ZonePredictive._DrawRoundDotOnPool(poolList, idx, canvas, cx, cy, diameter, col, zOrder)
    local d = diameter * 0.86
    idx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(poolList, idx, canvas, cx, cy, d, d, 0.0, col, zOrder)
    idx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(poolList, idx, canvas, cx, cy, d, d, 45.0, col, zOrder)
    return idx
end

function ATTC_ZonePredictive._DrawCircleOnPool(poolList, segIdx, canvas, cx, cy, radPx, numSegs, thickness, col, zOrder, clipMinX, clipMinY, clipMaxX, clipMaxY)
    if radPx < 1.5 then radPx = 1.5 end
    numSegs = numSegs or 24
    local stepRad = (2.0 * math.pi) / numSegs
    for i = 0, numSegs - 1 do
        local a1 = i * stepRad
        local a2 = (i + 1) * stepRad
        local x1 = cx + math.cos(a1) * radPx
        local y1 = cy + math.sin(a1) * radPx
        local x2 = cx + math.cos(a2) * radPx
        local y2 = cy + math.sin(a2) * radPx
        local mx = (x1 + x2) * 0.5
        local my = (y1 + y2) * 0.5
        if not clipMinX or (mx >= clipMinX and mx <= clipMaxX and my >= clipMinY and my <= clipMaxY) then
            segIdx = ATTC_ZonePredictive._DrawLineOnPool(poolList, segIdx, canvas, x1, y1, x2, y2, thickness, col, zOrder)
        end
    end
    return segIdx
end

function ATTC_ZonePredictive._HidePoolItemsFrom(poolList, startIdx)
    if type(poolList) ~= "table" then return end
    for i = startIdx, #poolList do
        local it = poolList[i]
        if it and it.w then
            ATTC_ZonePredictive._SetWidgetVis(it.w, false)
        end
    end
end

function ATTC_ZonePredictive._ResolveESPCanvas()
    local espV2 = rawget(_G, "__ATTC_ESP_V2") or rawget(_G, "AttcEspV2Runtime")
    if type(espV2) == "table" then
        if ATTC_Valid(espV2.ESPCanvas) then
            return espV2.ESPCanvas
        end
        if type(espV2.InitCanvas) == "function" then
            pcall(espV2.InitCanvas, false)
            if ATTC_Valid(espV2.ESPCanvas) then
                return espV2.ESPCanvas
            end
        end
    end
    local tools = (package and package.loaded and rawget(package.loaded, "GameLua.Mod.BaseMod.Common.UI.InGameUITools"))
        or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.Mod.BaseMod.Common.UI.InGameUITools"))
    if type(tools) == "table" and type(tools.GetMainControlBaseUI) == "function" then
        local okM, mainUI = pcall(tools.GetMainControlBaseUI)
        if okM and ATTC_Valid(mainUI) then
            local c = ATTC_GetProp(mainUI, "CanvasPanel_0") or ATTC_GetProp(mainUI, "CanvasPanel_42")
            if ATTC_Valid(c) then return c end
        end
    end
    return nil
end

-- ============================================================================
-- BÜYÜK HARİTA (EntireMapUI & HoldEntireMapWidget) %100 KEŞİF MOTORU
-- ============================================================================
function ATTC_ZonePredictive._IsHoldEntireMapWidget(w)
    if not ATTC_Valid(w) then return false end
    if ATTC_Valid(ATTC_GetProp(w, "EntireMapImage"))
        or ATTC_Valid(ATTC_GetProp(w, "CanvasPanel_MapImageSize"))
        or ATTC_Valid(ATTC_GetProp(w, "MapCircleAndLineBlackboard")) then
        return true
    end
    return false
end

function ATTC_ZonePredictive._ExtractFromWindowObj(winObj)
    if not winObj then return nil, nil, nil end
    local t = type(winObj)
    if t ~= "table" and t ~= "userdata" then return nil, nil, nil end

    if ATTC_ZonePredictive._IsHoldEntireMapWidget(winObj) then
        local bb = ATTC_GetProp(winObj, "MapCircleAndLineBlackboard")
        local mSelf = bb and ATTC_GetProp(bb, "MapUIBaseBP") or nil
        local cMapUI = (bb and ATTC_GetProp(bb, "MapUI")) or (mSelf and ATTC_GetProp(mSelf, "CurrentMapUI")) or nil
        return winObj, mSelf, cMapUI
    end

    if t == "table" then
        local hw = rawget(winObj, "HoldEntireMapWidget") or rawget(winObj, "HoldWidget") or ATTC_GetProp(winObj, "HoldEntireMapWidget")
        if ATTC_ZonePredictive._IsHoldEntireMapWidget(hw) then
            local cm = rawget(winObj, "CurrentMapUI") or ATTC_GetProp(winObj, "CurrentMapUI")
            return hw, winObj, cm
        end
        for _, subKey in ipairs({ "EntireMapUI", "m_EntireMapUI", "MapUI", "MapUIBase", "__inner_impl" }) do
            local sub = rawget(winObj, subKey)
            if type(sub) == "table" then
                local shw = rawget(sub, "HoldEntireMapWidget") or rawget(sub, "HoldWidget") or ATTC_GetProp(sub, "HoldEntireMapWidget")
                if ATTC_ZonePredictive._IsHoldEntireMapWidget(shw) then
                    local scm = rawget(sub, "CurrentMapUI") or ATTC_GetProp(sub, "CurrentMapUI")
                    return shw, sub, scm
                end
            end
        end
    end
    return nil, nil, nil
end

function ATTC_ZonePredictive._ResolveMapContext(hintSelf, hintWidget)
    if hintWidget and ATTC_ZonePredictive._IsHoldEntireMapWidget(hintWidget) then
        ATTC_ZonePredictive.LiveHoldMapWidget = hintWidget
    end
    if hintSelf then
        local hw, ms, cm = ATTC_ZonePredictive._ExtractFromWindowObj(hintSelf)
        if ATTC_Valid(hw) then
            ATTC_ZonePredictive.LiveHoldMapWidget = hw
            if ms then ATTC_ZonePredictive.LiveEntireMapUI = ms end
            if cm then ATTC_ZonePredictive.LiveCurrentMapUI = cm end
            return hw, ATTC_ZonePredictive.LiveEntireMapUI, ATTC_ZonePredictive.LiveCurrentMapUI
        elseif type(hintSelf) == "table" then
            ATTC_ZonePredictive.LiveEntireMapUI = hintSelf
            local cm2 = rawget(hintSelf, "CurrentMapUI") or ATTC_GetProp(hintSelf, "CurrentMapUI")
            if ATTC_Valid(cm2) then ATTC_ZonePredictive.LiveCurrentMapUI = cm2 end
        end
    end

    if ATTC_ZonePredictive._IsHoldEntireMapWidget(ATTC_ZonePredictive.LiveHoldMapWidget) then
        local hw = ATTC_ZonePredictive.LiveHoldMapWidget
        local bb = ATTC_GetProp(hw, "MapCircleAndLineBlackboard")
        local ms = ATTC_ZonePredictive.LiveEntireMapUI or (bb and ATTC_GetProp(bb, "MapUIBaseBP"))
        local cm = ATTC_ZonePredictive.LiveCurrentMapUI or (bb and ATTC_GetProp(bb, "MapUI")) or (ms and ATTC_GetProp(ms, "CurrentMapUI"))
        ATTC_ZonePredictive.LiveEntireMapUI  = ms
        ATTC_ZonePredictive.LiveCurrentMapUI = cm
        return hw, ms, cm
    end

    if type(ATTC_ZonePredictive.LiveEntireMapUI) == "table" then
        local hw, ms, cm = ATTC_ZonePredictive._ExtractFromWindowObj(ATTC_ZonePredictive.LiveEntireMapUI)
        if ATTC_Valid(hw) then
            ATTC_ZonePredictive.LiveHoldMapWidget = hw
            ATTC_ZonePredictive.LiveEntireMapUI  = ms or ATTC_ZonePredictive.LiveEntireMapUI
            ATTC_ZonePredictive.LiveCurrentMapUI = cm or ATTC_ZonePredictive.LiveCurrentMapUI
            return hw, ATTC_ZonePredictive.LiveEntireMapUI, ATTC_ZonePredictive.LiveCurrentMapUI
        end
    end

    pcall(function()
        local uim = _G.UIManager
            or (package and package.loaded and rawget(package.loaded, "client.slua_ui_framework.manager"))
            or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("client.slua_ui_framework.manager"))
        if type(uim) == "table" and type(uim.GetUI) == "function" and uim.UI_Config_InGame and uim.UI_Config_InGame.EntireMapWindow then
            local okW, liveWin = pcall(uim.GetUI, uim.UI_Config_InGame.EntireMapWindow)
            if okW and liveWin then
                local hw, ms, cm = ATTC_ZonePredictive._ExtractFromWindowObj(liveWin)
                if ATTC_Valid(hw) then
                    ATTC_ZonePredictive.LiveHoldMapWidget = hw
                    if ms then ATTC_ZonePredictive.LiveEntireMapUI = ms end
                    if cm then ATTC_ZonePredictive.LiveCurrentMapUI = cm end
                end
            end
        end
    end)

    return ATTC_ZonePredictive.LiveHoldMapWidget, ATTC_ZonePredictive.LiveEntireMapUI, ATTC_ZonePredictive.LiveCurrentMapUI
end

function ATTC_ZonePredictive._FindLiveEntireMapUI(hintSelf)
    local hw, ms, _ = ATTC_ZonePredictive._ResolveMapContext(hintSelf)
    return ms or hw
end

function ATTC_ZonePredictive.IsEntireMapOpen(hintSelf)
    if ATTC_ZonePredictive._MapClosedByHook then
        return false
    end
    local holdW, _, _ = ATTC_ZonePredictive._ResolveMapContext(hintSelf)
    if not ATTC_Valid(holdW) then
        return false
    end

    local mapImg = ATTC_GetProp(holdW, "EntireMapImage") or holdW

    for _, wTarget in ipairs({ mapImg, holdW }) do
        local isVisFn = ATTC_GetProp(wTarget, "IsVisible")
        if type(isVisFn) == "function" then
            local okV, v = pcall(isVisFn, wTarget)
            if okV and type(v) == "boolean" then
                if not v then return false end
            end
        end
    end

    local cur = holdW
    for _ = 1, 5 do
        if not ATTC_Valid(cur) then break end
        local gv = ATTC_GetProp(cur, "GetVisibility")
        if type(gv) == "function" then
            local okG, visEnum = pcall(gv, cur)
            if okG and (visEnum == 1 or visEnum == 2) then
                return false
            end
        end
        local gp = ATTC_GetProp(cur, "GetParent")
        if type(gp) == "function" then
            local okP, p = pcall(gp, cur)
            cur = okP and p or nil
        else
            break
        end
    end

    return true
end

function ATTC_ZonePredictive.HideCustomMapOverlay()
    pcall(function()
        local mp = ATTC_ZonePredictive.MapPool
        if mp then
            ATTC_ZonePredictive._HidePoolItemsFrom(mp.segments, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(mp.lines, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(mp.texts, 1)
        end
    end)
end

function ATTC_ZonePredictive.HideMapEnemiesOverlay()
    pcall(function()
        local ep = ATTC_ZonePredictive.MapEnemyPool
        if ep then
            ATTC_ZonePredictive._HidePoolItemsFrom(ep.borders, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(ep.texts, 1)
        end
    end)
end

function ATTC_ZonePredictive.HideTopMapOverlay()
    pcall(function()
        local tp = ATTC_ZonePredictive.TopMapPool
        if tp then
            ATTC_ZonePredictive._HidePoolItemsFrom(tp.borders, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(tp.texts, 1)
            if type(tp.hitboxes) == "table" then
                for i = 1, #tp.hitboxes do
                    if tp.hitboxes[i] then tp.hitboxes[i].active = false end
                end
            end
        end
    end)
end

function ATTC_ZonePredictive.HideHudRadar()
    pcall(function()
        local hp = ATTC_ZonePredictive.HudPool
        if hp then
            if hp.bg and hp.bg.w then ATTC_ZonePredictive._SetWidgetVis(hp.bg.w, false) end
            ATTC_ZonePredictive._HidePoolItemsFrom(hp.border, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(hp.segments, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(hp.lines, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(hp.texts, 1)
        end
    end)
end

function ATTC_ZonePredictive.HideRedPin3D()
    pcall(function()
        local rp = ATTC_ZonePredictive.RedPinPool
        if rp then
            ATTC_ZonePredictive._HidePoolItemsFrom(rp.borders, 1)
            ATTC_ZonePredictive._HidePoolItemsFrom(rp.texts, 1)
        end
    end)
end

function ATTC_ZonePredictive.HideFutureWhiteCircles(mapSelf)
    pcall(function()
        ATTC_ZonePredictive.ActiveMarks = {}
        ATTC_ZonePredictive.HideCustomMapOverlay()
        if not ATTC_ZonePredictive.IsEntireMapOpen(mapSelf) then
            ATTC_ZonePredictive.HideTopMapOverlay()
            ATTC_ZonePredictive.HideMapEnemiesOverlay()
        end
        if _G.AttcModConfig and _G.AttcModConfig.ZonePredictiveEnabled == false then
            ATTC_ZonePredictive.HideHudRadar()
            ATTC_ZonePredictive.HideRedPin3D()
        end
    end)
end

-- ============================================================================
-- ★ TÜM HARİTADAKİ RAKİPLERİ TARAMA & KALICI KONUM HAFIZASI (0m - 8000m+) ★
-- (Hem aktif Pawn'ları, hem UWorld STExtraBaseCharacter aktörlerini, hem
--  GameState.PlayerArray içindeki tüm oyuncuların PlayerState verilerini,
--  hem araçtaki rakipleri, hem de 400m dışına çıkan rakiplerin son bilinen/hız
--  vektörlü konumlarını birleştirir!)
-- ============================================================================
function ATTC_ZonePredictive._IsPawnAlive(ch)
    if not ATTC_Valid(ch) then return false end
    if ATTC_GetProp(ch, "bDead") == true or ATTC_GetProp(ch, "bIsDead") == true or ATTC_GetProp(ch, "bTearOff") == true then return false end
    local isAliveFn = ATTC_GetProp(ch, "IsAlive")
    if type(isAliveFn) == "function" then
        local okA, alv = pcall(isAliveFn, ch)
        if okA and type(alv) == "boolean" then return alv end
    end
    local hp = tonumber(ATTC_GetProp(ch, "Health") or ATTC_GetProp(ch, "HP"))
    if not hp then
        local ghp = ATTC_GetProp(ch, "GetHealth")
        if type(ghp) == "function" then
            local okH, hVal = pcall(ghp, ch)
            if okH then hp = tonumber(hVal) end
        end
    end
    local hpStatus = tonumber(ATTC_GetProp(ch, "HealthStatus"))
    if hpStatus == 2 or hpStatus == 3 then return false end
    return (hp == nil) or (hp > 0)
end

function ATTC_ZonePredictive._GetPawnTeamID(ch)
    if not ATTC_Valid(ch) then return nil end
    local t = ATTC_GetProp(ch, "TeamID")
    if t ~= nil then return tonumber(t) or t end
    local gt = ATTC_GetProp(ch, "GetTeamID")
    if type(gt) == "function" then
        local okT, tv = pcall(gt, ch)
        if okT and tv ~= nil then return tonumber(tv) or tv end
    end
    local ps = ATTC_GetProp(ch, "PlayerState") or (type(ATTC_GetProp(ch, "GetPlayerStateSafety")) == "function" and select(2, pcall(ch.GetPlayerStateSafety, ch)))
    if ATTC_Valid(ps) then
        local pst = ATTC_GetProp(ps, "TeamID")
        if pst ~= nil then return tonumber(pst) or pst end
    end
    return nil
end

function ATTC_ZonePredictive._IsPawnBot(ch)
    if not ATTC_Valid(ch) then return false end
    if ATTC_GetProp(ch, "bIsAI") == true or ATTC_GetProp(ch, "IsAI") == true or ATTC_GetProp(ch, "bIsABot") == true then
        return true
    end
    local isBotFn = ATTC_GetProp(ch, "IsBot")
    if type(isBotFn) == "function" then
        local okB, b = pcall(isBotFn, ch)
        if okB and b == true then return true end
    end
    local ps = ATTC_GetProp(ch, "PlayerState")
    if ATTC_Valid(ps) then
        if ATTC_GetProp(ps, "bIsABot") == true or ATTC_GetProp(ps, "bIsAI") == true or ATTC_GetProp(ps, "bIsBot") == true then
            return true
        end
    end
    return false
end

function ATTC_ZonePredictive._GetPawnShortName(ch, isAI)
    if not ATTC_Valid(ch) then return isAI and "BOT" or "Oyuncu" end
    local name = ATTC_GetProp(ch, "PlayerName")
    if not name or name == "" then
        local gpn = ATTC_GetProp(ch, "GetPlayerNameSafety") or ATTC_GetProp(ch, "GetPlayerName")
        if type(gpn) == "function" then
            local okN, nv = pcall(gpn, ch)
            if okN and type(nv) == "string" and nv ~= "" then name = nv end
        end
    end
    if (not name or name == "") then
        local ps = ATTC_GetProp(ch, "PlayerState")
        if ATTC_Valid(ps) then
            name = ATTC_GetProp(ps, "PlayerName") or ATTC_GetProp(ps, "PlayerNamePrivate")
        end
    end
    name = tostring(name or "")
    if name == "" or name == "nil" or name == "None" then
        return isAI and "BOT" or "Oyuncu"
    end
    if #name > 12 then
        name = string.sub(name, 1, 12)
    end
    return name
end

function ATTC_ZonePredictive._GetEnemyUniqueKey(ch)
    if not ATTC_Valid(ch) then return nil end
    local pk = ATTC_GetProp(ch, "PlayerKey") or ATTC_GetProp(ch, "UID") or ATTC_GetProp(ch, "PlayerUID")
    if pk and tostring(pk) ~= "" and tostring(pk) ~= "0" then
        return "PK_" .. tostring(pk)
    end
    local ps = ATTC_GetProp(ch, "PlayerState")
    if ATTC_Valid(ps) then
        local psk = ATTC_GetProp(ps, "PlayerKey") or ATTC_GetProp(ps, "PlayerId") or ATTC_GetProp(ps, "UID")
        if psk and tostring(psk) ~= "" and tostring(psk) ~= "0" then
            return "PK_" .. tostring(psk)
        end
    end
    local guidFn = ATTC_GetProp(ch, "GetUniqueID")
    if type(guidFn) == "function" then
        local okU, uid = pcall(guidFn, ch)
        if okU and uid then return "UID_" .. tostring(uid) end
    end
    return tostring(ch)
end

function ATTC_ZonePredictive.ScanMapEnemies(pc, localPlayer, forceNow)
    local now = _AttcNowClock()
    if not forceNow and (now - (ATTC_ZonePredictive.LastEnemyScanClock or -999)) < 0.25 then
        return ATTC_ZonePredictive.CachedMapEnemies
    end
    ATTC_ZonePredictive.LastEnemyScanClock = now

    local results = {}
    local realCnt = 0
    local botCnt  = 0

    pcall(function()
        localPlayer = ATTC_Valid(localPlayer) and localPlayer or ATTC_ZoneMath.GetLocalPlayer()
        if not ATTC_Valid(localPlayer) then return end

        local myTeam = ATTC_ZonePredictive._GetPawnTeamID(localPlayer)
        local okML, myLoc = pcall(function() return localPlayer:K2_GetActorLocation() end)
        local myX = (okML and myLoc and tonumber(myLoc.X)) or 0
        local myY = (okML and myLoc and tonumber(myLoc.Y)) or 0
        local myZ = (okML and myLoc and tonumber(myLoc.Z)) or 0

        local seenPawns = setmetatable({}, { __mode = "k" })
        seenPawns[localPlayer] = true
        local candidatePawns = {}

        local function addPawnCandidate(p)
            if p and ATTC_Valid(p) and not seenPawns[p] then
                seenPawns[p] = true
                candidatePawns[#candidatePawns + 1] = p
            end
        end

        local function collectFromList(col)
            if not col then return end
            local addedByArray = false
            pcall(function()
                if type(col.Num) == "function" and type(col.Get) == "function" then
                    local n = tonumber(col:Num()) or 0
                    for i = 0, n - 1 do
                        local item = col:Get(i)
                        if item then addPawnCandidate(item) end
                    end
                    addedByArray = true
                end
            end)
            if addedByArray then return end
            if type(col) == "table" then
                for _, v in pairs(col) do
                    if type(v) == "table" and v.enemy then
                        addPawnCandidate(v.enemy)
                    else
                        addPawnCandidate(v)
                    end
                end
            end
        end

        -- 1) Game:GetAllPlayerPawns() ve GameplayData.GetAllPlayerCharacters() & GameCharacters:
        pcall(function()
            if Game and type(Game.GetAllPlayerPawns) == "function" then
                collectFromList(Game:GetAllPlayerPawns())
            end
        end)
        pcall(function()
            local gd = (package and package.loaded and rawget(package.loaded, "GameLua.GameCore.Data.GameplayData"))
                or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("GameLua.GameCore.Data.GameplayData"))
                or rawget(_G, "GameplayData")
            if gd then
                if type(gd.GetAllPlayerCharacters) == "function" then
                    collectFromList(gd.GetAllPlayerCharacters())
                end
                if gd.GameCharacters then
                    collectFromList(gd.GameCharacters)
                end
            end
        end)

        -- 2) AttcEspV2.EnemyCache ve AttcModState.EnemyMarks:
        local espV2 = rawget(_G, "__ATTC_ESP_V2") or rawget(_G, "AttcEspV2Runtime")
        if type(espV2) == "table" and type(espV2.EnemyCache) == "table" then
            collectFromList(espV2.EnemyCache)
        end
        if _G.AttcModState and type(_G.AttcModState.EnemyMarks) == "table" then
            collectFromList(_G.AttcModState.EnemyMarks)
        end

        -- 3) UWorld içindeki TÜM Pawn / STExtraBaseCharacter aktörlerini tara (400m sınırı olmadan tüm dünyadaki karakterler):
        if (now - (ATTC_ZonePredictive.LastActorScanClock or -999)) >= 0.60 then
            ATTC_ZonePredictive.LastActorScanClock = now
            pcall(function()
                local ui_util = (package and package.loaded and rawget(package.loaded, "client.common.ui_util"))
                    or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("client.common.ui_util"))
                local gameInstance = ui_util and type(ui_util.GetGameInstance) == "function" and ui_util.GetGameInstance() or nil
                local gs = _G.CachedGameplayStatics or rawget(_G, "GameplayStatics") or (type(_AttcSafeImport) == "function" and _AttcSafeImport("GameplayStatics"))
                if gameInstance and gs and type(gs.GetAllActorsOfClass) == "function" then
                    if not _G.CachedPawnClass_ForMapRadar and type(_AttcSafeImport) == "function" then
                        _G.CachedPawnClass_ForMapRadar = _AttcSafeImport("STExtraBaseCharacter") or _AttcSafeImport("Pawn")
                        if _G.CachedPawnClass_ForMapRadar and slua and slua.Array and UEnums and UEnums.EPropertyClass then
                            pcall(function()
                                _G.CachedPawnArray_ForMapRadar = slua.Array(UEnums.EPropertyClass.Object, _G.CachedPawnClass_ForMapRadar)
                            end)
                        end
                    end
                    if _G.CachedPawnClass_ForMapRadar and _G.CachedPawnArray_ForMapRadar then
                        local okP, allPawns = pcall(gs.GetAllActorsOfClass, gameInstance, _G.CachedPawnClass_ForMapRadar, _G.CachedPawnArray_ForMapRadar)
                        if okP and allPawns then
                            collectFromList(allPawns)
                        end
                    end
                end
            end)
        end

        -- 4) GameState.PlayerArray (Maçtaki TÜM 100 oyuncunun PlayerState listesi -> Uzak mesafe Pawn/Konum ve Ölü kontrolü):
        local deadKeys = {}
        pcall(function()
            local gs = ATTC_ZoneMath.GetGameStateAndMode and ATTC_ZoneMath.GetGameStateAndMode() or nil
            local pArr = gs and (ATTC_GetProp(gs, "PlayerArray") or ATTC_GetProp(gs, "PlayerStateArray")) or nil
            if pArr then
                local function checkPS(ps)
                    if not ATTC_Valid(ps) then return end
                    local psTeam = ATTC_GetProp(ps, "TeamID")
                    if myTeam ~= nil and psTeam ~= nil and tonumber(myTeam) == tonumber(psTeam) and tonumber(myTeam) > 0 then
                        return
                    end
                    local psk = ATTC_GetProp(ps, "PlayerKey") or ATTC_GetProp(ps, "PlayerId") or ATTC_GetProp(ps, "UID")
                    local keyStr = psk and ("PK_" .. tostring(psk)) or nil
                    local liveState = tonumber(ATTC_GetProp(ps, "LiveState"))
                    local bDead = (ATTC_GetProp(ps, "bDead") == true) or (ATTC_GetProp(ps, "bIsDead") == true) or (liveState and liveState >= 4)
                    if bDead then
                        if keyStr then deadKeys[keyStr] = true end
                        return
                    end
                    -- PlayerState üzerinde bağlı Pawn referansı varsa ekle:
                    for _, pField in ipairs({ "PawnPrivate", "PlayerCharacter", "MyPawn", "Owner" }) do
                        local linkedP = ATTC_GetProp(ps, pField)
                        if ATTC_Valid(linkedP) and linkedP ~= ps then
                            addPawnCandidate(linkedP)
                        end
                    end
                    for _, pFnName in ipairs({ "GetPlayerCharacter", "GetPawn", "GetK2_Pawn" }) do
                        local fn = ATTC_GetProp(ps, pFnName)
                        if type(fn) == "function" then
                            local okLP, linkedP = pcall(fn, ps)
                            if okLP and ATTC_Valid(linkedP) then addPawnCandidate(linkedP) end
                        end
                    end
                    -- PlayerState üzerinde doğrudan konum vektörü (Position / ParachuteLocation / LastKnownLocation) varsa:
                    if keyStr and not (ATTC_ZonePredictive.KnownMapEnemies[keyStr] and (now - (ATTC_ZonePredictive.KnownMapEnemies[keyStr].seenAt or 0)) < 2.0) then
                        for _, locField in ipairs({ "Position", "Location", "LastKnownLocation", "ParachuteLocation", "CurLocation", "MoveLocation" }) do
                            local lv = ATTC_GetProp(ps, locField)
                            if lv and tonumber(ATTC_GetProp(lv, "X")) and tonumber(ATTC_GetProp(lv, "Y")) then
                                local lx, ly = tonumber(ATTC_GetProp(lv, "X")), tonumber(ATTC_GetProp(lv, "Y"))
                                if math.abs(lx) > 100 or math.abs(ly) > 100 then
                                    local isAI = (ATTC_GetProp(ps, "bIsABot") == true or ATTC_GetProp(ps, "bIsAI") == true)
                                    local pName = tostring(ATTC_GetProp(ps, "PlayerName") or (isAI and "BOT" or "Oyuncu"))
                                    if #pName > 12 then pName = string.sub(pName, 1, 12) end
                                    ATTC_ZonePredictive.KnownMapEnemies[keyStr] = {
                                        key    = keyStr,
                                        x      = lx,
                                        y      = ly,
                                        z      = tonumber(ATTC_GetProp(lv, "Z")) or myZ,
                                        vx     = 0,
                                        vy     = 0,
                                        yaw    = 0,
                                        isAI   = isAI,
                                        inVeh  = false,
                                        hpPct  = 1.0,
                                        name   = pName,
                                        seenAt = now,
                                    }
                                    break
                                end
                            end
                        end
                    end
                end
                if type(pArr.Num) == "function" and type(pArr.Get) == "function" then
                    local okN, n = pcall(pArr.Num, pArr)
                    n = (okN and tonumber(n)) or 0
                    for i = 0, n - 1 do
                        local okG, ps = pcall(pArr.Get, pArr, i)
                        if okG and ps then checkPS(ps) end
                    end
                elseif type(pArr) == "table" then
                    for _, ps in pairs(pArr) do checkPS(ps) end
                end
            end
        end)

        local activeKeysNow = {}

        for i = 1, #candidatePawns do
            local ch = candidatePawns[i]
            if ATTC_ZonePredictive._IsPawnAlive(ch) then
                -- Sadece karakter aktörlerini al (Health, TeamID veya PlayerState olanlar):
                local hasCharProps = (ATTC_GetProp(ch, "Health") ~= nil)
                    or (ATTC_GetProp(ch, "TeamID") ~= nil)
                    or (ATTC_GetProp(ch, "PlayerState") ~= nil)
                if hasCharProps then
                    local eTeam = ATTC_ZonePredictive._GetPawnTeamID(ch)
                    local isSameTeam = false
                    if myTeam ~= nil and eTeam ~= nil then
                        local nMy, nEn = tonumber(myTeam), tonumber(eTeam)
                        if nMy and nEn then
                            isSameTeam = (nMy > 0 and nEn > 0 and nMy == nEn)
                        else
                            isSameTeam = (tostring(myTeam) ~= "" and tostring(myTeam) == tostring(eTeam))
                        end
                    end
                    if not isSameTeam then
                        local okL, eLoc = pcall(function() return ch:K2_GetActorLocation() end)
                        if okL and eLoc and tonumber(eLoc.X) and tonumber(eLoc.Y) then
                            local ex = tonumber(eLoc.X)
                            local ey = tonumber(eLoc.Y)
                            local ez = tonumber(eLoc.Z) or 0
                            if ex ~= 0 or ey ~= 0 then
                                local yawDeg = 0
                                local okR, eRot = pcall(function() return ch:K2_GetActorRotation() end)
                                if okR and eRot and tonumber(eRot.Yaw) then
                                    yawDeg = tonumber(eRot.Yaw)
                                end
                                local isAI = ATTC_ZonePredictive._IsPawnBot(ch)
                                local inVeh = (ATTC_GetProp(ch, "CurrentVehicle") ~= nil)
                                    or (ATTC_GetProp(ch, "bIsInVehicle") == true)
                                local hp = tonumber(ATTC_GetProp(ch, "Health") or 100) or 100
                                local maxHp = tonumber(ATTC_GetProp(ch, "HealthMax") or ATTC_GetProp(ch, "MaxHealth") or 100) or 100
                                if maxHp <= 0 then maxHp = 100 end
                                local hpPct = math.max(0.0, math.min(1.0, hp / maxHp))

                                local ddx = ex - myX
                                local ddy = ey - myY
                                local ddz = ez - myZ
                                local distM = math.max(1, math.floor(math.sqrt(ddx * ddx + ddy * ddy + ddz * ddz) / 100.0 + 0.5))
                                local shortName = ATTC_ZonePredictive._GetPawnShortName(ch, isAI)
                                local uKey = ATTC_ZonePredictive._GetEnemyUniqueKey(ch)

                                local prev = uKey and ATTC_ZonePredictive.KnownMapEnemies[uKey] or nil
                                local vx, vy = 0, 0
                                if prev and prev.seenAt and (now - prev.seenAt) > 0.05 and (now - prev.seenAt) < 5.0 then
                                    local dt = now - prev.seenAt
                                    vx = (ex - prev.x) / dt
                                    vy = (ey - prev.y) / dt
                                end

                                local entry = {
                                    key    = uKey,
                                    pawn   = ch,
                                    x      = ex,
                                    y      = ey,
                                    z      = ez,
                                    vx     = vx,
                                    vy     = vy,
                                    yaw    = yawDeg,
                                    isAI   = isAI,
                                    inVeh  = inVeh,
                                    hpPct  = hpPct,
                                    distM  = distM,
                                    name   = shortName,
                                    seenAt = now,
                                    isLive = true,
                                }

                                if uKey then
                                    activeKeysNow[uKey] = true
                                    ATTC_ZonePredictive.KnownMapEnemies[uKey] = entry
                                end

                                if isAI then
                                    botCnt = botCnt + 1
                                else
                                    realCnt = realCnt + 1
                                end
                                results[#results + 1] = entry
                            end
                        end
                    end
                end
            end
        end

        -- 5) 400m dışına çıktığı için UE4 tarafından anlık Pawn'ı gizlenen ama hayatta olan rakipleri
        --    KnownMapEnemies hafızasından (son bilinen + hız vektörü tahmini ile) haritada göstermeye devam et:
        for k, mem in pairs(ATTC_ZonePredictive.KnownMapEnemies) do
            if deadKeys[k] or (now - (mem.seenAt or 0)) > 180.0 then
                ATTC_ZonePredictive.KnownMapEnemies[k] = nil
            elseif not activeKeysNow[k] then
                -- Eğer pawn hala geçerliyse ve ölmüşse sil:
                if mem.pawn and ATTC_Valid(mem.pawn) and not ATTC_ZonePredictive._IsPawnAlive(mem.pawn) then
                    ATTC_ZonePredictive.KnownMapEnemies[k] = nil
                else
                    local dt = math.min(6.0, math.max(0.0, now - (mem.seenAt or now)))
                    local px = mem.x + (mem.vx or 0) * dt
                    local py = mem.y + (mem.vy or 0) * dt
                    local ddx = px - myX
                    local ddy = py - myY
                    local distM = math.max(1, math.floor(math.sqrt(ddx * ddx + ddy * ddy) / 100.0 + 0.5))
                    if mem.isAI then
                        botCnt = botCnt + 1
                    else
                        realCnt = realCnt + 1
                    end
                    results[#results + 1] = {
                        key    = k,
                        pawn   = mem.pawn,
                        x      = px,
                        y      = py,
                        z      = mem.z or myZ,
                        yaw    = mem.yaw or 0,
                        isAI   = mem.isAI,
                        inVeh  = mem.inVeh,
                        hpPct  = mem.hpPct or 1.0,
                        distM  = distM,
                        name   = mem.name or (mem.isAI and "BOT" or "Oyuncu"),
                        isLive = false,
                    }
                end
            end
        end
    end)

    ATTC_ZonePredictive.CachedMapEnemies  = results
    ATTC_ZonePredictive.MapRealEnemyCount = realCnt
    ATTC_ZonePredictive.MapBotEnemyCount  = botCnt
    return results
end

-- ============================================================================
-- ★ BÜYÜK HARİTA (EntireMapUI -> HoldEntireMapWidget.CanvasPanel_MapImageSize) ★
--   2 PROMPT ÖNCEKİ (1000969348.jpg) %100 KUSURSUZ ALAN ÇİZİM MOTORU + RAKİP RADARI
-- ============================================================================
function ATTC_ZonePredictive._GetMapCanvasAndMetrics(mapSelf)
    local holdW, mSelf, curMapUI = ATTC_ZonePredictive._ResolveMapContext(mapSelf)
    if not ATTC_Valid(holdW) then return nil end

    -- 2 Prompt önceki (1000969348.jpg) kusursuz çalışan orijinal harita Canvas'ı: CanvasPanel_MapImageSize!
    local mapCanvas = ATTC_GetProp(holdW, "CanvasPanel_MapImageSize")
        or ATTC_GetProp(holdW, "ExtraAddTopPanel")
        or ATTC_GetProp(holdW, "PlayerAddPanel")
    if not ATTC_Valid(mapCanvas) then return nil end

    local mapW, mapH = 638.0, 638.0
    local mapImg = ATTC_GetProp(holdW, "EntireMapImage")
    if ATTC_Valid(mapImg) then
        local imgSlot = ATTC_GetProp(mapImg, "Slot")
        if ATTC_Valid(imgSlot) and type(imgSlot.GetSize) == "function" then
            local okSz, sz = pcall(function() return imgSlot:GetSize() end)
            if okSz and sz and tonumber(sz.X) and tonumber(sz.X) > 100 then
                mapW = tonumber(sz.X)
                mapH = tonumber(sz.Y) or mapW
            end
        end
    end
    if mapW <= 100 then
        local mcSlot = ATTC_GetProp(mapCanvas, "Slot")
        if ATTC_Valid(mcSlot) and type(mcSlot.GetSize) == "function" then
            local okSz, sz = pcall(function() return mcSlot:GetSize() end)
            if okSz and sz and tonumber(sz.X) and tonumber(sz.X) > 100 then
                mapW = tonumber(sz.X)
                mapH = tonumber(sz.Y) or mapW
            end
        end
    end
    if mSelf then
        local curSz = ATTC_GetProp(mSelf, "MapCurSize")
        if curSz and tonumber(curSz.X) and tonumber(curSz.X) > 100 then
            mapW = tonumber(curSz.X)
            mapH = tonumber(curSz.Y) or mapW
        end
    end

    local initSize = (mSelf and ATTC_GetProp(mSelf, "MapInitSize")) or nil
    local initW = (initSize and tonumber(initSize.X) and tonumber(initSize.X) > 100 and tonumber(initSize.X))
        or (mSelf and tonumber(ATTC_GetProp(mSelf, "CurMapSize")))
        or 638.0

    local extent = (mSelf and tonumber(ATTC_GetProp(mSelf, "LevelLandScapeExtent"))) or 0
    if extent <= 1000 and ATTC_Valid(curMapUI) then
        local l2m = tonumber(ATTC_GetProp(curMapUI, "LevelToMapScaleC"))
        if l2m and l2m > 0 then
            extent = initW / l2m
        else
            local cl2m = tonumber(ATTC_GetProp(curMapUI, "CorrectLevelToMapScaleC"))
            if cl2m and cl2m > 0 then
                extent = mapW / cl2m
            end
        end
    end
    if extent <= 1000 then extent = 800000.0 end

    local centerWorldX = extent * 0.5
    local centerWorldY = extent * 0.5
    if ATTC_Valid(curMapUI) then
        local lc = ATTC_GetProp(curMapUI, "LevelLandScapeCenterC")
        if not lc and slua and type(slua.IndexReference) == "function" then
            local okR, ref = pcall(slua.IndexReference, curMapUI, "LevelLandScapeCenterC")
            if okR and ref then lc = ref end
        end
        if lc and tonumber(lc.X) and tonumber(lc.Y) then
            centerWorldX = tonumber(lc.X)
            centerWorldY = tonumber(lc.Y)
        end
    end

    local function worldToMapXY(wx, wy)
        if ATTC_Valid(curMapUI) and type(curMapUI.Calculate3dTo2dPosition) == "function" and mapW > 100 then
            local okC, pos2d = pcall(function() return curMapUI:Calculate3dTo2dPosition(MakeFVector(wx, wy, 0)) end)
            if okC and pos2d and tonumber(pos2d.X) and tonumber(pos2d.Y) then
                local px, py = tonumber(pos2d.X), tonumber(pos2d.Y)
                if (px ~= 0 or py ~= 0) and math.abs(px) <= mapW * 0.65 and math.abs(py) <= mapH * 0.65 then
                    return (mapW * 0.5) + px, (mapH * 0.5) + py
                end
            end
        end
        local u = 0.5 + ((wx - centerWorldX) / extent)
        local v = 0.5 + ((wy - centerWorldY) / extent)
        return u * mapW, v * mapH
    end

    return mapCanvas, mapW, mapH, extent, worldToMapXY, holdW, mSelf, curMapUI
end

-- 1000969348.jpg Fotoğrafındaki Kusursuz Harita Alan Çizici (HoldEntireMapWidget.CanvasPanel_MapImageSize Üzerine!):
function ATTC_ZonePredictive.DrawOnEntireMap(mapSelf, FutureCircles)
    if not _G.AttcModConfig or _G.AttcModConfig.ZonePredictiveEnabled == false or _G.AttcModConfig.ZonePredictiveMapRings == false then
        ATTC_ZonePredictive.HideCustomMapOverlay()
        return false
    end

    if not FutureCircles or #FutureCircles == 0 then
        local ok, fc = pcall(ATTC_ZoneMath.GetFutureWhiteCircles)
        if ok and fc and #fc > 0 then
            FutureCircles = fc
            ATTC_ZonePredictive.CachedCircles = fc
            ATTC_ZonePredictive.TargetZone    = fc[#fc]
        else
            FutureCircles = ATTC_ZonePredictive.CachedCircles
        end
    else
        ATTC_ZonePredictive.CachedCircles = FutureCircles
        ATTC_ZonePredictive.TargetZone    = FutureCircles[#FutureCircles]
    end

    if not FutureCircles or #FutureCircles == 0 then
        ATTC_ZonePredictive.HideCustomMapOverlay()
        return false
    end

    local mapCanvas, mapW, mapH, extent, worldToMapXY = ATTC_ZonePredictive._GetMapCanvasAndMetrics(mapSelf)
    if not ATTC_Valid(mapCanvas) then
        return false
    end

    local mp = ATTC_ZonePredictive.MapPool
    if mp.parent ~= mapCanvas then
        mp.segments = {}
        mp.lines    = {}
        mp.texts    = {}
        mp.parent   = mapCanvas
    end

    pcall(function()
        local segIdx  = 0
        local lineIdx = 0
        local textIdx = 0
        local totalC  = #FutureCircles
        local lp      = ATTC_ZoneMath.GetLocalPlayer()
        local myX, myY = nil, nil
        if ATTC_Valid(lp) and type(lp.K2_GetActorLocation) == "function" then
            local okL, myLoc = pcall(lp.K2_GetActorLocation, lp)
            if okL and myLoc and tonumber(myLoc.X) then
                myX = tonumber(myLoc.X)
                myY = tonumber(myLoc.Y)
            end
        end

        for idx, c in ipairs(FutureCircles) do
            local wx, wy, wr = tonumber(c.X), tonumber(c.Y), tonumber(c.R)
            if wx and wy and wr and wr > 0 then
                local cx, cy = worldToMapXY(wx, wy)
                local radPx  = (wr / extent) * mapW
                local isFinal = (idx == totalC)
                local col     = ATTC_ZonePredictive._GetPhaseColor(idx, totalC)
                local drawRad = math.max(isFinal and 4.5 or 3.0, radPx)
                local numSegs = (drawRad > 90) and 32 or ((drawRad > 25) and 24 or 16)
                local thick   = isFinal and 2.8 or 2.0

                segIdx = ATTC_ZonePredictive._DrawCircleOnPool(
                    mp.segments, segIdx, mapCanvas,
                    cx, cy, drawRad, numSegs, thick, col, isFinal and 94 or 90,
                    2, 2, mapW - 2, mapH - 2
                )

                if isFinal then
                    -- ★ Son Alan Merkez Kırmızı Elmas + Beyaz '+' Artı Hedefi (1000969348.jpg ile Birebir Aynı):
                    lineIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(mp.lines, lineIdx, mapCanvas, cx, cy, 10, 10, 45.0, col, 95)
                    lineIdx = ATTC_ZonePredictive._DrawLineOnPool(mp.lines, lineIdx, mapCanvas, cx - 7, cy, cx + 7, cy, 2.0, _ZP_Color(1, 1, 1, 1), 96)
                    lineIdx = ATTC_ZonePredictive._DrawLineOnPool(mp.lines, lineIdx, mapCanvas, cx, cy - 7, cx, cy + 7, 2.0, _ZP_Color(1, 1, 1, 1), 96)

                    local finalDistM = 0
                    if myX and myY then
                        local ddx = wx - myX
                        local ddy = wy - myY
                        finalDistM = math.max(1, math.floor(math.sqrt(ddx * ddx + ddy * ddy) / 100.0 + 0.5))
                        if _G.AttcModConfig.ZonePredictiveGuideLine ~= false then
                            local myPx, myPy = worldToMapXY(myX, myY)
                            lineIdx = ATTC_ZonePredictive._DrawLineOnPool(
                                mp.lines, lineIdx, mapCanvas,
                                myPx, myPy, cx, cy, 2.2,
                                _ZP_Color(1.00, 0.14, 0.22, 0.92), 93
                            )
                        end
                    end

                    local radM = math.max(1, math.floor(wr / 100.0 + 0.5))
                    local lblStr = (finalDistM > 0)
                        and string.format("★ SON ALAN (%dm | R:%dm)", finalDistM, radM)
                        or string.format("★ SON ALAN (R:%dm)", radM)
                    textIdx = ATTC_ZonePredictive._DrawTextOnPool(
                        mp.texts, textIdx, mapCanvas,
                        cx, math.max(14, cy - math.max(14, drawRad + 10)),
                        lblStr, 9,
                        _ZP_Color(1.0, 0.25, 0.30, 1.0), 97
                    )
                end
            end
        end

        ATTC_ZonePredictive._HidePoolItemsFrom(mp.segments, segIdx + 1)
        ATTC_ZonePredictive._HidePoolItemsFrom(mp.lines, lineIdx + 1)
        ATTC_ZonePredictive._HidePoolItemsFrom(mp.texts, textIdx + 1)
    end)

    return true
end

-- Büyük Harita (HoldEntireMapWidget.CanvasPanel_MapImageSize) Üzerine Rakip Noktalarını Çizici:
function ATTC_ZonePredictive.DrawEnemiesOnEntireMap(mapSelf)
    if not _G.AttcModConfig or _G.AttcModConfig.MapEnemyRadarEnabled == false then
        ATTC_ZonePredictive.HideMapEnemiesOverlay()
        return false
    end

    local mapCanvas, mapW, mapH, _, worldToMapXY = ATTC_ZonePredictive._GetMapCanvasAndMetrics(mapSelf)
    if not ATTC_Valid(mapCanvas) then
        return false
    end

    local ep = ATTC_ZonePredictive.MapEnemyPool
    if ep.parent ~= mapCanvas then
        ep.borders = {}
        ep.texts   = {}
        ep.parent  = mapCanvas
    end

    local bIdx = 0
    local tIdx = 0

    pcall(function()
        local enemies = {} -- Zone-only build: enemy radar scan disabled
        if not enemies or #enemies == 0 then return end

        local style   = tonumber(_G.AttcModConfig.MapEnemyRadarStyle) or 1
        local botDiff = (_G.AttcModConfig.MapEnemyBotColor ~= false)

        local colShadow   = _ZP_Color(0.00, 0.00, 0.00, 0.82)
        local colPureW    = _ZP_Color(1.00, 1.00, 1.00, 1.00)
        local colEnemyRed = _ZP_Color(1.00, 0.06, 0.14, 1.00)
        local colBotAmber = _ZP_Color(1.00, 0.68, 0.04, 1.00)
        local colVehCyan  = _ZP_Color(0.00, 0.95, 1.00, 0.95)
        local colHpGreen  = _ZP_Color(0.15, 1.00, 0.40, 0.98)
        local colHpBg     = _ZP_Color(0.05, 0.05, 0.05, 0.85)
        local colGold     = _ZP_Color(1.00, 0.88, 0.22, 1.00)

        local placedLabels = {}

        for i = 1, #enemies do
            local e = enemies[i]
            if e and tonumber(e.x) and tonumber(e.y) then
                if e.pawn and ATTC_Valid(e.pawn) then
                    local okEL, liveLoc = pcall(function() return e.pawn:K2_GetActorLocation() end)
                    if okEL and liveLoc and tonumber(liveLoc.X) then
                        e.x = tonumber(liveLoc.X)
                        e.y = tonumber(liveLoc.Y)
                    end
                    if style ~= 2 then
                        local okER, liveRot = pcall(function() return e.pawn:K2_GetActorRotation() end)
                        if okER and liveRot and tonumber(liveRot.Yaw) then
                            e.yaw = tonumber(liveRot.Yaw)
                        end
                    end
                end

                local mx, my = worldToMapXY(e.x, e.y)
                if mx >= 4 and mx <= (mapW - 4) and my >= 4 and my <= (mapH - 4) then
                    local useBotCol = (e.isAI and botDiff and style ~= 2)
                    local coreCol   = useBotCol and colBotAmber or colEnemyRed

                    if e.inVeh and style ~= 2 then
                        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(ep.borders, bIdx, mapCanvas, mx, my, 18.0, 18.0, 45.0, colVehCyan, 102)
                    end

                    if style ~= 2 and e.yaw and e.isLive ~= false then
                        local yawRad = math.rad(e.yaw)
                        local tipX = mx + math.cos(yawRad) * 11.5
                        local tipY = my + math.sin(yawRad) * 11.5
                        bIdx = ATTC_ZonePredictive._DrawLineOnPool(ep.borders, bIdx, mapCanvas, mx, my, tipX, tipY, 2.6, colPureW, 103)
                        bIdx = ATTC_ZonePredictive._DrawLineOnPool(ep.borders, bIdx, mapCanvas, mx, my, tipX, tipY, 1.4, coreCol, 104)
                    end

                    -- Fotoğraftaki Beyaz Çerçeveli Parlak Kırmızı Yuvarlak Nokta (⚪ + 🔴):
                    bIdx = ATTC_ZonePredictive._DrawRoundDotOnPool(ep.borders, bIdx, mapCanvas, mx, my, 15.0, colShadow, 104)
                    bIdx = ATTC_ZonePredictive._DrawRoundDotOnPool(ep.borders, bIdx, mapCanvas, mx, my, 12.6, colPureW, 105)
                    bIdx = ATTC_ZonePredictive._DrawRoundDotOnPool(ep.borders, bIdx, mapCanvas, mx, my, 8.6, coreCol, 106)
                    bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(ep.borders, bIdx, mapCanvas, mx, my, 2.4, 2.4, 45.0, colPureW, 107)

                    if style == 3 then
                        local barW = 20.0
                        local barH = 3.0
                        local barY = my - 10.5
                        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(ep.borders, bIdx, mapCanvas, mx, barY, barW + 2, barH + 1.5, 0.0, colHpBg, 108)
                        local fillW = math.max(2.0, barW * (e.hpPct or 1.0))
                        local hpCol = (e.hpPct and e.hpPct < 0.35) and colEnemyRed or colHpGreen
                        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(ep.borders, bIdx, mapCanvas, (mx - barW * 0.5) + fillW * 0.5, barY, fillW, barH, 0.0, hpCol, 109)
                    end

                    if style == 1 or style == 3 then
                        local overlap = false
                        for k = 1, #placedLabels do
                            local pl = placedLabels[k]
                            local ddx = mx - pl.x
                            local ddy = my - pl.y
                            if (ddx * ddx + ddy * ddy) < (20.0 * 20.0) then
                                overlap = true
                                break
                            end
                        end
                        if not overlap then
                            placedLabels[#placedLabels + 1] = { x = mx, y = my }
                            local lblText
                            if style == 3 then
                                lblText = string.format("%s [%dm]", e.name or (e.isAI and "BOT" or "Enemy"), e.distM or 0)
                            else
                                if e.inVeh then
                                    lblText = string.format("🚗%dm", e.distM or 0)
                                elseif e.isAI and botDiff then
                                    lblText = string.format("🤖%dm", e.distM or 0)
                                else
                                    lblText = string.format("%dm", e.distM or 0)
                                end
                            end
                            local lblCol = useBotCol and colGold or colPureW
                            tIdx = ATTC_ZonePredictive._DrawTextOnPool(ep.texts, tIdx, mapCanvas, mx, my + 12.0, lblText, 8, lblCol, 110)
                        end
                    end
                end
            end
        end
    end)

    ATTC_ZonePredictive._HidePoolItemsFrom(ep.borders, bIdx + 1)
    ATTC_ZonePredictive._HidePoolItemsFrom(ep.texts, tIdx + 1)
    return true
end

-- ============================================================================
-- ★ HARİTA AÇILINCA ÇIKAN, HARİTA KAPANINCA KAPANAN İNTERAKTİF AÇ/KAPA TUŞU ★
-- (Sadece 3 hafif buton kutusu çizer; harita halkalarını her karede yeniden çizmez -> 0 Kasma!)
-- ============================================================================
function ATTC_ZonePredictive.OnToggleMapEnemyRadarClicked()
    local now = _AttcNowClock()
    if (now - (ATTC_ZonePredictive._LastToggleClickAt or -999)) < 0.22 then
        return
    end
    ATTC_ZonePredictive._LastToggleClickAt = now

    _G.AttcModConfig = _G.AttcModConfig or {}
    _G.AttcModConfig.MapEnemyRadarEnabled = not (_G.AttcModConfig.MapEnemyRadarEnabled ~= false)
    if _G.SaveModSettings then pcall(_G.SaveModSettings) end
    ATTC_ZonePredictive.DrawEnemiesOnEntireMap(nil)
    if Notify then
        pcall(Notify, _G.AttcModConfig.MapEnemyRadarEnabled
            and "🟢 Harita Rakip Radarı: AÇIK"
            or "⚪ Harita Rakip Radarı: KAPALI")
    end
end

function ATTC_ZonePredictive.OnCycleMapRadarStyleClicked()
    local now = _AttcNowClock()
    if (now - (ATTC_ZonePredictive._LastToggleClickAt or -999)) < 0.22 then
        return
    end
    ATTC_ZonePredictive._LastToggleClickAt = now

    _G.AttcModConfig = _G.AttcModConfig or {}
    local curStyle = tonumber(_G.AttcModConfig.MapEnemyRadarStyle) or 1
    local nextStyle = (curStyle % 3) + 1
    _G.AttcModConfig.MapEnemyRadarStyle = nextStyle
    if _G.SaveModSettings then pcall(_G.SaveModSettings) end
    ATTC_ZonePredictive.DrawEnemiesOnEntireMap(nil)
    if Notify then
        local names = { [1] = "PRO TAKTİK (Yön + Mesafe)", [2] = "SADE FOTOĞRAF (🔴 Nokta)", [3] = "TAM DETAY (İsim + Can + Mesafe)" }
        pcall(Notify, "🎨 Harita Radar Stili: " .. (names[nextStyle] or "PRO"))
    end
end

function ATTC_ZonePredictive.OnToggleMapZoneRingsClicked()
    local now = _AttcNowClock()
    if (now - (ATTC_ZonePredictive._LastToggleClickAt or -999)) < 0.22 then
        return
    end
    ATTC_ZonePredictive._LastToggleClickAt = now

    _G.AttcModConfig = _G.AttcModConfig or {}
    _G.AttcModConfig.ZonePredictiveMapRings = not (_G.AttcModConfig.ZonePredictiveMapRings ~= false)
    if _G.AttcModConfig.ZonePredictiveMapRings then
        _G.AttcModConfig.ZonePredictiveEnabled = true
    end
    if _G.SaveModSettings then pcall(_G.SaveModSettings) end
    ATTC_ZonePredictive.DrawOnEntireMap(nil, ATTC_ZonePredictive.CachedCircles)
    if Notify then
        pcall(Notify, _G.AttcModConfig.ZonePredictiveMapRings
            and "⭕ Harita Güvenli Alan Halkaları: AÇIK"
            or "⚪ Harita Güvenli Alan Halkaları: KAPALI")
    end
end

function ATTC_ZonePredictive._PollMapButtonsTouch(pc, tp, scaleX, scaleY, offX, offY)
    if not tp or type(tp.hitboxes) ~= "table" or not ATTC_Valid(pc) then return end
    pcall(function()
        local gits = ATTC_GetProp(pc, "GetInputTouchState")
        if type(gits) == "function" then
            local okT, tx, ty, isDown = pcall(gits, pc, 0)
            if okT and type(tx) == "number" and type(ty) == "number" then
                local downNow = (isDown == true or isDown == 1) and (tx > 1 or ty > 1)
                if downNow and not ATTC_ZonePredictive._WasTouchDown then
                    ATTC_ZonePredictive._WasTouchDown = true
                    local cx = tx * (scaleX or 1.0) + (offX or 0.0)
                    local cy = ty * (scaleY or 1.0) + (offY or 0.0)
                    for i = 1, #tp.hitboxes do
                        local b = tp.hitboxes[i]
                        if b and b.active and b.width > 0 then
                            if cx >= (b.x - 8) and cx <= (b.x + b.width + 8)
                                and cy >= (b.y - 8) and cy <= (b.y + b.height + 8) then
                                if type(b.cb) == "function" then pcall(b.cb) end
                                break
                            end
                        end
                    end
                elseif not downNow then
                    ATTC_ZonePredictive._WasTouchDown = false
                end
            end
        end
    end)
end

function ATTC_ZonePredictive.RenderMapToggleButtonsOnly(pc, scaleX, scaleY, offX, offY, vpW, vpH)
    if not ATTC_ZonePredictive.IsEntireMapOpen() then
        ATTC_ZonePredictive.HideTopMapOverlay()
        return false
    end

    local espCanvas = ATTC_ZonePredictive._ResolveESPCanvas()
    if not ATTC_Valid(espCanvas) then return false end

    local tp = ATTC_ZonePredictive.TopMapPool
    if tp.parent ~= espCanvas then
        tp.borders  = {}
        tp.texts    = {}
        tp.hitboxes = {}
        tp.parent   = espCanvas
    end

    local bIdx = 0
    local tIdx = 0

    pcall(function()
        local canvasW = (vpW or 1920.0) * (scaleX or 1.0)
        local canvasH = (vpH or 1080.0) * (scaleY or 1.0)
        local clipMaxX = canvasW - (canvasH * 0.1867) + (offX or 0.0)
        local clipMinX = clipMaxX - canvasH
        local clipMinY = (offY or 0.0)

        local panelW = 196.0
        local btnH   = 32.0
        local panelX = clipMinX - panelW - 8.0
        if panelX < 10.0 then panelX = clipMinX + 10.0 end
        local panelY = clipMinY + 280.0

        local radarOn = (_G.AttcModConfig.MapEnemyRadarEnabled ~= false)
        local style   = tonumber(_G.AttcModConfig.MapEnemyRadarStyle) or 1
        local zonesOn = (_G.AttcModConfig.ZonePredictiveEnabled ~= false and _G.AttcModConfig.ZonePredictiveMapRings ~= false)
        local realCnt = ATTC_ZonePredictive.MapRealEnemyCount or 0
        local botCnt  = ATTC_ZonePredictive.MapBotEnemyCount or 0

        local colBgDark     = _ZP_Color(0.04, 0.07, 0.12, 0.92)
        local colBorderOn   = _ZP_Color(0.10, 0.95, 0.48, 0.96)
        local colBorderOff  = _ZP_Color(0.95, 0.20, 0.28, 0.90)
        local colBorderCyan = _ZP_Color(0.00, 0.85, 1.00, 0.90)
        local colWhite      = _ZP_Color(1.00, 1.00, 1.00, 1.00)
        local colGold       = _ZP_Color(1.00, 0.88, 0.22, 1.00)
        local colMuted      = _ZP_Color(0.75, 0.82, 0.90, 0.95)

        -- TUŞ 1: RAKİP HARİTA RADARI [AÇIK / KAPALI]
        local btn1X, btn1Y = panelX, panelY
        local btn1Col = radarOn and colBorderOn or colBorderOff
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn1X + panelW * 0.5, btn1Y + btnH * 0.5, panelW, btnH, 0.0, colBgDark, 240)
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn1X + 4.0, btn1Y + btnH * 0.5, 5.0, btnH - 4.0, 0.0, btn1Col, 242)
        local btn1Txt = radarOn and string.format("🟢 RAKİP HARİTA: AÇIK (%d/%d)", realCnt, botCnt) or "🔴 RAKİP HARİTA: KAPALI"
        tIdx = ATTC_ZonePredictive._DrawTextOnPool(tp.texts, tIdx, espCanvas, btn1X + panelW * 0.5 + 3.0, btn1Y + btnH * 0.5, btn1Txt, 9, radarOn and colWhite or colMuted, 245)
        tp.hitboxes[1] = { x = btn1X, y = btn1Y, width = panelW, height = btnH, active = true, cb = ATTC_ZonePredictive.OnToggleMapEnemyRadarClicked }

        -- TUŞ 2: STİL DEĞİŞTİRME
        local btn2X, btn2Y = panelX, btn1Y + btnH + 6.0
        local styleNames = { [1] = "🎨 STİL: PRO (Yön+Mesafe)", [2] = "🎨 STİL: FOTOĞRAF (🔴 Sade)", [3] = "🎨 STİL: DETAY (İsim+Can)" }
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn2X + panelW * 0.5, btn2Y + btnH * 0.5, panelW, btnH, 0.0, colBgDark, 240)
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn2X + 4.0, btn2Y + btnH * 0.5, 5.0, btnH - 4.0, 0.0, colGold, 242)
        tIdx = ATTC_ZonePredictive._DrawTextOnPool(tp.texts, tIdx, espCanvas, btn2X + panelW * 0.5 + 3.0, btn2Y + btnH * 0.5, styleNames[style] or styleNames[1], 9, colGold, 245)
        tp.hitboxes[2] = { x = btn2X, y = btn2Y, width = panelW, height = btnH, active = true, cb = ATTC_ZonePredictive.OnCycleMapRadarStyleClicked }

        -- TUŞ 3: HARİTA ALAN TAHMİNİ [AÇIK / KAPALI]
        local btn3X, btn3Y = panelX, btn2Y + btnH + 6.0
        local zCol = zonesOn and colBorderCyan or colBorderOff
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn3X + panelW * 0.5, btn3Y + btnH * 0.5, panelW, btnH, 0.0, colBgDark, 240)
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(tp.borders, bIdx, espCanvas, btn3X + 4.0, btn3Y + btnH * 0.5, 5.0, btnH - 4.0, 0.0, zCol, 242)
        tIdx = ATTC_ZonePredictive._DrawTextOnPool(tp.texts, tIdx, espCanvas, btn3X + panelW * 0.5 + 3.0, btn3Y + btnH * 0.5, zonesOn and "⭕ ALAN TAHMİNİ: AÇIK" or "⚪ ALAN TAHMİNİ: KAPALI", 9, zonesOn and colBorderCyan or colMuted, 245)
        tp.hitboxes[3] = { x = btn3X, y = btn3Y, width = panelW, height = btnH, active = true, cb = ATTC_ZonePredictive.OnToggleMapZoneRingsClicked }

        ATTC_ZonePredictive._PollMapButtonsTouch(pc, tp, scaleX, scaleY, offX, offY)
    end)

    ATTC_ZonePredictive._HidePoolItemsFrom(tp.borders, bIdx + 1)
    ATTC_ZonePredictive._HidePoolItemsFrom(tp.texts, tIdx + 1)
    return true
end

-- ============================================================================
-- ★ SON ALANIN TAM ORTASINA HER ZAMAN RENDER ALINAN 3D KIRMIZI İNFO İŞARETİ ★
-- (Sıfır kasma için sadece 3D Kırmızı Pin + Harita Açıkken 3 Kutu Tuş günceller!)
-- ============================================================================
function ATTC_ZonePredictive.RenderRealtimeHUD(pc, localPlayer)
    -- Screen clutter disabled: never draw the 3D last-zone pin or its three-line label.
    pcall(ATTC_ZonePredictive.HideRedPin3D)
    pcall(ATTC_ZonePredictive.HideTopMapOverlay)
    pcall(ATTC_ZonePredictive.HideHudRadar)
    return false

    pc = ATTC_Valid(pc) and pc or ATTC_ZoneMath.GetPlayerController()
    localPlayer = ATTC_Valid(localPlayer) and localPlayer or ATTC_ZoneMath.GetLocalPlayer()
    if not ATTC_Valid(pc) or not ATTC_Valid(localPlayer) or not _G.ATTC_IsMatchFullyLoadedAndReady(localPlayer) then
        ATTC_ZonePredictive.HideRedPin3D()
        ATTC_ZonePredictive.HideTopMapOverlay()
        return
    end

    local now = _AttcNowClock()
    if (now - (ATTC_ZonePredictive.LastRedPinClock or -999)) < 0.028 then
        return
    end
    ATTC_ZonePredictive.LastRedPinClock = now

    local espV2  = rawget(_G, "__ATTC_ESP_V2") or rawget(_G, "AttcEspV2Runtime")
    local scaleX = (type(espV2) == "table" and espV2._CanvasScaleX) or 1.0
    local scaleY = (type(espV2) == "table" and espV2._CanvasScaleY) or 1.0
    local offX   = (type(espV2) == "table" and espV2._CanvasOffsetX) or 0.0
    local offY   = (type(espV2) == "table" and espV2._CanvasOffsetY) or 0.0
    local vpW    = (type(espV2) == "table" and espV2._CachedViewportW) or 1920.0
    local vpH    = (type(espV2) == "table" and espV2._CachedViewportH) or 1080.0

    if not ATTC_ZonePredictive.TargetZone or (now - (ATTC_ZonePredictive.LastCircleCacheAt or -999)) > 1.0 then
        ATTC_ZonePredictive.LastCircleCacheAt = now
        local okF, fc = pcall(ATTC_ZoneMath.GetFutureWhiteCircles, 1)
        if okF and fc and #fc > 0 then
            ATTC_ZonePredictive.CachedCircles = fc
            ATTC_ZonePredictive.TargetZone = fc[#fc]
        end
    end

    -- Harita açıkken sadece 3 hafif tuşu kontrol et ve her 0.25sn'de bir harita üstü rakipleri/halkaları güncelle:
    if ATTC_ZonePredictive.IsEntireMapOpen() then
        pcall(ATTC_ZonePredictive.RenderMapToggleButtonsOnly, pc, scaleX, scaleY, offX, offY, vpW, vpH)
        if (now - (ATTC_ZonePredictive.LastMapDrawClock or -999)) >= 0.25 then
            ATTC_ZonePredictive.LastMapDrawClock = now
            pcall(ATTC_ZonePredictive.DrawOnEntireMap, nil, ATTC_ZonePredictive.CachedCircles)
            pcall(ATTC_ZonePredictive.DrawEnemiesOnEntireMap, nil)
        end
    else
        ATTC_ZonePredictive.HideTopMapOverlay()
    end

    if not _G.AttcModConfig or _G.AttcModConfig.ZonePredictiveEnabled == false or _G.AttcModConfig.ZonePredictiveRedPin3D == false then
        ATTC_ZonePredictive.HideRedPin3D()
        return
    end

    local targetZ = ATTC_ZonePredictive.TargetZone
    if not targetZ or not tonumber(targetZ.X) or not tonumber(targetZ.Y) then
        ATTC_ZonePredictive.HideRedPin3D()
        return
    end

    local canvas = ATTC_ZonePredictive._ResolveESPCanvas()
    if not ATTC_Valid(canvas) then return end

    local rp = ATTC_ZonePredictive.RedPinPool
    if rp.parent ~= canvas then
        rp.borders = {}
        rp.texts   = {}
        rp.parent  = canvas
    end

    pcall(function()
        local okL, myLoc = pcall(function() return localPlayer:K2_GetActorLocation() end)
        if not okL or not myLoc or not tonumber(myLoc.X) then return end
        local myX = tonumber(myLoc.X) or 0
        local myY = tonumber(myLoc.Y) or 0
        local myZ = tonumber(myLoc.Z) or 0

        local fx = tonumber(targetZ.X)
        local fy = tonumber(targetZ.Y)
        local fr = tonumber(targetZ.R) or 1500
        local dx = fx - myX
        local dy = fy - myY
        local distM = math.max(1, math.floor(math.sqrt(dx * dx + dy * dy) / 100.0 + 0.5))
        local radM  = math.max(1, math.floor(fr / 100.0 + 0.5))

        local worldVec = MakeFVector(fx, fy, myZ + 40.0)
        local pix2D = _ZP_V2(0, 0)
        local validProj = false
        local projFn = ATTC_GetProp(pc, "ProjectWorldLocationToScreen")
        if type(projFn) == "function" then
            local okP, onScr, outV = pcall(projFn, pc, worldVec, pix2D, true)
            if (type(outV) == "table" or type(outV) == "userdata") and outV.X and outV.Y then
                pix2D.X, pix2D.Y = outV.X, outV.Y
            end
            local px, py = tonumber(pix2D.X) or 0, tonumber(pix2D.Y) or 0
            validProj = okP and (onScr == true or onScr == 1)
                and (px ~= 0 or py ~= 0)
                and px >= -30 and px <= (vpW + 30)
                and py >= -30 and py <= (vpH + 30)
        end

        local bIdx = 0
        local colRedBright = _ZP_Color(1.00, 0.10, 0.18, 0.98)
        local colRedDark   = _ZP_Color(0.16, 0.01, 0.03, 0.94)
        local colGold      = _ZP_Color(1.00, 0.92, 0.20, 1.00)
        local colWhite     = _ZP_Color(1.00, 1.00, 1.00, 1.00)

        local cx, cy = 0, 0
        local labelX, labelY = 0, 0

        if validProj then
            cx = pix2D.X * scaleX + offX
            cy = pix2D.Y * scaleY + offY
            local diamondY = cy - 52.0

            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, cy, 7, 7, 45.0, colRedBright, 110)
            bIdx = ATTC_ZonePredictive._DrawLineOnPool(rp.borders, bIdx, canvas, cx, cy, cx, diamondY + 14.0, 2.5, colRedBright, 110)

            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, diamondY, 26, 26, 45.0, colRedBright, 111)
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, diamondY, 18, 18, 45.0, colRedDark, 112)
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, diamondY, 7, 7, 45.0, colGold, 113)

            labelX = cx
            labelY = diamondY - 26.0
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, labelX, labelY, 118, 20, 0.0, colRedDark, 111)
            bIdx = ATTC_ZonePredictive._DrawLineOnPool(rp.borders, bIdx, canvas, labelX - 59, labelY - 10, labelX + 59, labelY - 10, 2.0, colRedBright, 112)
        else
            local yawDeg = 0
            local getRot = ATTC_GetProp(pc, "GetControlRotation")
            if type(getRot) == "function" then
                local okR, rot = pcall(getRot, pc)
                if okR and rot and rot.Yaw then yawDeg = tonumber(rot.Yaw) or 0 end
            end
            local yawRad = math.rad(yawDeg)
            local fwd = dx * math.cos(yawRad) + dy * math.sin(yawRad)
            local rgt = -dx * math.sin(yawRad) + dy * math.cos(yawRad)
            local dirX, dirY = rgt, -fwd
            local dLen = math.sqrt(dirX * dirX + dirY * dirY)
            if dLen < 0.001 then dirX, dirY = 0, -1 else dirX, dirY = dirX / dLen, dirY / dLen end

            local cW = vpW * scaleX
            local cH = vpH * scaleY
            local halfW = cW * 0.5
            local halfH = cH * 0.5
            local maxRX = math.max(100.0, halfW - 85.0)
            local maxRY = math.max(80.0, halfH - 85.0)
            local tx = (math.abs(dirX) > 0.0001) and (maxRX / math.abs(dirX)) or 999999.0
            local ty = (math.abs(dirY) > 0.0001) and (maxRY / math.abs(dirY)) or 999999.0
            local t = math.min(tx, ty)

            cx = halfW + dirX * t + offX
            cy = halfH + dirY * t + offY

            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, cy, 26, 26, 45.0, colRedBright, 111)
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, cy, 18, 18, 45.0, colRedDark, 112)
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, cx, cy, 7, 7, 45.0, colGold, 113)

            local tipX = cx + dirX * 24.0
            local tipY = cy + dirY * 24.0
            local perpX, perpY = -dirY * 7.0, dirX * 7.0
            local baseX = cx + dirX * 14.0
            local baseY = cy + dirY * 14.0
            bIdx = ATTC_ZonePredictive._DrawLineOnPool(rp.borders, bIdx, canvas, baseX + perpX, baseY + perpY, tipX, tipY, 3.0, colRedBright, 113)
            bIdx = ATTC_ZonePredictive._DrawLineOnPool(rp.borders, bIdx, canvas, baseX - perpX, baseY - perpY, tipX, tipY, 3.0, colRedBright, 113)

            labelX = cx
            labelY = (dirY > 0.3) and (cy - 26.0) or (cy + 26.0)
            bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(rp.borders, bIdx, canvas, labelX, labelY, 118, 20, 0.0, colRedDark, 111)
        end

        local tPin = rp.texts[1]
        if not tPin or not ATTC_Valid(tPin.w) or not ATTC_Valid(tPin.slot) then
            tPin = ATTC_ZonePredictive._CreateTextOnCanvas(canvas, 10, 114)
            rp.texts[1] = tPin
        end
        if tPin then
            local infoStr = string.format("★ SON ALAN %dm (R:%dm)", distM, radM)
            tPin.w:SetText(infoStr)
            ATTC_ZonePredictive._SetTextColor(tPin.w, colWhite)
            tPin.slot:SetPosition(_ZP_V2(labelX, labelY))
            ATTC_ZonePredictive._SetWidgetVis(tPin.w, true)
        end

        ATTC_ZonePredictive._HidePoolItemsFrom(rp.borders, bIdx + 1)
        ATTC_ZonePredictive._HidePoolItemsFrom(rp.texts, 2)
    end)
end

-- ============================================================================
-- EKRAN ÜSTÜ (SOL ÜST KÖŞE) TAKTİK GÜVENLİ ALAN RADARI (1000969348.jpg BİREBİR)
-- ============================================================================
function ATTC_ZonePredictive.UpdateHudRadar(FutureCircles)
    -- The small top-left tactical radar is intentionally disabled.
    pcall(ATTC_ZonePredictive.HideHudRadar)
    return false

    if not _G.AttcModConfig or _G.AttcModConfig.ZonePredictiveEnabled == false or _G.AttcModConfig.ZonePredictiveHudRadar == false then
        ATTC_ZonePredictive.HideHudRadar()
        return false
    end

    local lp = ATTC_ZoneMath.GetLocalPlayer()
    if not ATTC_Valid(lp) or not _G.ATTC_IsMatchFullyLoadedAndReady(lp) then
        ATTC_ZonePredictive.HideHudRadar()
        return false
    end

    if not FutureCircles then
        local ok, fc = pcall(ATTC_ZoneMath.GetFutureWhiteCircles)
        if ok then FutureCircles = fc end
    end
    if not FutureCircles or #FutureCircles == 0 then
        ATTC_ZonePredictive.HideHudRadar()
        return false
    end

    local canvas = ATTC_ZonePredictive._ResolveESPCanvas()
    if not ATTC_Valid(canvas) then return false end

    local hp = ATTC_ZonePredictive.HudPool
    if hp.parent ~= canvas then
        hp.bg       = nil
        hp.border   = {}
        hp.segments = {}
        hp.lines    = {}
        hp.texts    = {}
        hp.parent   = canvas
    end

    pcall(function()
        local boxX = 52.0
        local boxY = 54.0
        local boxW = 212.0
        local boxH = 212.0
        local centerRX = boxX + boxW * 0.5
        local centerRY = boxY + boxH * 0.5 + 8.0
        local usableHalf = (boxW * 0.5) - 18.0

        local bIdx = 0
        bIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(
            hp.border, bIdx, canvas,
            boxX + boxW * 0.5, boxY + boxH * 0.5, boxW, boxH, 0.0,
            _ZP_Color(0.03, 0.05, 0.09, 0.68), 80
        )

        local bCol = _ZP_Color(0.0, 0.85, 1.0, 0.82)
        bIdx = ATTC_ZonePredictive._DrawLineOnPool(hp.border, bIdx, canvas, boxX, boxY, boxX + boxW, boxY, 1.8, bCol, 81)
        bIdx = ATTC_ZonePredictive._DrawLineOnPool(hp.border, bIdx, canvas, boxX + boxW, boxY, boxX + boxW, boxY + boxH, 1.8, bCol, 81)
        bIdx = ATTC_ZonePredictive._DrawLineOnPool(hp.border, bIdx, canvas, boxX + boxW, boxY + boxH, boxX, boxY + boxH, 1.8, bCol, 81)
        bIdx = ATTC_ZonePredictive._DrawLineOnPool(hp.border, bIdx, canvas, boxX, boxY + boxH, boxX, boxY, 1.8, bCol, 81)
        ATTC_ZonePredictive._HidePoolItemsFrom(hp.border, bIdx + 1)

        local outerC = FutureCircles[1]
        local finalC = FutureCircles[#FutureCircles]
        local refX = tonumber(outerC.X) or 0
        local refY = tonumber(outerC.Y) or 0
        local maxSpan = math.max(tonumber(outerC.R) or 10000, 2500) * 1.12

        local myX, myY = nil, nil
        if type(lp.K2_GetActorLocation) == "function" then
            local okL, myLoc = pcall(lp.K2_GetActorLocation, lp)
            if okL and myLoc and tonumber(myLoc.X) then
                myX = tonumber(myLoc.X)
                myY = tonumber(myLoc.Y)
                local distFromRef = math.max(math.abs(myX - refX), math.abs(myY - refY)) * 1.15
                if distFromRef > maxSpan and distFromRef < (maxSpan * 2.8) then
                    maxSpan = distFromRef
                end
            end
        end

        local worldToRadarScale = usableHalf / maxSpan
        local segIdx  = 0
        local lineIdx = 0
        local totalC  = #FutureCircles

        for idx, c in ipairs(FutureCircles) do
            local wx, wy, wr = tonumber(c.X), tonumber(c.Y), tonumber(c.R)
            if wx and wy and wr and wr > 0 then
                local rx = centerRX + (wx - refX) * worldToRadarScale
                local ry = centerRY + (wy - refY) * worldToRadarScale
                local rRad = math.max((idx == totalC) and 4.0 or 2.5, wr * worldToRadarScale)
                local col = ATTC_ZonePredictive._GetPhaseColor(idx, totalC)
                local numSegs = (rRad > 45) and 24 or ((rRad > 18) and 18 or 12)
                local thick = (idx == totalC) and 2.6 or 1.9

                segIdx = ATTC_ZonePredictive._DrawCircleOnPool(
                    hp.segments, segIdx, canvas,
                    rx, ry, rRad, numSegs, thick, col, (idx == totalC) and 86 or 83,
                    boxX + 2, boxY + 20, boxX + boxW - 2, boxY + boxH - 2
                )

                if idx == totalC then
                    lineIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(hp.lines, lineIdx, canvas, rx, ry, 7, 7, 45.0, col, 87)
                end
            end
        end

        local finalDistM = 0
        if myX and myY and finalC then
            local fx, fy = tonumber(finalC.X) or refX, tonumber(finalC.Y) or refY
            local ddx = fx - myX
            local ddy = fy - myY
            finalDistM = math.floor(math.sqrt(ddx * ddx + ddy * ddy) / 100.0 + 0.5)

            local pRx = math.max(boxX + 6, math.min(boxX + boxW - 6, centerRX + (myX - refX) * worldToRadarScale))
            local pRy = math.max(boxY + 24, math.min(boxY + boxH - 6, centerRY + (myY - refY) * worldToRadarScale))
            local fRx = centerRX + (fx - refX) * worldToRadarScale
            local fRy = centerRY + (fy - refY) * worldToRadarScale

            if _G.AttcModConfig.ZonePredictiveGuideLine ~= false then
                lineIdx = ATTC_ZonePredictive._DrawLineOnPool(
                    hp.lines, lineIdx, canvas,
                    pRx, pRy, fRx, fRy, 2.2,
                    _ZP_Color(1.00, 0.14, 0.20, 0.95), 85
                )
            end
            lineIdx = ATTC_ZonePredictive._DrawBoxOrDiamondOnPool(
                hp.lines, lineIdx, canvas,
                pRx, pRy, 6, 6, 45.0,
                _ZP_Color(0.15, 1.00, 0.35, 1.00), 88
            )
        end

        local tTitle = hp.texts[1]
        if not tTitle or not ATTC_Valid(tTitle.w) or not ATTC_Valid(tTitle.slot) then
            tTitle = ATTC_ZonePredictive._CreateTextOnCanvas(canvas, 10, 89)
            hp.texts[1] = tTitle
        end
        if tTitle then
            local finalRadM = math.max(1, math.floor((tonumber(finalC.R) or 1500) / 100.0 + 0.5))
            local curPhaseNum = (tonumber(outerC.Phase) or 0) + 1
            local hdrText = string.format("SAFE ZONE [Faz %d] ★ Son:%dm (R:%dm)", curPhaseNum, finalDistM, finalRadM)
            tTitle.w:SetText(hdrText)
            ATTC_ZonePredictive._SetTextColor(tTitle.w, _ZP_Color(1.0, 0.95, 0.30, 1.0))
            tTitle.slot:SetPosition(_ZP_V2(boxX + boxW * 0.5, boxY + 11.0))
            ATTC_ZonePredictive._SetWidgetVis(tTitle.w, true)
        end

        ATTC_ZonePredictive._HidePoolItemsFrom(hp.segments, segIdx + 1)
        ATTC_ZonePredictive._HidePoolItemsFrom(hp.lines, lineIdx + 1)
        ATTC_ZonePredictive._HidePoolItemsFrom(hp.texts, 2)
    end)
    return true
end

function ATTC_ZonePredictive.ShowFutureWhiteCircles(mapSelf)
    if mapSelf then ATTC_ZonePredictive._ResolveMapContext(mapSelf) end
    if not _G.ATTC_IsMatchFullyLoadedAndReady() then
        return false
    end

    local Ok, FutureCircles = pcall(function() return ATTC_ZoneMath.GetFutureWhiteCircles() end)
    if Ok and FutureCircles and #FutureCircles > 0 then
        ATTC_ZonePredictive.CachedCircles  = FutureCircles
        ATTC_ZonePredictive.TargetZone     = FutureCircles[#FutureCircles]
        ATTC_ZonePredictive.LastDrawnPhase = FutureCircles[1].Phase or 0
        ATTC_ZonePredictive.LastDrawnRad   = math.floor(tonumber(FutureCircles[1].R) or 0)
    end

    -- 1) Büyük Harita (HoldEntireMapWidget.CanvasPanel_MapImageSize) üzerine çiz:
    if _G.AttcModConfig and _G.AttcModConfig.ZonePredictiveEnabled ~= false then
        ATTC_ZonePredictive.DrawOnEntireMap(mapSelf, ATTC_ZonePredictive.CachedCircles)
        ATTC_ZonePredictive.UpdateHudRadar(ATTC_ZonePredictive.CachedCircles)
    else
        ATTC_ZonePredictive.HideCustomMapOverlay()
        ATTC_ZonePredictive.HideHudRadar()
    end

    -- 2) Harita açıkken rakipleri de harita üzerine çiz:
    if ATTC_ZonePredictive.IsEntireMapOpen(mapSelf) then
        ATTC_ZonePredictive.DrawEnemiesOnEntireMap(mapSelf)
    end

    pcall(ATTC_ZonePredictive.RenderRealtimeHUD)
    return true
end

function ATTC_ZonePredictive.RefreshFutureWhiteCircles(mapSelf)
    if _G.AttcModConfig and _G.AttcModConfig.ZonePredictiveEnabled == false then
        ATTC_ZonePredictive.HideFutureWhiteCircles(mapSelf)
        return false
    end
    return ATTC_ZonePredictive.ShowFutureWhiteCircles(mapSelf)
end

function ATTC_ZonePredictive.ScheduleMapRedraw(mapSelf)
    pcall(function()
        ATTC_ZonePredictive._MapClosedByHook = false
        ATTC_ZonePredictive._MapOpenByHook   = true
        if mapSelf then ATTC_ZonePredictive._ResolveMapContext(mapSelf) end
        if not _G.ATTC_IsMatchFullyLoadedAndReady() then return end

        -- Zone-only build: enemy radar scan disabled
        ATTC_ZonePredictive.ShowFutureWhiteCircles(mapSelf)
        local ticker = (package and package.loaded and rawget(package.loaded, "common.time_ticker"))
            or (type(_AttcSafeRequire) == "function" and _AttcSafeRequire("common.time_ticker"))
            or rawget(_G, "time_ticker")
        if ticker and type(ticker.AddTimerOnce) == "function" then
            ticker.AddTimerOnce(0.05, function()
                ATTC_ZonePredictive.ShowFutureWhiteCircles(mapSelf)
            end)
            ticker.AddTimerOnce(0.20, function()
                ATTC_ZonePredictive.ShowFutureWhiteCircles(mapSelf)
            end)
        end
    end)
end

local function _AttcPatchEntireMapUITable(tbl)
    if type(tbl) ~= "table" then return end
    tbl.ATTC_HideFutureWhiteCircles = function(self)
        return ATTC_ZonePredictive.HideFutureWhiteCircles(self)
    end
    tbl.ATTC_ShowFutureWhiteCircles = function(self)
        return ATTC_ZonePredictive.ShowFutureWhiteCircles(self)
    end
    tbl.ATTC_RefreshFutureWhiteCircles = function(self)
        return ATTC_ZonePredictive.ShowFutureWhiteCircles(self)
    end

    -- 1) HandleConstruct / SetWidget / OnSetupUIMarkRoot (%90 yüklenme ekranında çalışır -> SADECE referansları kaydet, widget oluşturma!):
    for _, initFnName in ipairs({ "HandleConstruct", "SetWidget", "OnSetupUIMarkRoot" }) do
        local hookFlag = "__attc_zone_" .. initFnName .. "_hooked"
        if type(tbl[initFnName]) == "function" and not rawget(tbl, hookFlag) then
            rawset(tbl, hookFlag, true)
            local origInitFn = tbl[initFnName]
            tbl[initFnName] = function(self, wArg, ...)
                local ret = origInitFn(self, wArg, ...)
                pcall(function()
                    ATTC_ZonePredictive._ResolveMapContext(self, (initFnName == "HandleConstruct") and wArg or nil)
                    if _G.ATTC_IsMatchFullyLoadedAndReady() then
                        ATTC_ZonePredictive.ShowFutureWhiteCircles(self)
                    end
                end)
                return ret
            end
        end
    end

    -- 2) Harita Açılış ve Zoom Fonksiyonları (Maç içinde harita açılınca veya zoom değişince halkaları + rakipleri çiz!):
    for _, fnName in ipairs({
        "ShowEntiremap", "OnShowUI",
        "ResizeAndRedrawMap", "ChangeMapSize", "HandleSliderValueChange",
        "HandleBtnZoomIn", "HandleBtnZoomOut", "RepositionMarkerAndPin"
    }) do
        local hookFlag = "__attc_zone_" .. fnName .. "_hooked"
        if type(tbl[fnName]) == "function" and not rawget(tbl, hookFlag) then
            rawset(tbl, hookFlag, true)
            local origFn = tbl[fnName]
            tbl[fnName] = function(self, ...)
                ATTC_ZonePredictive._MapClosedByHook = false
                ATTC_ZonePredictive._ResolveMapContext(self)
                local ret = origFn(self, ...)
                if _G.ATTC_IsMatchFullyLoadedAndReady() then
                    if fnName == "ShowEntiremap" or fnName == "OnShowUI" then
                        ATTC_ZonePredictive.ScheduleMapRedraw(self)
                    else
                        ATTC_ZonePredictive.DrawOnEntireMap(self, ATTC_ZonePredictive.CachedCircles)
                        ATTC_ZonePredictive.DrawEnemiesOnEntireMap(self)
                    end
                end
                return ret
            end
        end
    end

    -- 3) Haritanın "Uçuş Rotası" (OnClickReShowRouteBtn) tuşuna basıldığında da Rakip Radarını Aç/Kapa yap:
    if type(tbl.OnClickReShowRouteBtn) == "function" and not rawget(tbl, "__attc_route_btn_toggle_hooked") then
        rawset(tbl, "__attc_route_btn_toggle_hooked", true)
        local origRouteBtn = tbl.OnClickReShowRouteBtn
        tbl.OnClickReShowRouteBtn = function(self, ...)
            pcall(ATTC_ZonePredictive.OnToggleMapEnemyRadarClicked)
            return origRouteBtn(self, ...)
        end
    end

    -- 4) Harita Kapanış Fonksiyonları:
    for _, closeFnName in ipairs({ "HandleHideAllUI", "OnHideUI", "HideEntiremap", "OnDestroy" }) do
        local closeFlag = "__attc_zone_close_" .. closeFnName .. "_hooked"
        if type(tbl[closeFnName]) == "function" and not rawget(tbl, closeFlag) then
            rawset(tbl, closeFlag, true)
            local origCloseFn = tbl[closeFnName]
            tbl[closeFnName] = function(self, ...)
                ATTC_ZonePredictive._MapClosedByHook = true
                ATTC_ZonePredictive._MapOpenByHook   = false
                pcall(ATTC_ZonePredictive.HideTopMapOverlay)
                return origCloseFn(self, ...)
            end
        end
    end
end

function ATTC_ZonePredictive.HookEntireMapUI(allowRequire)
    pcall(function()
        -- 2 Prompt önceki (1000969348.jpg) çalışan orijinal EntireMapUI & MapUIBase kancası:
        for _, mapModName in ipairs({
            "GameLua.Mod.BaseMod.Client.Map.MapUI.EntireMapUI",
            "GameLua.Mod.BaseMod.Client.Map.MapUI.MapUIBase",
        }) do
            local m = package and package.loaded and rawget(package.loaded, mapModName)
            if not m and allowRequire ~= false and type(_AttcSafeRequire) == "function" then
                m = _AttcSafeRequire(mapModName)
            end
            if type(m) == "table" then
                if type(m.__inner_impl) == "table" then
                    _AttcPatchEntireMapUITable(m.__inner_impl)
                end
                _AttcPatchEntireMapUITable(m)
            end
        end

        for _, bwName in ipairs({ "BatttleWindowMgr", "BattleWindowMgr" }) do
            local bwm = rawget(_G, bwName)
            if type(bwm) == "table" then
                if type(bwm.ShowUI) == "function" and not bwm.__attc_map_show_hooked then
                    bwm.__attc_map_show_hooked = true
                    local origBShow = bwm.ShowUI
                    bwm.ShowUI = function(winName, ...)
                        local ret = origBShow(winName, ...)
                        if tostring(winName or ""):lower():find("entiremap") then
                            ATTC_ZonePredictive.ScheduleMapRedraw(nil)
                        end
                        return ret
                    end
                end
                if type(bwm.HideUI) == "function" and not bwm.__attc_map_hide_hooked then
                    bwm.__attc_map_hide_hooked = true
                    local origBHide = bwm.HideUI
                    bwm.HideUI = function(winName, ...)
                        if tostring(winName or ""):lower():find("entiremap") then
                            ATTC_ZonePredictive._MapClosedByHook = true
                            ATTC_ZonePredictive._MapOpenByHook   = false
                            pcall(ATTC_ZonePredictive.HideTopMapOverlay)
                        end
                        return origBHide(winName, ...)
                    end
                end
            end
        end

        local _, liveMap, _ = ATTC_ZonePredictive._ResolveMapContext()
        if type(liveMap) == "table" then
            _AttcPatchEntireMapUITable(liveMap)
        end
    end)
end

function ATTC_ZonePredictive.SetEnabled(enableVal)
    pcall(ATTC_ZonePredictive.HideRedPin3D)
    pcall(ATTC_ZonePredictive.HideHudRadar)
    pcall(ATTC_ZonePredictive.HideTopMapOverlay)
    _G.AttcModConfig.ZonePredictiveEnabled = (enableVal == true)
    if _G.SaveModSettings then pcall(_G.SaveModSettings) end
    ATTC_ZonePredictive.HookEntireMapUI(true)
    if _G.AttcModConfig.ZonePredictiveEnabled then
        ATTC_ZonePredictive.LastDrawnPhase = -999
        ATTC_ZonePredictive.LastDrawnRad = -999
        local ok = ATTC_ZonePredictive.ShowFutureWhiteCircles()
        if Notify then
            pcall(Notify, ok and "🟢 Safe Zone: AKTİF (Harita + Taktik Radar + 3D Kırmızı Son Alan Info)" or "🟢 Safe Zone: AKTİF (Alan Bekleniyor)")
        end
    else
        ATTC_ZonePredictive.HideFutureWhiteCircles()
        ATTC_ZonePredictive.HideHudRadar()
        ATTC_ZonePredictive.HideRedPin3D()
        ATTC_ZonePredictive.LastDrawnPhase = -999
        ATTC_ZonePredictive.LastDrawnRad = -999
        if Notify then
            pcall(Notify, "⚪ Safe Zone: KAPALI")
        end
    end
end

function ATTC_ZonePredictive.TickInMatch(hasValidLocalPlayer)
    pcall(function()
        if not hasValidLocalPlayer then
            _G.__AttcLastReadyPawn = nil
            _G.__AttcPawnFirstSeenClock = nil
            ATTC_ZonePredictive.KnownMapEnemies   = {}
            ATTC_ZonePredictive.CachedMapEnemies  = {}
            ATTC_ZonePredictive.HideFutureWhiteCircles()
            ATTC_ZonePredictive.HideTopMapOverlay()
            ATTC_ZonePredictive.HideMapEnemiesOverlay()
            ATTC_ZonePredictive.HideHudRadar()
            ATTC_ZonePredictive.HideRedPin3D()
            ATTC_ZonePredictive.LastDrawnPhase = -999
            ATTC_ZonePredictive.LastDrawnRad = -999
            return
        end

        local lp = ATTC_ZoneMath.GetLocalPlayer()
        if not _G.ATTC_IsMatchFullyLoadedAndReady(lp) then
            return
        end

        ATTC_ZonePredictive.HookEntireMapUI(true)
        pcall(ATTC_ZonePredictive.RenderRealtimeHUD)

        local now = _AttcNowClock()
        -- Arka planda saniyede 1 kez tüm rakiplerin son konumunu KnownMapEnemies hafızasına kaydet (400m dışına çıkan rakipleri kaçırmamak için):
        if false and _G.AttcModConfig and _G.AttcModConfig.MapEnemyRadarEnabled ~= false and (now - (ATTC_ZonePredictive.LastBgTrackClock or -999)) >= 0.85 then
            ATTC_ZonePredictive.LastBgTrackClock = now
            pcall(ATTC_ZonePredictive.ScanMapEnemies, nil, lp, false)
        end

        if (now - (ATTC_ZonePredictive.LastHudDrawClock or 0)) >= 0.35 then
            ATTC_ZonePredictive.LastHudDrawClock = now
            if _G.AttcModConfig and _G.AttcModConfig.ZonePredictiveEnabled ~= false then
                local okC, fc = pcall(ATTC_ZoneMath.GetFutureWhiteCircles)
                if okC and fc and #fc > 0 then
                    ATTC_ZonePredictive.CachedCircles = fc
                    ATTC_ZonePredictive.TargetZone = fc[#fc]
                    ATTC_ZonePredictive.UpdateHudRadar(fc)
                    -- Harita açık olsun ya da olmasın CanvasPanel_MapImageSize hazırsa alan halkalarını haritaya çiz:
                    ATTC_ZonePredictive.DrawOnEntireMap(nil, fc)
                else
                    ATTC_ZonePredictive.HideHudRadar()
                end
            else
                ATTC_ZonePredictive.HideHudRadar()
                ATTC_ZonePredictive.HideCustomMapOverlay()
            end
        end
    end)
end

ATTC_ZonePredictive.HookEntireMapUI(true)

)ZP";

static const char kMirStarBypass[] = R"MIRSTAR(
if _G._BYPASS_LOADED then return end
_G._BYPASS_LOADED = true

-- Через 3 секунды флаг «протухает», чтобы зависший прогон не блокировал
-- модуль до перезапуска игры.
local __now = (os and os.time and os.time()) or 0
local __running = _G.__MIRSTAR_BYPASS_RUNNING
if type(__running) == "number" and __now > 0 and (__now - __running) < 3 then return end
_G.__MIRSTAR_BYPASS_RUNNING = __now

-- ============================================================================
-- 1) КОНФИГУРАЦИЯ
-- ============================================================================
-- Всё можно переопределить до загрузки: _G.MirStarConfig = { antiBan = false }
local CFG = _G.MirStarConfig
if type(CFG) ~= "table" then CFG = {} end

local function cfgGet(key, def)
    local v = CFG[key]
    if v == nil then return def end
    return v
end

CFG.version              = cfgGet("version", "3.0")
CFG.build                = cfgGet("build", "12-15 PAK-V1")
CFG.killAntiCheat        = cfgGet("killAntiCheat", true)     -- весь античит
CFG.killPakChecks        = cfgGet("killPakChecks", true)     -- проверки pak-файлов
CFG.antiBan              = cfgGet("antiBan", true)           -- антибан-слой
CFG.blockPackets         = cfgGet("blockPackets", true)      -- гасить пакеты отчётов
CFG.killTelemetry        = cfgGet("killTelemetry", true)     -- TLog/CrashSight/Bugly...
CFG.selfHeal             = cfgGet("selfHeal", true)          -- переприменение
CFG.selfHealInterval     = cfgGet("selfHealInterval", 45)    -- сек
CFG.netBlocker           = cfgGet("netBlocker", false)       -- тяжёлый блокер хостов
CFG.killGlobals          = cfgGet("killGlobals", false)      -- резать глобалы (опасно)
CFG.nativeHooks          = cfgGet("nativeHooks", false)      -- memcpy/strstr и т.п.
CFG.autoDump             = cfgGet("autoDump", false)         -- авто-дамп Lua при старте
CFG.verbose              = cfgGet("verbose", false)
_G.MirStarConfig = CFG

-- ============================================================================
-- 2) ЛИЦЕНЗИЯ / ПРИВЕТСТВИЕ
-- ============================================================================
local EXPIRY_YEAR, EXPIRY_MONTH, EXPIRY_DAY = 2027, 11, 34
local EXPIRY_HOUR, EXPIRY_MIN, EXPIRY_SEC = 23, 59, 59

local function checkLicenseAndShowMessage()
    local okTime, expiryTime = pcall(os.time, {
        year = EXPIRY_YEAR, month = EXPIRY_MONTH, day = EXPIRY_DAY,
        hour = EXPIRY_HOUR, min = EXPIRY_MIN, sec = EXPIRY_SEC,
    })
    if not okTime or type(expiryTime) ~= "number" then return true end

    local now = os.time()
    local msgBox = package.loaded["client.slua.logic.common.logic_common_msg_box"]
    if not msgBox then
        local ok, loaded = pcall(require, "client.slua.logic.common.logic_common_msg_box")
        if ok then msgBox = loaded end
    end

    local expiryText = string.format("%04d/%02d/%02d - %02d:%02d",
        EXPIRY_YEAR, EXPIRY_MONTH, EXPIRY_DAY, EXPIRY_HOUR, EXPIRY_MIN)

    if expiryTime < now then
        pcall(function()
            if msgBox and msgBox.Show then
                msgBox.Show(4, "STATUS ALERT",
                    " VIP BYPASS\n\n● STATUS: EXPIRED\n\n● انتهت الصلاحية في:\n" ..
                    expiryText .. "\n\n● Contact: @b33noo", function() end)
            end
        end)
        return false
    end

    if not _G.WelcomeShown then
        local remaining = expiryTime - now
        local days = math.floor(remaining / 86400)
        local hours = math.floor((remaining % 86400) / 3600)
        local minutes = math.floor((remaining % 3600) / 60)
        local remainingText = string.format("%d يوم / %d ساعة / %d دقيقة", days, hours, minutes)

        pcall(function()
            if msgBox and msgBox.Show then
                msgBox.Show(4, "حماية بلكية ",
                    "تم تفعيل الحماية ✔\n\n📅 تاريخ الانتهاء:\n" .. expiryText ..
                    "\n\n⏳ الوقت المتبقي:\n" .. remainingText ..
                    "\n\n● العضو بذكاء\n● لا تتخطي 10 كيل", function() end)
            end
            _G.WelcomeShown = true
        end)
    end

    return true
end

local licenseOk = checkLicenseAndShowMessage()

-- ============================================================================
-- 3) БАЗОВЫЕ ХЕЛПЕРЫ  (Lua 5.3)
-- ============================================================================
local noop            = function() return true end
local retTrue         = function() return true end
local retFalse        = function() return false end
local retZero         = function() return 0 end
local retEmpty        = function() return {} end
local retNil          = function() return nil end
local retEmptyString  = function() return "" end

-- Нулевой MD5: его возвращают все подменённые хеш-функции
local ZERO_MD5 = "00000000000000000000000000000000"

local function log(...)
    if not CFG.verbose then return end
    if type(print) ~= "function" then return end
    pcall(print, "[MirStar]", ...)
end

-- Безопасный require: не бросает, возвращает nil при ошибке.
local function safe_require(path)
    if type(path) ~= "string" or path == "" then return nil end
    local ok, mod = pcall(require, path)
    if ok then return mod end
    return nil
end

-- Проверка валидности UObject (slua.isValid может отсутствовать)
local sluaIsValid = (type(slua) == "table" and type(slua.isValid) == "function") and slua.isValid or nil
local function isValidObj(o)
    if o == nil then return false end
    if sluaIsValid then
        local ok, r = pcall(sluaIsValid, o)
        if ok then return r and true or false end
    end
    return true
end

local function getPlayerController()
    local hud = rawget(_G, "slua_GameFrontendHUD")
    if type(hud) == "table" and type(hud.GetPlayerController) == "function" then
        local ok, pc = pcall(hud.GetPlayerController, hud)
        if ok then return pc end
    end
    return nil
end

local function getPlayerPawn()
    local pc = getPlayerController()
    if not isValidObj(pc) then return nil end
    local ok, pawn = pcall(function() return pc.Pawn or pc.K2_GetPawn(pc) end)
    if ok then return pawn end
    return nil
end

-- ============================================================================
-- 4) СТАТИСТИКА ПРОГОНА (её читает меню)
-- ============================================================================
local S = _G.MIRSTAR_BYPASS_STATS
if type(S) ~= "table" then S = {} end
S.version      = 3
S.runs         = (tonumber(S.runs) or 0) + 1
S.applied      = 0
S.failed       = 0
S.modules      = 0
S.global_tables = 0
S.pak          = 0
S.antiban      = 0
S.errors       = {}
S.stages       = {}
_G.MIRSTAR_BYPASS_STATS = S

local function note(name, ok, err)
    if #S.stages < 64 then
        S.stages[#S.stages + 1] = tostring(name) .. (ok and ":ok" or ":fail")
    end
    if not ok then
        S.failed = S.failed + 1
        if #S.errors < 20 then
            S.errors[#S.errors + 1] = tostring(name) .. ": " .. tostring(err)
        end
    end
end

local function stage(name, fn, ...)
    local ok, err = pcall(fn, ...)
    note(name, ok, err)
    if CFG.verbose and not ok then log("stage failed", name, err) end
    return ok
end

-- ============================================================================
-- 5) КЛАССИФИКАТОР SECURITY-МЕТОДОВ
-- ============================================================================
-- Глушим только то, что реально относится к античиту. Раньше сюда попадало
-- всё, где есть Send/Flow/Record — включая сетевой код игры (дисконнекты).
local SECURITY_TOKENS = {
    "report", "upload", "verify", "validat", "check", "scan", "detect", "trace",
    "tlog", "telemetry", "exception", "security", "flag", "ban", "compliance",
    "integrity", "cheat", "punish", "kick", "inspect", "notify", "replay",
    "record", "collect", "flow", "anticheat", "tss", "corona", "higgs",
    "hawk", "shootverify", "bullettss", "anosdk", "avatarcheck", "memoryscan",
    "mprotect", "ptrace", "frida", "emulator", "signature", "md5", "crc",
}

local BLOCKED_METHOD_TOKENS = { "input", "movement", "packet", "rpc", "timer" }

local DANGEROUS_METHODS = {
    Init = true, OnInit = true, OnTick = true, Tick = true, Update = true,
    AddGameTimer = true, RemoveGameTimer = true, GetGameTimer = true, ClearGameTimer = true,
    SendPacket = true, SendPkg = true, SendRPC = true,
    Register = true, Unregister = true, Bind = true, Unbind = true,
    Constructor = true, Destructor = true, OnDestroy = true,
}

local function isSecurityMethod(k)
    if type(k) ~= "string" or k == "" then return false end
    if DANGEROUS_METHODS[k] then return false end
    local lk = k:lower()
    for i = 1, #BLOCKED_METHOD_TOKENS do
        if lk:find(BLOCKED_METHOD_TOKENS[i], 1, true) then return false end
    end
    local hit = false
    for i = 1, #SECURITY_TOKENS do
        if lk:find(SECURITY_TOKENS[i], 1, true) then hit = true break end
    end
    if not hit then return false end
    if lk:find("send", 1, true) then
        local ok = lk:find("report", 1, true) or lk:find("tlog", 1, true)
            or lk:find("security", 1, true) or lk:find("anti", 1, true)
            or lk:find("cheat", 1, true) or lk:find("ban", 1, true)
            or lk:find("flag", 1, true) or lk:find("verify", 1, true)
            or lk:find("telemetry", 1, true)
        if not ok then return false end
    end
    return true
end

-- ============================================================================
-- 6) БЛОКИРУЕМЫЕ ПАКЕТЫ / RPC
-- ============================================================================
-- Всё, что клиент шлёт на сервер «про игрока». Гасим на уровне SendPacket и
-- SendRPC: до сервера не доходит — банить не за что.
local BLOCKED_PACKETS = {
    -- Отчёты о поведении / атаках / движении
    ReportAttackFlow = true, ReportSecAttackFlow = true, ReportFireArms = true,
    ReportVerifyInfoFlow = true, ReportMrpcsFlow = true, ReportPlayerBehavior = true,
    ReportTeammatHurt = true, ReportPlayerMoveRoute = true, ReportPlayerPosition = true,
    ReportSecVehicleMoveFlow = true, ReportVehicleMoveFlow = true, ReportSecTgameMovingFlow = true,
    ReportAimFlow = true, ReportHitFlow = true, ReportCircleFlow = true,
    ReportMisKillByTeammate = true, ReportForbitPick = true, ReportEquipmentFlow = true,
    ReportParachuteData = true, report_parachute_data = true,
    ReportPlayersPing = true, report_players_ping = true,
    ReportPlayerIP = true, report_player_ip = true,
    ReportDSNetSaturation = true, report_net_saturate = true,
    ReportNetContinuousSaturate = true, ReportDSNetRate = true,
    ReportPlayerFramePingRecord = true,
    -- Явные читерские флоу
    report_speed_hack = true, report_wall_hack = true, report_aim_bot = true,
    report_esp_usage = true, report_modded_files = true,
    detect_cheat = true, ban_player = true, client_anti_cheat_report = true,
    -- TSS / ANO SDK
    on_tss_sdk_anti_data = true, tss_sdk_report = true,
    ClientSecMrpcsFlow = true, MrpcsData = true,
    CheckReportSecAttackFlow = true, CheckReportSecAttackFlowWithAttackFlow = true,
    -- CoronaLab
    RPC_ClientCoronaLab = true, CoronaLabReport = true, CoronaLabData = true,
    -- Безопасность / MRPCS
    PlayerSecurityInfo = true, ReportSecurityInfo = true, SendSecurityData = true,
    ClientCircleFlow = true,
    IsEnableReportMrpcsInCircleFlow = true, IsEnableReportMrpcsInPartCircleFlow = true,
    -- Модификаторы / симуляция
    bReportedModifierException = true, ReportModifierException = true,
    RPC_Server_ReportSimulateCharacterLocation = true, ReportSimulateCharacterLocation = true,
    -- Стрельба / попадания
    RPC_Client_ShootVertifyRes = true, BulletHitInfoUploadData = true,
    ShootVerifyFailed = true, report_unrealnet_exception = true,
    -- SwiftHawk
    SwiftHawk = true, ClientSwiftHawk = true, ClientSwiftHawkWithParams = true,
    SwiftHawkReport = true, SwiftHawkData = true,
    -- Общие античит-отчёты
    AntiCheatReport = true, CheatDetection = true, ViolationReport = true,
    SecurityViolation = true, IntegrityCheck = true, SignatureVerify = true,
    -- Баны
    offline_ban_check = true, online_ban_check = true, data_check_failed = true,
    request_account_ban_status = true, report_ban_status = true,
    check_offline_ban = true, sync_ban_penalty = true,
    -- Расширение из дампа
    cheat_warn_notify = true, player_cheat_state_notify = true,
    busi_security_info_notify = true, notify_ban_info = true, notify_punish = true,
    ReportCheatFlow = true, ReportHawkEyeFlow = true, ReportInspectorFlow = true,
    ReportMemoryScan = true, ReportEmulator = true, ReportHook = true,
    ReportSimulator = true, ReportDebugger = true, ReportFrida = true,
    ReportFileCheck = true, ReportPakCheck = true, ReportMD5 = true,
    ReportAvatarCheck = true, ReportScreenshotFlow = true,
    ClientAntiDataReport = true, AntiDataUpload = true, AntiDataFlow = true,
    ReportAntiData = true, ReportTssData = true, ReportAnoData = true,
    ReportGokuba = true, ReportBeacon = true, ReportBugly = true, ReportCrash = true,
}

local BLOCKED_RPCS = {
    RPC_Server_ClientSecMrpcsFlow = true,
    RPC_Server_SwiftHawk = true,
    RPC_Server_ClientSwiftHawkWithParams = true,
    RPC_Server_ReportSimulateCharacterLocation = true,
    RPC_Client_ShootVertifyRes = true,
    RPC_ClientCoronaLab = true,
    RPC_Server_ReportCheat = true,
    RPC_Server_ReportHawkEye = true,
    RPC_Server_ReportInspector = true,
    RPC_Server_ReportAntiData = true,
    RPC_Server_ReportTssData = true,
    RPC_Server_ReportMemory = true,
    RPC_Server_ReportEmulator = true,
    RPC_Server_ReportHook = true,
    RPC_Server_ClientBan = true,
    RPC_Client_NotifyBan = true,
    RPC_Client_NotifyPunish = true,
    RPC_Client_SyncBanID = true,
    RPC_Client_SyncBanInfo = true,
    RPC_Server_ReportViolation = true,
    RPC_Server_ReportIntegrity = true,
    RPC_Server_ReportPak = true,
    RPC_Server_ReportFile = true,
    RPC_Server_ReportScreenshot = true,
    ServerRPC_HawkReportCheat = true,
    ServerRPC_RequestImprison = true,
    ServerRPC_SecReportReconcile = true,
    ClientRPC_SyncBanID = true,
    ClientRPC_NotifyBan = true,
    ClientRPC_NotifyPunish = true,
    ClientRPC_NotifyIllegalProgram = true,
    ClientRPC_SyncFatalDamagerMap = true,
}

-- Отдаём наружу для внешних скриптов/меню
_G.MIRSTAR_BLOCKED_PACKETS = BLOCKED_PACKETS
_G.MIRSTAR_BLOCKED_RPCS = BLOCKED_RPCS
local ACD = _G.MIRSTAR_AC_DUMP
if type(ACD) ~= "table" then ACD = {} end
ACD.version = 1
ACD.runs = (ACD.runs or 0) + 1
ACD.modules = ACD.modules or {}
ACD.index = ACD.index or {}
ACD.count = 0
ACD.funcs = 0
ACD.fields = 0
ACD.unpatched = 0
ACD.bytes = 0
ACD.lastRun = (os and os.time and os.time()) or 0
ACD.path = _G.__MIRSTAR_AC_DUMP_PATH
ACD.report = nil
_G.MIRSTAR_AC_DUMP = ACD

-- Токены поиска. w — вес: чем выше, тем «античитнее» имя модуля.
local AC_TOKENS = {
    { "tss", 8 }, { "anosdk", 8 }, { "ano_sdk", 8 }, { "corona", 8 },
    { "shootverify", 8 }, { "shoot_verify", 8 }, { "bullettss", 8 },
    { "bullet_tss", 8 }, { "tssmanager", 8 }, { "tss_manager", 8 },
    { "anticheat", 7 }, { "anti_cheat", 7 }, { "acm", 5 },
    { "higgsboson", 7 }, { "higgs", 6 },
    { "hawkeye", 6 }, { "hawk_eye", 6 },
    { "security", 5 }, { "integrity", 5 }, { "verify", 4 }, { "verif", 3 },
    { "detect", 4 }, { "detection", 4 },
    { "ban", 3 }, { "punish", 4 }, { "kick", 2 },
    { "inspect", 4 }, { "patrol", 4 }, { "cheat", 5 }, { "risk", 3 },
    { "report", 2 }, { "tlog", 3 }, { "telemetry", 4 },
    { "crashsight", 4 }, { "bugly", 3 }, { "beacon", 3 },
    { "gokuba", 4 }, { "hostedproto", 3 },
    { "emulator", 4 }, { "mprotect", 4 }, { "ptrace", 4 }, { "frida", 4 },
    { "md5", 2 }, { "hash", 2 }, { "pak", 2 }, { "signature", 3 },
    { "avatarcheck", 5 }, { "memoryscan", 5 }, { "screenshot", 2 },
    { "replay", 1 }, { "sdk", 1 },
}

-- Токены для второго прохода: ищем функции античита по ИМЕНИ внутри
-- модулей с обычным названием (например logic_main -> TssSdkReport).
local AC_FUNC_TOKENS = {
    "tss", "anosdk", "corona", "shootverify", "bullettss", "tssmanager",
    "higgs", "hawkeye", "anticheat", "acm", "cheat", "punish", "integrity",
    "memoryscan", "avatarcheck", "mprotect", "ptrace", "frida", "detect",
    "verify", "ban",
}

-- Рабочий список токенов: можно переопределить на лету —
--   _G.mirstar_ac_dump({ tokens = { "mycheck", "xyz", { "abc", 5 } } })
local acTokens = AC_TOKENS

local function acScore(name)
    if type(name) ~= "string" or name == "" then return 0, "" end
    local ln = name:lower()
    local score, hits = 0, ""
    for i = 1, #acTokens do
        local entry = acTokens[i]
        local tok = type(entry) == "table" and entry[1] or entry
        local w = type(entry) == "table" and (tonumber(entry[2]) or 5) or 8
        if type(tok) == "string" and tok ~= "" and ln:find(tok, 1, true) then
            score = score + w
            hits = (hits == "") and tok or (hits .. "," .. tok)
        end
    end
    return score, hits
end

local function acHex(s, limit)
    if type(s) ~= "string" or s == "" then return "" end
    if limit and #s > limit then s = s:sub(1, limit) end
    return (s:gsub(".", function(ch) return string.format("%02X", string.byte(ch)) end))
end

local function acSig(f)
    local file, lines, args, upv = "?", "?", "?", ""
    if type(debug) == "table" and type(debug.getinfo) == "function" then
        local ok, i = pcall(debug.getinfo, f, "Snu")
        if ok and type(i) == "table" then
            file = tostring(i.source or "?")
            file = file:gsub("^@", "")
            local ld = tonumber(i.linedefined) or -1
            local lld = tonumber(i.lastlinedefined) or -1
            if ld > 0 then
                lines = tostring(ld)
                if lld > 0 and lld ~= ld then lines = lines .. "-" .. tostring(lld) end
            end
            if i.what == "C" then
                args = "C"
            else
                local np = tonumber(i.nparams) or 0
                args = tostring(np)
                if i.isvararg then args = args .. "+..." end
            end
            if type(debug.getupvalue) == "function" then
                local names, n = {}, 0
                while n < 16 do
                    local okn, un = pcall(debug.getupvalue, f, n + 1)
                    if not okn or un == nil then break end
                    n = n + 1
                    names[#names + 1] = tostring(un)
                end
                if n > 0 then upv = " upv=" .. n .. "(" .. table.concat(names, ",") .. ")" end
            end
        end
    end
    return file, lines, args, upv
end

local function acBytecode(f, budget)
    if budget.noBytecode then return nil end
    if budget.hexLeft <= 0 then return nil end
    if type(string) ~= "table" or type(string.dump) ~= "function" then return nil end
    local ok, dumped = pcall(string.dump, f)
    if not ok or type(dumped) ~= "string" or dumped == "" then return nil end
    local limit = budget.hexPerFn
    if #dumped < limit then limit = #dumped end
    if limit > budget.hexLeft then limit = budget.hexLeft end
    if limit <= 0 then return nil end
    budget.hexLeft = budget.hexLeft - limit
    local hex = acHex(dumped, limit)
    if #dumped > limit then hex = hex .. "..." end
    return #dumped, hex
end

local function acPatched(cfg, name)
    if type(cfg) ~= "table" then return false end
    if type(cfg.methods) == "table" and cfg.methods[name] ~= nil then return true end
    if type(cfg.retvals) == "table" and cfg.retvals[name] ~= nil then return true end
    if type(cfg.fields) == "table" and cfg.fields[name] ~= nil then return true end
    return false
end

local function acRecordIndex(fullName, src, score, hits, nf, nunpatched)
    local e = ACD.index[#ACD.index + 1]
    if not e then
        ACD.index[#ACD.index + 1] = {
            name = fullName, src = src, score = score,
            hits = hits, funcs = nf, unpatched = nunpatched,
        }
    end
end

local function acDumpModule(fullName, realName, mod, src, score, hits, out, budget)
    local function w(s)
        if #out < 400000 then out[#out + 1] = s end
    end

    local cfg = nil
    local reg = _G.__MIRSTAR_MODULE_PATCHES
    if type(reg) == "table" then cfg = reg[realName] end
    if cfg == nil and type(reg) == "table" then cfg = reg[fullName] end

    local funcs, consts, tbls = {}, {}, {}
    local nf, nc, nt = 0, 0, 0
    local okIter = pcall(function()
        for k, v in next, mod do
            local tk = type(k)
            if tk == "string" then
                local tv = type(v)
                if tv == "function" then
                    nf = nf + 1
                    if nf <= 512 then funcs[#funcs + 1] = k end
                elseif tv == "table" then
                    nt = nt + 1
                    if nt <= 64 then tbls[#tbls + 1] = k end
                elseif tv ~= "userdata" then
                    nc = nc + 1
                    if nc <= 160 then consts[#consts + 1] = k .. " = " .. tostring(v) end
                end
            end
        end
    end)
    if not okIter then
        w("     !! не удалось перебрать модуль (метатаблица/ошибка)")
    end
    pcall(table.sort, funcs)
    pcall(table.sort, tbls)
    pcall(table.sort, consts)

    local nunpatched = 0
    local body = {}
    local snippet = {}
    local shown = 0
    for i = 1, #funcs do
        local fn = funcs[i]
        local f = nil
        pcall(function() f = mod[fn] end)
        if type(f) == "function" then
            local file, lines, args, upv = acSig(f)
            local patched = acPatched(cfg, fn)
            if not patched then
                nunpatched = nunpatched + 1
                snippet[#snippet + 1] = fn
            end
            if shown < budget.maxFuncs and budget.funcs > 0 then
                shown = shown + 1
                budget.funcs = budget.funcs - 1
                local bcSize, bcHex = acBytecode(f, budget)
                local tail = ""
                if bcSize then
                    tail = string.format("  bc=%dB", bcSize)
                    ACD.bytes = ACD.bytes + bcSize
                end
                body[#body + 1] = string.format(
                    "    %s %-46s @%s:%s  args=%s%s%s",
                    patched and "[+]" or "[ ]", fn, file, lines, args, upv, tail)
                if bcHex then body[#body + 1] = "          BC " .. bcHex end
            end
        end
    end
    ACD.funcs = ACD.funcs + nf
    ACD.fields = ACD.fields + nc
    ACD.unpatched = ACD.unpatched + nunpatched
    acRecordIndex(fullName, src, score, hits, nf, nunpatched)

    w(string.rep("=", 100))
    w(string.format("[%d] %s", ACD.count, fullName))
    w(string.format("     найдено в: %s   score: %d (%s)", tostring(src), score, tostring(hits)))
    w(string.format("     тип: table   функций: %d   констант: %d   подтаблиц: %d   пропатчено: %s",
                    nf, nc, nt, cfg and "да" or "нет"))
    if nf > shown then
        w(string.format("     ... показаны первые %d из %d функций (лимит бюджета)", shown, nf))
    end
    for i = 1, #body do w(body[i]) end
    for i = 1, #consts do w("    [c] " .. consts[i]) end
    for i = 1, #tbls do
        local tv = nil
        pcall(function() tv = mod[tbls[i]] end)
        local n = 0
        if type(tv) == "table" then
            local okc = pcall(function() for _ in next, tv do n = n + 1 end end)
            if not okc then n = -1 end
        end
        w(string.format("    [t] %s = table(%s)", tbls[i], n >= 0 and tostring(n) or "?"))
    end

    -- метатаблица / __index
    local mt = nil
    pcall(function() mt = getmetatable(mod) end)
    if type(mt) == "table" then
        local mts = {}
        local okm = pcall(function()
            for k, v in next, mt do
                if type(v) == "function" then
                    mts[#mts + 1] = tostring(k) .. "()"
                else
                    mts[#mts + 1] = tostring(k) .. "=" .. type(v)
                end
            end
        end)
        if okm and #mts > 0 then w("    [meta] " .. table.concat(mts, " ")) end
        local idx = nil
        pcall(function() idx = mt.__index end)
        if type(idx) == "table" then
            local idn, idf = 0, 0
            local idfuncs = {}
            pcall(function()
                for k, v in next, idx do
                    idn = idn + 1
                    if type(v) == "function" then
                        idf = idf + 1
                        if #idfuncs < 256 then idfuncs[#idfuncs + 1] = tostring(k) end
                    end
                end
            end)
            pcall(table.sort, idfuncs)
            w(string.format("    [index] __index -> table  полей: %d  функций: %d", idn, idf))
            for i = 1, #idfuncs do
                local f = nil
                pcall(function() f = idx[idfuncs[i]] end)
                local file, lines, args, upv = acSig(f)
                w(string.format("        [ ] %-42s @%s:%s  args=%s%s",
                                idfuncs[i], file, lines, args, upv))
            end
        end
    end

    -- __inner_impl (в slua/UE обёртках там лежит реальная реализация)
    local inner = nil
    pcall(function() inner = mod.__inner_impl end)
    if type(inner) == "table" then
        local inf, ifuncs = 0, {}
        pcall(function()
            for k, v in next, inner do
                if type(v) == "function" then
                    inf = inf + 1
                    if #ifuncs < 256 then ifuncs[#ifuncs + 1] = tostring(k) end
                end
            end
        end)
        pcall(table.sort, ifuncs)
        w(string.format("    [inner] __inner_impl  функций: %d", inf))
        for i = 1, #ifuncs do
            local f = nil
            pcall(function() f = inner[ifuncs[i]] end)
            local file, lines, args, upv = acSig(f)
            w(string.format("        [ ] %-42s @%s:%s  args=%s%s",
                            ifuncs[i], file, lines, args, upv))
        end
    end

    -- готовый фрагмент для modulePatches
    if #snippet > 0 then
        w("    -- фрагмент для modulePatches (дополнительные функции) --")
        local key = realName
        if src == "_G" or src == "slua" then
            w(string.format('    _G_%s = {', key:gsub("[^%w_]", "_")))
            w(string.format('        table = "%s.%s",', src, key))
        else
            w(string.format('    ["%s"] = {', key))
        end
        w("        methods = {")
        local line = "            "
        for i = 1, #snippet do
            local piece = snippet[i] .. " = noop, "
            if #line + #piece > 108 then
                w(line)
                line = "            "
            end
            line = line .. piece
        end
        if line:match("%S") then w(line) end
        w("        },")
        w("    },")
    end
end

local acVisited = _G.__MIRSTAR_AC_VISITED
if type(acVisited) ~= "table" then
    acVisited = setmetatable({}, { __mode = "k" })
    _G.__MIRSTAR_AC_VISITED = acVisited
end

local AC_SKIP = {
    string = true, table = true, math = true, io = true, os = true, debug = true,
    coroutine = true, package = true, _G = true, slua = true, UE4 = true,
    bit32 = true, utf8 = true, arg = true, jit = true,
}

local AC_DESCEND = {
    "module", "loaded", "cache", "regist", "subsystem", "manager",
    "security", "logic", "game", "client", "anticheat", "tss",
}

local function acWalk(label, reg, depth, budget, out, realPrefix)
    if type(reg) ~= "table" or budget.left <= 0 then return 0 end
    if acVisited[reg] then return 0 end
    acVisited[reg] = true
    local found, count = 0, 0
    pcall(function()
        for name, mod in next, reg do
            count = count + 1
            if count > 20000 or budget.left <= 0 or ACD.count >= budget.maxModules then break end
            budget.left = budget.left - 1
            if type(name) == "string" and type(mod) == "table" and not AC_SKIP[name]
               and name:sub(1, 1) ~= "_" then
                local real = (realPrefix == "") and name or (realPrefix .. "." .. name)
                local score, hits = acScore(name)
                if score > 0 then
                    ACD.count = ACD.count + 1
                    pcall(acDumpModule, real, real, mod, label, score, hits, out, budget)
                    found = found + 1
                elseif depth > 0 then
                    local ln = name:lower()
                    local descend = false
                    for i = 1, #AC_DESCEND do
                        if ln:find(AC_DESCEND[i], 1, true) then descend = true break end
                    end
                    if descend then
                        found = found + acWalk(label, mod, depth - 1, budget, out, real)
                    end
                end
            end
        end
    end)
    return found
end

-- Второй проход: модуль может называться безобидно, а функции внутри - нет.
local AC_FUNC_HINT = {
    "logic", "module", "subsystem", "manager", "client", "game", "security",
    "util", "report", "net", "sdk", "check", "anti", "ban", "player",
    "system", "service", "handler", "feature",
}

local function acScanFuncNames(out, maxMods, maxKeys)
    local pl = package and package.loaded
    if type(pl) ~= "table" then return 0 end
    local found, scanned, keys = 0, 0, 0
    pcall(function()
        for name, mod in next, pl do
            if scanned >= maxMods or keys >= maxKeys then break end
            local ln = name:lower()
            local hint = false
            for i = 1, #AC_FUNC_HINT do
                if ln:find(AC_FUNC_HINT[i], 1, true) then hint = true break end
            end
            if hint and type(name) == "string" and type(mod) == "table" and not AC_SKIP[name]
               and name:sub(1, 1) ~= "_" and acScore(name) == 0 then
                scanned = scanned + 1
                local names, cnt = {}, 0
                pcall(function()
                    for k, v in next, mod do
                        cnt = cnt + 1
                        keys = keys + 1
                        if cnt > 400 or keys >= maxKeys then break end
                        if type(k) == "string" and type(v) == "function" then
                            local lk = k:lower()
                            local h = nil
                            for i = 1, #AC_FUNC_TOKENS do
                                if lk:find(AC_FUNC_TOKENS[i], 1, true) then
                                    h = (h and (h .. ",") or "") .. AC_FUNC_TOKENS[i]
                                end
                            end
                            if h then names[#names + 1] = k .. "   (" .. h .. ")" end
                        end
                    end
                end)
                if #names > 0 then
                    found = found + 1
                    pcall(table.sort, names)
                    out[#out + 1] = string.format("[F] %s   функций по токенам: %d", name, #names)
                    local lim = #names > 40 and 40 or #names
                    for i = 1, lim do out[#out + 1] = "      " .. names[i] end
                    if #names > lim then out[#out + 1] = "      ... ещё " .. (#names - lim) end
                end
            end
        end
    end)
    return found
end

local function acWrite(text, append)
    local path = _G.__MIRSTAR_AC_DUMP_PATH
    if type(path) ~= "string" or path == "" then return false, "no path" end
    if type(io) ~= "table" or type(io.open) ~= "function" then return false, "no io" end
    local ok, f = pcall(io.open, path, append and "ab" or "wb")
    if not ok or not f then return false, "open failed" end
    local wok = pcall(function() f:write(text) end)
    pcall(function() f:close() end)
    return wok
end

local function acBuild(opts)
    opts = opts or {}
    local budget = {
        left = tonumber(opts.budget) or 40000,
        maxModules = tonumber(opts.maxModules) or 2500,
        maxFuncs = tonumber(opts.maxFuncs) or 1500,
        funcs = tonumber(opts.maxFuncs) or 1500,
        hexLeft = tonumber(opts.hexLeft) or 196608,
        hexPerFn = tonumber(opts.hexPerFn) or 128,
        noBytecode = opts.noBytecode and true or false,
        depth = tonumber(opts.depth) or 2,
    }
    if type(opts.tokens) == "table" and #opts.tokens > 0 then
        acTokens = opts.tokens
    else
        acTokens = AC_TOKENS
    end
    ACD.modules = {}
    ACD.index = {}
    ACD.count = 0
    ACD.funcs = 0
    ACD.fields = 0
    ACD.unpatched = 0
    ACD.bytes = 0
    acVisited = setmetatable({}, { __mode = "k" })
    _G.__MIRSTAR_AC_VISITED = acVisited

    local out = {}
    local scanned = 0
    local pl = (package and package.loaded) or nil
    if type(pl) == "table" then
        scanned = scanned + acWalk("package.loaded", pl, budget.depth, budget, out, "")
    end
    if type(slua) == "table" then
        scanned = scanned + acWalk("slua", slua, 1, budget, out, "")
    end
    if type(_G) == "table" then
        scanned = scanned + acWalk("_G", _G, 1, budget, out, "")
    end

    local t = (os and os.date and os.date("%Y-%m-%d %H:%M:%S")) or "?"
    local head = {}
    local function h(s) head[#head + 1] = s end
    h("################################################################################")
    h(string.format("# MirStar AC DUMP v1   runs=%d   %s", ACD.runs, t))
    h(string.format("# токенов: %d   просканировано записей: %d   найдено модулей: %d",
                    #AC_TOKENS, scanned, ACD.count))
    h(string.format("# функций всего: %d   из них НЕ пропатчено: %d   констант: %d   байткода: %d",
                    ACD.funcs, ACD.unpatched, ACD.fields, ACD.bytes))
    h("# легенда: [+] уже пропатчен modulePatches   [ ] ещё нет   [c] константа   [t] подтаблица")
    h("################################################################################")
    h("--- INDEX ---")
    local sorted = {}
    for i = 1, #ACD.index do sorted[#sorted + 1] = ACD.index[i] end
    pcall(table.sort, sorted, function(a, b) return (a.score or 0) > (b.score or 0) end)
    for i = 1, #sorted do
        local e = sorted[i]
        h(string.format("  %-78s score=%-3d %s", e.name, e.score, tostring(e.hits)))
    end
    h("--- MODULES ---")

    local tail = table.concat(out, "\n")
    local fnOut = {}
    local fnMods = 0
    if opts.funcScan ~= false then
        fnMods = acScanFuncNames(fnOut, tonumber(opts.maxFuncNameModules) or 600,
                                 tonumber(opts.maxFuncNameKeys) or 60000)
    end
    ACD.funcNameModules = fnMods
    tail = tail .. string.format(
        "\n--- ФУНКЦИИ ПО ИМЕНИ (модуль не античит, но функции - да): модулей %d ---\n", fnMods)
    if fnMods > 0 then tail = tail .. table.concat(fnOut, "\n") .. "\n" end
    return table.concat(head, "\n") .. "\n" .. tail .. "\n"
end

function _G.mirstar_ac_dump(opts)
    local ok, text = pcall(acBuild, opts)
    if not ok then
        _G.MIRSTAR_AC_DUMP_ERR = tostring(text)
        return "AC dump error: " .. tostring(text)
    end
    ACD.report = text
    local wrote, werr = acWrite(text, false)
    ACD.written = wrote and true or false
    ACD.writeError = wrote and nil or tostring(werr)
    local summary = string.format(
        "AC DUMP: modules=%d funcs=%d unpatched=%d fields=%d bytes=%d file=%s",
        ACD.count, ACD.funcs, ACD.unpatched, ACD.fields, ACD.bytes,
        ACD.written and tostring(_G.__MIRSTAR_AC_DUMP_PATH) or ("write failed: " .. tostring(werr)))
    if type(print) == "function" then pcall(print, "[MirStar] " .. summary) end
    S.ac_modules = ACD.count
    S.ac_funcs = ACD.funcs
    return summary
end

-- Сырой байткод конкретной функции: можно сохранить в .luac и скормить
-- unluac/luadec, чтобы получить читаемый исходник.
--   local b = _G.mirstar_ac_get_bytecode("TssSdk", "ReportData")
--   if b then local f = io.open("/tmp/x.luac","wb") f:write(b) f:close() end
function _G.mirstar_ac_get_bytecode(moduleName, funcName)
    if type(moduleName) ~= "string" or type(funcName) ~= "string" then return nil end
    local mod = nil
    if type(package) == "table" and type(package.loaded) == "table" then
        mod = rawget(package.loaded, moduleName)
    end
    if type(mod) ~= "table" then mod = rawget(_G, moduleName) end
    if type(mod) ~= "table" then return nil end
    local f = rawget(mod, funcName)
    if type(f) ~= "function" then return nil end
    local ok, dumped = pcall(string.dump, f)
    if not ok or type(dumped) ~= "string" then return nil end
    return dumped
end

function _G.mirstar_ac_query(token)
    local ln = tostring(token or ""):lower()
    local res = {}
    if ln == "" or type(package) ~= "table" or type(package.loaded) ~= "table" then return res end
    for name, mod in next, package.loaded do
        if type(name) == "string" and type(mod) == "table" and name:lower():find(ln, 1, true) then
            local funcs = {}
            pcall(function()
                for k, v in next, mod do
                    if type(k) == "string" and type(v) == "function" then funcs[#funcs + 1] = k end
                end
            end)
            pcall(table.sort, funcs)
            res[#res + 1] = { name = name, funcs = funcs }
        end
    end
    return res
end

-- Вызывается из хуков require/import: логирует новый модуль античита.
function _G.mirstar_ac_log_module(name, mod)
    if type(name) ~= "string" or type(mod) ~= "table" then return false end
    local score, hits = acScore(name)
    if score <= 0 then return false end
    if ACD.count >= 5000 then return false end
    local out = {}
    local budget = { maxFuncs = 256, funcs = 256, hexLeft = 65536, hexPerFn = 128, depth = 0 }
    ACD.count = ACD.count + 1
    local ok = pcall(acDumpModule, name, name, mod, "require", score, hits, out, budget)
    if not ok or #out == 0 then return false end
    acWrite("\n" .. table.concat(out, "\n") .. "\n", true)
    return true
end

-- Вызывается стадией активации: полный проход + отчёт для кнопки.
local function acActivate()
    local ok = type(_G.mirstar_ac_dump) == "function" and _G.mirstar_ac_dump() ~= nil
    S.ac_modules = ACD.count
    S.ac_funcs = ACD.funcs
    return ok and true or false
end


-- >>> FULL LUA DUMPER (весь Lua-код, не только античит) >>>
-- ============================================================================
-- FULL LUA DUMPER v1 — выгружает ВЕСЬ Lua-код игры, а не только античит
-- ============================================================================
-- Что делает:
--   * обходит package.loaded, _G, slua и вложенные реестры и собирает ВСЕ
--     таблицы-модули (не по токенам античита, а вообще все);
--   * по каждому модулю пишет отдельный файл: полное имя, все функции
--     (имя, файл, строки, число аргументов, upvalue), константы, подтаблицы,
--     метатаблицу, __index и __inner_impl;
--   * ведёт плоский _FUNCTIONS.txt (модуль.функция @файл:строки) — по нему
--     удобно искать grep'ом;
--   * опционально выгружает байткод КАЖДОЙ функции в .luac (bytecode=true) —
--     такие файлы потом скармливаются unluac и дают читаемый исходник;
--   * работает порциями по времени через common.time_ticker, чтобы не
--     вешать игровой поток (120 КБ/сек — это не дамп, а фриз);
--   * состояние пишет в _STATUS.txt, его читает кнопка в меню.
--
-- Запуск:   _G.mirstar_lua_dump()                       — всё, метаданные
--           _G.mirstar_lua_dump({ bytecode = true })    — всё + .luac
--           _G.mirstar_lua_dump({ only = "game" })      — только модули с "game"
--           _G.mirstar_lua_dump_stop()                  — прервать
--           _G.mirstar_lua_query("SendAnti")            — поиск функции по имени
--           _G.mirstar_lua_save_bytecode("TssSdk","ReportData")
-- ===========================================================================
local LD = rawget(_G, "MIRSTAR_LUA_DUMP")
if type(LD) ~= "table" then LD = {} end
_G.MIRSTAR_LUA_DUMP = LD

LD.version = 1
LD.runs = tonumber(LD.runs) or 0
LD.state = LD.state or "idle"
LD.mods = tonumber(LD.mods) or 0
LD.funcs = tonumber(LD.funcs) or 0
LD.files = tonumber(LD.files) or 0
LD.bytes = tonumber(LD.bytes) or 0
LD.walked = tonumber(LD.walked) or 0
LD.total = tonumber(LD.total) or 0
LD.idx = tonumber(LD.idx) or 1
LD.err = LD.err
LD.queue = LD.queue or {}
LD.opts = LD.opts or {}

local unpackFn = table.unpack or unpack

-- ---------------------------------------------------------------------------
-- Пути. Каталог создаёт C++-часть (io.open папок не создаёт), сюда приходит
-- уже готовый путь: Documents/MirStar_LuaDump
-- ---------------------------------------------------------------------------
local function ldDir()
    local d = _G.__MIRSTAR_LUA_DUMP_DIR
    if type(d) == "string" and d ~= "" then return d end
    -- запасной вариант: рядом с отчётом AC-дампа
    local ac = _G.__MIRSTAR_AC_DUMP_PATH
    if type(ac) == "string" and ac ~= "" then
        local base = ac:match("^(.*)[/\\][^/\\]*$")
        if base then return base .. "/MirStar_LuaDump" end
    end
    return nil
end

local function ldBcDir()
    local d = _G.__MIRSTAR_LUA_DUMP_BC_DIR
    if type(d) == "string" and d ~= "" then return d end
    local base = ldDir()
    if base then return base .. "/bc" end
    return nil
end

local function ldJoin(dir, name)
    if not dir then return name end
    if dir:sub(-1) == "/" or dir:sub(-1) == "\\" then return dir .. name end
    return dir .. "/" .. name
end

-- ---------------------------------------------------------------------------
-- Файловые операции (всё через pcall: io может быть урезан)
-- ---------------------------------------------------------------------------
local function ldWriteFile(path, text)
    if type(io) ~= "table" or type(io.open) ~= "function" then
        return false, "io unavailable"
    end
    local ok, f = pcall(io.open, path, "wb")
    if not ok or not f then return false, "open failed" end
    local wok = pcall(function() f:write(text) end)
    pcall(function() f:close() end)
    if not wok then return false, "write failed" end
    return true, #text
end

local function ldAppendFile(path, text)
    if type(io) ~= "table" or type(io.open) ~= "function" then return false end
    local ok, f = pcall(io.open, path, "ab")
    if not ok or not f then return false end
    local wok = pcall(function() f:write(text) end)
    pcall(function() f:close() end)
    return wok and true or false
end

local function ldStatusPath()
    local p = LD.statusPath
    if type(p) == "string" and p ~= "" then return p end
    local d = ldDir()
    if not d then return nil end
    return ldJoin(d, "_STATUS.txt")
end

local function ldWriteStatus()
    local p = ldStatusPath()
    if not p then return end
    local line = string.format("v1|%s|%d|%d|%d|%d|%d|%d|%s",
        tostring(LD.state or "?"),
        LD.mods or 0, LD.funcs or 0, LD.files or 0, LD.bytes or 0,
        LD.walked or 0, LD.total or 0, tostring(LD.err or ""))
    ldWriteFile(p, line .. "\n")
end

-- ---------------------------------------------------------------------------
-- Утилиты
-- ---------------------------------------------------------------------------
local LD_SKIP = {
    string = true, table = true, math = true, io = true, os = true, debug = true,
    coroutine = true, package = true, utf8 = true, bit32 = true, arg = true,
    jit = true, _VERSION = true,
    -- сами движки и их корни: их внутренности — не игровой Lua-код
    _G = true, slua = true, UE4 = true, UE = true, ue = true,
    python = true, lupa = true, require = true, load = true,
}

local function ldSafe(name)
    local s = tostring(name or "unnamed"):gsub("[^%w%._%-]", "_")
    if #s > 100 then s = s:sub(1, 100) end
    if s == "" then s = "unnamed" end
    return s
end

local function ldHex(s, limit)
    if type(s) ~= "string" or s == "" then return "" end
    if limit and #s > limit then s = s:sub(1, limit) end
    return (s:gsub(".", function(ch) return string.format("%02X", string.byte(ch)) end))
end

-- Имя файла + строки + аргументы + upvalue для функции.
local function ldSig(f)
    local file, lines, args, upv = "?", "?", "?", ""
    if type(debug) == "table" and type(debug.getinfo) == "function" then
        local ok, inf = pcall(debug.getinfo, f, "Snu")
        if ok and type(inf) == "table" then
            file = tostring(inf.source or "?")
            file = file:gsub("^@", "")
            local ld1 = tonumber(inf.linedefined) or -1
            local ll = tonumber(inf.lastlinedefined) or -1
            if ld1 > 0 then
                lines = tostring(ld1)
                if ll > 0 and ll ~= ld1 then lines = lines .. "-" .. tostring(ll) end
            end
            if inf.what == "C" then
                args = "C"
            else
                args = tostring(tonumber(inf.nparams) or 0)
                if inf.isvararg then args = args .. "+..." end
            end
            if type(debug.getupvalue) == "function" then
                local names, n = {}, 0
                while n < 12 do
                    local okn, un = pcall(debug.getupvalue, f, n + 1)
                    if not okn or un == nil then break end
                    n = n + 1
                    names[#names + 1] = tostring(un)
                end
                if n > 0 then upv = string.format(" upv=%d(%s)", n, table.concat(names, ",")) end
            end
        end
    end
    return file, lines, args, upv
end

local function ldDumpFn(f)
    if type(string) ~= "table" or type(string.dump) ~= "function" then return nil end
    local ok, d = pcall(string.dump, f)
    if not ok or type(d) ~= "string" or d == "" then return nil end
    return d
end

-- ---------------------------------------------------------------------------
-- Сбор очереди модулей
-- ---------------------------------------------------------------------------
local function ldCollect(opts)
    local queue = {}
    local visited = {}          -- по самому объекту таблицы (ловит циклы)
    local nTables = 0
    local byName = {}

    local function moduleLike(t)
        local nf, nt = 0, 0
        local ok = pcall(function()
            for k, v in next, t do
                if type(v) == "function" then
                    nf = nf + 1
                elseif type(v) == "table" then
                    nt = nt + 1
                end
                if nf >= 1 then break end
            end
        end)
        return ok and (nf >= (opts.minFuncs or 1) or (opts.minFuncs == 0 and nt > 0))
    end

    local enqueue

    local function walkTable(name, t, src, depth, top)
        if type(t) ~= "table" or visited[t] then return end
        visited[t] = true
        nTables = nTables + 1
        if nTables > opts.maxTables then return end

        -- В очередь попадают только КОРНЕВЫЕ модули (из package.loaded, _G,
        -- slua). Подтаблицы внутрь очереди не идут: они расписываются внутри
        -- файла своего модуля. Иначе GameLua.Mod.Foo.Helper попадал в список
        -- отдельным «модулем» и все функции считались дважды.
        if top and name and name ~= "" and moduleLike(t) and #queue < opts.maxModules then
            local key = ldSafe(name)
            if not byName[key] then
                byName[key] = true
                queue[#queue + 1] = { name = name, mod = t, src = src }
            end
        end

        if depth > 0 then
            local cnt = 0
            pcall(function()
                for k, v in next, t do
                    cnt = cnt + 1
                    if cnt > opts.maxKeys then break end
                    if type(k) == "string" and type(v) == "table"
                       and not LD_SKIP[k] and k:sub(1, 2) ~= "__" then
                        local child = (name and name ~= "") and (name .. "." .. k) or k
                        walkTable(child, v, src, depth - 1, false)
                        if nTables > opts.maxTables or #queue >= opts.maxModules then break end
                    end
                end
            end)
        end
    end

    -- 1) package.loaded — основной источник настоящих Lua-модулей
    if type(package) == "table" and type(package.loaded) == "table" then
        local cnt = 0
        pcall(function()
            for name, mod in next, package.loaded do
                cnt = cnt + 1
                if cnt > opts.maxKeys then break end
                if type(name) == "string" and type(mod) == "table"
                   and not LD_SKIP[name] and name:sub(1, 1) ~= "_" then
                    walkTable(name, mod, "package.loaded", opts.depth, true)
                end
                if nTables > opts.maxTables or #queue >= opts.maxModules then break end
            end
        end)
    end

    -- 2) slua — там лежат загруженные модули без записи в package.loaded
    if type(slua) == "table" and #queue < opts.maxModules then
        pcall(function()
            for _, reg in ipairs({ "module", "loaded", "cache", "regist", "registry",
                                   "subsystem", "manager" }) do
                local t = rawget(slua, reg)
                if type(t) == "table" then
                    walkTable("slua." .. reg, t, "slua", 2, true)
                end
                if nTables > opts.maxTables or #queue >= opts.maxModules then break end
            end
        end)
    end

    -- 3) _G — глобальные таблицы-модули (часть кода живёт прямо в глобалах)
    if type(_G) == "table" and #queue < opts.maxModules then
        local cnt = 0
        pcall(function()
            for k, v in next, _G do
                cnt = cnt + 1
                if cnt > opts.maxKeys then break end
                if type(k) == "string" and type(v) == "table"
                   and not LD_SKIP[k] and k:sub(1, 2) ~= "__" then
                    walkTable(k, v, "_G", opts.depth - 1, true)
                end
                if nTables > opts.maxTables or #queue >= opts.maxModules then break end
            end
        end)
    end

    -- 4) фильтр include/exclude по имени модуля
    if opts.only or opts.skip then
        local filtered = {}
        for i = 1, #queue do
            local e = queue[i]
            local ln = e.name:lower()
            local keep = true
            if opts.only then
                keep = ln:find(tostring(opts.only):lower(), 1, true) ~= nil
            end
            if keep and opts.skip then
                for j = 1, #opts.skip do
                    if ln:find(tostring(opts.skip[j]):lower(), 1, true) then keep = false break end
                end
            end
            if keep then filtered[#filtered + 1] = e end
        end
        queue = filtered
    end

    LD.tablesWalked = nTables
    return queue
end

-- ---------------------------------------------------------------------------
-- Дамп одного модуля
-- ---------------------------------------------------------------------------
local function ldEntrySummary(e)
    local nf, nc, nt = 0, 0, 0
    pcall(function()
        for k, v in next, e.mod do
            if type(k) == "string" then
                local tv = type(v)
                if tv == "function" then nf = nf + 1
                elseif tv == "table" then nt = nt + 1
                else nc = nc + 1 end
            end
        end
    end)
    return nf, nc, nt
end

local function ldDumpEntry(e, opts)
    -- один раз проверяем, не пора ли перестать писать .luac
    if opts.bytecode and not LD.bcCapped
       and ((LD.bytes or 0) >= (opts.maxBytes or 314572800)
            or (LD.bcFiles or 0) >= (opts.maxBcFiles or 20000)) then
        LD.bcCapped = true
    end
    local lines = {}
    local fnIndex = {}      -- строки для плоского _FUNCTIONS.txt
    local nf, nc, nt = 0, 0, 0
    local dumped = 0
    local bcFiles = 0

    local function w(s) lines[#lines + 1] = s end

    w(string.rep("=", 100))
    w("MODULE: " .. tostring(e.name))
    w("SOURCE: " .. tostring(e.src))

    local function dumpFuncGroup(prefix, tbl, kind)
        local names, cnt = {}, 0
        local lim = opts.maxFuncsPerModule
        pcall(function()
            for k, v in next, tbl do
                cnt = cnt + 1
                if cnt > opts.maxKeys then break end
                if type(k) == "string" and type(v) == "function" then
                    names[#names + 1] = k
                end
            end
        end)
        pcall(table.sort, names)
        local shown = 0
        for i = 1, #names do
            local fn = names[i]
            if shown < lim then
                local f = nil
                pcall(function() f = tbl[fn] end)
                if type(f) == "function" then
                    shown = shown + 1
                    nf = nf + 1
                    local file, ln, args, upv = ldSig(f)
                    local full = (prefix == "") and fn or (prefix .. "." .. fn)
                    local bcInfo = ""
                    if opts.bytecode and not LD.bcCapped
                       and (LD.bytes or 0) < (opts.maxBytes or 314572800)
                       and (LD.bcFiles or 0) < (opts.maxBcFiles or 20000) then
                        local bc = ldDumpFn(f)
                        if bc then
                            local bd = ldBcDir()
                            if bd then
                                local fname = string.format("%s__%s.luac",
                                    ldSafe(e.name), ldSafe(full):gsub("%.", "_"))
                                if ldWriteFile(ldJoin(bd, fname), bc) then
                                    bcFiles = bcFiles + 1
                                    LD.bcFiles = (LD.bcFiles or 0) + 1
                                    LD.files = LD.files + 1
                                    LD.bytes = LD.bytes + #bc
                                    bcInfo = string.format("  luac=bc/%s (%dB)", fname, #bc)
                                end
                            end
                        end
                    elseif opts.hexBytes and opts.hexBytes > 0 then
                        local bc = ldDumpFn(f)
                        if bc then
                            bcInfo = string.format("  bc=%dB %s", #bc, ldHex(bc, opts.hexBytes))
                            LD.bytes = LD.bytes + #bc
                        end
                    end
                    w(string.format("  %-56s @%s:%s  args=%s%s%s",
                        full, file, ln, args, upv, bcInfo))
                    fnIndex[#fnIndex + 1] = string.format("%s.%s\t%s:%s\targs=%s",
                        tostring(e.name), full, file, ln, args)
                    dumped = dumped + 1
                end
            end
        end
        if #names > shown then
            w(string.format("  ... %d функций не показано (лимит %d)", #names - shown, lim))
        end
    end

    -- сами функции модуля
    dumpFuncGroup("", e.mod, "top")

    -- константы и подтаблицы
    local consts, tbls = {}, {}
    pcall(function()
        for k, v in next, e.mod do
            if type(k) == "string" then
                local tv = type(v)
                if tv == "table" then
                    if #tbls < 200 and k ~= "__inner_impl" and k ~= "__index" then tbls[#tbls + 1] = k end
                elseif tv ~= "userdata" and tv ~= "function" then
                    nc = nc + 1
                    if #consts < 300 then
                        consts[#consts + 1] = k .. " = " .. tostring(v)
                    end
                end
            end
        end
    end)
    pcall(table.sort, consts)
    pcall(table.sort, tbls)

    for i = 1, #consts do w("  [c] " .. consts[i]) end
    for i = 1, #tbls do
        local key = tbls[i]
        local sub = nil
        pcall(function() sub = e.mod[key] end)
        if type(sub) == "table" then
            local sn = 0
            local okc = pcall(function()
                for _ in next, sub do
                    sn = sn + 1
                    if sn > 5000 then break end
                end
            end)
            local subFuncs = 0
            pcall(function()
                for _, v in next, sub do
                    if type(v) == "function" then subFuncs = subFuncs + 1 end
                end
            end)
            w(string.format("  [t] %s = table(%s)  funcs=%d", key, okc and tostring(sn) or "?", subFuncs))
            -- функции подтаблиц — на один уровень, это реальный игровой код
            if opts.subTables ~= false and subFuncs > 0 then
                dumpFuncGroup(key, sub, "sub")
            end
        end
    end

    -- метатаблица / __index
    local mt = nil
    pcall(function() mt = getmetatable(e.mod) end)
    if type(mt) == "table" then
        local meta = {}
        pcall(function()
            for k, v in next, mt do
                meta[#meta + 1] = tostring(k) .. "=" .. type(v)
            end
        end)
        if #meta > 0 then w("  [meta] " .. table.concat(meta, " ")) end
        local idx = nil
        pcall(function() idx = mt.__index end)
        if type(idx) == "table" then
            local idf = {}
            pcall(function()
                for k, v in next, idx do
                    if type(v) == "function" then idf[#idf + 1] = tostring(k) end
                end
            end)
            pcall(table.sort, idf)
            if #idf > 0 then
                w("  [index] __index: " .. #idf .. " функций")
                dumpFuncGroup("__index", idx, "index")
            end
        end
    end

    -- __inner_impl — в slua/UE здесь лежит реальная реализация
    local inner = nil
    pcall(function() inner = e.mod.__inner_impl end)
    if type(inner) == "table" then
        local inf = 0
        pcall(function()
            for _, v in next, inner do
                if type(v) == "function" then inf = inf + 1 end
            end
        end)
        w("  [inner] __inner_impl: " .. inf .. " функций")
        dumpFuncGroup("__inner_impl", inner, "inner")
    end

    w(string.rep("-", 100))

    -- запись файла модуля
    local dir = ldDir()
    local written = false
    local size = 0
    if dir then
        local fname = string.format("%03d_%s.txt", LD.mods + 1, ldSafe(e.name))
        local body = string.format(
            "-- MODULE: %s\n-- SOURCE: %s\n-- FUNCS: %d  CONSTS: %d  TABLES: %d  BC: %d\n",
            tostring(e.name), tostring(e.src), nf, nc, nt, bcFiles)
        local text = body .. table.concat(lines, "\n") .. "\n"
        local ok, n = ldWriteFile(ldJoin(dir, fname), text)
        written = ok
        size = tonumber(n) or 0
        e.file = fname
        if ok then
            LD.files = LD.files + 1
            LD.bytes = LD.bytes + size
        end
    end

    LD.mods = LD.mods + 1
    LD.funcs = LD.funcs + nf
    LD.units = dumped

    -- плоский индекс модулей и функций
    local idxLine = string.format("%-70s funcs=%-5d consts=%-4d tables=%-4d file=%s\n",
        tostring(e.name), nf, nc, nt, e.file or "-")
    LD.indexLines[#LD.indexLines + 1] = idxLine
    if #LD.fnLines < 300000 then
        for i = 1, #fnIndex do LD.fnLines[#LD.fnLines + 1] = fnIndex[i] end
    end
end

-- ---------------------------------------------------------------------------
-- Планировщик
-- ---------------------------------------------------------------------------
local function ldSchedule(fn, delay)
    local ok, t = pcall(function() return require("common.time_ticker") end)
    if ok and type(t) == "table" then
        local f = t.AddTimerOnce or t.AddTimer
        if type(f) == "function" then
            if pcall(f, t, delay or 0.05, fn) then return true end
            if pcall(f, delay or 0.05, fn) then return true end
        end
    end
    return false
end

local ldStep

local function ldFinish(state, err)
    LD.state = state
    if err then LD.err = tostring(err) end
    LD.finishedAt = (os and os.time and os.time()) or 0
    local dir = ldDir()
    if dir then
        ldAppendFile(ldJoin(dir, "_INDEX.txt"), table.concat(LD.indexLines, ""))
        ldAppendFile(ldJoin(dir, "_FUNCTIONS.txt"), table.concat(LD.fnLines, "\n") .. "\n")
        LD.indexLines = {}
        LD.fnLines = {}
        local summary = string.format(
            "MIRSTAR FULL LUA DUMP v1\nstate=%s\ntime=%s\nmodules=%d\nfunctions=%d\nfiles=%d\nbytes=%d\n" ..
            "bc_files=%d\nbc_capped=%s\ntables_walked=%d\ndir=%s\nindex=_INDEX.txt\nfunctions=_FUNCTIONS.txt\nerror=%s\n",
            tostring(state),
            tostring((os and os.date and os.date("%Y-%m-%d %H:%M:%S")) or "?"),
            LD.mods, LD.funcs, LD.files, LD.bytes,
            LD.bcFiles or 0, tostring(LD.bcCapped and "yes" or "no"),
            LD.walked or 0, tostring(ldDir() or "?"), tostring(LD.err or ""))
        ldWriteFile(ldJoin(dir, "_SUMMARY.txt"), summary)
    end
    LD.walked = LD.idx - 1
    ldWriteStatus()
    if type(print) == "function" then
        pcall(print, string.format("[MirStar] LUA DUMP %s: modules=%d funcs=%d files=%d",
            tostring(state), LD.mods, LD.funcs, LD.files))
    end
end

local function ldRunSlice(cpuBudget)
    if LD.state ~= "running" then return end
    local clock = (os and os.clock) or nil
    local t0 = clock and clock() or 0
    local processed = 0
    while LD.idx <= LD.total do
        local e = LD.queue[LD.idx]
        LD.idx = LD.idx + 1
        if e then pcall(ldDumpEntry, e, LD.opts) end
        processed = processed + 1
        if LD.cancel then break end
        if clock then
            if processed >= 4 and (clock() - t0) >= (cpuBudget or 0.02) then break end
        elseif processed >= 40 then
            break
        end
    end
    LD.walked = LD.idx - 1
    ldWriteStatus()

    if LD.cancel then
        ldFinish("stopped")
    elseif LD.idx > LD.total then
        ldFinish("done")
    else
        if not ldSchedule(ldStep, 0.05) then
            LD.blocking = true
            ldStep()
        end
    end
end

ldStep = function() pcall(ldRunSlice, LD.opts and LD.opts.cpuPerStep) end

-- ---------------------------------------------------------------------------
-- Публичный API
-- ---------------------------------------------------------------------------
local function ldGet(o, k, default)
    if o == nil then return default end
    local v = nil
    local ok = pcall(function() v = o[k] end)
    if not ok or v == nil then return default end
    return v
end

local function ldNormalize(opts)
    opts = opts or {}
    return {
        maxModules        = tonumber(ldGet(opts, "maxModules")) or 4000,
        maxTables         = tonumber(ldGet(opts, "maxTables")) or 40000,
        maxKeys           = tonumber(ldGet(opts, "maxKeys")) or 6000,
        maxFuncsPerModule = tonumber(ldGet(opts, "maxFuncsPerModule")) or 4000,
        depth             = tonumber(ldGet(opts, "depth")) or 2,
        minFuncs          = tonumber(ldGet(opts, "minFuncs")) or 1,
        bytecode          = ldGet(opts, "bytecode") and true or false,
        hexBytes          = tonumber(ldGet(opts, "hexBytes")) or 0,
        subTables         = (ldGet(opts, "subTables", true) == false) and false or true,
        only              = type(ldGet(opts, "only")) == "string" and ldGet(opts, "only") or nil,
        skip              = type(ldGet(opts, "skip")) == "table" and ldGet(opts, "skip") or nil,
        cpuPerStep        = tonumber(ldGet(opts, "cpuPerStep")) or 0.02,
        sync              = ldGet(opts, "sync") and true or false,
        -- защита от переполнения диска: байткод всех функций может весить
        -- сотни мегабайт, поэтому объём и число .luac ограничены
        maxBytes          = tonumber(ldGet(opts, "maxBytes")) or 314572800,
        maxBcFiles        = tonumber(ldGet(opts, "maxBcFiles")) or 20000,
    }
end

function _G.mirstar_lua_dump(opts)
    local o = ldNormalize(opts)
    local dir = ldDir()
    if not dir then
        LD.state = "error"
        LD.err = "no dump dir (C++ side not set)"
        return "LUA DUMP error: " .. LD.err
    end
    if type(io) ~= "table" or type(io.open) ~= "function" then
        LD.state = "error"
        LD.err = "io unavailable"
        ldWriteStatus()
        return "LUA DUMP error: io unavailable (нет доступа к файлам)"
    end

    LD.runs = LD.runs + 1
    LD.opts = o
    LD.cancel = false
    LD.blocking = false
    LD.state = "collecting"
    LD.mods, LD.funcs, LD.files, LD.bytes = 0, 0, 0, 0
    LD.bcFiles = 0
    LD.bcCapped = false
    LD.err = nil
    LD.indexLines = {}
    LD.fnLines = {}
    LD.statusPath = ldJoin(dir, "_STATUS.txt")
    LD.startedAt = (os and os.time and os.time()) or 0
    ldWriteStatus()

    local ok, queue = pcall(ldCollect, o)
    if not ok then
        LD.state = "error"
        LD.err = "collect: " .. tostring(queue)
        ldWriteStatus()
        return "LUA DUMP error: " .. tostring(queue)
    end
    LD.queue = queue
    LD.total = #queue
    LD.idx = 1

    -- начинаем с чистых индексов
    ldWriteFile(ldJoin(dir, "_INDEX.txt"), "")
    ldWriteFile(ldJoin(dir, "_FUNCTIONS.txt"), "")

    if LD.total == 0 then
        ldFinish("empty")
        return "LUA DUMP: ничего не найдено"
    end

    LD.state = "running"
    ldWriteStatus()

    if o.sync then
        while LD.state == "running" do
            LD.opts.cpuPerStep = 1e9 -- без ограничения по времени
            ldRunSlice(1e9)
            if LD.total > 500 then break end
        end
    else
        if not ldSchedule(ldStep, 0.1) then
            -- нет таймера — гоним синхронно, но порциями, чтобы не зависнуть
            LD.blocking = true
            local guard = 0
            while LD.state == "running" and guard < 80 do
                guard = guard + 1
                ldRunSlice(0.05)
            end
        end
    end

    local summary = string.format(
        "LUA DUMP: state=%s modules=%d/%d funcs=%d files=%d dir=%s",
        tostring(LD.state), LD.walked or 0, LD.total, LD.funcs, LD.files, dir)
    if type(print) == "function" then pcall(print, "[MirStar] " .. summary) end
    return summary
end

function _G.mirstar_lua_dump_stop()
    if LD.state ~= "running" and LD.state ~= "collecting" then return false end
    LD.cancel = true
    LD.state = "stopped"
    ldWriteStatus()
    return true
end

function _G.mirstar_lua_dump_status()
    return string.format("state=%s %d/%d modules=%d funcs=%d files=%d bytes=%d err=%s",
        tostring(LD.state), LD.walked or 0, LD.total or 0, LD.mods or 0,
        LD.funcs or 0, LD.files or 0, LD.bytes or 0, tostring(LD.err or "-"))
end

-- Дамп одного модуля по имени (быстро, без полного обхода).
function _G.mirstar_lua_dump_module(name, opts)
    if type(name) ~= "string" or name == "" then return nil end
    local mod = nil
    if type(package) == "table" and type(package.loaded) == "table" then
        mod = rawget(package.loaded, name)
    end
    if type(mod) ~= "table" then mod = rawget(_G, name) end
    if type(mod) ~= "table" then return nil end
    local o = ldNormalize(opts)
    LD.opts = o
    if not LD.indexLines then LD.indexLines = {} end
    if not LD.fnLines then LD.fnLines = {} end
    local ok = pcall(ldDumpEntry, { name = name, mod = mod, src = "manual" }, o)
    if not ok then return nil end
    return LD.indexLines[#LD.indexLines]
end

-- Поиск по имени модуля / функции / файла во всех загруженных модулях.
-- Возвращает таблицу записей: { module=, func=, file=, lines=, args= }
function _G.mirstar_lua_query(token, opts)
    local res = {}
    local ln = tostring(token or ""):lower()
    if ln == "" then return res end
    opts = opts or {}
    local limit = tonumber(ldGet(opts, "limit")) or 500
    local maxMods = tonumber(ldGet(opts, "maxModules")) or 4000
    if type(package) ~= "table" or type(package.loaded) ~= "table" then return res end
    local scanned = 0
    pcall(function()
        for name, mod in next, package.loaded do
            scanned = scanned + 1
            if scanned > maxMods or #res >= limit then break end
            if type(name) == "string" and type(mod) == "table" then
                local nameHit = name:lower():find(ln, 1, true) ~= nil
                local cnt = 0
                pcall(function()
                    for k, v in next, mod do
                        cnt = cnt + 1
                        if cnt > 3000 or #res >= limit then break end
                        if type(k) == "string" and type(v) == "function" then
                            if nameHit or k:lower():find(ln, 1, true) then
                                local file, lines, args = ldSig(v)
                                res[#res + 1] = {
                                    module = name, func = k,
                                    file = file, lines = lines, args = args,
                                }
                            end
                        end
                    end
                end)
            end
        end
    end)
    return res
end

-- Байткод одной функции: сохранить в bc-каталог и вернуть путь.
function _G.mirstar_lua_save_bytecode(moduleName, funcName)
    if type(moduleName) ~= "string" or type(funcName) ~= "string" then return nil end
    local get = _G.mirstar_ac_get_bytecode
    local bc = nil
    if type(get) == "function" then
        bc = get(moduleName, funcName)
    else
        local mod = (type(package) == "table" and type(package.loaded) == "table")
                    and rawget(package.loaded, moduleName) or nil
        if type(mod) == "table" then
            local f = rawget(mod, funcName)
            if type(f) == "function" then bc = ldDumpFn(f) end
        end
    end
    if type(bc) ~= "string" or bc == "" then return nil end
    local bd = ldBcDir()
    if not bd then return nil end
    local fname = string.format("%s__%s.luac", ldSafe(moduleName), ldSafe(funcName):gsub("%.", "_"))
    local ok = ldWriteFile(ldJoin(bd, fname), bc)
    if not ok then return nil end
    return ldJoin(bd, fname)
end

-- Удобный список «где вообще лежит этот токен»: модули + число функций.
function _G.mirstar_lua_modules(filter)
    local out = {}
    local ln = tostring(filter or ""):lower()
    if type(package) ~= "table" or type(package.loaded) ~= "table" then return out end
    local n = 0
    pcall(function()
        for name, mod in next, package.loaded do
            if type(name) == "string" and type(mod) == "table" then
                if ln == "" or name:lower():find(ln, 1, true) then
                    local f = 0
                    pcall(function()
                        for _, v in next, mod do
                            if type(v) == "function" then f = f + 1 end
                        end
                    end)
                    n = n + 1
                    out[#out + 1] = { name = name, funcs = f }
                    if n >= 2000 then break end
                end
            end
        end
    end)
    return out
end

-- Стадия активации: полный дамп сам по себе не запускаем (это долго и
-- пишет много файлов) — только готовим состояние и статус.
local function ldActivate()
    LD.statusPath = ldStatusPath()
    if LD.state == nil then LD.state = "idle" end
    ldWriteStatus()
    return true
end

ldActivate()
local modulePatches = {
    ["GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent"] = {
        methods = {
            ControlMHActive = noop, Tick = noop, OnTick = noop, ReceiveTick = noop, MHActiveLogic = noop,
            TriggerAvatarCheck = noop, StartAvatarCheck = noop, ReportItemID = noop, OnReportItemID = noop,
            ReceiveAnyDamage = noop, OnWeaponHitRecord = noop, ShowSecurityAlert = noop, StaticShowSecurityAlertInDev = noop,
            SendHisarData = noop, OnLogin = noop, ValidateSecurityData = noop, CheckMemoryIntegrity = noop,
            ReportAbnormalMemory = noop, OnMemoryScanComplete = noop, SendDetectionResult = noop, TriggerClientScan = noop,
            SendAntiDataFlow = noop, SendHitFireBtnFlow = noop, SkipAlertServer = function() end,
            CheckWeaponIntegrity = retTrue, CheckAvatarIntegrity = retTrue, CheckBulletIntegrity = retTrue,
            OnGameModeType = noop,
        },
        fields = { bMHActive = false, mHActive = 0 },
        retvals = { GetNetAvatarItemIDs = retEmpty, GetCurWeaponSkinID = retZero, GetDetectionResult = retEmpty },
        custom = function(m)
            if m.__inner_impl then
                local i = m.__inner_impl
                i.SendAntiDataFlow = noop; i.SendHitFireBtnFlow = noop; i.OnBattleResult = noop; i.SendHisarData = noop
            end
            if m.BlackList then for k in pairs(m.BlackList) do m.BlackList[k] = nil end end
            if m.SkipAlertServer then pcall(m.SkipAlertServer, m) end
        end,
    },
    ["GameLua.Mod.BaseMod.Common.Security.SafetyDetectionSubsystem"] = {
        methods = { DetectAbnormal = noop, ReportAbnormal = noop, OnDetectionResult = noop, TriggerSafetyScan = noop },
        retvals = { GetScanResults = retEmpty, IsAnomalyDetected = retFalse },
    },
    _G_AvatarCheckCallback = {
        table = "_G.AvatarCheckCallback",
        methods = {
            StartAvatarCheck = noop, OnReportItemID = noop,
            PostPlayerControllerLoginInit = function(pc)
                pcall(function()
                    if pc and pc.HiggsBosonComponent then
                        pc.HiggsBosonComponent:ControlMHActive(0)
                        pc.HiggsBosonComponent.bMHActive = false
                    end
                end)
            end
        }
    },
    ["GameLua.Mod.BaseMod.Common.Security.PakIntegrityChecker"] = {
        methods = { ShowPakMismatchAlert = noop },
        retvals = { Verify = retFalse, CheckPakFile = retZero, GetPakStatus = retZero }
    },
    ["client.slua.logic.pak.logic_pak_verify"] = {
        retvals = { Verify = retFalse, CheckPakFile = retZero, GetPakStatus = retZero }
    },
    _G_STExtra = {
        table = "_G.STExtraBlueprintFunctionLibrary",
        retvals = { CheckFileIntegrity = retFalse, VerifySignature = retFalse, CheckGameLuaIntegrity = retFalse }
    },
    _G_TssSDK = {
        table = "_G.TssSDK",
        methods = {
            ReportData = noop, SendToServer = noop, SetUserInfo = noop,
            Init = noop, Start = noop, Verify = retTrue, CheckIntegrity = retTrue, Check = retTrue,
        },
        retvals = { GetSignature = function() return "BYPASSED" end }
    },
    _G_TssSDKHelper = { table = "_G.TssSDKHelper", methods = { ReportData = noop } },
    _G_Bugly = { table = "_G.Bugly", methods = { ReportException = noop, SetCustomData = noop } },
    _G_Beacon = { table = "_G.Beacon", methods = { Report = noop } },
    _G_CrashSight = { table = "_G.CrashSight", methods = { ReportException = noop, SetCustomData = noop, Log = noop } },
    ["GameLua.Mod.BaseMod.Common.Security.SecurityNotifyPCFeature"] = {
        methods = {
            ClientRPC_SyncBanID = noop, ClientRPC_StrongTips = noop, ClientRPC_NormalTips = noop, Notify = noop,
            ClientRPC_NotifyBan = noop, ClientRPC_NotifyPunish = noop, ClientRPC_NotifyIllegalProgram = noop
        },
        custom = function(m) if m.__inner_impl then m.__inner_impl.SyncBanInfo = noop end end,
    },
    ["client.slua.logic.ban.ClientBanLogic"] = {
        methods = {
            OnSyncBanInfo = noop, OnVoiceBanNotify = noop, OnRealTimeVoiceBanNotify = noop, OnVoiceBanSuccess = noop,
            OnSyncMicSuspicious = noop, OnSyncMicPreFilter = noop, OnNotifyWarningTips = noop, ReqBanInfo = noop
        },
    },
    ["client.slua.logic.ban.BanTipsLogic"] = {
        methods = { ShowBanTips = noop, ShowPunishTips = noop, ShowWarningTips = noop, OnReceiveBanNotice = noop }
    },
    _G_ban_util = { table = "_G.ban_util", retvals = { CheckBanStatus = retFalse, GetBanTime = retZero, IsBanForever = retFalse } },
    _G_logic_tt_ban = {
        table = "_G.logic_tt_ban",
        methods = { CheckIfCanCreateRole = noop },
        retvals = { JumpAppealURL = retFalse, GetCarrierInfo = function() return '[{"mcc":"000"}]' end }
    },
    ["GameLua.Mod.BaseMod.Client.Security.ClientHawkEyePatrolSubsystem"] = {
        methods = {
            _OnHawkSync = noop, _OnHawkReportSuccess = noop, _StartExitGameTimer = noop,
            _OnRecvInspectorBroadcastCount = noop, SendReportTLog = noop, ReportCheat = noop,
            _OnHawkFlag = noop, ReportPlayerFlag = noop, RequestFlagPlayer = noop, SendFlagReport = noop,
            RequestImprison = noop, IsDuringHawkEyePatrol = retFalse, HasReported = retTrue,
            _InitHawkEyePatrolSubsystem = noop, _CollectBeWatchedPlayerInfo = noop, ServerRPC_HawkReportCheat = noop,
        },
        retvals = { CanInspectorBroadcast = retFalse },
        custom = function(mod)
            if mod.__inner_impl then
                local i = mod.__inner_impl
                i._OnHawkSync = noop; i._OnHawkReportSuccess = noop; i.TryShowReportedTips = noop
            end
        end,
    },
    ["GameLua.Mod.BaseMod.Client.Security.HawkEyeSpectate.ClientHawkEyePatrolSubsystem"] = {
        custom = function(mod)
            if mod.__inner_impl then
                local i = mod.__inner_impl
                i._OnHawkSync = noop; i._OnHawkReportSuccess = noop; i.TryShowReportedTips = noop
            end
        end,
    },
    ["GameLua.Mod.BaseMod.Common.Subsystem.DataLayerSubsystem"] = {
        custom = function(m)
            if m.OnSpectatorReplayChanged then
                local o = m.OnSpectatorReplayChanged
                m.OnSpectatorReplayChanged = function(...)
                    _G.IsBeingWatched = true
                    return o(...)
                end
            end
        end,
    },
    _G_ServerDataMgr = {
        table = "_G.ServerDataMgr",
        custom = function(m)
            if m.DeletablePlayerResultKey then
                for _, k in ipairs({
                    "SuspiciousHitCount", "EspTotalSimTraceCnt", "EspTotalImeFocusCnt",
                    "ClientGravityAnomalyCount", "FireCount", "SpeedCheatCount", "JumpCount", "VehicleSpeedHackCount",
                    "HeadshotCount", "KillCount", "Accuracy", "FlagCount", "TotalFlags", "IsFlagged",
                    "FlaggedByHawkEye", "FlaggedByInspection", "FlagTimestamp", "FlagLevel", "FlagSeverity",
                }) do m.DeletablePlayerResultKey[k] = true end
            end
            if m.FlagCount then m.FlagCount = 0 end
            if m.TotalFlags then m.TotalFlags = 0 end
            if m.IsFlagged then m.IsFlagged = false end
            if m.FlaggedByHawkEye then m.FlaggedByHawkEye = false end
            if m.FlaggedByInspection then m.FlaggedByInspection = false end
            if m.FlagTimestamp then m.FlagTimestamp = 0 end
            if m.FlagLevel then m.FlagLevel = 0 end
            if m.FlagSeverity then m.FlagSeverity = 0 end
        end
    },
    ["client.slua.logic.report.ToolReportUtil"] = {
        retvals = { IsReleaseVersion = retFalse, IsWhite = retFalse, GetReportSwitch = retFalse }
    },
    _G_ClientToolsReport = { table = "_G.ClientToolsReport", methods = { SendReport = noop, SendException = noop } },
    _G_ReportPlatformCrashKit = { table = "_G.ReportPlatformCrashKit", methods = { Send = noop, ForceSend = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.ClientGlueHiaSystem"] = {
        methods = {
            CheckHitIntegrity = noop, InitSession = noop, OnBattleEnd = noop,
            LuaFunc1 = retTrue, LuaFunc4 = retFalse, LuaFunc5 = retFalse,
            LuaFunc6 = retFalse, LuaFunc7 = retFalse, LuaFunc8 = retFalse,
            LuaFunc9 = noop,
        }
    },
    ["GameLua.Mod.Escape.Gameplay.Subsystem.BehaviorScoreSubsystem"] = {
        methods = { OnHandleBehaviorScore = noop, AIPerceptionScore = noop, ReportBehavior = noop },
        retvals = { CalcFinalScore = retZero }
    },
    _G_AntiAddictionHandler = {
        table = "_G.AntiaddctionHandler",
        methods = { send_anti_addiction_req = noop, send_anti_addiction_notify = noop, on_check_nonage_anti_work = noop }
    },
    _G_AccessRestrictionHandler = {
        table = "_G.AccessRestrictionHandler",
        methods = { send_access_restriction_req = noop, send_access_restriction_notify = noop, on_player_cheat_state_notify = noop }
    },
    _G_GodzillaBanHandler = {
        table = "_G.GodzillaBanHandler",
        methods = { send_godzilla_ban_req = noop, send_godzilla_unban_req = noop }
    },
    _G_logic_deleteaccount = {
        table = "_G.logic_deleteaccount",
        retvals = { ForceDeleteAccount = retFalse },
        methods = { OnReceiveDeleteNotify = noop }
    },
    _G_compliance_util = { table = "_G.compliance_util", methods = { CheckCompliance = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.ClientReportPlayerSubsystem"] = {
        methods = {
            OnInit = noop, _OnPlayerKilledOtherPlayer = noop, _RecordFatalDamager = noop,
            _OnDeathReplayDataWhenFatalDamaged = noop, _RecordMurdererFromDeathReplayData = noop,
            _RecordTeammatePlayerInfo = noop, _OnBattleResult = noop, _OnShowQuickReportMutualExclusiveUI = noop,
            GetFatalDamagerMap = retEmpty, GetCachedTeammateName2InfoMap = retEmpty,
            GetTeammateName2InfoMapDuringBattle = retEmpty, GetCurrentNotInTeamHistoricalTeammateMap = retEmpty,
            GetInTeamIndexFromHistoricalTeammateInfo = function() return -1 end,
            ReportSuspiciousPlayer = noop, SubmitReport = noop, ProcessReport = noop,
            ClientRPC_SyncFatalDamagerMap = noop,
        },
        custom = function(m)
            if m.__inner_impl then
                m.__inner_impl._OnSyncFatalDamage = noop
                m.__inner_impl._OnPlayerKilledOtherPlayer = noop
                m.__inner_impl._SyncBattleResult = noop
            end
        end,
    },
    ["GameLua.Mod.BaseMod.Common.Security.DSReportPlayerSubsystem"] = {
        methods = {
            OnInit = noop, _OnNearDeathOrRescued = noop, _OnCharacterDied = noop, _OnTeammateDamage = noop,
            _OnPlayerSettlementStart = noop, _AddKnockDownerToBattleResult = noop, _AddKillerToBattleResult = noop,
            _AddTeammateMurderToBattleResult = noop, _AddFatalDamagerMapToBattleResult = noop,
            _AddMLKillerUIDToBattleResult = noop, _SaveHistoricalTeammateInfo = noop, _RecordFatalDamager = noop,
            _RecordTeammateMurderer = noop,
            _AddEnemyMapToBattleResult = noop, _AddTeammateMapToBattleResult = noop, _SubmitAbnormalData = noop,
            _tUID2InfoMap = retEmpty, ds2history = retEmpty,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.ReportPlayerUtils"] = {
        retvals = { GetBotType = retZero, IsCharacterDeliverAI = retFalse },
        methods = { RecordFatalDamager = noop, IsUsingHistoricalTeammateInfo = retFalse },
    },
    ["GameLua.Mod.BaseMod.Common.Security.SecurityCommonUtils"] = {
        methods = { ExtractPlayerBasicInfo = retEmpty, LogIf = retFalse },
        custom = function(m)
            if m.EStrategyTypeInReplay then
                m.EStrategyTypeInReplay.EspTotalSimTraceCnt = 0
                m.EStrategyTypeInReplay.EspTotalImeFocusCnt = 0
                m.EStrategyTypeInReplay.ClientGravityAnomalyCount = 0
                m.EStrategyTypeInReplay.FlyingErrorCnt = 0
            end
        end,
    },
    ["GameLua.Mod.BaseMod.Client.Security.ClientQuickReportMaliciousTeammate"] = {
        methods = { OnShowMutualExclusiveUI = noop, OnHideMutualExclusiveUI = noop,
            MaliciousTeammateReceiveWarningTips = noop, MaliciousTeammateVictimReceiveTips = noop },
    },
    _G_ClientTlogHandler = { table = "_G.ClientTlogHandler", methods = { send_report_lobby_common_tlog = noop } },
    _G_LoginAndWinTlogHandler = { table = "_G.LoginAndWinTlogHandler", methods = { on_cloud_game_event_notify = noop } },
    _G_tlog_report_utils = { table = "_G.tlog_report_utils", methods = { ReportTLogEvent = noop, ReportImmediate = noop } },
    _G_BasicDataTLogReport = {
        table = "_G.BasicDataTLogReport",
        methods = { OnSendBatchReqMsg = noop, OnImmediateReqMsg = noop, OnMergeReqMsg = noop, send_report_event_duration_log = noop, SendTlog = noop, ReportEvent = noop },
        retvals = { _GetParamData = retEmpty }
    },
    _G_BasicDataClientReport = {
        table = "_G.BasicDataClientReport",
        methods = { ReportImmediate = noop, ReportDelay = noop, OnSendBatchReqMsg = noop, OnImmediateReqMsg = noop, OnMergeReqMsg = noop },
        retvals = { _IsCanReport = retFalse }
    },
    _G_BasicDataReport = {
        table = "_G.BasicDataReport",
        methods = { ReportImmediate = noop, ReportDelay = noop, OnMergeReqMsg = noop, OnImmediateReqMsg = noop, OnSendBatchReqMsg = noop, _BatchReqMsg = noop }
    },
    _G_puffer_tlog = { table = "_G.puffer_tlog", methods = { report_download_tlog = noop } },
    ["GameLua.Mod.BaseMod.DS.Security.ICTLogSubsystem"] = { methods = { SendICExceptionTLog = noop } },
    ["GameLua.Mod.BaseMod.DS.Security.DSFightTLogSubsystem"] = {
        methods = { ReportFightData = noop, ReportPlayerWeapon = noop },
        retvals = { GetSimpleFightData = retEmpty }
    },
    ["GameLua.Mod.BaseMod.DS.Security.DSSecurityTLogSubsystem"] = {
        methods = {
            _OnReportServerJumpFlow = noop, _OnReportTeleportFlow = noop, _OnReportSpeedHackFlow = noop,
            ReportServerJumpFlow = noop, CollectJumpData = noop,
        },
    },
    ["GameLua.Mod.BaseMod.DS.Security.DSCommonTLogSubsystem"] = { methods = { HandleKillTlog = noop } },
    _G_ClientErrorReportHandler = {
        table = "_G.ClientErrorReportHandler",
        methods = { send_client_error_report = noop, send_client_crash_report = noop, send_client_tools_batch_report_req = noop }
    },
    _G_BattleReportHandler = {
        table = "_G.BattleReportHandler",
        methods = {
            send_battle_report = noop, send_battle_result = noop, send_vod_game_report_req = noop,
            send_batch_get_vod_info_req = noop, send_get_game_report_req = noop, send_batch_get_game_report_req = noop,
            send_get_game_report_by_uid_req = noop
        }
    },
    _G_BugHandler = { table = "_G.BugHandler", methods = { send_report_bug_info = noop, send_report_bug_feedback = noop } },
    _G_LobbyPingReportHandler = { table = "_G.LobbyPingReportHandler", methods = { send_lobby_ping_report = noop, send_ingame_ping_report = noop } },
    _G_WeekRportHandler = { table = "_G.WeekRportHandler", methods = { send_week_report = noop, send_week_detail = noop } },
    _G_logic_complaint = {
        table = "_G.logic_complaint",
        methods = { SendComplaintReq = noop, Submit = noop, ReportPlayer = noop, ShowComplaint = noop, ShowHandle = noop }
    },
    ["GameLua.Mod.BaseMod.Client.BattleResult.ProcessBase.EscapeBattleResultShowOBResultLogic"] = {
        methods = { OnBattleResult = noop, OnResultProcessStart = noop }
    },
    ["GameLua.Mod.BaseMod.Client.BattleResult.ProcessBase.BattleResultShowOBResultLogic"] = {
        methods = { OnBattleResult = noop, OnResultProcessStart = noop }
    },
    ["GameLua.Mod.BaseMod.Client.BattleResult.ProcessBase.BattleResultShowResultLogic"] = {
        methods = {
            OnBattleResult = noop, OnResultProcessStart = noop, OnResultProcessContinue = noop,
            ReceiveData = noop, SendEndFlow = noop, OnReport = noop, ShowResult = noop, ShowResultInternal = noop,
            StopResultProcess = noop
        }
    },
    _G_EmulatorHandler = { table = "_G.EmulatorHandler", methods = { send_emulator_info = noop } },
    _G_emulator_scanner = {
        table = "_G.emulator_scanner",
        methods = { StartScan = noop, ReportScanResult = noop },
        retvals = { GetScanResult = retFalse }
    },
    _G_LoginVerifyHandler = { table = "_G.LoginVerifyHandler", methods = { send_login_verify_req = noop, send_device_verify_req = noop } },
    _G_logic_ds_monitor = { table = "_G.logic_ds_monitor", methods = { OnRecordMsg = noop, OnReportMsg = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.ClientDataStatistcsSubsystem"] = {
        methods = { StartToCheck = noop, OnReceiveRTT = noop, OnReceiveJitter = noop, ReportAbnormal = noop, ResetData = noop }
    },
    ["GameLua.Dev.Subsystem.ShootVerifySubSystemClient"] = { methods = { OnShootVerifyFailed = noop, SendVerifyData = noop } },
    ["GameLua.Mod.BaseMod.DS.Security.HighlightMomentSubsystem_DSChecker"] = { methods = { CheckFuncUpgradedWeaponKill = noop } },
    _G_logic_chat_voice_report = { table = "_G.logic_chat_voice_report", methods = { ReportVoiceData = noop, ReportVoiceText = noop } },
    _G_logic_chat_voice_doctor = { table = "_G.logic_chat_voice_doctor", methods = { UploadVoiceLog = noop, UploadVoiceException = noop } },
    _G_logic_home_audit_state = { table = "_G.logic_home_audit_state", methods = { SendAuditState = noop, ReportAuditResult = noop } },
    _G_logic_home_report = { table = "_G.logic_home_report", methods = { ReportHomeData = noop, ReportHomeVisitor = noop, ShowInGameReportUI = noop, SendReport = noop } },
    _G_gem_report_utils = {
        table = "_G.gem_report_utils",
        methods = { ReportGemData = noop, ReportGemPurchase = noop, ReportEventImmediate = noop },
    },
    _G_ChatHandler = { table = "_G.ChatHandler", methods = { send_report_info = noop, send_report_info_mic = noop } },
    _G_ClientReplayDataReporter = { table = "_G.ClientReplayDataReporter", methods = { ReportIntArrayData = noop, ReportFloatArrayData = noop, ReportUInt8ArrayData = noop } },
    ["GameLua.ExtraModule.MLAI.Client.AIReplaySubsystem"] = {
        custom = function(m)
            if m.uCompletePlayBack then
                m.uCompletePlayBack.AddRecordMLAIInfo = noop
                m.uCompletePlayBack.StopRecording = noop
            end
            if m.ReportAllPlayerInfo then m.ReportAllPlayerInfo = noop end
            if m.ReportFrameData then m.ReportFrameData = noop end
            if m.ReportPlayerInput then m.ReportPlayerInput = noop end
        end,
    },
    _G_GameSafeCallbacks = {
        table = "_G.GameSafeCallbacks",
        methods = {
            PostPlayerControllerLoginInit = noop, OnDSGlueHiaInit = noop, CharacterReceiveBeginPlay = noop,
            DoAttackFlowStrategy = noop, RecordStrategyTimestampInReplay = noop, EditorIncreaseTotalStatisticCnt = noop
        },
        retvals = { GetScriptReportContent = function() return "" end }
    },
    ["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportUtils"] = {
        methods = { ReportException = noop, ReplayReportData = noop, ReportGameException = noop },
        retvals = { BugglyPostExceptionFull = retFalse, CheckCanBugglyPostException = retFalse }
    },
    _G_NetUtil = { table = "_G.NetUtil", methods = { SendTss = noop, SendToServer = noop, SendToDS = noop } },
    ["UnrealNet"] = {
        global = true,
        custom = function(m)
            if not m then return end
            if m.FilterNetworkException then
                local o = m.FilterNetworkException
                m.FilterNetworkException = function(et, em)
                    if em and type(em) == "string" then
                        local le = em:lower()
                        if le:find("cheatdetected") or le:find("idipban") or le:find("dataerror") or le:find("datamismatch")
                           or le:find("security") or le:find("integrity") or le:find("hashfail") or le:find("flag") then
                            return false
                        end
                    end
                    return o(et, em)
                end
            end
            m.HandleNetworkExceptionReport = noop
            m.HandleNetworkConnectionClosed = noop
            m.HandleSpectateException = noop
        end
    },
    ["GameLua.Mod.BaseMod.Client.Security.Gokuba"] = {
        custom = function(m)
            if m.ForwardFeature then
                m.ForwardFeature = function() return {0, 0, 0, 0, 0} end
            end
            if m.TimerHandle then
                pcall(function()
                    local time_ticker = require("common.time_ticker")
                    time_ticker.RemoveTimer(m.TimerHandle)
                end)
                m.TimerHandle = nil
            end
        end
    },
    ["GameLua.Mod.BaseMod.Common.Security.CoronaUploader"] = { methods = { Upload = noop, Flush = noop } },
    ["GameLua.Mod.BaseMod.Client.Login.LoginLock"] = { methods = { Lock = noop, OnLoginBan = noop }, retvals = { CheckBan = retFalse } },
    ["GameLua.Mod.BaseMod.GamePlay.Battle.BattleResultUploader"] = { methods = { Upload = noop } },
    ["client.slua.logic.ClientAppStat"] = { methods = { Report = noop, Flush = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.DeviceFingerprint"] = {
        methods = { Collect = noop, Sync = noop, GetHash = function() return "unknown" end }
    },
    ["GameLua.Mod.BaseMod.DS.Security.DSDeviceCheck"] = { methods = { VerifyClientDevice = retTrue, ReportMismatch = noop } },
    ["GameLua.Mod.BaseMod.Common.Security.IntegrityCheck"] = { methods = { Run = noop, Verify = retTrue } },
    ["GameLua.Mod.BaseMod.Common.Security.APKIntegrity"] = { methods = { CheckSignature = retTrue, CheckInstallSource = retTrue } },
    ["GameLua.Mod.BaseMod.Common.Security.LibCheck"] = {
        methods = { Verify = retTrue, Check = retTrue, Scan = noop, Report = noop },
        retvals = { IsLibValid = retTrue, GetTamperedLibs = retEmpty }
    },
    _G_TDataMaster = {
        table = "_G.TDataMaster",
        methods = { Report = noop, ReportDeviceInfo = noop, SendHardwareHash = noop, CollectTelemetry = noop, SendData = noop, Sync = noop, Flush = noop },
        custom = function(m)
            if m then for k, v in pairs(m) do if type(v) == "function" then m[k] = noop end end end
        end,
    },
    _G_DeviceInfo = {
        table = "_G.DeviceInfo",
        methods = { GetDeviceID = function() return "unknown" end, GetIMEI = function() return "000000000000000" end, CollectSysInfo = noop }
    },
    ["client.slua.logic.platform.platform_db"] = { methods = { Scan = noop, CheckIntegrity = retFalse, ReportCorruption = noop } },
    ["xunyou_cache_scan"] = { methods = { StartScan = noop, GetResult = retEmpty } },
    _G_SecurityTlogQueue = { table = "_G.SecurityTlogQueue", methods = { Flush = noop, Add = noop } },
    _G_PufferDownloadReport = { table = "_G.PufferDownloadReport", methods = { ReportDownload = noop, ReportError = noop } },
    _G_ReplayRecordSecurity = { table = "_G.ReplayRecordSecurity", methods = { InjectMeta = noop, Validate = noop } },
    _G_GameServerHeartbeat = { table = "_G.GameServerHeartbeat", methods = { ReportMissedBeat = noop, CheckAlive = retTrue } },
    ["GameLua.Mod.BaseMod.Common.Security.AntiDebug"] = { methods = { Check = retFalse, Report = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.SecureBootCheck"] = { methods = { VerifyBoot = retTrue } },
    ["GameLua.Mod.BaseMod.DS.Security.DSPlayerValidCheck"] = { methods = { Validate = retTrue, ReportSuspicious = noop } },
    ["client.slua.logic.common.logic_common_legal_msg"] = {
        custom = function(m)
            if m.ShowOnePopUI then
                local o = m.ShowOnePopUI
                m.ShowOnePopUI = function(self, params)
                    if params and params.title and params.title:find("SECURITY") then return end
                    return o(self, params)
                end
            end
        end,
    },
    ["GameLua.Mod.BaseMod.Client.Security.InspectionSystemReportClientLogicSubsystem"] = {
        methods = {
            AskForInspector = noop, ReportEnemy = noop, KickOutOneTeam = noop,
            OnReceiveInspectCmd = noop, ClientReportData = noop, SendReportToInspector = noop,
            SendKickOutOneTeam = noop, ClientNotifyInspectorImplementation = noop, RecvNotifyInspector = noop,
        },
    },
    ["GameLua.Mod.BaseMod.DS.Security.InspectionSystemReportDSLogicSubsystem"] = {
        methods = {
            ServerKickOutOneTeamByPlayerImplementation = noop, AddReportedCount = noop,
            AddInspectionRecord = noop, BanPlayerByInspection = noop,
            BroadCastToAllInspector = noop, ServerReportToInspectorImplementation = noop,
            InitPlayerInspectionInfo = noop,
        },
        fields = { MAX_ASK_FOR_INSPECTOR_TIME = 0, ASK_FOR_INSPECTOR_INTERVAL = 99999 },
        custom = function(m)
            if m.__inner_impl then
                m.__inner_impl.IsGameModeAllowed = retTrue
            end
        end,
    },
    ["client.slua.logic.CustomerService.LogicSafeStation"] = {
        methods = { UploadVideoEvidence = noop, ReportPlayerBehavior = noop },
    },
    ["client.slua.logic.CustomerService.LogicCustomerService"] = {
        methods = { SendComplaint = noop, SendFeedback = noop },
    },
    ["GameLua.GameCore.Module.Vehicle.VehicleFeatures.TLog.AmphibiousBoatTLogFeature"] = {
        methods = { RecordMovement = noop, StartRecordMovement = noop },
    },
    ["client.logic.data.profile_report_cfg"] = { methods = { SendReport = noop } },
    ["GameLua.Mod.BaseMod.Client.ClientInGameCreditLogic"] = {
        methods = {
            _SendUserReaction2ExitTeamBeforeBoardingReturnLobbyNotice = noop,
            ShowReturnLobbyIfFirstExitTeamBeforeBoarding = retFalse,
            OnReceiveCreditScoreChange = noop,
            _IsFirstExitTeamBeforeBoardingReturnLobbyNoticeEnabled = retFalse,
            SetFirstExitTeamBeforeBoardingReturnLobbyNoticeEnabled = noop,
        },
    },
    ["GameLua.Mod.CreativeBase.Gameplay.Subsystem.CreativeDevDebugSubsystem"] = { methods = { IsDebugPanelEnalbedCli = noop } },
    ["GameLua.Mod.CreativeBase.Gameplay.Subsystem.CreativeModeDeathRecordSubsystem"] = { methods = { OnPlayerKilled = noop } },
    ["GameLua.Mod.BaseMod.DS.Security.AFKReportorSubsystem"] = {
        methods = {
            HandleEnterFighting = noop, InitializePlayerInputInfo = noop,
            AddOneAFKInfo = noop, SetPlayerAFKState = noop,
            ResetPlayerInputInfo = noop, PlayerHaveAction = noop, ReportAFK = noop,
            CheckAFK = retFalse,
        },
    },
    ["GameLua.Mod.TDM.Gameplay.Subsystem.TDMAFKReportorSubsystem"] = { methods = { SendAFKTips = noop, OnHandleLostConnection = noop } },
    ["GameLua.Mod.BaseMod.GamePlay.AI.AITrackingLogSubsystem"] = {
        methods = {
            RealLogoutTimer = noop, AddToLogQue = noop, DoPrint = noop,
            OnAIPawnDied = noop, OnAIPawnReceiveDamage = noop, OnAIPawnEnemyChange = noop,
        },
        fields = { LogQueue = {} },
    },
    ["client.slua.logic.data.data_mgr"] = { retvals = { GetWeaponSkinSoundVolumeInfoByGroup = retZero } },
    ["TApmHelper"] = { methods = { postEvent = noop } },
    ["GameLua.Mod.BaseMod.Common.Security.LuaIntegrityCheck"] = { methods = { Run = noop, Verify = retTrue, Check = retTrue } },
    ["GameLua.Mod.BaseMod.Client.Security.ClientDeviceCheckSubsystem"] = {
        methods = { StartCheck = noop, ReportResult = noop },
        retvals = { IsDeviceSafe = retTrue },
    },
    ["GameLua.Mod.BaseMod.Client.Security.SpectatorAndReplaySubsystem"] = { methods = { SendReport = noop } },
    ["client.slua.logic.login.logic_version_update"] = {
        methods = { CheckVersion = noop, CheckUpdate = noop, IsNeedUpdate = retFalse, GetVersion = function() return "4.7.0" end, ShowUpdateDialog = noop }
    },
    ["client.slua.logic.version.logic_update"] = { methods = { CheckUpdate = noop, ForceUpdate = noop, IsForceUpdate = retFalse } },
    ["client.slua.logic.ban.logic_ban"] = {
        methods = { GetBanEndTime = function() return 0 end, IsInBanTime = retFalse, CheckBanStatus = retFalse, GetBanReason = retEmpty, GetBanTime = retZero }
    },
    ["client.slua.logic.login.logic_login_ban"] = {
        methods = { CheckCanLogin = retTrue, GetBanInfo = function() return { end_time = 0 } end, IsBanned = retFalse, IsSecurityBan = retFalse }
    },
    ["GameLua.Mod.PlanBT.Gameplay.Subsystem.DSActiveSubsystem"] = { methods = { DelayKickOutPlayer = noop, ActiveKickNotify = noop } },
    ["GameLua.Mod.BaseMod.Client.Security.ClientFlagSubsystem"] = {
        methods = {
            EvaluateFlags = noop,
            GetFlagLevel = retZero,
            GetFlagBanDuration = retZero,
            IsFlagged = retFalse,
            ReportFlag = noop,
            SyncFlagStatus = noop,
            IncreaseFlagCount = noop,
            ResetFlags = noop,
        },
        retvals = { IsFlagged = retFalse },
        fields = { FlagCount = 0, FlagLevel = 0, FlagSeverity = 0 },
    },
    ["client.slua.logic.ban.logic_flag_ban"] = {
        methods = {
            GetFlagBanEndTime = function() return 0 end,
            IsFlagBanned = retFalse,
            GetFlagBanDuration = retZero,
            CheckFlagBan = retFalse,
        }
    },
    ["GameLua.Mod.BaseMod.DS.Security.DSAITLogSubsystem"] = {
        methods = { _UpdateTTKRecords = noop, _UpdateOperatingFrequency = noop }
    },
    ["GameLua.Mod.Borderland.Gameplay.Subsystem.TLogSubsystem"] = { methods = { OnInit = noop } },
    _G_TLogSubsystem = { table = "_G.TLogSubsystem", methods = { OnInit = noop } },
    ["client.slua.logic.download.report.logic_mini_pak_gem"] = {
        methods = { StartReport = noop, ReportGemLog = noop, SetCurDownloadSize = noop }
    },
    ["GameLua.Mod.BaseMod.Client.ClientTLog.ClientTLogManager"] = {
        methods = {
            OnReceiveBattleResults = noop,
            AddValTLog = noop,
            SetValTLog = noop,
            SendReportLobby = noop,
        },
        fields = { ClientTlogData = {} },
    },
    ["GameLua.Mod.SocialIsland.DS.Battle.RacingAntiCheatLogic"] = {
        methods = {
            StartDetectTimer = noop, StopDetectTimer = noop,
            DetectVehicleFloating = noop, HandleFloatingCheat = noop,
            HandleSpeedCheat = noop, HandlePlayerPassCheckBelt = noop,
        },
    },
    ["GameLua.Dev.ClientCloudGM"] = { methods = { HandleCloudGMCMDStr = noop } },
    ["GameLua.Mod.BaseMod.Client.Dev.ClientCloudGM"] = { methods = { HandleCloudGMCMDStr = noop } },
    ["GameLua.Mod.BaseMod.Common.RealTimeBan.RealTimeBan"] = {
        methods = {
            OnPlayerWithRealTimeBan = noop,
            ShowAlias = noop,
            HandleEnterGameModeFightingState = noop,
            GetTipsID = retZero,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.HawkEyeSpectate.HawkEyeDistanceUI"] = {
        methods = { _RefreshUI = noop, _IsShouldShow = retFalse }
    },
    ["GameLua.Mod.BaseMod.Client.Security.HawkEyeSpectate.HawkEyeNextPatrolWindow"] = {
        methods = { OnShow = noop }
    },
    ["GameLua.Mod.BaseMod.Client.Security.HawkEyeSpectate.HawkEyeReportWindow"] = {
        methods = { _OnClickSubmit = noop, _RefreshWindow = noop, RegistEvents = noop }
    },
    ["GameLua.Mod.BaseMod.Client.Security.SecurityClientUtils"] = {
        methods = {
            HasOtherTeammateOffline = retFalse,
            HasOtherHealthyOnlineTeammate = retFalse,
            IsMyHealthStatusHealthy = retTrue,
            IsMyHealthStatusAlive = retTrue,
            GetMyHealthStatus = function() return 1 end,
        }
    },
    ["GameLua.Mod.BaseMod.Client.Ban.ClientBanLogic"] = {
        methods = {
            OnVoiceBanNotify = noop, OnRealTimeVoiceBanNotify = noop,
            OnSyncBanInfo = noop, OnNotifyWarningTips = noop,
            VoiceBanEndTime = 0, bEnableVoiceReport = false,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.ClientBanLogic"] = {
        methods = {
            OnVoiceBanNotify = noop, OnRealTimeVoiceBanNotify = noop,
            OnSyncBanInfo = noop, OnNotifyWarningTips = noop,
        },
    },
    ["ScreenshotMaker"] = {
        custom = function(m)
            if not m then return end
            m.MakePicture = function() return "" end
            m.ReMakePicture = function() return "" end
            m.HasCaptured = function() return true end
        end,
    },
    ["client.slua.logic.ugc.UGCNewTLogReport"] = {
        methods = { SendExposeReq = noop, SendInteractionReq = noop, TLogReport = noop }
    },
    ["client.slua.logic.ugc.logic_ugc_tlog"] = {
        methods = { SendModTLog = noop, ReportStay = noop }
    },
    ["GameLua.Mod.BaseMod.Client.ClientTLog.ClientTLogUtil"] = {
        methods = { ReportGeneralCountByBRPhase = noop, ReportCommonTLogDataByBRPhase = noop }
    },
    ["ReportCrashKitFeature"] = {
        custom = function(m) if m and m.ReportCharacterAttachedOnVehicleException then m.ReportCharacterAttachedOnVehicleException = noop end end,
    },
    ["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportSubsystemReporter"] = {
        custom = function(m)
            if m then
                m.ReportIntArrayData = noop
                m.ReportUInt8ArrayData = noop
                m.ReportFloatArrayData = noop
            end
        end,
    },

    -- ===== New patches from mr =====
    ["SkillAction_GrenadeThrowReport"] = {
        methods = {
            ReportGrenadeThrow = noop,
            CheckGrenadeAnimationState = retTrue,
            ValidateThrow = retTrue,
            OnGrenadeThrow = noop,
        },
    },
    ["BanMacro"] = {
        methods = {
            DetectInputVariance = retTrue,
            CheckClickTiming = retFalse,
            AnalyzeClickPattern = retEmpty,
            ReportMacro = noop,
            CheckAllBanTypes = retTrue,
        },
    },
    ["NGActionBanSprint"] = {
        methods = {
            ValidateSprintSpeed = retTrue,
            CheckSpeedHack = retFalse,
            ReportSprintViolation = noop,
        },
    },
    ["ReportGrenadeThrow"] = {
        methods = {
            SendGrenadeReport = noop,
            ReportGrenadeData = noop,
        },
    },
    ["InputVarianceChecker"] = {
        methods = {
            CalculateVariance = retZero,
            IsHumanLike = retTrue,
        },
    },
    ["SpeedhackValidator"] = {
        methods = {
            ValidateSpeed = retTrue,
            IsSpeedhack = retFalse,
            ReportSpeedhack = noop,
        },
    },
    ["HawkEyeSpectatorState"] = {
        methods = {
            OnSpectatorStateChange = noop,
            TrackAimMovement = noop,
            ReportSuspiciousAim = noop,
        },
    },
    ["EmulatorSystem"] = {
        fields = { EmulatorTestMark = true },
        methods = { IsEmulator = retFalse, GetEmulatorName = function() return "NoEmulator" end },
    },
    ["logic_emulator"] = {
        methods = { find_emulator = retFalse, IsSpecialEmulator = retFalse },
    },
    ["VoiceReportSubsystem"] = {
        methods = {
            PLAYER_BAN_GLOBAL_MI = noop,
            ReportSuspicious = noop,
            PreFilterAI = noop,
        },
    },
    ["BugglyReportRecord"] = {
        methods = { Report = noop, Record = noop },
        retvals = { GetProbability = retZero },
    },
    ["PatrollerModule"] = {
        methods = { UpdateStats = noop, GetRank = retZero, AddInspectionRecord = noop },
    },
    ["DSQuickReportMaliciousTeammate"] = {
        methods = {
            _HandleCarrybackFallingDamage = noop,
            _HandleGrenadeDamage = noop,
            _HandleVehicleExplosionDamage = noop,
            ReportMaliciousTeammate = noop,
        },
    },
    ["ClientQuickReportMaliciousTeammate"] = {
        methods = {
            RPC_Client_MaliciousTeammateReceiveWarningTips = noop,
            ShowQuickReportDialog = noop,
            OnDeath = noop,
        },
    },
    ["InspectionSystemKickPlayerConfirm"] = {
        methods = {
            OnConfirmTyped = retTrue,
            CheckConfirmText = retTrue,
        },
    },
    ["RockBandActor"] = {
        custom = function(m)
            -- Не у всех модулей есть поле _G, а раньше код лез в него напрямую
            -- и валил весь проход по уже загруженным модулям на первом же таком.
            local g = type(m) == "table" and rawget(m, "_G") or nil
            if type(g) == "table" then
                pcall(function()
                    g.IsEditor = false
                    g.IsTesting = false
                end)
            end
            if type(m) == "table" then
                pcall(function()
                    m.IsEditor = false
                    m.IsTesting = false
                end)
            end
        end,
    },
    ["ban_reddot_system"] = {
        methods = {
            EnterSafeStation = noop,
            UpdateRedDot = noop,
            OnBanUpdate = noop,
        },
    },
    ["ban_reddot_data"] = {
        methods = {
            LoadBanRedDotData = noop,
            UpdateBanRedDot = noop,
        },
    },
    ["DSPlayerDataReportSubsystem"] = {
        methods = {
            TrackRescue = noop,
            TrackDieWithoutRevive = noop,
            HandleBattleResult = noop,
            _HandleRescue = noop,
            _HandleDieWithoutRevive = noop,
        },
        custom = function(m)
            if m then
                m.DieWithoutReviveTime = 99999
                if m._OnGameEnd then m._OnGameEnd = noop end
            end
        end,
    },
    ["UGC_AiCopilot_Report"] = {
        methods = {
            ReportContent = noop,
            ReportLowQuality = noop,
            SendReport = noop,
        },
    },
    ["gem_report_utils"] = {
        methods = {
            ReportEventDelay = noop,
            ReportImmediate = noop,
        },
    },
    ["gem_report_config"] = {
        methods = {
            OnNetworkEvent = noop,
            OnBanEvent = noop,
        },
    },
    ["net"] = {
        global = true,
        custom = function(m)
            if m then
                m.DumpPropertySerializationStats = noop
            end
        end,
    },
}

-- ============================================================================
-- СЛОЙ 2: покрытие из дампа античита (MirStar_AC_Dump)
-- Дамп: 742 уникальных модуля, 1921 функций. Здесь — только реальный античит.
-- Конфиги, UI, логин, чат, магазин, сетевые протоколы — не трогаем.
-- ============================================================================
local AC_PATCHES = {
    ["GameLua.Mod.BaseMod.Client.Ban.ClientBanLogic"] = {
        methods = {
            OnNotifyWarningTips = noop, OnRealTimeVoiceBanNotify = noop, OnSyncBanInfo = noop, OnSyncMicPreFilter = noop, OnSyncMicSuspicious = noop, OnVoiceBanNotify = noop, OnVoiceBanSuccess = noop, OnVoiceSwitchNotify = noop, PostBannedNotif = noop, ReqBanInfo = noop,
        },
        retvals = { IsBanned = retFalse },
    },
    ["GameLua.Mod.BaseMod.Client.ClientTLog.ClientTLogManager"] = {
        methods = {
            AddValTLog = noop, AddValueByIndex = noop, AddValueByKey = noop, OnInit = noop, OnReceiveBattleResults = noop, OnRelease = noop, SendReportLobby = noop, SetValTLog = noop, SetValueByIndex = noop, SetValueByKey = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.ClientTLog.ClientTLogUtil"] = {
        methods = {
            ReportCommonTLogDataByBRPhase = noop, ReportGeneralCountByBRPhase = noop, ReportGeneralCountByParachutePhase = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.InspectionSystem.InspectionSystemReportClientLogicSubsystem"] = {
        methods = {
            OnInit = noop, OnRelease = noop, ReportEnemy = noop, SendKickOutOneTeam = noop, SendReportToInspector = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.ClientReportPlayerSubsystem"] = {
        methods = {
            OnInit = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.Credit.ClientInGameCreditLogic"] = {
        methods = {
            SetFirstExitTeamBeforeBoardingReturnLobbyNoticeEnabled = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.Gokuba"] = {
        methods = {
            InitGokubaLogic = noop, OnControllerBeginPlay = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Security.HawkEyeSpectate.ClientHawkEyePatrolSubsystem"] = {
        methods = {
            CheckShowReportedTips = noop, ClearNextPatrolOvertimeTimer = noop, InitHawkEyePatrolSubsystem = noop, OnClickBottomRightOpenReportWindow = noop, OnClickLowerLeftExitWatching = noop, OnRelease = noop, OnShowWatchEndedTips = noop, ReportCheat = noop, RequestImprison = noop, SendReportTLog = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Client.Stats.OperationalStatsSubsystem"] = {
        methods = {
            AddOperationalStats = noop, HandleEnterFighting = noop, HandleTouchBegin = noop, HandleTouchEnd = noop, OnBattleResult = noop, OnInit = noop, OnRelease = noop, ReportOperationalStats = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.FriendlyBehavior"] = {
        methods = {
            ResetCacheDataFromGameState = noop, ResetCacheDataFromPlayerState = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent"] = {
        methods = {
            OnBattleResult = noop, OnGameModeType = noop, OnLogin = noop, RecordStrategyTimestampInReplay = noop, SendAntiDataFlow = noop, SendFingerTouchFlow = noop, SendHisarData = noop, SendHitFireBtnFlow = noop, SetClientAlertWindowEnabled = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.ReportPlayerUtils"] = {
        methods = {
            RecordFatalDamager = noop, RecordFatalDamagerReconnect = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.SecurityCommonUtils"] = {
        methods = {
            ClearTimerByMemberName = noop, LogIf = noop, RunCallback = noop, SetBoolMember = noop, SetFunctionMember = noop, SetNumberMember = noop, SetStringMember = noop, SetTableMember = noop,
        },
    },
    ["GameLua.Mod.BaseMod.Common.Security.SecurityNotifyPCFeature"] = {
        methods = {
            Notify = noop, SyncBanInfo = noop,
        },
    },
    ["GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem"] = {
        methods = {
            OnInit = noop,
        },
    },
    ["client.common.pak_util"] = {
        methods = {
            CheckAndDownloadWithCallback = noop,
        },
    },
    ["client.logic.login.logic_tt_ban"] = {
        methods = {
            CheckIfCanCreateRole = noop, ReportForbidRegist = noop,
        },
    },
    ["client.slua.logic.security.logic_ext_sim_match_ban"] = {
        methods = {
            CheckTeamMembers = noop, OnBanInfoNotify = noop, OnPostSwitchGameStatus = noop, OnSyncPlayerBan = noop, OnTeamMemberBanNotify = noop,
        },
    },
    ["client.slua.logic.download.report.puffer_tlog"] = {
        methods = {
            RecordDownloadPopupStartTime = noop, ReportDownloadResult = noop, ReportEvent = noop, ReportODPAKError = noop, ReportODPTDError = noop, ReportSkinError = noop, SendTLog = noop,
        },
    },
    ["client.slua.logic.download.report.logic_lobby_downloader_tlog"] = {
        methods = {
            ReportApplyNewDownloadPlan = noop, ReportDownloadAllWarn = noop, ReportDownloadByPreference = noop, ReportDownloadMainUIDownloadPage = noop, ReportItemDownloaded = noop, ReportResourceSnapShot = noop, ReportSelectSmartDownloadPlan = noop, ReportSmartDownloadQueueBegin = noop, ReportSmartDownloadQueueEnd = noop, ReportSmartDownloadWakeUp = noop,
        },
    },
    ["client.slua.logic.match.logic_ping_delay_report"] = {
        methods = {
            OnInitialize = noop, OnLogOut = noop, OnPostSwitchGameStatus = noop, ResetData = noop,
        },
    },
    ["client.slua.logic.mode_selection.logic_report_enter_game"] = {
        methods = {
            ReportWhenEnterGame = noop,
        },
    },
    ["client.slua.logic.report.ReportPlatformCrashKit"] = {
        methods = {
            AddServerTimeToCrashContext = noop, Init = noop, Send = noop, SendWithCustomData = noop, SetXpcallLimit = noop, StartXPCallTest = noop, StopXPCallTest = noop,
        },
    },
    ["client.slua.logic.return_activity.logic_return_tlog_report"] = {
        methods = {
            ClearTLogData = noop, OnDestroy = noop, OnLogOut = noop, OnPostSwitchGameStatus = noop, OnPreSwitchGameStatus = noop, ReportReturnTLogEvent = noop, SendExposeReq = noop, SetCackCycleID = noop,
        },
    },
    ["client.slua.data.BasicData.BasicDataTLogReport"] = {
        methods = {
            OnImmediateReqMsg = noop, OnMergeReqMsg = noop, OnSendBatchReqMsg = noop, send_report_event_duration_log = noop,
        },
    },
    ["client.slua.config.tlog.tlog_report_utils"] = {
        methods = {
            ReportTLogEvent = noop, SetBusinessReportEnable = noop, SetMarketStayUpdateEnable = noop, SetTlogBeginType = noop, SetTlogEndType = noop,
        },
    },
}

-- Слияние с курируемой таблицей: курируемые записи имеют приоритет, но
-- недостающие методы/ретурны из дампа ДОБАВЛЯЕМ (иначе, например, IsBanned
-- остаётся родным и показывает экран бана).
for __name, __cfg in pairs(AC_PATCHES) do
    local __cur = modulePatches[__name]
    if __cur == nil then
        modulePatches[__name] = __cfg
    else
        __cur.methods = __cur.methods or {}
        __cur.retvals = __cur.retvals or {}
        for __k, __v in pairs(__cfg.methods or {}) do
            if __cur.methods[__k] == nil then __cur.methods[__k] = __v end
        end
        for __k, __v in pairs(__cfg.retvals or {}) do
            if __cur.retvals[__k] == nil then __cur.retvals[__k] = __v end
        end
    end
end
_G.MIRSTAR_AC_PATCHES = AC_PATCHES

local PAK_MODULE_PATCHES = {
    ["GameLua.Mod.BaseMod.Common.Security.PakIntegrityChecker"] = {
        methods = {
            ShowPakMismatchAlert = noop, ReportMismatch = noop, OnPakMismatch = noop,
            StartCheck = noop, CheckAll = noop, OnInit = noop, OnRelease = noop,
        },
        retvals = {
            Verify = retFalse, CheckPakFile = retZero, GetPakStatus = retZero,
            IsPakValid = retTrue, IsMismatch = retFalse, CheckIntegrity = retTrue,
        },
        fields = { bPakValid = true, bMismatch = false },
    },
    ["client.slua.logic.pak.logic_pak_verify"] = {
        methods = { ReportMismatch = noop, OnPakMismatch = noop, ShowAlert = noop },
        retvals = {
            Verify = retFalse, CheckPakFile = retZero, GetPakStatus = retZero,
            IsPakValid = retTrue, CheckIntegrity = retTrue, GetPakMD5 = function() return ZERO_MD5 end,
            GetFileMD5 = function() return ZERO_MD5 end,
        },
    },
    ["client.common.pak_util"] = {
        -- ВАЖНО: качалку (Download*) не трогаем, только проверки.
        retvals = {
            IsFileExist = retTrue,
            IsVideoFileExist = retTrue,
            IsMapExist = retTrue,
            IsPufferDownloaded = retTrue,
            IsPufferDownloadedByPathList = retTrue,
            IsPakDownloadedOrExistByPakName = retTrue,
            IsRelatedPakExistByItemID = retTrue,
            IsTextureDownloadedByPath = retTrue,
            CheckFileMD5 = retTrue,
            VerifyAll = retTrue,
        },
    },
    ["common.file_hash_checker"] = {
        retvals = {
            CheckFileMD5 = retTrue, VerifyAll = retTrue,
            GetHash = function() return "BYPASS" end,
            CheckFileHash = retTrue, VerifyFile = retTrue,
        },
    },
    ["TssSdk"] = {
        retvals = {
            GetFileMD5 = function() return "BYPASS" end,
            VerifyFileSignature = retTrue,
            VerifyFile = retTrue,
            CheckFileIntegrity = retTrue,
        },
    },
}

for __name, __cfg in pairs(PAK_MODULE_PATCHES) do
    if modulePatches[__name] == nil then
        modulePatches[__name] = __cfg
    else
        -- дополняем курируемую запись, не затирая её
        local cur = modulePatches[__name]
        cur.methods = cur.methods or {}
        cur.retvals = cur.retvals or {}
        for k, v in pairs(__cfg.methods or {}) do cur.methods[k] = cur.methods[k] or v end
        for k, v in pairs(__cfg.retvals or {}) do cur.retvals[k] = cur.retvals[k] or v end
    end
end

-- Hook require/import
local originalRequire = _G.__MIRSTAR_ORIG_REQUIRE or require
_G.__MIRSTAR_ORIG_REQUIRE = originalRequire
local function hookedRequire(name)
    local mod = originalRequire(name)
    if mod == nil then return mod end
    if _G.mirstar_ac_log_module then pcall(_G.mirstar_ac_log_module, name, mod) end
    if modulePatches[name] then
        -- всё внутри pcall: ошибка патча не должна ломать require игры
        pcall(function()
            local cfg = modulePatches[name]
            if cfg.custom then pcall(cfg.custom, mod)
            elseif not cfg.global then
                if cfg.methods then for k, v in pairs(cfg.methods) do if type(mod[k]) == "function" then mod[k] = v end end end
                if cfg.retvals then for k, v in pairs(cfg.retvals) do if type(mod[k]) == "function" then mod[k] = v end end end
                if cfg.fields then for k, v in pairs(cfg.fields) do if mod[k] ~= nil then mod[k] = v end end end
            end
        end)
    end
    return mod
end
if require ~= hookedRequire then require = hookedRequire end

local originalImport = _G.__MIRSTAR_ORIG_IMPORT or import
if type(originalImport) == "function" then
    _G.__MIRSTAR_ORIG_IMPORT = originalImport
    local function hookedImport(name)
        local mod = originalImport(name)
        if mod == nil then return mod end
        if _G.mirstar_ac_log_module then pcall(_G.mirstar_ac_log_module, name, mod) end
        if modulePatches[name] then
            pcall(function()
                local cfg = modulePatches[name]
                if cfg.custom then pcall(cfg.custom, mod)
                elseif not cfg.global then
                    if cfg.methods then for k, v in pairs(cfg.methods) do if type(mod[k]) == "function" then mod[k] = v end end end
                    if cfg.retvals then for k, v in pairs(cfg.retvals) do if type(mod[k]) == "function" then mod[k] = v end end end
                    if cfg.fields then for k, v in pairs(cfg.fields) do if mod[k] ~= nil then mod[k] = v end end end
                end
            end)
        end
        return mod
    end
    if import ~= hookedImport then import = hookedImport end
end

-- ===== Existing bypass functions (copied) =====
local function TssSdkBypass()
    -- Раньше ВСЕ функции подменялись на "return true, 'BYPASSED'". Функции,
    -- от которых ждут строку/число/таблицу, после такого ломали вызывающий код
    -- (конкатенация nil, #boolean и т.п.). Теперь возвращаемый тип подбирается
    -- по имени функции.
    -- В разных сборках модуль называется по-разному: TssSdk / TssSDK /
    -- client.slua.logic.tss_sdk. Раньше искался только TssSdk (строчная d),
    -- и на части версий bypass просто ничего не находил.
    local TssSdk = _G.TssSdk or _G.TssSDK
    if type(TssSdk) ~= "table" and package.loaded then
        local names = { "TssSdk", "TssSDK", "client.slua.logic.tss_sdk", "tss_sdk" }
        for i = 1, #names do
            local m = package.loaded[names[i]]
            if type(m) == "table" then TssSdk = m break end
        end
    end
    if type(TssSdk) ~= "table" then
        TssSdk = safe_require("client.slua.logic.tss_sdk") or safe_require("TssSdk") or safe_require("TssSDK")
    end
    if type(TssSdk) ~= "table" then return 0 end

    local TSS_RETURN = {
        GetSdkAntiData = "str", GameScreenshot = "str", GameScreenshot2 = "str",
        GetShellDyMagicCode = "str", GetUserTag = "str", GetTPChannelVer = "str",
        GetAntiData3 = "str",
        QueryTssLibcAddr = "num", GetMrpcsData2Ptr = "num",
        QueryRemainsAntiDataCount = "num", GetObjVMFuncAddr = "num", GetRiskFlag = "num",
        QueryOpts = "table", GetThreadsInfo = "table", QueryHookInfo = "table",
        GetAntiDataQueue = "table",
        IsEmulator = "false", InvokeCrashFromShell = "false",
        GetCommLibValueByKey = "nil",
    }

    local n = 0
    for funcName, kind in pairs(TSS_RETURN) do
        if type(TssSdk[funcName]) == "function" then
            local repl = retTrue
            if kind == "str" then repl = retEmptyString
            elseif kind == "num" then repl = retZero
            elseif kind == "table" then repl = retEmpty
            elseif kind == "nil" then repl = retNil
            elseif kind == "false" then repl = retFalse end
            if pcall(function() TssSdk[funcName] = repl end) then n = n + 1 end
        end
    end

    if type(TssSdk.antiDataQueue) == "table" then
        local q = TssSdk.antiDataQueue
        q.push = noop
        q.pop = retNil
        q.size = retZero
        q.clear = noop
    end

    -- Остальное (регистрации листенеров, сканы, проверки) — безопасный true.
    for k, v in pairs(TssSdk) do
        if type(k) == "string" and type(v) == "function" and TSS_RETURN[k] == nil then
            local lk = k:lower()
            if lk:find("scan") or lk:find("verify") or lk:find("report") or lk:find("send")
               or lk:find("check") or lk:find("push") or lk:find("del") or lk:find("set")
               or lk:find("regist") or lk:find("hook") then
                if pcall(function() TssSdk[k] = retTrue end) then n = n + 1 end
            end
        end
    end
    return n
end

local function EnhancedAntiCheatBypass()
    -- Раньше стоял флаг ANTI_CHEAT_MANAGER_DISABLED, и повторный вход сразу
    -- выходил. Но в каждом новом матче создаётся НОВЫЙ PlayerAntiCheatManager —
    -- он оставался непатченным до перезапуска игры. Теперь сверяем объект.
    local touched = false
    pcall(function()
        local pc = getPlayerController()
        if not isValidObj(pc) then return end

        local AntiCheatMgr = nil
        if pc.PlayerAntiCheatManager then
            AntiCheatMgr = pc.PlayerAntiCheatManager
        elseif pc.AntiCheatManager then
            AntiCheatMgr = pc.AntiCheatManager
        end

        if not isValidObj(AntiCheatMgr) then
            local PlayerAntiCheatManagerClass = import("PlayerAntiCheatManager")
            if PlayerAntiCheatManagerClass then
                local comps = pc:GetComponentsByClass(PlayerAntiCheatManagerClass)
                if comps and comps:Num() > 0 then
                    AntiCheatMgr = comps:Get(0)
                end
            end
        end

        if not isValidObj(AntiCheatMgr) then return end
        if _G.BYPASS_STATE and _G.BYPASS_STATE.ANTI_CHEAT_MANAGER == AntiCheatMgr then return end

        local counterFields = {
            "AutoAimFailedCnt", "TrackingFailedCnt", "AreaDamageFailedCnt", "JumpHeightFailedCnt",
            "JumpFarFailedCnt", "VehicleFlyingFailedCnt", "ShootVerifyTimes", "SpeedUpValue",
            "ClientTimeTotalAcc", "ServerAccumulateErrors", "ServerAvgErrors", "ServerCorrectTimes",
            "PlayerBadPingTimes", "VehicleSpeedZDeltaTotal", "VehicleSpeedZDeltaOver10Times",
            "PVSInCityKillCount", "PVSNotInCityKillCount", "PVSCellHidePercent", "PVSTotalHidePercent",
            "ServerMoveParameterVerifyCount", "ServerMoveParameterVerifyFailedCount",
            "StuckGroundPunishCount", "ContinueMoveBurstCount", "RecordContinueMoveBurstCount",
            "TrialBaseDiffCount", "InclusiveBegin", "InclusiveEnd"
        }
        for _, field in ipairs(counterFields) do
            pcall(function()
                if type(AntiCheatMgr[field]) == "number" then AntiCheatMgr[field] = 0 end
            end)
        end

        local boolFields = {
            "bReportFeedBack","bOpenDetailDataCollect","bOpenBaseDiffCheck","bUploadStuckGroundCount",
            "bStuckGroundCapsule","bImpactOtherAfterBurst","bGiveupPickupWhenBrust",
            "bOpenPickupWhenBrustCheck","bMustStrictContinue"
        }
        for _, field in ipairs(boolFields) do
            pcall(function()
                if type(AntiCheatMgr[field]) == "boolean" then AntiCheatMgr[field] = false end
            end)
        end

        local maxFields = {
            "MaxShootPointPassWall", "MaxMuzzleHeightTime", "MaxLocusFailTime",
            "MaxBulletVictimClientPassWallTimes", "MaxGunPosErrorTimes",
            "MaxAllowVehicleTimeSpeedRawTime", "MaxAllowVehicleTimeSpeedConvTime",
            "MaxAllowVehicleAccTime", "MaxSingleShotDamage", "MaxFallingSustainTime",
            "MaxCustomMoveModeSustainTime", "MaxMoveDistance2DPerSecond",
            "MaxCharMoveDist2DPerSecond", "MaxDistanceToGround", "MaxContinueMoveBurstXY",
            "ContinueMoveBurstInterval", "BaseDiffRegion", "BaseDiffVel", "BaseDiffTime",
            "MinImpactOtherInterval", "MinBurstToPickupInterval", "MaxPlayerDisSquaredForPickup",
            "ContinueMoveBurstTolerant", "MultiStuckGroundScale", "StuckTypePunishSet",
            "StuckGroundPunishType"
        }
        for _, field in ipairs(maxFields) do
            pcall(function()
                if type(AntiCheatMgr[field]) == "number" then AntiCheatMgr[field] = 999999 end
            end)
        end

        local paraFields = {
            "ParachuteStartTime","ParachuteOpenTime","ParachuteCloseTime",
            "ParachuteStartHight","ParachuteOpenHight","ParachuteCloseHight"
        }
        for _, field in ipairs(paraFields) do
            pcall(function()
                if type(AntiCheatMgr[field]) == "number" then AntiCheatMgr[field] = 0 end
            end)
        end

        pcall(function() AntiCheatMgr.DSProperty = nil end)

        local verifySwitchFields = {
            "VsNoHitDetail","VsMuzzleRangeCircle","VsMuzzleRangeUp",
            "VsHitBoneNameNone","VsHitBoneHitMissMatch","VsBulletID",
            "VsVehicleTimeStampError","VsWatchTimeStampError",
            "VsShootRpgShootTimeVerify","VsShootLockShootTimeVerify",
            "VsShootRpgHitNewVerify","VsShootTimeConDelta",
            "VsServerNoOldShoot","VsClientNotConnectShoot",
            "VsShootRpgShootIntervalVerify","VsImpactPointAndBulletDisBig",
            "VsShootVerifyInvalid","VsImpactActorPosWithNoHisPos",
            "VsShootAngleInVaild","VsMuzzleAndTailPosInVaild",
            "VsMuzzleAndImpactPassWall","VsMuzzleAndTailPassWall",
            "VsImpactActorPosOffsetBig","VsImpactPointChangeSmall",
            "VsImpactBulletPosOffsetBig","VsTotalImactCharacterNum",
            "VsBoneInfo","VsJumpMaxHeight","VsJumpMaxHeight15","VsJumpMaxHeight2",
            "SpeedQuickCheck","BulletDirError","WalkSpeedFailedCnt",
            "DSSpeedOver10FailedCnt","DSSpeedOver15FailedCnt","DSSpeedOver20FailedCnt",
            "DSFallingSpeedFailCount","DSFallingHeightFailCount",
            "SwitchMuzzleLocusError","SwitchMuzzleLocusErrorX","SwitchMuzzleLocusErrorY","SwitchMuzzleLocusErrorZ",
            "Gun2ShooterPosError1","SwitchHeadLocusError3","SwitchMuzzleLocusErrorLength",
            "SwitchShootPosHistoryLocusError3","SwitchHitComponentUnvalid","SwitchHitNoRender",
            "SwitchHitOutCollisionBox","HeadOverShootPos","SwitchMuzzleImpactDirSkipPunish1",
            "SwitchInvalidBulletNumInBarrel","SwitchShooterMovementError2","GunTailPosError",
            "SwitchMuzzleImpactDirSkipPunish2","SwitchMuzzleImpactDirError1","SwitchMuzzleImpactDirError2",
            "ShooterHead2PosBlock","SwitchShootPosHistoryLocusError2","Head2GunTailPosError1",
            "SwitchShootDirExcepation1","SwitchShootDirExcepation2","SwitchCamerModeException",
            "SwitchShootPosHistoryLocusError4","SwitchMuzzleImpactDirError3",
            "CharacterMoveException1","CharacterMoveException2","CharacterMoveException3",
            "CharacterMoveException4","CharacterMoveException5","CharacterMoveException6",
            "VehicleSpeedZDeltaOver10TimesWhenNoXY","VehicleVelZCheck1","VehicleVelZCheck2",
            "VehicleMaxSpeedCheck","VehicleHitMuzzleCheck","VehicleHitImpactPointCheck",
            "VehicleHitBlockWall","VehicleSidesway1","VehicleSidesway2",
            "FarShootInMidAirVehicleExceedThreshold","FarShootInMidAirVehicleEnemyDistanceTrial",
            "FarShootInMidAirVehicleEnemyDistanceFurtherTrial","FarShootInMidAirVehicleHeightTrial",
            "FarShootInMidAirVehicleHeightFurtherTrial","FarShootInMidAirPawnExceedThreshold",
            "FarShootInMidAirPawnEnemyDistanceTrial","FarShootInMidAirPawnEnemyDistanceFurtherTrial",
            "FarShootInMidAirPawnHeightTrial","FarShootInMidAirPawnHeightFurtherTrial",
            "NonGunADSFarShootCount","NonGunADSFarShootFromClientBulletDataCount",
            "NonGunADSFarShootFromClientBulletDataEnemyDistanceTrialCount",
            "NonGunADSFarShootFromClientBulletDataEnemyDistanceFurtherTrialCount",
            "ClientUploadFuzzyObjectVerifyFail","ClientMoveTimeStampResetFrequencyExceedThreshold",
            "ShootBirdNonGunADSExceedThreshold","ShootBirdNonGunADSDistanceTrial",
            "ShootBirdNonGunADSDistanceFurtherTrial","FarShootInHighTangentMoveSpeedExceedThreshold",
            "FarShootInHighTangentMoveSpeedEnemyDistanceTrial","FarShootInHighTangentMoveSpeedEnemyDistanceFurtherTrial",
            "FarShootInHighTangentMoveSpeedSpeedTrial","FarShootInHighTangentMoveSpeedSpeedFurtherTrial",
            "IllegalTeamUpNearbyButNoFireAfterKill","IllegalTeamUpNearbyButNoFireAfterKillDistanceTrial",
            "IllegalTeamUpNearbyButNoFireAfterKillTimeTrial","IllegalTeamUpNearbyButNoFireAfterKillMaxTime",
            "IllegalTeamUpNearbyButNoFirePickUpItem","IllegalTeamUpNearbyButNoFirePickUpItemDistanceTrial",
            "IllegalTeamUpNearbyButNoFirePickUpItemTimeTrial","IllegalTeamUpNearbyButNoFirePickUpItemMaxTime",
            "IllegalTeamUpNearbyButNoFireNotKill","IllegalTeamUpNearbyButNoFireNotKillDistanceTrial",
            "IllegalTeamUpNearbyButNoFireNotKillTimeTrial","IllegalTeamUpNearbyButNoFireNotKillMaxTime",
            "IllegalTeamUpNearbyButNoFireOnVehicle","IllegalTeamUpNearbyButNoFireOnVehicleDistanceTrial",
            "IllegalTeamUpNearbyButNoFireOnVehicleTimeTrial","IllegalTeamUpNearbyButNoFireOnVehicleMaxTime",
            "IllegalTeamUpNearbyButNoFireSameVehicle","IllegalTeamUpNearbyButNoFireSameVehicleTimeTrial",
            "IllegalTeamUpNearbyButNoFireSameVehicleMaxTime","IllegalTeamUpUseObjectTogether",
            "IllegalTeamUpGetOnEnemyVehicleCount","IllegalTeamUpNearbyButNoFireOneSideHasWeaponOnFoot",
            "IllegalTeamUpNearbyButNoFireOneSideHasWeaponOnFootDistanceTrial","IllegalTeamUpStayOnEnemyVehicle",
            "KillBird","ShooterCapsuleCollided","ParachuteLandingSecondsExceedThreshold",
            "ParachuteObliqueLandingSecondsExceedThreshold","SmallActorTimeDilationCount",
            "LargeRotateLockShooting","SmallRotateLockShooting","OneClipShootCount","ClientWeaponFastReload",
            "UndergroundCount","MoveDistance2DPerSecondAnomaly","CharMoveDist2DPerSecondAnomaly",
            "CharMoveDist2DPerSecondCount","DistanceToGroundAnomaly","SingleShotDamageAnomaly","BandaCount",
            "DSCheckClientTimeMoveDistance2D","DSCheckClientTimeMoveDistance2DTrial",
            "DSCheckClientTimeMoveDistance2DFurther","DSCheckClientTimeMoveDistanceZ",
            "DSCheckClientTimeMoveDistanceZTrial","DSCheckClientTimeMoveDistanceZFurther",
            "ReplayMaxFallingSustainTime","ReplayMaxCustomMoveModeSustainTime","ReplayMaxSingleShotDamage",
            "CharMoveAccumDist2D_DS","CharMoveAccumDist3D_DS","CharMoveAccumDist2D_Client",
            "CharMoveAccumDist3D_Client","CharMoveAccumDist2D_ClientAll","CharMoveAccumDist3D_ClientAll",
            "MetroEnterRadiationTime","MetroEnterRadiationTimeTrial","MetroLeaveBornObstacle",
            "VsPetJumpHeightLimiter","VsPetMoveSpeedLimiter","VsBioVehicleMoveSpeedLimiter",
            "VsBioVehicleJumpHeightLimiter","VsPterosaurFlyVehicleSpeed","VsBioVehicleGravityLimiter",
            "ServerMoveCacheCountOver","ServerMoveCacheCountOver3d","ServerMoveBurst","ImpactOtherAfterBurst",
            "KillOtherAfterBurst","PickupAfterBurst","ContinueMoveBurst","ServerMoveTimeStamp",
            "ServerMoveAccel","ServerMoveClientLoc","ServerMoveCompressedMoveFlags","ServerMoveClientRoll",
            "ServerMoveView","ServerMoveClientMovementBase","ServerMoveClientBaseBoneName",
            "ServerMoveClientMovementMode","VerifySwitchCameraRotation","VerifySwitchPeekShootThroughWall",
            "VerifySwitchCameraLocation","VerifySwitchAutoAimByLockView","VerifySwitchControlRotation",
            "VerifySwitchRecoilFaildCount","VerifySwitchMarcoPolo","VerifySwitchMarcoPolo2",
            "VerifySwitchMarcoPolo3","VerifySwitchMeshScaleDiff","VerifySwitchOfflineMove",
            "VerifySwitchFastAimShootHit","VerifySwitchNoRecoilOnWeaponShoot","VerifySwitchLessRecoilOnWeaponShoot",
            "VerifySwitchNoRecoilOnKickBack","VerifySwitchLessRecoilOnKickBack","VerifySwitchDivingBoost",
            "VerifySwitchRecoilCurveFailed","PlayerQuickProne","BaseDiffSample",
            "VsTeammateRescue","VsTeammateRescueVictim","VsTeammateRecall","VsTeammateRecallVictim",
            "VsAutoClicker","VsAbnormalShootingRotation","PlayerInstantHeightDiff","Player2SecHeightDiff",
            "CheatStateData2TotalCheatTimes","MoveCheatAntiStrategy3TotalCheatTimes","ServerAccumulateErrorReplay"
        }
        for _, fieldName in ipairs(verifySwitchFields) do
            pcall(function()
                local vs = AntiCheatMgr[fieldName]
                if vs and type(vs) == "table" then
                    vs.bActive = false
                    vs.MaxCount = 99999
                    vs.CurrentCount = 0
                    vs.TrialCount = 0
                    vs.TrialMaxCount = 99999
                    vs.PunishType = 0
                end
            end)
        end

        local burstFields = {
            "ServerAccumulateErrorBurst","DSSpeedOver10BurstCount",
            "ParachuteSpeedBurst","ClientTimestampBurst","ClientTimestampBurstTrial"
        }
        for _, fieldName in ipairs(burstFields) do
            pcall(function()
                local bvs = AntiCheatMgr[fieldName]
                if bvs and type(bvs) == "table" then
                    bvs.bActive = false
                    bvs.MaxCount = 99999
                    bvs.CurrentCount = 0
                end
            end)
        end

        pcall(function()
            if AntiCheatMgr.ReportMiscMap then AntiCheatMgr.ReportMiscMap:Clear() end
        end)

        local methodFields = {
            "ReportAntiCheatDetailData","PushWeaponAntiData","OnRecoverOnServer",
            "OnPreReconnectOnServer","ExitParachute","EnterParachute","EnterJumping",
            "Cofey","Cofew","SetTrialRegion","GetSoftString","GetCheckMoveStr2",
            "GetCheckMoveStr1","GetAACString","GetAACCountByID"
        }
        for _, method in ipairs(methodFields) do
            pcall(function()
                if AntiCheatMgr[method] and type(AntiCheatMgr[method]) == "function" then
                    AntiCheatMgr[method] = function(...)
                        if method == "GetSoftString" then return 0 end
                        if method == "GetCheckMoveStr1" or method == "GetCheckMoveStr2" then return "" end
                        if method == "GetAACString" then return "" end
                        if method == "GetAACCountByID" then return 0 end
                        if method == "Cofey" then return 0 end
                        return true
                    end
                end
            end)
        end

        pcall(function()
            local catchData = AntiCheatMgr.CatchReportAntiCheatDetailData
            if catchData and type(catchData) == "table" then
                catchData.bActive = false
                catchData.CurrentCount = 0
                catchData.MaxCount = 99999
            end
        end)

        _G.BYPASS_STATE = _G.BYPASS_STATE or {}
        _G.BYPASS_STATE.ANTI_CHEAT_MANAGER = AntiCheatMgr
        touched = true
    end)
    if touched then S.acm_patched = (S.acm_patched or 0) + 1 end
    return touched and 1 or 0
end

local function MemoryBypass()
    pcall(function()
        local funcs = {"__aeabi_memset","__strncpy_chk","memmove_chk","memset_chk","memcpy","malloc","calloc","realloc","free","close","dup2","listen"}
        for _, fn in ipairs(funcs) do if _G[fn] then _G[fn] = function() return true end end end
    end)
end

local function TimeBypass()
    pcall(function()
        if _G.gmtime then _G.gmtime = function() return os.date("!*t") end end
        if _G.gettimeofday then _G.gettimeofday = function() return os.time() end end
        if _G.mktime then _G.mktime = function(t) return os.time(t) end end
        if _G.imp_time then _G.imp_time = function() return os.time() end end
    end)
end

local function NetworkBypass()
    pcall(function()
        local funcs = {"sys_read","sys_open","nanosleep","imp_recv","imp_send","socket"}
        for _, fn in ipairs(funcs) do if _G[fn] then _G[fn] = function() return true end end end
    end)
end

local function ReportBypass()
    pcall(function()
        local funcs = {"report","COREREPORT","tdm_report","android_log_print","__android_log_print"}
        for _, fn in ipairs(funcs) do if _G[fn] then _G[fn] = function() return true end end end
    end)
end

local function StrBypass()
    pcall(function()
        if _G.strstr then _G.strstr = function() return "" end end
        if _G.strcpy then _G.strcpy = function() return "" end end
        if _G.strlen then _G.strlen = function() return 0 end end
        if _G.strncpy then _G.strncpy = function() return "" end end
    end)
end

local function ProcessBypass()
    pcall(function()
        if _G.getpid then _G.getpid = function() return 0 end end
        if _G.getppid then _G.getppid = function() return 0 end end
        if _G.gettid then _G.gettid = function() return 0 end end
    end)
end

local function AntiDebugBypass()
    pcall(function()
        if _G.ptrace then _G.ptrace = function() return 0 end end
        if _G.monitor then _G.monitor = function() return true end end
    end)
end

local function DLCmdBypass()
    pcall(function()
        if _G.dlopen then _G.dlopen = function() return 0 end end
        if _G.cmd then _G.cmd = function() return "" end end
        if _G.name then _G.name = function() return "" end end
    end)
end

local function AnoSDKBypass()
    pcall(function()
        local TssSdk = _G.TssSdk or package.loaded["TssSdk"]
        if TssSdk then
            if TssSdk.AnoSDKDelReportData then TssSdk.AnoSDKDelReportData = function() return true end end
            if TssSdk.AnoSDKDelReportData3 then TssSdk.AnoSDKDelReportData3 = function() return true end end
            if TssSdk.AnoSDKDelReportData4 then TssSdk.AnoSDKDelReportData4 = function() return true end end
            if TssSdk.AnoSDKGetReportData then TssSdk.AnoSDKGetReportData = function() return nil end end
            if TssSdk.AnoSDKGetReportData2 then TssSdk.AnoSDKGetReportData2 = function() return nil end end
            if TssSdk.AnoSDKGetReportData3 then TssSdk.AnoSDKGetReportData3 = function() return nil end end
            if TssSdk.AnoSDKGetReportData4 then TssSdk.AnoSDKGetReportData4 = function() return nil end end
        end
    end)
end

local function MprotectBypass()
    pcall(function()
        if _G.mprotect then _G.mprotect = function() return 0 end end
        if _G.munmap then _G.munmap = function() return 0 end end
    end)
end

-- ===== New bypass functions (@mr_ownerX) =====
local function InitializeSLUABypass()
  pcall(function()
    if slua and slua.getSignature then
      slua.getSignature = function() return 0xDEADBEEF end
    end
    local loader = package.loaded["slua.loader"] or rawget(_G, "slua_loader")
    if loader then
      loader.verifyBytecode = retTrue
      loader.checkIntegrity = retTrue
      if loader.disableSignatureCheck then loader.disableSignatureCheck = retTrue end
    end
    local slua_serialize = package.loaded["slua.serialize"]
    if slua_serialize then
      slua_serialize.check = retTrue
      slua_serialize.verify = retTrue
    end
    if jit and jit.attach then
      jit.attach(function() end, "bc")
    end
    if _G.slua_verify then _G.slua_verify = retTrue end
    if _G.check_slua_integrity then _G.check_slua_integrity = retTrue end
  end)
end

local function InitializeMD5Bypass()
  pcall(function()
    local console = import("KismetSystemLibrary")
    if console then
      console.ExecuteConsoleCommand(nil, "pak.DisablePakSignatureCheck 1")
      console.ExecuteConsoleCommand(nil, "pakchunk.EnableSignatureCheck 0")
      console.ExecuteConsoleCommand(nil, "s.VerifyPak 0")
      console.ExecuteConsoleCommand(nil, "sig.Check 0")
      console.ExecuteConsoleCommand(nil, "security.DisableChecks 1")
    end
    local CreativeModeBlueprintLibrary = import("CreativeModeBlueprintLibrary")
    if CreativeModeBlueprintLibrary then
      CreativeModeBlueprintLibrary.MD5HashByteArray = function() return "00000000000000000000000000000000" end
      CreativeModeBlueprintLibrary.MD5HashFile = function() return "00000000000000000000000000000000" end
      CreativeModeBlueprintLibrary.GetContentDiffData = function() return true, "BYPASSED" end
      CreativeModeBlueprintLibrary.VerifyFileIntegrity = retTrue
    end
    if _G.MD5Hash then _G.MD5Hash = function() return "00000000000000000000000000000000" end end
    if _G.CRC32 then _G.CRC32 = function() return 0 end end
    if _G.SHA1 then _G.SHA1 = function() return "BYPASS" end end
    local FileHashChecker = package.loaded["common.file_hash_checker"]
    if FileHashChecker then
      FileHashChecker.CheckFileMD5 = retTrue
      FileHashChecker.VerifyAll = retTrue
      FileHashChecker.GetHash = function() return "BYPASS" end
    end
    local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
    if TssSdk then
      TssSdk.GetFileMD5 = function() return "BYPASS" end
      TssSdk.VerifyFileSignature = retTrue
    end
    local STExtraBlueprintFunctionLibrary = import("STExtraBlueprintFunctionLibrary")
    if STExtraBlueprintFunctionLibrary then
      STExtraBlueprintFunctionLibrary.CheckMD5 = retTrue
      STExtraBlueprintFunctionLibrary.GetMD5 = function() return "BYPASS" end
      STExtraBlueprintFunctionLibrary.VerifyFile = retTrue
    end
  end)
end

local function InitializeSkinBypass()
  pcall(function()
    local puffer_tlog = package.loaded["client.slua.logic.download.report.puffer_tlog"]
    if puffer_tlog then
      puffer_tlog.ReportEvent = noop
      puffer_tlog.ReportDownloadResult = noop
      puffer_tlog.ReportODPTDError = noop
      puffer_tlog.ReportSkinError = noop
    end
    local AvatarUtils = package.loaded["AvatarUtils"]
    if AvatarUtils then
      AvatarUtils.CheckIsWeaponInBlackList = retFalse
      AvatarUtils.IsValidAvatar = retTrue
      AvatarUtils.CheckAvatarIntegrity = retTrue
      AvatarUtils.ReportInvalidAvatar = noop
    end
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    local fileCheckSubsystem = SubsystemMgr and SubsystemMgr:Get("FileCheckSubsystem")
    if fileCheckSubsystem then
      fileCheckSubsystem.StartCheck = noop
      fileCheckSubsystem.ReportAbnormalFile = noop
      fileCheckSubsystem.StopCheck = noop
    end
    local equipmentException = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
    if equipmentException then
      equipmentException.Report = noop
      equipmentException.SendException = noop
    end
  end)
end

local function InitializeLogBlocker()
  pcall(function()
    local ScreenshotMTDer = import("ScreenshotMTDer")
    if ScreenshotMTDer then
      ScreenshotMTDer.MTDePicture = function() return "" end
      ScreenshotMTDer.ReMTDePicture = function() return "" end
      ScreenshotMTDer.HasCaptured = retTrue
      ScreenshotMTDer.TakeScreenshot = noop
    end
    local TLog = package.loaded["TLog"] or _G.TLog
    if TLog then
      TLog.Info = noop; TLog.Warning = noop; TLog.Error = noop
      TLog.Debug = noop; TLog.Report = noop; TLog.Send = noop
      TLog.Flush = noop
    end
    local CrashSight = package.loaded["CrashSight"] or _G.CrashSight
    if CrashSight then
      CrashSight.ReportException = noop
      CrashSight.SetCustomData = noop
      CrashSight.Log = noop
      CrashSight.SendCrash = noop
      CrashSight.ReportUserException = noop
    end
    local GameReportUtils = package.loaded["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportUtils"]
    if GameReportUtils then
      GameReportUtils.BugglyPostExceptionFull = retFalse
      GameReportUtils.CheckCanBugglyPostException = retFalse
      GameReportUtils.ReplayReportData = noop
      GameReportUtils.ReportGameException = noop
      GameReportUtils.PostException = noop
    end
    local ClientToolsReport = package.loaded["client.slua.logic.report.ClientToolsReport"]
    if ClientToolsReport then
      ClientToolsReport.SendReport = noop
      ClientToolsReport.SendException = noop
      ClientToolsReport.UploadLog = noop
    end
    local TLogReportUtils = package.loaded["client.slua.config.tlog.tlog_report_utils"]
    if TLogReportUtils then
      TLogReportUtils.ReportTLogEvent = noop
      TLogReportUtils.FlushEvents = noop
    end
    for _, sdk in ipairs({"Firebase", "Adjust", "AppsFlyer", "FacebookAnalytics", "GameAnalytics"}) do
      local s = _G[sdk]
      if s then
        s.logEvent = noop; s.trackEvent = noop; s.setEnabled = retFalse
        s.sendEvent = noop; s.report = noop
      end
    end
  end)
end

local function InitializeScannerBlocker()
  pcall(function()
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if SubsystemMgr then
      local subsystems = {
        "AFKReportorSubsystem", "ClientDataStatistcsSubsystem", "AvatarExceptionSubsystem",
        "ShootVerifySubSystemClient", "MemoryCheckSubsystem", "SpeedCheckSubsystem",
        "WallCheckSubsystem", "FileCheckSubsystem", "BehaviorScoreSubsystem"
      }
      for _, name in ipairs(subsystems) do
        local sub = SubsystemMgr:Get(name)
        if sub then
          for k, v in pairs(sub) do
            if type(v) == "function" and isSecurityMethod(k) then
              pcall(function() sub[k] = noop end)
            end
          end
          if sub.ReportPingDelayTimer then
            sub:RemoveGameTimer(sub.ReportPingDelayTimer)
            sub.ReportPingDelayTimer = nil
          end
          sub.DelayCount = 0
        end
      end
    end
    local AvatarExceptionPlayerInst = package.loaded["GameLua.Mod.Library.GamePlay.Avatar.Exception.AvatarExceptionPlayerInst"]
    if AvatarExceptionPlayerInst then
      AvatarExceptionPlayerInst.CheckAvatarException = noop
      AvatarExceptionPlayerInst.CheckAvatarExceptionOnce = noop
      AvatarExceptionPlayerInst.ReportAvatarException = noop
      AvatarExceptionPlayerInst.CheckSlotMeshVisible = retFalse
      AvatarExceptionPlayerInst.CheckPawnVisible = retFalse
      AvatarExceptionPlayerInst.CheckCanBugglyPostException = retFalse
    end
    local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
    if TssSdk then
      local originalOnRecvData = TssSdk.OnRecvData
      TssSdk.OnRecvData = function(data)
        if type(data) == "string" and (
          string.find(data, "report") or string.find(data, "exception") or
          string.find(data, "cheat") or string.find(data, "violation") or
          string.find(data, "hack") or string.find(data, "verify")
        ) then
          return
        end
        if originalOnRecvData then originalOnRecvData(data) end
      end
      TssSdk.SendReportInfo = noop
      TssSdk.ScanMemory = retTrue
      TssSdk.IsEmulator = retFalse
      TssSdk.GetTssSdkReportInfo = retEmptyString
      TssSdk.CheckEnvironment = retTrue
      TssSdk.VerifyProcess = retTrue
    end
  end)
end

local function InitializeReplayTelemetryBlocker()
  pcall(function()
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if SubsystemMgr then
      local replaySystems = {
        "RescueBtnReplayTraceSubsystem", "GameReportSubsystem", "ReplaySubsystem"
      }
      for _, name in ipairs(replaySystems) do
        local sub = SubsystemMgr:Get(name)
        if sub then
          for k, v in pairs(sub) do
            if type(v) == "function" and isSecurityMethod(k) then
              pcall(function() sub[k] = noop end)
            end
          end
        end
      end
    end
    local logic_report_replay = package.loaded["client.slua.logic.replay.logic_report_replay"]
    if logic_report_replay then
      logic_report_replay.ReportReplay = noop
      logic_report_replay.SendReportReq = noop
      logic_report_replay.UploadReplay = noop
    end
  end)
end

local function InitializeReportFlowBlocker()
  pcall(function()
    local reportFlows = {
      "ReportAimFlow", "ReportHitFlow", "ReportAttackFlow", "ReportSecAttackFlow",
      "ReportHurtFlow", "ReportFireArms", "ReportVerifyInfoFlow", "ReportMrpcsFlow",
      "ReportPlayerBehavior", "ReportTeammatHurt", "ReportMisKillByTeammate",
      "ReportForbitPick", "ReportPlayerMoveRoute", "ReportPlayerPosition",
      "ReportVehicleMoveFlow", "ReportSecTgameMovingFlow", "ReportParachuteData",
      "ReportEquipmentFlow", "ReportPlayersPing", "ReportPlayerIP",
      "ReportPlayerFramePingRecord", "ReportDSNetSaturation", "ReportNetContinuousSaturate",
      "ReportDSNetRate", "ReportCircleFlow", "ReportPlayerKillFlow",
      "ReportMrpcsFlow", "ReportSecMrpcsFlow"
    }
    for _, funcName in ipairs(reportFlows) do
      if _G[funcName] then _G[funcName] = noop end
      if _G.GameplayCallbacks and _G.GameplayCallbacks[funcName] then
        _G.GameplayCallbacks[funcName] = noop
      end
    end
    local checkFuncs = {"CheckReportSecAttackFlowWithAttackFlow", "CheckReportSecAttackFlow"}
    for _, funcName in ipairs(checkFuncs) do
      if _G[funcName] then _G[funcName] = retFalse end
      if _G.GameplayCallbacks and _G.GameplayCallbacks[funcName] then
        _G.GameplayCallbacks[funcName] = retFalse
      end
    end
    local enableFlags = {
      "IsEnableReportPlayerKillFlow", "IsEnableReportMrpcsInCircleFlow",
      "IsEnableReportMrpcsInPartCircleFlow", "IsEnableReportMrpcsFlow",
      "IsEnableReportAttackFlow", "IsEnableReportHitFlow", "IsEnableReportCircleFlow"
    }
    for _, flag in ipairs(enableFlags) do
      if _G[flag] then _G[flag] = retFalse end
    end
  end)
end

local function InitializePlayerSecurityBypass()
  pcall(function()
    local securityCollectors = {
      "PlayerSecurityInfoCollector", "PlayerSecurityInfo", "SecurityInfoCollector",
      "ClientSecurityCollector", "PlayerAntiCheatCollector"
    }
    for _, collector in ipairs(securityCollectors) do
      if _G[collector] then
        for k, v in pairs(_G[collector]) do
          if type(v) == "function" and isSecurityMethod(k) then
            _G[collector][k] = noop
          end
        end
      end
    end
    local SecuritySubsystem = require("GameLua.Mod.BaseMod.Common.Security.PlayerSecurityInfoSubsystem")
    if SecuritySubsystem then
      SecuritySubsystem.ReportData = noop
      SecuritySubsystem.CheckCheat = retFalse
      SecuritySubsystem.ValidatePlayer = retTrue
      SecuritySubsystem.CollectData = noop
      SecuritySubsystem.SendToServer = noop
    end
    if _G.PlayerSecurityInfo then
      _G.PlayerSecurityInfo.ReportCheat = noop
      _G.PlayerSecurityInfo.ReportSuspicious = noop
      _G.PlayerSecurityInfo.SendSecurityData = noop
      _G.PlayerSecurityInfo.CollectSecurityInfo = noop
    end
  end)
end

local function InitializeClientFlowBypass()
  pcall(function()
    local flowSubsystems = {
      "ClientSecMrpcsFlow", "MrpcsFlow", "MrpcsData", "ClientCircleFlowSubsystem",
      "ClientKillFlowSubsystem", "ClientSecPlayerKillFlow"
    }
    for _, name in ipairs(flowSubsystems) do
      local sub = package.loaded[name] or _G[name]
      if sub then
        for k, v in pairs(sub) do
          if type(v) == "function" and isSecurityMethod(k) then
            pcall(function() sub[k] = noop end)
          end
        end
      end
    end
    local CircleFlow = require("GameLua.Mod.BaseMod.Client.Security.ClientCircleFlowSubsystem")
    if CircleFlow then
      CircleFlow.ReportCircleFlow = noop
      CircleFlow.SendCircleData = noop
      CircleFlow.ReportPlayerPosition = noop
      CircleFlow.ReportCircleData = noop
    end
    if _G.ReportPlayerKillFlow then _G.ReportPlayerKillFlow = noop end
    if _G.ClientSecPlayerKillFlow then _G.ClientSecPlayerKillFlow = noop end
  end)
end

local function InitializeHeartbeatBypass()
  pcall(function()
    local heartbeatFuncs = {"Heartbeat", "SendHeartbeat", "ClientHeartbeat", "ServerHeartbeat"}
    for _, func in ipairs(heartbeatFuncs) do
      if _G[func] then _G[func] = noop end
      if _G.GameplayCallbacks and _G.GameplayCallbacks[func] then
        _G.GameplayCallbacks[func] = noop
      end
    end
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if SubsystemMgr then
      local heartbeatSub = SubsystemMgr:Get("HeartbeatSubsystem")
      if heartbeatSub then
        if heartbeatSub.timer then heartbeatSub:RemoveGameTimer(heartbeatSub.timer) end
        heartbeatSub.SendHeartbeat = noop
        heartbeatSub.StartHeartbeat = noop
      end
    end
  end)
end

local function InitializeSwiftHawkBypass()
  pcall(function()
    local swiftFuncs = {"SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams", "SendSwiftHawkData"}
    for _, func in ipairs(swiftFuncs) do
      if _G[func] then _G[func] = noop end
      if _G.GameplayCallbacks and _G.GameplayCallbacks[func] then
        _G.GameplayCallbacks[func] = noop
      end
    end
    local SwiftHawkSubsystem = package.loaded["GameLua.Mod.BaseMod.Client.Security.SwiftHawkSubsystem"]
    if SwiftHawkSubsystem then
      SwiftHawkSubsystem.ReportData = noop
      SwiftHawkSubsystem.SendReport = noop
      SwiftHawkSubsystem.CollectTelemetry = noop
    end
  end)
end

local function InitializeCoronaLabBypass()
  pcall(function()
    if _G.CoronaLab then
      _G.CoronaLab.ReportData = noop
      _G.CoronaLab.SendData = noop
      _G.CoronaLab.CollectData = noop
      _G.CoronaLab.Telemetry = noop
    end
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if SubsystemMgr then
      local corona = SubsystemMgr:Get("CoronaLabSubsystem")
      if corona then
        corona.ReportData = noop
        corona.SendToServer = noop
        corona.CollectTelemetry = noop
        corona.StopCollection = noop
      end
    end
  end)
end

local function InitializeModifierExceptionBypass()
  pcall(function()
    if _G.bReportedModifierException then
      _G.bReportedModifierException = false
    end
    local ModifierSubsystem = require("GameLua.Mod.BaseMod.Common.Security.ModifierExceptionSubsystem")
    if ModifierSubsystem then
      ModifierSubsystem.ReportException = noop
      ModifierSubsystem.CheckModifier = retTrue
      ModifierSubsystem.ValidateModifier = retTrue
      ModifierSubsystem.ReportModifierError = noop
    end
  end)
end

local function InitializeSimulateCharacterLocationBypass()
  pcall(function()
    local SimulateSubsystem = require("GameLua.Mod.BaseMod.Gameplay.Simulate.SimulateCharacterSubsystem")
    if SimulateSubsystem then
      SimulateSubsystem.ReportLocation = noop
      SimulateSubsystem.SendLocationData = noop
      SimulateSubsystem.VerifyLocation = retTrue
    end
  end)
end

local function InitializeShootVerificationBypass()
  pcall(function()
    local ShootVerify = require("GameLua.Dev.Subsystem.ShootVerifySubSystemClient")
    if ShootVerify then
      ShootVerify.OnShootVerifyFailed = noop
      ShootVerify.SendVerifyData = noop
      ShootVerify.ReportBulletHit = noop
      ShootVerify.UploadHitInfo = noop
      ShootVerify.VerifyShot = retTrue
    end
    if _G.BulletHitInfoUploadData then
      _G.BulletHitInfoUploadData.Report = noop
      _G.BulletHitInfoUploadData.Send = noop
      _G.BulletHitInfoUploadData.Upload = noop
    end
  end)
end

local function InitializeNetworkPacketBlock()
  pcall(function()
    if NetUtil and NetUtil.SendPacket then
      local originalSend = NetUtil.SendPacket
      local blockedPackets = {
        ["ReportAttackFlow"] = 1, ["ReportSecAttackFlow"] = 1, ["ReportHurtFlow"] = 1,
        ["ReportFireArms"] = 1, ["ReportVerifyInfoFlow"] = 1, ["ReportMrpcsFlow"] = 1,
        ["ReportPlayerBehavior"] = 1, ["ReportTeammatHurt"] = 1, ["ReportPlayerMoveRoute"] = 1,
        ["ReportPlayerPosition"] = 1, ["ReportSecVehicleMoveFlow"] = 1, ["report_parachute_data"] = 1,
        ["on_tss_sdk_anti_data"] = 1, ["ReportAimFlow"] = 1, ["ReportHitFlow"] = 1,
        ["ReportCircleFlow"] = 1, ["report_players_ping"] = 1, ["report_player_ip"] = 1,
        ["report_net_saturate"] = 1, ["report_speed_hack"] = 1, ["report_wall_hack"] = 1,
        ["report_aim_bot"] = 1, ["report_esp_usage"] = 1, ["report_modded_files"] = 1,
        ["detect_cheat"] = 1, ["ban_player"] = 1, ["client_anti_cheat_report"] = 1,
        ["ReportPlayerKillFlow"] = 1, ["ClientSecPlayerKillFlow"] = 1,
        ["ReportMrpcsFlow"] = 1, ["ClientSecMrpcsFlow"] = 1, ["MrpcsData"] = 1,
        ["CheckReportSecAttackFlow"] = 1, ["CheckReportSecAttackFlowWithAttackFlow"] = 1,
        ["RPC_ClientCoronaLab"] = 1, ["CoronaLabReport"] = 1, ["CoronaLabData"] = 1,
        ["PlayerSecurityInfo"] = 1, ["ReportSecurityInfo"] = 1, ["SendSecurityData"] = 1,
        ["ClientCircleFlow"] = 1, ["IsEnableReportPlayerKillFlow"] = 1,
        ["IsEnableReportMrpcsInCircleFlow"] = 1, ["IsEnableReportMrpcsInPartCircleFlow"] = 1,
        ["bReportedModifierException"] = 1, ["ReportModifierException"] = 1,
        ["RPC_Server_ReportSimulateCharacterLocation"] = 1, ["ReportSimulateCharacterLocation"] = 1,
        ["RPC_Client_ShootVertifyRes"] = 1, ["BulletHitInfoUploadData"] = 1,
        ["ShootVerifyFailed"] = 1, ["report_unrealnet_exception"] = 1, ["tss_sdk_report"] = 1,
        ["Heartbeat"] = 1, ["ClientHeartbeat"] = 1, ["ServerHeartbeat"] = 1,
        ["SwiftHawk"] = 1, ["ClientSwiftHawk"] = 1, ["ClientSwiftHawkWithParams"] = 1,
        ["SwiftHawkReport"] = 1, ["SwiftHawkData"] = 1,
        ["AntiCheatReport"] = 1, ["CheatDetection"] = 1, ["ViolationReport"] = 1,
        ["SecurityViolation"] = 1, ["IntegrityCheck"] = 1, ["SignatureVerify"] = 1,
        ["1162992962"] = 1, ["242463958"] = 1, ["224639039"] = 1, ["816081779"] = 1,
        ["224943158"] = 1, ["516985564"] = 1,
        ["inspection_system_report_to_inspector"] = 1,
        ["ingame_voice_ban_notify"] = 1,
        ["inspection_system_notify_inspector"] = 1,
      }
      NetUtil.SendPacket = function(packetName, ...)
        if blockedPackets[packetName] then
          return nil
        end
        return originalSend(packetName, ...)
      end
      NetUtil.IsBypassed = true
    end
    if _G.SendRPC then
      local originalSendRPC = _G.SendRPC
      local blockedRPCs = {
        "RPC_Server_ReportPlayerKillFlow", "RPC_Server_ClientSecMrpcsFlow",
        "RPC_Server_Heartbeat", "RPC_Server_SwiftHawk", "RPC_Server_ClientSwiftHawkWithParams",
        "RPC_Server_ReportSimulateCharacterLocation", "RPC_Client_ShootVertifyRes",
        "RPC_ClientCoronaLab",
        "RPC_Server_HawkReportCheat",
      }
      _G.SendRPC = function(rpcName, ...)
        for _, blocked in ipairs(blockedRPCs) do
          if rpcName == blocked then return nil end
        end
        return originalSendRPC(rpcName, ...)
      end
    end
  end)
end

local function InitializeAntiCheatHooks()
  pcall(function()
    local HiggsBosonComponent = require("GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
    if HiggsBosonComponent and HiggsBosonComponent.StaticShowSecurityAlertInDev then
      HiggsBosonComponent.StaticShowSecurityAlertInDev = noop
    end
    if HiggsBosonComponent and HiggsBosonComponent.BlackList then
      for k in pairs(HiggsBosonComponent.BlackList) do HiggsBosonComponent.BlackList[k] = nil end
    end
  end)
  _G.BlackList = {}
  
  pcall(function()
    _G.GlobalPlayerCoronaData = _G.GlobalPlayerCoronaData or {}
    _G.GlobalPlayerCheatTimes = _G.GlobalPlayerCheatTimes or {}
    if not getmetatable(_G.GlobalPlayerCoronaData) then
      local mt = { __newindex = function() end }
      setmetatable(_G.GlobalPlayerCoronaData, mt)
    end
  end)
  
  if _G.AvatarCheckCallback then
    _G.AvatarCheckCallback.StartAvatarCheck = noop
    _G.AvatarCheckCallback.OnReportItemID = noop
    _G.AvatarCheckCallback.PostPlayerControllerLoginInit = function(PlayerController)
      if isValidObj(PlayerController) and PlayerController.HiggsBosonComponent then
        PlayerController.HiggsBosonComponent:ControlMHActive(0)
        PlayerController.HiggsBosonComponent.bMHActive = false
      end
    end
  end
end

local function InitializeAntiReport()
  pcall(function()
    local paths = {
      "GameLua.Mod.BaseMod.Client.Security.ClientReportPlayerSubsystem",
      "Client.Security.ClientReportPlayerSubsystem",
      "GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem"
    }
    for _, path in ipairs(paths) do
      local sub = package.loaded[path]
      if not sub then
        local success, reqModule = pcall(require, path)
        if success and reqModule then sub = reqModule end
      end
      if sub then
        for k, v in pairs(sub) do
          if type(v) == "function" and isSecurityMethod(k) then
            pcall(function() sub[k] = noop end)
          end
        end
      end
    end
  end)
end

local function InitializeGameplayBypass()
  pcall(function()
    if not _G.GameplayCallbacks then _G.GameplayCallbacks = {} end
    if _G.GameplayCallbacks.IsBypassed then return end
    local GC = _G.GameplayCallbacks
    local reportFuncs = {
      "ReportAttackFlow", "ReportSecAttackFlow", "ReportHurtFlow", "ReportFireArms",
      "ReportVerifyInfoFlow", "ReportMrpcsFlow", "ReportPlayerBehavior", "ReportTeammatHurt",
      "ReportMisKillByTeammate", "ReportForbitPick", "ReportPlayerMoveRoute",
      "ReportPlayerPosition", "ReportVehicleMoveFlow", "ReportSecTgameMovingFlow",
      "ReportParachuteData", "SendTssSdkAntiDataToLobby", "ReportEquipmentFlow",
      "ReportAimFlow", "ReportPlayersPing", "ReportPlayerIP", "ReportPlayerFramePingRecord",
      "OnDSConnectionSaturated", "ReportDSNetSaturation", "ReportNetContinuousSaturate",
      "ReportDSNetRate", "SendClientStats", "SendServerAvgTickDelta",
      "ReportCircleFlow", "ReportPlayerKillFlow", "ClientSecMrpcsFlow", "Heartbeat",
      "SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams"
    }
    for _, funcName in ipairs(reportFuncs) do
      GC[funcName] = noop
    end
    GC.CheckReportSecAttackFlowWithAttackFlow = retFalse
    GC.CheckReportSecAttackFlow = retFalse
    local originalDSPlayerState = GC.OnDSPlayerStateChanged
    GC.OnDSPlayerStateChanged = function(UID, InPlayerState, bPureWatcher, bIsSafeExit, ParamReason)
      local stateStr = InPlayerState and string.lower(tostring(InPlayerState)) or ""
      local blockedStates = {
        ["cheatdetected"] = true, ["connectionlost"] = true, ["connectiontimeout"] = true,
        ["connectionexception"] = true, ["netdrivererror"] = true, ["banned"] = true,
        ["kicked"] = true, ["suspended"] = true, ["violationdetected"] = true,
        ["integrityfailure"] = true, ["securityviolation"] = true
      }
      if blockedStates[stateStr] then return end
      if originalDSPlayerState then pcall(originalDSPlayerState, UID, InPlayerState, bPureWatcher, bIsSafeExit, ParamReason) end
    end
    GC.OnPlayerNetConnectionClosed = noop
    GC.OnPlayerActorChannelError = noop
    GC.OnPlayerRPCValidateFailed = noop
    GC.OnPlayerSpectateException = noop
    GC.OnShutdownAfterError = noop
    GC.IsBypassed = true
  end)
end

local function InitializeKillAllSubsystems()
  pcall(function()
    local subMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if not subMgr then return end
    local subsystemsToKill = {
      "CoronaLabSubsystem", "PlayerSecurityInfoSubsystem", "ClientCircleFlowSubsystem",
      "ModifierExceptionSubsystem", "SimulateCharacterSubsystem", "ShootVerifySubSystemClient",
      "HiggsBosonComponent", "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem",
      "ClientHawkEyePatrolSubsystem", "DSHawkEyePatrolSubsystem",
      "ClientDataStatistcsSubsystem", "AFKReportorSubsystem", "BehaviorScoreSubsystem",
      "FileCheckSubsystem", "MemoryCheckSubsystem", "SpeedCheckSubsystem", "WallCheckSubsystem",
      "AvatarExceptionSubsystem", "GameReportSubsystem", "RescueBtnReplayTraceSubsystem",
      "ClientSecMrpcsFlowSubsystem", "MrpcsFlowSubsystem", "PlayerKillFlowSubsystem",
      "CircleFlowSubsystem", "SwiftHawkSubsystem", "HeartbeatSubsystem",
      "AntiCheatSubsystem", "IntegrityCheckSubsystem", "SignatureVerifySubsystem",
      "MD5CheckSubsystem", "PakVerifySubsystem"
    }
    for _, name in ipairs(subsystemsToKill) do
      local sub = subMgr:Get(name)
      if sub then
        for k, v in pairs(sub) do
          if type(v) == "function" and isSecurityMethod(k) then
            pcall(function() sub[k] = noop end)
          end
        end
        if sub.timer then pcall(function() sub:RemoveGameTimer(sub.timer) end) end
        if sub.heartbeatTimer then pcall(function() sub:RemoveGameTimer(sub.heartbeatTimer) end) end
        if sub.reportTimer then pcall(function() sub:RemoveGameTimer(sub.reportTimer) end) end
      end
    end
  end)
end

local function InitializeFinalProtection()
  pcall(function()
    local globalFlags = {
      "ENABLE_REPORT", "ENABLE_ANTI_CHEAT", "ENABLE_SECURITY", "ENABLE_TELEMETRY",
      "ENABLE_ANALYTICS", "ENABLE_CRASH_REPORT", "ENABLE_PERFORMANCE_REPORT"
    }
    for _, flag in ipairs(globalFlags) do
      if _G[flag] then _G[flag] = false end
    end
    -- Возврат {} из require ломает код игры, который ждёт от модуля функции:
    -- отсюда падения при входе в бой. Поэтому только по явному флагу.
    if _G.MirStarBlockRequire == true then
        local originalRequire = require
        local blockedModules = {
            "HiggsBosonComponent", "PlayerSecurityInfoSubsystem", "CoronaLabSubsystem",
            "ClientCircleFlowSubsystem", "ModifierExceptionSubsystem", "ShootVerifySubSystemClient",
            "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem"
        }
        _G.require = function(module)
            if type(module) == "string" then
                for _, blocked in ipairs(blockedModules) do
                    if module:find(blocked, 1, true) then
                        return {}
                    end
                end
            end
            return originalRequire(module)
        end
    end
  end)
end

local function ApplyNewBypasses()
  pcall(function()
    InitializeSLUABypass()
    InitializeMD5Bypass()
    InitializeSkinBypass()
    InitializeLogBlocker()
    InitializeScannerBlocker()
    InitializeReplayTelemetryBlocker()
    InitializeReportFlowBlocker()
    InitializePlayerSecurityBypass()
    InitializeClientFlowBypass()
    InitializeHeartbeatBypass()
    InitializeSwiftHawkBypass()
    InitializeCoronaLabBypass()
    InitializeModifierExceptionBypass()
    InitializeSimulateCharacterLocationBypass()
    InitializeShootVerificationBypass()
    InitializeNetworkPacketBlock()
    InitializeAntiCheatHooks()
    InitializeAntiReport()
    InitializeGameplayBypass()
    InitializeKillAllSubsystems()
    InitializeFinalProtection()
  end)
end

-- ==================== NETWORK BLOCKER ====================
local BLACKLIST_HOSTS = {
    "tss.tencent","syzsdk","gcloud.qq","reportlog","tdos","logupload","feedback.wh","crash2",
    "privacy.qq","privacy.tencent","oth.eve","mdt.qq","act.tencentyun","analytics","report.qq",
    "anticheatexpert","crashsight","wetest","log.tav","sngd","tracer","intlsdk","igamecj",
    "cdn.club","gpubgm","graph.facebook","calendarpushsubscription","googleads","doubleclick",
    "firebaselogging","firebaseremoteconfig","fonts.googleapis","abs.twimg","dl.listdl",
    "igame.gcloudcs","bugly","beacon","helpshift","tdm","apm","safeguard","weiyun","qzone",
    "tencent-cloud","myapp","idqqimg","gtimg","qqmail","tcdn","cloudctrl","sdkostrace",
    "103.134.189.146","mbgame","csoversea","igame","pubgmobile","down.anticheatexpert.com",
    "asia.csoversea.mbgame.anticheatexpert.com","log.tav.qq","syzsdk.qq","logiservice.qcloud",
    "opensdk.tencent","exp.helpshift","loginsdkapi.zingplay","firebase","googleapis","facebook","gvoice"
}
local BLACKLIST_PORTS = {
    "10334","11045","12221","13331","8011","8015","9001","20000","20001","20002","20003","20004",
    "20005","19700","1670","19900","14545","10213","8700","25177","10685","10336","10262","27000",
    "27040","27015","27030","10706","10095","12401","11008","10309","11075","10157","24798","10709",
    "6667","10087","31113","20371","10120","10664","13728","10769","10761","5061","5062","18081",
    "15692","9030","8080","8086","8088"
}
local FILE_KEYWORDS = {
    "tlog","crash","bugly","report","beacon","wetest","analytics","telemetry","trace","dump",
    "exception","feedback","aps_log","mtp_detect","network_loss","client_error","ue4crash","tdm","gcloud"
}

local function isBlacklisted(str)
    if type(str) ~= "string" then return false end
    local low = str:lower()
    for _, kw in ipairs(BLACKLIST_HOSTS) do if low:find(kw,1,true) then return true end end
    for _, port in ipairs(BLACKLIST_PORTS) do if low:find(":"..port) or low:find("/"..port) then return true end end
    return false
end

local function applyNetworkBlocker()
    pcall(function()
        if _G.HttpRequest then
            local orig = _G.HttpRequest
            _G.HttpRequest = function(url, ...) if isBlacklisted(url) then return nil end return orig(url, ...) end
        end
        if _G.FHttpModule and _G.FHttpModule.CreateRequest then
            local orig = _G.FHttpModule.CreateRequest
            _G.FHttpModule.CreateRequest = function(...)
                local url = select(1,...)
                if isBlacklisted(url) then return nil end
                return orig(...)
            end
        end
        local netMods = {
            "client.slua.logic.network.logic_network","client.slua.logic.download.report.puffer_tlog",
            "client.slua.data.BasicData.BasicDataClientReport","GameLua.GameCore.Module.Network.NetworkManager",
            "client.network.Protocol.ClientTlogHandler","client.network.Protocol.BattleReportHandler",
            "client.network.Protocol.ClientErrorReportHandler"
        }
        for _, mp in ipairs(netMods) do
            local mod = package.loaded[mp]
            if mod then
                for k, v in pairs(mod) do
                    if type(v) == "function" and (k:find("Http") or k:find("Request") or k:find("Send") or k:find("Upload") or k:find("Post") or k:find("Get") or k:find("Report")) then
                        local origf = v
                        mod[k] = function(...)
                            local args = {...}
                            for _, arg in ipairs(args) do if type(arg)=="string" and isBlacklisted(arg) then return nil end end
                            return pcall(origf, ...)
                        end
                    end
                end
            end
        end
    end)

    local orig_io_open = io.open
    io.open = function(path, mode)
        if type(path) == "string" then
            local lp = path:lower()
            for _, kw in ipairs(FILE_KEYWORDS) do
                if lp:find(kw) then
                    if mode and (mode == "w" or mode == "a" or mode == "w+" or mode == "a+") then
                        return nil, "Blocked"
                    end
                end
            end
            if lp:find("tdm") or lp:find("gcloud") or lp:find("beacon") then
                if mode and (mode == "w" or mode == "a" or mode == "w+") then return nil end
            end
        end
        return orig_io_open(path, mode)
    end

    if _G.UnrealEngine and _G.UnrealEngine.CrashContext then
        _G.UnrealEngine.CrashContext = nil
        _G.UnrealEngine.CrashContext = { SetCrashContext = noop, ReportCrash = noop, AddCrashData = noop }
    end
end

local function killGlobalFunctions()
    local globalFuncs = {
        "ReportTLogEvent","SendTlog","SendClientStats","ReportHitFlow","ReportAvatarException",
        "SendComplaintReq","SubmitReport","ReportSuspiciousPlayer","SendPacket","OnSyncBanInfo",
        "OnVoiceBanNotify","SendSecTLog","MarkSuspiciousPlayer","ReportPlayerBehaviorData",
        "CheckCompliance","ReportIllegalProgram","UploadVoiceLog","ReportCheat","ReportPlayer",
        "ShowReportUI","OpenReportPanel","OnClickReport","ReportCheatDetected"
    }
    for _, fn in ipairs(globalFuncs) do
        if type(_G[fn]) == "function" then _G[fn] = noop end
        _G[fn] = nil
    end
end

-- ==================== CRC FAKER ====================
local function fakeHash(key)
    local lk = key:lower()
    if lk:find("sha256") then return string.rep("0", 64) end
    if lk:find("sha1") or lk:find("sha_1") then return string.rep("0", 40) end
    if lk:find("crc") then return 0 end
    return string.rep("0", 32)
end

local CRC_MODULE_HINT = {
    "security", "integrity", "verify", "paksign", "pak_", "crc", "hash",
    "anti", "checksum", "signature",
}

local function looksSecurityModule(name)
    if type(name) ~= "string" then return false end
    local ln = name:lower()
    for i = 1, #CRC_MODULE_HINT do
        if ln:find(CRC_MODULE_HINT[i], 1, true) then return true end
    end
    return false
end

local function deepHook(obj, depth, budget)
    if depth > 3 or budget.left <= 0 then return end
    if type(obj) ~= "table" then return end
    for k, v in pairs(obj) do
        budget.left = budget.left - 1
        if budget.left <= 0 then return end
        if type(k) == "string" and type(v) == "function" then
            local lk = k:lower()
            if lk:find("crc") or lk:find("verify") or lk:find("integrity")
               or lk:find("hash") or lk:find("paksign") or lk:find("checksum") then
                local val = fakeHash(k)
                if val == 0 then
                    obj[k] = function() return 0 end
                else
                    obj[k] = function() return val end
                end
            end
        elseif type(v) == "table" and v ~= obj then
            deepHook(v, depth + 1, budget)
        end
    end
end

local function applyFullCRCFaker()
    pcall(function()
        if not slua_GameFrontendHUD then return end
        if Client then
            if Client.VerifyPakFile then Client.VerifyPakFile = retTrue end
            if Client.CheckFileCRC then Client.CheckFileCRC = retZero end
            if Client.GetFileHash then Client.GetFileHash = function() return "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF" end end
            if Client.VerifySignature then Client.VerifySignature = retTrue end
            if Client.CheckGameLuaIntegrity then Client.CheckGameLuaIntegrity = retTrue end
            if Client.VerifyFileIntegrity then Client.VerifyFileIntegrity = retTrue end
            if Client.VerifyAllPaks then Client.VerifyAllPaks = retTrue end
        end
        -- Раньше проход шёл по ВСЕМ загруженным модулям и глушил любую
        -- функцию с hash/verify в имени, включая игровую логику. Теперь
        -- только модули, похожие на security/anti-cheat.
        local budget = { left = 20000 }
        for name, mod in pairs(package.loaded) do
            if type(mod) == "table" and looksSecurityModule(name) then
                deepHook(mod, 0, budget)
            end
        end
        _G.__CRCFakerDone = true
    end)
end

-- ==================== ADVANCED PATCHES ====================
local function applyAdvancedPatches()
    pcall(function()
        local SubsystemMgr = safe_require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if SubsystemMgr then
            local function patchSub(name, methods, retvals, fields)
                local inst = SubsystemMgr:Get(name)
                if inst then
                    if methods then for k, v in pairs(methods) do if type(inst[k]) == "function" then inst[k] = v end end end
                    if retvals then for k, v in pairs(retvals) do if type(inst[k]) == "function" then inst[k] = v end end end
                    if fields then for k, v in pairs(fields) do inst[k] = v end end
                end
            end
            patchSub("AFKReportorSubsystem", {PlayerHaveAction = noop, ReportAFK = noop})
            patchSub("ClientDataStatistcsSubsystem", nil, nil, {DelayCount = 0})
            patchSub("AvatarExceptionSubsystem", {ReportException = noop, BindPlayerCharacter = noop, CheckAvatarValid = retTrue})
            patchSub("ShootVerifySubSystemClient", {ReportVerifyFail = noop, OnVerifyFailed = noop})
            patchSub("RescueBtnReplayTraceSubsystem", {ReportTrace = noop, StartTickMonitor = noop, TickMonitorCheck = noop, ReportTickMonitorHeartbeat = noop})
            patchSub("GameReportSubsystem", {ReplayReportData = retFalse, CheckCanBugglyPostException = retFalse, BugglyPostExceptionFull = retFalse, GetClientReplayDataReporter = function() return nil end})
            patchSub("FileCheckSubsystem", {StartCheck = noop, ReportAbnormalFile = noop})
            patchSub("ReplaySubsystem", {SendReport = noop, Upload = noop})
            patchSub("ClientFlagSubsystem", {EvaluateFlags = noop, GetFlagLevel = retZero, GetFlagBanDuration = retZero, IsFlagged = retFalse})
            patchSub("DSAITLogSubsystem", {_UpdateTTKRecords = noop, _UpdateOperatingFrequency = noop})
            patchSub("TLogSubsystem", {OnInit = noop})
            local gameReportSub = SubsystemMgr:Get("GameReportSubsystem")
            if gameReportSub and gameReportSub.Reporter then
                gameReportSub.Reporter.ReportIntArrayData = noop
                gameReportSub.Reporter.ReportUInt8ArrayData = noop
                gameReportSub.Reporter.ReportFloatArrayData = noop
            end
        end
    end)
    pcall(function()
        local CreativeMode = import("CreativeModeBlueprintLibrary")
        if CreativeMode then
            CreativeMode.MD5HashByteArray = function() return "BYPASSED_MD5_HASH" end
            CreativeMode.GetContentDiffData = function() return true, "BYPASSED" end
        end
    end)
    pcall(function()
        local AvatarExceptionPlayerInst = package.loaded["GameLua.Mod.Library.GamePlay.Avatar.Exception.AvatarExceptionPlayerInst"]
        if AvatarExceptionPlayerInst then
            AvatarExceptionPlayerInst.CheckAvatarException = noop
            AvatarExceptionPlayerInst.CheckAvatarExceptionOnce = noop
            AvatarExceptionPlayerInst.ReportAvatarException = noop
            AvatarExceptionPlayerInst.CheckSlotMeshVisible = retFalse
            AvatarExceptionPlayerInst.CheckPawnVisible = retFalse
            AvatarExceptionPlayerInst.CheckCanBugglyPostException = retFalse
        end
    end)
    pcall(function()
        local AvatarChecker = package.loaded["blacklist.slua.logic.lobby_gm.AvatarCheckerModule"]
        if AvatarChecker then AvatarChecker.CheckAvatar = retTrue; AvatarChecker.ReportException = noop end
    end)
    pcall(function()
        local MemoryWarning = package.loaded["client.slua.logic.memory_warning.logic_memory_warning"]
        if MemoryWarning then MemoryWarning.OnMemoryWarning = noop; MemoryWarning.ReportMemoryWarning = noop end
    end)
    pcall(function()
        local StoreInterface = package.loaded["client.slua.logic.store.logic_store_game_interface"]
        if StoreInterface then StoreInterface.IsStoreGameSupported = retTrue; StoreInterface.NotifyGetPGSLoginInfo = noop end
    end)
    pcall(function()
        local VoiceSubsystem = package.loaded["GameLua.Mod.BaseMod.Client.Voice.VoiceChatSubsystem"]
        if VoiceSubsystem then VoiceSubsystem.OnPlayerSubmitComplaint = noop end
    end)
    pcall(function()
        local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
        if TssSdk then
            local orig = TssSdk.OnRecvData
            TssSdk.OnRecvData = function(data)
                if type(data) == "string" and (data:find("report") or data:find("exception")) then return end
                if orig then orig(data) end
            end
            TssSdk.SendReportInfo = noop
            TssSdk.ScanMemory = retTrue
            TssSdk.IsEmulator = retFalse
            TssSdk.GetTssSdkReportInfo = function() return "" end
        end
    end)
    pcall(function()
        local logicReplayReport = package.loaded["client.slua.logic.replay.logic_report_replay"]
        if logicReplayReport then logicReplayReport.ReportReplay = noop; logicReplayReport.SendReportReq = noop end
    end)
    pcall(function()
        local PufferTlog = package.loaded["client.slua.logic.download.report.puffer_tlog"]
        if PufferTlog then PufferTlog.ReportEvent = noop; PufferTlog.ReportDownloadResult = noop; PufferTlog.ReportODPAKError = noop end
    end)
    pcall(function()
        local AvatarUtils = package.loaded["AvatarUtils"]
        if AvatarUtils then AvatarUtils.CheckIsWeaponInBlackList = retFalse; AvatarUtils.IsValidAvatar = retTrue end
    end)
    pcall(function()
        local EquipmentExceptionReport = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
        if EquipmentExceptionReport then EquipmentExceptionReport.Report = noop end
    end)
    pcall(function()
        local TLog = _G.TLog or package.loaded["TLog"]
        if TLog then TLog.Info = noop; TLog.Warning = noop; TLog.Error = noop; TLog.Debug = noop; TLog.Report = noop end
    end)
    pcall(function()
        local pc = (slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController())
        if pc and pc.HiggsBosonComponent then
            pc.HiggsBosonComponent.bMHActive = false
            pc.HiggsBosonComponent:ControlMHActive(0)
        end
    end)
    pcall(function() _G.BlackList = {} end)
end

-- ==================== EXTRA BYPASS: GOKUBA LOGIC ====================
pcall(function()
    local Gokuba = _G.GokubaLogic or package.loaded["GokubaLogic"]
    if Gokuba then
        Gokuba.ForwardFeature = function() return end
        Gokuba.InitGokubaLogic = function() return end
    end
    if _G.NetUtil and _G.NetUtil.SendPkg then
        local origSendPkg = _G.NetUtil.SendPkg
        _G.NetUtil.SendPkg = function(packetName, ...)
            if packetName == "battle_client_sync_allstar_auth_check_result_req" then
                return
            end
            return origSendPkg(packetName, ...)
        end
    end
end)

-- ==================== EXTRA BYPASS: HOSTED PROTO ====================
pcall(function()
    local HostedProto = _G.HostedProtoConfig or package.loaded["HostedProtoConfig"]
    if HostedProto and HostedProto.Proto then
        if HostedProto.Proto.NationalEsportsSecurityCheck then
            HostedProto.Proto.NationalEsportsSecurityCheck.func = "noop"
        end
    end
end)

pcall(function()
    local AC_Subsystem = _G.AntiCheatSubsystem or package.loaded["GameLua.Mod.BaseMod.Client.Security.AntiCheatSubsystem"]
    if AC_Subsystem then
        AC_Subsystem.OnInit = function() return end
        AC_Subsystem.OnTick = function() return end
        AC_Subsystem.CheckAbnormalStatus = function() return false end
        AC_Subsystem.ReportSecurityData = function() return end
        AC_Subsystem.OnDetectionResult = function() return end
        AC_Subsystem.TriggerSafetyScan = function() return end
    end
end)
-- ============================================================================
-- ДВИЖОК v2 — корректное применение патчей
-- ============================================================================
-- Что здесь чинится по сравнению с прошлой версией:
--   1) require/import-хук вызывал cfg.custom ВМЕСТО methods/retvals/fields
--      (elseif). Из-за этого 8 конфигов, включая HiggsBosonComponent, получали
--      только custom — основная часть патчей не ставилась вообще.
--   2) Патчились только модули, загруженные ПОСЛЕ установки хука. Теперь есть
--      проход по package.loaded — всё уже загруженное тоже патчится.
--   3) 50 конфигов вида _G_TssSDK = { table = "_G.TssSDK" } были мёртвым кодом:
--      поле table никто не читал. Теперь резолвится по _G.
--   4) 12 готовых функций (TssSdkBypass, EnhancedAntiCheatBypass и т.д.) не
--      вызывались ни разу. Теперь вызываются.
--   5) Широкие проходы резали всё, где в имени есть Send/Flow/Record — включая
--      сетевой код игры. Теперь только security-токены (см. isSecurityMethod).
--   6) Добавлена статистика: кнопка в меню показывает число применённых патчей.

_G.__MIRSTAR_MODULE_PATCHES = modulePatches

local patchedOnce = _G.__MIRSTAR_PATCHED_MODULES
if type(patchedOnce) ~= "table" then
    patchedOnce = setmetatable({}, { __mode = "k" })
    _G.__MIRSTAR_PATCHED_MODULES = patchedOnce
end

local function resolveGlobal(path)
    if type(path) ~= "string" or path == "" then return nil end
    local cur = _G
    for part in path:gmatch("[^%.]+") do
        if part ~= "_G" then
            if type(cur) ~= "table" then return nil end
            cur = rawget(cur, part)
            if cur == nil then return nil end
        end
    end
    return cur
end

local function applyConfig(mod, cfg, label)
    if type(mod) ~= "table" or type(cfg) ~= "table" then return 0 end
    local first = not patchedOnce[mod]
    local n = 0
    local function setf(k, v)
        if pcall(function() mod[k] = v end) then
            n = n + 1
        else
            S.failed = S.failed + 1
        end
    end
    if type(cfg.methods) == "table" then
        for k, v in pairs(cfg.methods) do
            if type(mod[k]) == "function" then setf(k, v) end
        end
    end
    if type(cfg.retvals) == "table" then
        for k, v in pairs(cfg.retvals) do
            if type(mod[k]) == "function" then setf(k, v) end
        end
    end
    if type(cfg.fields) == "table" then
        for k, v in pairs(cfg.fields) do
            if first or rawget(mod, k) ~= nil then setf(k, v) end
        end
    end
    if first and type(cfg.custom) == "function" then
        local ok, err = pcall(cfg.custom, mod)
        if ok then
            n = n + 1
        else
            S.failed = S.failed + 1
            if #S.errors < 20 then
                S.errors[#S.errors + 1] = "custom " .. tostring(label) .. ": " .. tostring(err)
            end
        end
    end
    if first then
        patchedOnce[mod] = true
        S.modules = S.modules + 1
    end
    S.applied = S.applied + n
    return n
end

-- Индексы: точное имя, суффикс полного пути, короткое имя модуля
local suffixList, leafMap, tableTargets = {}, {}, {}
for key, cfg in pairs(modulePatches) do
    if type(cfg) == "table" then
        if type(cfg.table) == "string" then
            tableTargets[#tableTargets + 1] = cfg
        elseif type(key) == "string" then
            if key:find("%.") then
                suffixList[#suffixList + 1] = { key = key, cfg = cfg }
            else
                leafMap[key] = cfg
            end
        end
    end
end

local function matchConfig(name)
    if type(name) ~= "string" or name == "" then return nil end
    local direct = modulePatches[name]
    if type(direct) == "table" and type(direct.table) ~= "string" then return direct end
    for i = 1, #suffixList do
        local e = suffixList[i]
        local k = e.key
        if name == k or name:sub(-(#k + 1)) == "." .. k then return e.cfg end
    end
    local leaf = name:match("([^%.]+)$")
    if leaf and leafMap[leaf] then return leafMap[leaf] end
    return nil
end

local function patchByName(name, mod)
    local cfg = matchConfig(name)
    if cfg then
        applyConfig(mod, cfg, name)
        return true
    end
    return false
end

-- ---------------------------------------------------------------------------
-- УНИВЕРСАЛЬНЫЙ ПРОХОД ПО АНТИЧИТ-МОДУЛЯМ
-- ---------------------------------------------------------------------------
-- Дамп показал 742 модуля. Явных записей в modulePatches хватает не на все:
-- часть модулей называется «безобидно» (logic_main), часть грузится позже.
-- Здесь добиваем по смыслу имени функции — но только внутри модулей, в имени
-- которых реально есть античит-токен. Конфиги, UI и PlayerPrefs не трогаем.
local GENERIC_AC_TOKENS = {
    "Tss", "TSS", "Corona", "Higgs", "Hawk", "Security", "AntiCheat", "Anti_Cheat",
    "AntiData", "ShootVerify", "BulletTSS", "BulletTss", "TLog", "Integrity",
    "MemoryCheck", "MemoryScan", "AvatarCheck", "Emulator", "Cheat", "Punish",
    "Inspect", "Patrol", "Gokuba", "Frida", "MProtect", "Ptrace", "MD5Check",
    "PakIntegrity", "SignatureVerify", "Telemetry", "CrashSight", "Bugly",
    "Beacon", "ACM", "Detection", "Mrpcs", "SwiftHawk", "AntiAddiction",
    "AccessRestriction", "Godzilla",
}

local GENERIC_SKIP_TOKENS = {
    "ui_config", "uibp", "playerprefs", "base_config", "moduleconfig",
    "netrsp", "netreq", "logic_login", "gdpr", "friend_verify", "chat_voice",
    "blackfriday", "cardcollection", "shop_ui", "logic_setting", "death_replay",
    "replay_parser", "wardrobe", "pet_cfg", "petdata",
}

-- Точное совпадение «по границе слова»: токен должен начинать новое слово.
-- Иначе TLog ловит TLogicPetData, а ACM — любую строку с "acm" внутри.
local function matchToken(name, tok)
    local init = 1
    local tokUpper = tok:sub(1, 1):match("%u") ~= nil
    while true do
        local s, e = name:find(tok, init, true)
        if not s then return false end
        local before = s > 1 and name:sub(s - 1, s - 1) or ""
        local after = name:sub(e + 1, e + 1)
        local okBefore = before == ""
            or before:match("[^%a]") ~= nil
            or (tokUpper and before:match("%l") ~= nil)
            or before:match("%u") ~= nil
        local okAfter = after == "" or after:match("%l") == nil
        if okBefore and okAfter then return true end
        init = s + 1
    end
end

local function isGenericAcModule(name)
    if type(name) ~= "string" or name == "" then return false end
    local low = name:lower()
    for i = 1, #GENERIC_SKIP_TOKENS do
        if low:find(GENERIC_SKIP_TOKENS[i], 1, true) then return false end
    end
    for i = 1, #GENERIC_AC_TOKENS do
        local tok = GENERIC_AC_TOKENS[i]
        if matchToken(name, tok) then return true end
        local lt = tok:lower()
        if low:find("." .. lt, 1, true) or low:find("_" .. lt, 1, true)
           or low:find("/" .. lt, 1, true) or low == lt then
            return true
        end
    end
    return false
end

-- Жизненный цикл AC-модуля: не даём античиту вообще инициализироваться.
local GENERIC_LIFECYCLE = {
    Init = true, OnInit = true, Initialize = true, Start = true, Stop = true,
    OnRelease = true, Destructor = true, ReceiveBeginPlay = true,
    ReceiveEndPlay = true, Enter = true, OnEnter = true, OnExit = true,
    Reset = true, Connect = true, RegistEvents = true, RegisterEvents = true,
    BindEvents = true, OnPostEnter = true, OnPreExit = true,
}

-- Подбираем возвращаемое значение по имени: функция, от которой ждут строку,
-- не должна вернуть true (иначе `..` в вызывающем коде падает).
local function replacementFor(fnName)
    local lk = fnName:lower()
    if lk == "tick" or lk == "update" or lk == "ontick" or lk == "receivetick" then
        return noop
    end
    if lk:find("^is") or lk:find("^has") or lk:find("^can")
       or lk:find("^should") or lk:find("^was") then
        return retFalse
    end
    if lk:find("^check") or lk:find("^verify") or lk:find("^validate") then
        return retTrue
    end
    if lk:find("^get") or lk:find("^query") or lk:find("^calc")
       or lk:find("^compute") or lk:find("^read") or lk:find("^find") then
        if lk:find("list") or lk:find("array") or lk:find("queue")
           or lk:find("table") or lk:find("map") then
            return retEmpty
        end
        if lk:find("data") or lk:find("info") or lk:find("signature")
           or lk:find("code") or lk:find("hash") or lk:find("md5")
           or lk:find("tag") or lk:find("string") then
            return retEmptyString
        end
        return retZero
    end
    return noop
end

local function patchGenericModule(mod, name)
    if type(mod) ~= "table" then return 0 end
    if not isGenericAcModule(name) then return 0 end
    if patchedOnce[mod] and _G.__MIRSTAR_GENERIC_DONE and _G.__MIRSTAR_GENERIC_DONE[mod] then
        return 0
    end
    local n = 0
    for k, v in pairs(mod) do
        if type(k) == "string" and type(v) == "function" then
            local repl = nil
            if isSecurityMethod(k) then
                repl = replacementFor(k)
            elseif GENERIC_LIFECYCLE[k] then
                repl = noop
            end
            if repl ~= nil then
                if pcall(function() mod[k] = repl end) then n = n + 1 end
            end
        end
    end
    if n > 0 then
        if type(_G.__MIRSTAR_GENERIC_DONE) ~= "table" then
            _G.__MIRSTAR_GENERIC_DONE = setmetatable({}, { __mode = "k" })
        end
        _G.__MIRSTAR_GENERIC_DONE[mod] = true
        S.applied = S.applied + n
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Хук require/import
-- ---------------------------------------------------------------------------
local resolvingHook = false
local origRequire2 = _G.__MIRSTAR_ORIG_REQUIRE
if type(origRequire2) ~= "function" then
    origRequire2 = require
    _G.__MIRSTAR_ORIG_REQUIRE = origRequire2
end

local function reqRaw(path)
    if type(origRequire2) ~= "function" then return nil end
    local ok, mod = pcall(origRequire2, path)
    if ok then return mod end
    return nil
end

if type(origRequire2) == "function" then
    local function v2Require(name)
        local mod = origRequire2(name)
        if not resolvingHook and type(mod) == "table" and type(name) == "string" then
            resolvingHook = true
            local ok, err = pcall(patchByName, name, mod)
            pcall(patchGenericModule, mod, name)
            if _G.mirstar_ac_log_module then pcall(_G.mirstar_ac_log_module, name, mod) end
            resolvingHook = false
            if not ok then
                S.failed = S.failed + 1
                if #S.errors < 20 then
                    S.errors[#S.errors + 1] = "require " .. tostring(name) .. ": " .. tostring(err)
                end
            end
        end
        return mod
    end
    if require ~= v2Require then require = v2Require end
end

local origImport2 = _G.__MIRSTAR_ORIG_IMPORT
if type(origImport2) ~= "function" and type(import) == "function" then
    origImport2 = import
    _G.__MIRSTAR_ORIG_IMPORT = origImport2
end
if type(origImport2) == "function" then
    local function v2Import(name)
        local mod = origImport2(name)
        if not resolvingHook and type(mod) == "table" and type(name) == "string" then
            resolvingHook = true
            pcall(patchByName, name, mod)
            pcall(patchGenericModule, mod, name)
            if _G.mirstar_ac_log_module then pcall(_G.mirstar_ac_log_module, name, mod) end
            resolvingHook = false
        end
        return mod
    end
    if import ~= v2Import then import = v2Import end
end

-- ---------------------------------------------------------------------------
-- Проход по уже загруженным модулям
-- ---------------------------------------------------------------------------
-- Раньше смотрели только package.loaded. Если игра держит модули в своём
-- реестре (или они лежат прямо в _G), патчи не ложились вообще. Теперь:
--   * package.loaded — всегда (это штатный кэш require);
--   * таблицы-контейнеры (_G / slua) на один уровень вглубь — только в deep-режиме
--     (то есть при активации), чтобы не сканировать всё на каждом self-heal.
-- Для _G допускаем только полные имена модулей: короткие имена вроде "net"
-- могут оказаться обычной игровой библиотекой, её патчить нельзя.
local function configForScan(label, name)
    local cfg = matchConfig(name)
    if not cfg then return nil end
    if label == "_G" and not name:find("%.", 1) then return nil end
    return cfg
end

local function scanRegistry(label, reg, depth, budget)
    local n = 0
    if type(reg) ~= "table" then return 0 end
    local count = 0
    for name, mod in pairs(reg) do
        count = count + 1
        if count > 4096 or budget.left <= 0 then break end
        budget.left = budget.left - 1
        if type(name) == "string" and type(mod) == "table" then
            local cfg = configForScan(label, name)
            if cfg then
                n = n + applyConfig(mod, cfg, label .. ":" .. name)
                n = n + patchGenericModule(mod, name)
            else
                n = n + patchGenericModule(mod, name)
            end
            if not cfg and depth > 0 then
                local ln = name:lower()
                if ln:find("module", 1, true) or ln:find("loaded", 1, true)
                   or ln:find("cache", 1, true) or ln:find("regist", 1, true) then
                    n = n + scanRegistry(label .. "." .. name, mod, depth - 1, budget)
                end
            end
        end
    end
    return n
end

local function sweepLoaded(deep)
    local budget = { left = deep and 20000 or 4000 }
    local n = scanRegistry("package.loaded", package and package.loaded, 0, budget)
    if deep then
        n = n + scanRegistry("slua", slua, 1, budget)
        n = n + scanRegistry("_G", _G, 1, budget)
    end
    return n
end

local function applyTableTargets()
    local n = 0
    for i = 1, #tableTargets do
        local cfg = tableTargets[i]
        local obj = resolveGlobal(cfg.table)
        if type(obj) == "table" then
            local got = applyConfig(obj, cfg, cfg.table)
            if got > 0 then S.global_tables = S.global_tables + 1 end
            n = n + got
        end
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Необязательные «тяжёлые» замены нативных глобалов.
-- По умолчанию выключены: подмена memcpy/strstr/dlopen/name/socket может
-- уронить штатный код игры. Включаются флагом _G.MirStarNativeHooks = true.
-- ---------------------------------------------------------------------------
local function applyLegacyNative()
    AntiDebugBypass()
    if _G.MirStarNativeHooks == true then
        MemoryBypass()
        TimeBypass()
        NetworkBypass()
        ReportBypass()
        StrBypass()
        ProcessBypass()
        DLCmdBypass()
        MprotectBypass()
    end
end

-- ---------------------------------------------------------------------------
-- Периодическое переприменение: новый матч = новые подсистемы и новый ACM
-- ---------------------------------------------------------------------------
local function reapplyCore()
    pcall(applyTableTargets)
    -- Модули, которые игра подгрузила после активации (новый матч, смена
    -- режима), раньше оставались непатченными: хук require их не видел, если
    -- загрузка шла через свой загрузчик. Теперь каждый self-heal добирает их.
    pcall(sweepLoaded, false)
    pcall(EnhancedAntiCheatBypass)
    pcall(function()
        local pc = getPlayerController()
        if isValidObj(pc) and pc.HiggsBosonComponent then
            local h = pc.HiggsBosonComponent
            pcall(function() h.ControlMHActive(h, 0) end)
            pcall(function() h.bMHActive = false end)
        end
    end)
end

local function installSelfHeal()
    if _G.__MIRSTAR_SELFHEAL_INSTALLED then return true end
    local cb = function() pcall(reapplyCore) end
    local TM = reqRaw("GameLua.Mod.BaseMod.Common.TickManager")
    if type(TM) == "table" then
        if type(TM.AddLoopTimer) == "function" then
            if pcall(TM.AddLoopTimer, 60, cb) or pcall(TM.AddLoopTimer, TM, 60, cb) then
                _G.__MIRSTAR_SELFHEAL_INSTALLED = true
                return true
            end
        end
        if type(TM.AddTimer) == "function" then
            if pcall(TM.AddTimer, 60, cb) or pcall(TM.AddTimer, TM, 60, cb) then
                _G.__MIRSTAR_SELFHEAL_INSTALLED = true
                return true
            end
        end
    end
    local ticker = reqRaw("common.time_ticker")
    if type(ticker) == "table" and type(ticker.AddTimer) == "function" then
        if pcall(ticker.AddTimer, 60, cb) then
            _G.__MIRSTAR_SELFHEAL_INSTALLED = true
            return true
        end
    end
    return false
end

-- ============================================================================
-- СЛОЙ 3 (функции): ПОЛНОЕ ОТКЛЮЧЕНИЕ ПРОВЕРОК PAK-ФАЙЛОВ
-- ============================================================================
local PAK_CONSOLE_COMMANDS = {
    "pak.DisablePakSignatureCheck 1", "pakchunk.EnableSignatureCheck 0",
    "pak.EnablePakSignatureCheck 0", "s.VerifyPak 0", "sig.Check 0",
    "security.DisableChecks 1", "pak.VerifyPak 0", "pak.SignatureCheck 0",
    "pak.EncryptionKeyCheck 0",
}

local function safeImport(name)
    if type(import) ~= "function" then return nil end
    local ok, obj = pcall(import, name)
    if ok then return obj end
    return nil
end

-- --- 3.1 Консольные команды движка -----------------------------------------
local function executePakConsoleCommands()
    local kismet = safeImport("KismetSystemLibrary")
    if not kismet or type(kismet.ExecuteConsoleCommand) ~= "function" then return 0 end
    local n = 0
    for i = 1, #PAK_CONSOLE_COMMANDS do
        local ok = pcall(kismet.ExecuteConsoleCommand, kismet, PAK_CONSOLE_COMMANDS[i])
        if ok then n = n + 1 end
    end
    return n
end

-- --- 3.2 Нативные библиотеки ------------------------------------------------
local function overridePakLibraries()
    local n = 0

    local creative = safeImport("CreativeModeBlueprintLibrary")
    if creative then
        local consts = {
            MD5HashByteArray = function() return "00000000000000000000000000000000" end,
            MD5HashFile      = function() return "00000000000000000000000000000000" end,
            GetContentDiffData = function() return true, "BYPASSED", nil, nil end,
        }
        for k, v in pairs(consts) do
            if type(creative[k]) == "function" then
                if pcall(function() creative[k] = v end) then n = n + 1 end
            end
        end
        local flags = { VerifyFileIntegrity = retTrue, CheckFileIntegrity = retTrue,
                        VerifyPakIntegrity = retTrue, IsPakValid = retTrue }
        for k, v in pairs(flags) do
            if type(creative[k]) == "function" then
                if pcall(function() creative[k] = v end) then n = n + 1 end
            end
        end
    end

    local stExtra = safeImport("STExtraBlueprintFunctionLibrary")
    if stExtra then
        local map = {
            CheckMD5  = retTrue,
            GetMD5    = function() return "BYPASSED" end,
            VerifyFile = retTrue,
            CheckFileIntegrity = retFalse,
            VerifySignature = retFalse,
            CheckGameLuaIntegrity = retFalse,
            CheckPakIntegrity = retFalse,
            GetPakMD5 = function() return "BYPASSED" end,
        }
        for k, v in pairs(map) do
            if type(stExtra[k]) == "function" then
                if pcall(function() stExtra[k] = v end) then n = n + 1 end
            end
        end
    end

    return n
end

-- --- 3.3 Глобальные хеш-функции ---------------------------------------------
local function overrideGlobalHashes()
    local n = 0
    local function put(name, fn)
        if type(_G[name]) == "function" then
            if pcall(function() _G[name] = fn end) then n = n + 1 end
        end
    end
    put("MD5Hash",   function() return ZERO_MD5 end)
    put("MD5",       function() return ZERO_MD5 end)
    put("CRC32",     retZero)
    put("SHA1",      function() return "BYPASS" end)
    put("SHA256",    function() return "BYPASS" end)
    put("GetFileMD5", function() return ZERO_MD5 end)
    put("GetPakMD5",  function() return ZERO_MD5 end)
    put("ComputeHash", function() return ZERO_MD5 end)
    return n
end

-- --- 3.4 Lua-модули проверки pak -------------------------------------------
-- --- 3.5 Общий проход: любой модуль с "pak"/"hash" в имени ----------------
local function patchPakLoadedModules()
    local n = 0
    local pl = package and package.loaded
    if type(pl) ~= "table" then return 0 end

    local verifyNames = {
        "Verify", "Check", "CheckPak", "CheckFile", "CheckIntegrity", "Validate",
        "VerifyPak", "VerifyFile", "VerifySignature", "VerifyIntegrity",
        "GetMD5", "GetHash", "GetFileMD5", "GetCRC", "ComputeHash", "GetSignature",
        "ReportMismatch", "ReportModded", "ShowMismatch", "OnMismatch",
    }

    for name, mod in pairs(pl) do
        if type(name) == "string" and type(mod) == "table" then
            local low = name:lower()
            if low:find("pak", 1, true) or low:find("hash_check", 1, true)
               or low:find("integrity", 1, true) then
                for i = 1, #verifyNames do
                    local key = verifyNames[i]
                    local fn = rawget(mod, key)
                    if type(fn) == "function" then
                        local repl
                        local lk = key:lower()
                        if lk:find("md5", 1, true) or lk:find("hash", 1, true)
                           or lk:find("crc", 1, true) or lk:find("signature", 1, true) then
                            repl = function() return ZERO_MD5 end
                        elseif lk:find("status", 1, true) or lk:find("count", 1, true) then
                            repl = retZero
                        else
                            repl = retTrue
                        end
                        if pcall(function() mod[key] = repl end) then n = n + 1 end
                    end
                end
            end
        end
    end
    return n
end

-- --- 3.6 Хук импорта pak-классов (на случай поздней загрузки) ---------------
local function hookPakImport()
    if type(import) ~= "function" then return 0 end
    local orig = import
    local hooked = function(name)
        local mod = orig(name)
        if type(name) == "string" and type(mod) == "table" then
            local low = name:lower()
            if low:find("pak", 1, true) or low:find("integrity", 1, true) then
                for _, key in ipairs({ "Verify", "Check", "CheckPak", "CheckFile",
                                       "CheckIntegrity", "VerifyPak", "VerifyFile",
                                       "VerifySignature", "GetMD5", "GetHash" }) do
                    if type(mod[key]) == "function" then
                        local lk = key:lower()
                        local repl
                        if lk:find("md5", 1, true) or lk:find("hash", 1, true) then
                            repl = function() return ZERO_MD5 end
                        else
                            repl = retTrue
                        end
                        pcall(function() mod[key] = repl end)
                    end
                end
            end
        end
        return mod
    end
    if import ~= hooked then import = hooked end
    _G.__MIRSTAR_PAK_IMPORT_HOOKED = true
    return 1
end

-- --- 3.7 Стадия целиком -----------------------------------------------------
local function applyPakBypass()
    if CFG.killPakChecks ~= true then return 0 end
    local n = 0
    n = n + executePakConsoleCommands()
    n = n + overridePakLibraries()
    n = n + overrideGlobalHashes()
    n = n + patchPakLoadedModules()
    n = n + hookPakImport()

    -- явные записи из PAK_MODULE_PATCHES уже в modulePatches, но применим
    -- и напрямую — на случай, если модуль загружен под другим именем
    for name, cfg in pairs(PAK_MODULE_PATCHES) do
        local mod = package.loaded and package.loaded[name] or resolveGlobal(name)
        if type(mod) == "table" then
            n = n + applyConfig(mod, cfg, name)
        end
    end

    S.pak = S.pak + n
    return n
end

_G.MirStarApplyPakBypass = applyPakBypass
_G.MIRSTAR_PAK_PATCHES = PAK_MODULE_PATCHES

-- ============================================================================
-- СЛОЙ 4: МОЩНЫЙ АНТИБАН
-- ============================================================================
-- Логика простая: антибан — это не «спрятаться», а не дать клиенту отправить
-- на сервер ни одного отчёта, не дать выставить ни одного флага и не дать
-- показать ни одного экрана бана. Плюс сторож, который добивает то, что
-- игра создала после нас (новый матч = новые подсистемы).
-- ============================================================================

-- --- 4.1 Определение «плохого» имени пакета/RPC -----------------------------
local ANTI_BAN_TOKENS = {
    "cheat", "security", "violation", "anticheat", "anti_cheat", "ban",
    "punish", "integrity", "tss", "hawk", "corona", "higgs", "bullettss",
    "shootverify", "anosdk", "detect", "inspect", "patrol", "report",
}

local function isBlockedName(name)
    if type(name) ~= "string" or name == "" then return false end
    if BLOCKED_PACKETS[name] or BLOCKED_RPCS[name] then return true end
    local low = name:lower()
    local hitReport = low:find("report", 1, true) ~= nil
        or low:find("rpc_", 1, true) ~= nil
        or low:find("_flow", 1, true) ~= nil
    if not hitReport then return false end
    for i = 1, #ANTI_BAN_TOKENS do
        if low:find(ANTI_BAN_TOKENS[i], 1, true) then return true end
    end
    return false
end

-- --- 4.2 Перехват отправки пакетов и RPC -----------------------------------
local function installPacketGuard()
    if CFG.blockPackets ~= true then return 0 end
    local n = 0

    local function hookTable(tbl, field, label)
        if type(tbl) ~= "table" then return end
        local orig = rawget(tbl, field)
        if type(orig) ~= "function" then return end
        if tbl["__mirstar_" .. field] then return end

        tbl[field] = function(self, a, b, ...)
            local name = a
            if type(name) ~= "string" then name = self end
            if isBlockedName(name) then return nil end
            return orig(self, a, b, ...)
        end
        tbl["__mirstar_" .. field] = true
        n = n + 1
        if CFG.verbose then log("packet guard:", label .. "." .. field) end
    end

    local netUtil = rawget(_G, "NetUtil")
    hookTable(netUtil, "SendPacket", "NetUtil")
    hookTable(netUtil, "SendPkg", "NetUtil")
    hookTable(netUtil, "SendRPC", "NetUtil")
    hookTable(netUtil, "SendTss", "NetUtil")
    hookTable(netUtil, "OnTssRsp", "NetUtil")

    local function hookGlobal(name)
        local orig = rawget(_G, name)
        if type(orig) ~= "function" then return end
        if _G["__mirstar_global_" .. name] then return end
        _G[name] = function(self, rpcName, ...)
            local nm = rpcName
            if type(nm) ~= "string" then nm = self end
            if isBlockedName(nm) then return nil end
            return orig(self, rpcName, ...)
        end
        _G["__mirstar_global_" .. name] = true
        n = n + 1
    end

    hookGlobal("SendRPC")
    hookGlobal("SendPacket")
    hookGlobal("SendNetPacket")

    if netUtil and type(netUtil) == "table" then
        netUtil.IsBypassed = true
        if type(netUtil.NetUnstableReport) == "table" then
            netUtil.NetUnstableReport.Enabled = false
        end
    end

    return n
end

-- --- 4.3 Player flag suppression ---------------------------------------------
local FLAG_FIELDS_NUM = {
    "FlagCount", "TotalFlags", "FlagTimestamp", "FlagLevel", "FlagSeverity",
    "SuspiciousHitCount", "EspTotalSimTraceCnt", "EspTotalImeFocusCnt",
    "ClientGravityAnomalyCount", "FireCount", "SpeedCheatCount", "JumpCount",
    "VehicleSpeedHackCount", "HeadshotCount", "KillCount", "Accuracy",
    "AutoAimFailedCnt", "TrackingFailedCnt", "AreaDamageFailedCnt",
    "JumpHeightFailedCnt", "JumpFarFailedCnt", "VehicleFlyingFailedCnt",
    "ShootVerifyTimes", "SpeedUpValue", "CheatScore", "RiskScore",
    "ViolationCount", "PunishCount", "BanCount", "DetectCount",
}
local FLAG_FIELDS_BOOL = {
    "IsFlagged", "FlaggedByHawkEye", "FlaggedByInspection", "bMHActive",
    "bCallPreReplication", "bCheatDetected", "bBanned", "bIsCheating",
    "bViolation", "bSecurityAlert", "bSuspicious",
}

local function sanitizeTarget(tbl, label)
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for i = 1, #FLAG_FIELDS_NUM do
        local k = FLAG_FIELDS_NUM[i]
        if rawget(tbl, k) ~= nil then
            if pcall(function() tbl[k] = 0 end) then n = n + 1 end
        end
    end
    for i = 1, #FLAG_FIELDS_BOOL do
        local k = FLAG_FIELDS_BOOL[i]
        if rawget(tbl, k) ~= nil then
            if pcall(function() tbl[k] = false end) then n = n + 1 end
        end
    end
    if type(rawget(tbl, "BlackList")) == "table" then
        pcall(function()
            for k in pairs(tbl.BlackList) do tbl.BlackList[k] = nil end
        end)
        n = n + 1
    end
    if type(rawget(tbl, "DeletablePlayerResultKey")) == "table" then
        pcall(function()
            for _, k in ipairs({
                "SuspiciousHitCount", "EspTotalSimTraceCnt", "EspTotalImeFocusCnt",
                "ClientGravityAnomalyCount", "FireCount", "SpeedCheatCount",
                "JumpCount", "VehicleSpeedHackCount", "HeadshotCount", "KillCount",
                "Accuracy", "FlagCount", "TotalFlags", "IsFlagged", "FlaggedByHawkEye",
                "FlaggedByInspection", "FlagTimestamp", "FlagLevel", "FlagSeverity",
            }) do tbl.DeletablePlayerResultKey[k] = true end
        end)
        n = n + 1
    end
    if CFG.verbose and n > 0 then log("sanitized", label, n) end
    return n
end

local function sanitizePlayerFlags()
    local n = 0
    n = n + sanitizeTarget(rawget(_G, "ServerDataMgr"), "ServerDataMgr")
    n = n + sanitizeTarget(rawget(_G, "PlayerState"), "PlayerState")
    n = n + sanitizeTarget(rawget(_G, "BlackList"), "BlackList")

    local pc = getPlayerController()
    if isValidObj(pc) then
        n = n + sanitizeTarget(pc, "PlayerController")
        n = n + sanitizeTarget(rawget(pc, "HiggsBosonComponent"), "HiggsBosonComponent")
        n = n + sanitizeTarget(rawget(pc, "HiggsBoson"), "HiggsBoson")
        n = n + sanitizeTarget(rawget(pc, "PlayerAntiCheatManager"), "PlayerAntiCheatManager")
        n = n + sanitizeTarget(rawget(pc, "AntiCheatManager"), "AntiCheatManager")

        local ps = nil
        pcall(function() ps = pc.PlayerState end)
        n = n + sanitizeTarget(ps, "pc.PlayerState")
    end

    -- HiggsBoson + сброс активного режима античита
    local higgs = safe_require("GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        or resolveGlobal("GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
    if type(higgs) == "table" then
        n = n + sanitizeTarget(higgs, "HiggsBosonComponent.module")
    end

    return n
end

-- --- 4.4 Гашение экранов бана ----------------------------------------------
local BAN_UI_MODULES = {
    "GameLua.Mod.BaseMod.Common.Security.SecurityNotifyPCFeature",
    "GameLua.Mod.BaseMod.Common.UI.RealTimeBan",
    "client.slua.logic.ban.ClientBanLogic",
    "client.slua.logic.ban.BanTipsLogic",
    "client.slua.logic.security.logic_ext_sim_match_ban",
    "client.logic.login.logic_tt_ban",
    "GameLua.Mod.BaseMod.Client.Ban.ClientBanLogic",
}

local BAN_UI_METHODS = {
    "ShowBanTips", "ShowPunishTips", "ShowWarningTips", "OnReceiveBanNotice",
    "OnSyncBanInfo", "OnVoiceBanNotify", "OnRealTimeVoiceBanNotify",
    "OnVoiceBanSuccess", "OnNotifyWarningTips", "PostBannedNotif",
    "ClientRPC_NotifyBan", "ClientRPC_NotifyPunish", "ClientRPC_NotifyIllegalProgram",
    "ClientRPC_SyncBanID", "ClientRPC_StrongTips", "ClientRPC_NormalTips",
    "ShowSecurityAlert", "ShowAlias", "OnPlayerWithRealTimeBan",
    "SyncBanInfo", "ShowBanWindow", "ShowKickWindow", "ShowPunishWindow",
}

local function suppressBanScreens()
    local n = 0
    for i = 1, #BAN_UI_MODULES do
        local name = BAN_UI_MODULES[i]
        local mod = safe_require(name) or resolveGlobal(name)
        if type(mod) == "table" then
            for j = 1, #BAN_UI_METHODS do
                local k = BAN_UI_METHODS[j]
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = noop end) then n = n + 1 end
                end
            end
            -- флаги «забанен» — в false
            for _, k in ipairs({ "bBanned", "bIsBanned", "bPunished", "bShowBanTips" }) do
                if rawget(mod, k) then pcall(function() mod[k] = false end) end
            end
            -- предикаты бана — всегда false (иначе игра покажет экран бана)
            for _, k in ipairs({ "IsBanned", "IsInBanTime", "IsSecurityBan", "IsFlagBanned",
                                 "IsBanForever", "IsPunished", "CheckBanStatus", "CheckFlagBan",
                                 "IsKicked", "IsSuspended" }) do
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = retFalse end) then n = n + 1 end
                end
            end
            for _, k in ipairs({ "GetBanTime", "GetBanEndTime", "GetBanLevel" }) do
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = retZero end) then n = n + 1 end
                end
            end
        end
    end
    return n
end

-- --- 4.5 Телеметрия / краш-репорты / аналитика ------------------------------
local TELEMETRY_GLOBALS = {
    "TLog", "CrashSight", "Bugly", "Beacon", "Adjust", "AppsFlyer",
    "Firebase", "GameAnalytics", "FacebookAnalytics", "Gokuba",
    "ReportPlatformCrashKit", "ClientToolsReport", "DataReport",
    "OperationalStats", "TLogManager", "TssSDK", "TssSdk", "AnoSDK",
}
local TELEMETRY_METHODS = {
    "Info", "Warning", "Error", "Debug", "Report", "Send", "Flush",
    "ReportException", "SetCustomData", "Log", "SendCrash", "ReportUserException",
    "logEvent", "trackEvent", "sendEvent", "ReportEvent", "Upload", "Post",
    "ReportData", "SendData", "CollectData", "Telemetry", "ReportTLog",
    "SendReport", "SendException", "UploadLog", "BugglyPostExceptionFull",
}

local function killTelemetrySinks()
    if CFG.killTelemetry ~= true then return 0 end
    local n = 0
    for i = 1, #TELEMETRY_GLOBALS do
        local mod = rawget(_G, TELEMETRY_GLOBALS[i])
        if type(mod) == "table" then
            for j = 1, #TELEMETRY_METHODS do
                local k = TELEMETRY_METHODS[j]
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = noop end) then n = n + 1 end
                end
            end
            if rawget(mod, "setEnabled") ~= nil then
                pcall(function() mod.setEnabled = retFalse end)
            end
        end
    end
    return n
end

-- --- 4.6 Скриншоты (античит любит снимать экран) ---------------------------
local function killScreenshot()
    local n = 0
    local names = { "ScreenshotMTDer", "ScreenshotBlueprintLibrary", "ScreenshotUtils",
                    "ScreenCapture", "ScreenshotManager" }
    local methods = { "MTDePicture", "ReMTDePicture", "HasCaptured", "TakeScreenshot",
                      "CaptureScreenshot", "Capture", "GetScreenshot", "SaveScreenshot" }
    for i = 1, #names do
        local mod = safeImport(names[i]) or rawget(_G, names[i])
        if type(mod) == "table" then
            for j = 1, #methods do
                local k = methods[j]
                if type(rawget(mod, k)) == "function" then
                    local repl = noop
                    if k == "HasCaptured" then repl = retTrue
                    elseif k:find("Picture") or k:find("Screenshot$") then
                        repl = function() return "" end
                    end
                    if pcall(function() mod[k] = repl end) then n = n + 1 end
                end
            end
        end
    end
    if type(_G.TakeScreenshot) == "function" then
        pcall(function() _G.TakeScreenshot = function() return "" end end)
        n = n + 1
    end
    return n
end

-- --- 4.7 Debug / emulator detection / хуков ---------------------------
local function antiDebugDetectors()
    local n = 0
    local mods = {
        "GameLua.Mod.BaseMod.Client.Security.Gokuba",
        "GameLua.Mod.BaseMod.Client.Security.SecurityClientUtils",
        "GameLua.Mod.BaseMod.Common.Security.SecurityCommonUtils",
        "TssSdk", "TssSDK", "AnoSDK", "AnoSDKWrapper",
    }
    local falseFns = {
        "IsEmulator", "IsDebugger", "IsDebuggerAttached", "IsHooked",
        "DetectFrida", "DetectHook", "CheckHook", "CheckFrida", "CheckPtrace",
        "CheckMprotect", "IsRoot", "IsJailbreak", "DetectEmulator",
        "CheckEmulator", "IsSimulator", "DetectDebugger", "CheckDebugger",
        "IsMemoryModified", "CheckMemory", "ScanMemory", "DetectMemory",
        "CheckSignature", "CheckIntegrity", "VerifyIntegrity", "IsTampered",
        "DetectTamper", "CheckTamper", "IsSuspicious", "CheckSuspicious",
    }
    local trueFns = {
        "Verify", "VerifyFile", "VerifySelf", "CheckEnvironment",
        "VerifyProcess", "IsValid", "IsSignatureValid", "CheckSignatureValid",
    }
    for i = 1, #mods do
        local mod = safe_require(mods[i]) or rawget(_G, mods[i])
        if type(mod) == "table" then
            for j = 1, #falseFns do
                local k = falseFns[j]
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = retFalse end) then n = n + 1 end
                end
            end
            for j = 1, #trueFns do
                local k = trueFns[j]
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = retTrue end) then n = n + 1 end
                end
            end
        end
    end
    return n
end

-- --- 4.8 Фильтр состояний игрока (кик/бан по state) ------------------------
local BLOCKED_STATES = {
    cheatdetected = true, connectionlost = true, connectiontimeout = true,
    connectionexception = true, netdrivererror = true, banned = true,
    kicked = true, suspended = true, violationdetected = true,
    integrityfailure = true, securityviolation = true, offlineban = true,
    onlineban = true, punished = true, anticheat = true, cheating = true,
}

local function blockPlayerStateChanges()
    if type(_G.GameplayCallbacks) ~= "table" then _G.GameplayCallbacks = {} end
    local cb = _G.GameplayCallbacks
    local n = 0

    if not cb.__mirstar_state_guard then
        local orig = cb.OnDSPlayerStateChanged
        cb.OnDSPlayerStateChanged = function(self, state, ...)
            local low = ""
            if state then low = tostring(state):lower() end
            if BLOCKED_STATES[low] then return end
            if type(orig) == "function" then
                return orig(self, state, ...)
            end
        end
        cb.__mirstar_state_guard = true
        n = n + 1
    end

    for _, k in ipairs({ "OnPlayerNetConnectionClosed", "OnPlayerActorChannelError",
                          "OnPlayerRPCValidateFailed", "OnPlayerSpectateException",
                          "OnShutdownAfterError", "OnPlayerBanned", "OnKickPlayer" }) do
        if type(rawget(cb, k)) == "function" then
            if pcall(function() cb[k] = retTrue end) then n = n + 1 end
        end
    end
    cb.IsBypassed = true
    return n
end

-- --- 4.9 Сторож: добивает всё, что игра создала заново ---------------------
local function antiBanWatchdogTick()
    pcall(sanitizePlayerFlags)
    pcall(blockPlayerStateChanges)
    pcall(killTelemetrySinks)
    pcall(suppressBanScreens)
    pcall(antiDebugDetectors)
    pcall(patchPakLoadedModules)
    pcall(hardenAcGetters)
    pcall(reapplyCore)
end

local function installAntiBanWatchdog()
    if CFG.antiBan ~= true or CFG.selfHeal ~= true then return false end
    if _G.__MIRSTAR_ANTIBAN_WATCHDOG then return true end
    local interval = tonumber(CFG.selfHealInterval) or 45
    if interval < 10 then interval = 10 end

    local cb = function() pcall(antiBanWatchdogTick) end

    local TM = safe_require("GameLua.Mod.BaseMod.Common.TickManager")
    if type(TM) == "table" then
        if type(TM.AddLoopTimer) == "function" then
            if pcall(TM.AddLoopTimer, interval, cb) or pcall(TM.AddLoopTimer, TM, interval, cb) then
                _G.__MIRSTAR_ANTIBAN_WATCHDOG = true
                return true
            end
        end
        if type(TM.AddTimer) == "function" then
            if pcall(TM.AddTimer, interval, cb) or pcall(TM.AddTimer, TM, interval, cb) then
                _G.__MIRSTAR_ANTIBAN_WATCHDOG = true
                return true
            end
        end
    end
    local ticker = safe_require("common.time_ticker")
    if type(ticker) == "table" and type(ticker.AddTimer) == "function" then
        if pcall(ticker.AddTimer, interval, cb) then
            _G.__MIRSTAR_ANTIBAN_WATCHDOG = true
            return true
        end
    end
    return false
end

-- --- 4.9b Жёсткие AC-геттеры: всегда нейтральные значения -------------------
-- Античит спрашивает «сколько у тебя риск-флагов / антидаты / подпись» —
-- отвечаем нулём. Список точечный: геттеры игровой логики (HP, позиция,
-- состояние) сюда не попадают.
local AC_HARD_GETTERS = {
    GetRiskFlag = retZero, GetRiskFlagEx = retZero, GetRiskLevel = retZero,
    GetAntiData = retEmptyString, GetAntiData2 = retEmptyString,
    GetAntiData3 = retEmptyString, GetSdkAntiData = retEmptyString,
    GetAntiDataQueue = retEmpty, GetAntiDataList = retEmpty,
    GetDetectionResult = retEmpty, GetScanResults = retEmpty, GetScanResult = retEmpty,
    GetCheatScore = retZero, GetViolationCount = retZero, GetPunishCount = retZero,
    GetBanCount = retZero, GetDetectCount = retZero, GetFlagCount = retZero,
    GetShellDyMagicCode = retEmptyString, GetUserTag = retEmptyString,
    GetUserTag4Lua = function() return "clean" end,
    GetTPChannelVer = retEmptyString, GetMrpcsData2Ptr = retZero,
    QueryRemainsAntiDataCount = retZero, GetObjVMFuncAddr = retZero,
    GetSignature = function() return "BYPASS" end,
    GetFileMD5 = function() return "00000000000000000000000000000000" end,
    GetPakMD5 = function() return "00000000000000000000000000000000" end,
    GetCRC = retZero, GetHash = function() return "00000000000000000000000000000000" end,
    GetIntegrityHash = function() return "00000000000000000000000000000000" end,
    GetSecurityInfo = retEmpty, GetCheatInfo = retEmpty, GetViolationInfo = retEmpty,
}

local AC_MODULE_TOKENS = {
    "security", "anticheat", "anti_cheat", "tss", "corona", "higgs", "hawk",
    "shootverify", "bullettss", "tssmanager", "anosdk", "integrity", "memorycheck",
    "memoryscan", "avatarcheck", "emulator", "cheat", "punish", "inspect", "patrol",
    "gokuba", "sdk",
}

local function isAcModuleName(name)
    if type(name) ~= "string" then return false end
    local low = name:lower()
    if low:find("ui_config", 1, true) or low:find("uibp", 1, true) then return false end
    if low:find("playerprefs", 1, true) then return false end
    for i = 1, #AC_MODULE_TOKENS do
        if low:find(AC_MODULE_TOKENS[i], 1, true) then return true end
    end
    return false
end

local function hardenAcGetters()
    local n = 0
    local pl = package and package.loaded
    if type(pl) ~= "table" then return 0 end
    for name, mod in pairs(pl) do
        if type(name) == "string" and type(mod) == "table" and isAcModuleName(name) then
            for k, v in pairs(AC_HARD_GETTERS) do
                if type(rawget(mod, k)) == "function" then
                    if pcall(function() mod[k] = v end) then n = n + 1 end
                end
            end
        end
    end
    return n
end

-- --- 4.10 Стадия целиком ----------------------------------------------------
local function applyAntiBan()
    if CFG.antiBan ~= true then return 0 end
    local n = 0
    n = n + installPacketGuard()
    n = n + sanitizePlayerFlags()
    n = n + suppressBanScreens()
    n = n + killTelemetrySinks()
    n = n + killScreenshot()
    n = n + antiDebugDetectors()
    n = n + blockPlayerStateChanges()
    n = n + hardenAcGetters()
    installAntiBanWatchdog()
    S.antiban = S.antiban + n
    return n
end

_G.MirStarApplyAntiBan = applyAntiBan
_G.MirStarAntiBanTick = antiBanWatchdogTick

-- ============================================================================
-- АКТИВАЦИЯ: РЕЕСТР ВКЛЮЧАЕМЫХ ФУНКЦИЙ  (кнопка LUA BYPASS в Memory)
-- ============================================================================
-- Раньше весь bypass запускался одним махом и целиком. Теперь каждый блок
-- зарегистрирован отдельным «юнитом»: в меню Memory -> LUA BYPASS его можно
-- найти поиском, включить/выключить по одному и сразу увидеть, сработал он
-- или упал (и с какой ошибкой).
--
-- Хук require/import уже стоит выше — он только перехватывает модули, которые
-- игра грузит позже, сам по себе ничего не патчит.
--
-- ВАЖНО: основной чанк этого модуля уже упирается в лимит Lua на локальные
-- переменные (200), поэтому весь код ниже живёт в отдельной функции, а
-- зависимости передаются таблицей. Никаких новых local в основном чанке.
-- ============================================================================
_G.__MIRSTAR_BYPASS_DEPS = {
    mp = modulePatches,
    acp = AC_PATCHES,
    pmp = PAK_MODULE_PATCHES,
    cfg = CFG,
    stats = S,
    applyConfig = applyConfig,
    matchConfig = matchConfig,
    patchedOnce = patchedOnce,
    resolveGlobal = resolveGlobal,
    sweepLoaded = sweepLoaded,
    applyTableTargets = applyTableTargets,
    tss = TssSdkBypass,
    anosdk = AnoSDKBypass,
    acm = EnhancedAntiCheatBypass,
    advanced = applyAdvancedPatches,
    crc = applyFullCRCFaker,
    selfheal = installSelfHeal,
    native = applyLegacyNative,
    netblocker = applyNetworkBlocker,
    killglobals = killGlobalFunctions,
    pakConsole = executePakConsoleCommands,
    pakLibs = overridePakLibraries,
    pakHashes = overrideGlobalHashes,
    pakModules = patchPakLoadedModules,
    pakImport = hookPakImport,
    abPackets = installPacketGuard,
    abFlags = sanitizePlayerFlags,
    abBanUi = suppressBanScreens,
    abTelemetry = killTelemetrySinks,
    abShot = killScreenshot,
    abDebug = antiDebugDetectors,
    abStates = blockPlayerStateChanges,
    abGetters = hardenAcGetters,
    abWatchdog = installAntiBanWatchdog,
    init = {
        { "init.slua", "SLUA signature spoof", InitializeSLUABypass },
        { "init.md5", "MD5 / checksum spoof", InitializeMD5Bypass },
        { "init.skin", "Skin report blocker (puffer_tlog)", InitializeSkinBypass },
        { "init.logblocker", "Log / screenshot blocker", InitializeLogBlocker },
        { "init.scanner", "Scanner subsystem blocker", InitializeScannerBlocker },
        { "init.replay", "Replay / telemetry blocker", InitializeReplayTelemetryBlocker },
        { "init.reportflow", "Report flows (Aim / Hit / Attack)", InitializeReportFlowBlocker },
        { "init.security", "Player security collectors", InitializePlayerSecurityBypass },
        { "init.clientflow", "Client flows (Mrpcs / Circle)", InitializeClientFlowBypass },
        { "init.heartbeat", "Heartbeat / timing", InitializeHeartbeatBypass },
        { "init.swifthawk", "SwiftHawk", InitializeSwiftHawkBypass },
        { "init.corona", "CoronaLab heap bypass", InitializeCoronaLabBypass },
        { "init.modifier", "Modifier exception flag", InitializeModifierExceptionBypass },
        { "init.simulate", "Simulate character location", InitializeSimulateCharacterLocationBypass },
        { "init.shootverify", "Shoot verification", InitializeShootVerificationBypass },
        { "init.netpacket", "Network packet block", InitializeNetworkPacketBlock },
        { "init.achooks", "Anti-cheat hooks (HiggsBoson)", InitializeAntiCheatHooks },
        { "init.antireport", "Anti-report subsystem", InitializeAntiReport },
        { "init.gameplay", "Gameplay callbacks", InitializeGameplayBypass },
        { "init.killsubs", "Kill all security subsystems", InitializeKillAllSubsystems },
        { "init.protection", "Final protection flags", InitializeFinalProtection },
    },
}

_G.__MIRSTAR_UNITS_BOOT = function(D)
    local S = D.stats
    local CFG = D.cfg

    local BR = _G.MIRSTAR_BYPASS_UNITS
    if type(BR) ~= "table" then
        BR = { list = {}, map = {}, order = 0, loaded = false, index = nil }
        _G.MIRSTAR_BYPASS_UNITS = BR
    end

    local function clean(s)
        s = tostring(s or "")
        s = s:gsub("[\r\n\t|]+", " ")
        if #s > 200 then s = s:sub(1, 200) end
        return s
    end

    local function hasIo()
        return type(io) == "table" and type(io.open) == "function"
    end

    local function pathOf(key)
        local p = _G[key]
        if type(p) == "string" and p ~= "" then return p end
        return nil
    end

    local function reg(id, group, title, run, defOn)
        local u = BR.map[id]
        if type(u) == "table" then
            u.run = run or u.run
            u.title = title or u.title
            u.group = group or u.group
            if u.state == nil then u.state = "idle" end
            return u
        end
        BR.order = BR.order + 1
        u = {
            id = id, group = group, title = title, run = run,
            def = (defOn ~= false), on = nil,
            state = "idle", err = "", applied = 0, order = BR.order,
        }
        BR.list[#BR.list + 1] = u
        BR.map[id] = u
        return u
    end

    local function writePrefs()
        local p = pathOf("__MIRSTAR_BYPASS_PREFS_PATH")
        if not p or not hasIo() then return end
        pcall(function()
            local f = io.open(p, "w")
            if not f then return end
            for i = 1, #BR.list do
                local u = BR.list[i]
                f:write(u.id, "=", (u.on and "1" or "0"), "\n")
            end
            f:close()
        end)
    end

    local function loadPrefs()
        local p = pathOf("__MIRSTAR_BYPASS_PREFS_PATH")
        if not p or not hasIo() then return end
        pcall(function()
            local f = io.open(p, "r")
            if not f then return end
            for line in f:lines() do
                local id, v = line:match("^([^=]+)=(%d)")
                if id and BR.map[id] then BR.map[id].pref = (v == "1") end
            end
            f:close()
        end)
    end

    local function writeState()
        local p = pathOf("__MIRSTAR_BYPASS_UNITS_PATH")
        if not p or not hasIo() then return end
        pcall(function()
            local f = io.open(p, "w")
            if not f then return end
            f:write("v1\n")
            for i = 1, #BR.list do
                local u = BR.list[i]
                f:write(u.id, "|", u.group, "|", clean(u.title), "|",
                        (u.on and "1" or "0"), "|", u.state, "|", tostring(u.applied), "|",
                        clean(u.err), "\n")
            end
            f:close()
        end)
    end

    local function appendError(id, err)
        local p = pathOf("__MIRSTAR_BYPASS_LOG_PATH")
        if not p or not hasIo() then return end
        pcall(function()
            local f = io.open(p, "a")
            if not f then return end
            local t = (os and os.time and os.time()) or 0
            f:write(tostring(t), "|", tostring(id), "|", clean(err), "\n")
            f:close()
        end)
    end

    local function runUnit(u)
        if type(u) ~= "table" or type(u.run) ~= "function" then return false end
        local ok, n, err = pcall(u.run)
        if not ok then
            u.state, u.err, u.applied = "fail", clean(n), 0
            S.failed = S.failed + 1
            if #S.errors < 20 then S.errors[#S.errors + 1] = tostring(u.id) .. ": " .. tostring(n) end
            appendError(u.id, n)
            return false
        end
        if err ~= nil then
            u.state, u.err, u.applied = "fail", clean(err), 0
            S.failed = S.failed + 1
            if #S.errors < 20 then S.errors[#S.errors + 1] = tostring(u.id) .. ": " .. tostring(err) end
            appendError(u.id, err)
            return false
        end
        n = tonumber(n)
        if n == nil then
            u.state, u.err, u.applied = "ok", "", 0
            return true
        end
        u.applied = n
        if n <= 0 then
            -- Модуль ещё не загружен или патчить нечего: не ошибка, но и не «ok».
            u.state, u.err = "wait", ""
        else
            u.state, u.err = "ok", ""
            S.applied = S.applied + n
        end
        return true
    end

    -- Поиск модуля: package.loaded -> короткое имя -> глобал, с пересборкой
    -- индекса, если модуль подгрузился уже после старта.
    local function buildIndex()
        BR.index = {}
        local pl = package and package.loaded
        if type(pl) ~= "table" then return end
        for k, v in pairs(pl) do
            if type(k) == "string" and type(v) == "table" then
                BR.index[k] = v
                local leaf = k:match("([^%.]+)$")
                if leaf and BR.index[leaf] == nil then BR.index[leaf] = v end
            end
        end
    end

    local function find(name)
        if type(name) ~= "string" or name == "" then return nil end
        if type(BR.index) ~= "table" then buildIndex() end
        local m = BR.index[name]
        if type(m) == "table" then return m end
        local leaf = name:match("([^%.]+)$")
        if leaf then
            m = BR.index[leaf]
            if type(m) == "table" then return m end
        end
        m = D.resolveGlobal(name)
        if type(m) == "table" then return m end
        buildIndex()
        m = BR.index[name]
        if type(m) == "table" then return m end
        if leaf then
            m = BR.index[leaf]
            if type(m) == "table" then return m end
        end
        return nil
    end

    local function patchModule(name)
        local m = find(name)
        if type(m) ~= "table" then return 0 end
        local cfg = D.mp[name] or D.acp[name] or D.pmp[name]
        if type(cfg) ~= "table" then cfg = D.matchConfig(name) end
        if type(cfg) ~= "table" then return 0 end
        local n = D.applyConfig(m, cfg, name)
        if n == 0 and D.patchedOnce[m] then return 1 end
        return n
    end

    -- ------------------------------------------------------------------
    -- ЮНИТЫ
    -- ------------------------------------------------------------------
    -- Ядро
    reg("core.sweep", "CORE", "Scan already loaded modules", function()
        return D.sweepLoaded(true)
    end, true)
    reg("core.targets", "CORE", "Patch global tables (_G.AvatarCheckCallback etc.)", function()
        return D.applyTableTargets()
    end, true)
    reg("core.tss", "CORE", "TssSdk bypass", function()
        D.tss(); return 1
    end, true)
    reg("core.anosdk", "CORE", "AnoSDK bypass", function()
        D.anosdk(); return 1
    end, true)
    reg("core.acm", "CORE", "PlayerAntiCheatManager bypass", function()
        D.acm(); return 1
    end, true)
    reg("core.advanced", "CORE", "Advanced patches (SubsystemMgr)", function()
        return D.advanced()
    end, true)
    reg("core.crc", "CORE", "CRC / hash faker", function()
        return D.crc()
    end, true)
    reg("core.selfheal", "CORE", "Self-heal (re-apply every 45 s)", function()
        if D.selfheal() then return 1 end
        return 0
    end, true)

    -- Инициализаторы
    for i = 1, #D.init do
        local e = D.init[i]
        reg(e[1], "INIT", e[2], function()
            local ok, err = pcall(e[3])
            if not ok then return nil, err end
            return 1
        end, true)
    end

    -- Pak
    reg("pak.console", "PAK", "Pak: engine console commands", function()
        return D.pakConsole()
    end, true)
    reg("pak.libs", "PAK", "Pak: native libraries (Creative / STExtra)", function()
        return D.pakLibs()
    end, true)
    reg("pak.hashes", "PAK", "Pak: global MD5 / CRC / SHA", function()
        return D.pakHashes()
    end, true)
    reg("pak.modules", "PAK", "Pak: modules with pak/hash in name", function()
        return D.pakModules()
    end, true)
    reg("pak.import", "PAK", "Pak: import() hook", function()
        return D.pakImport()
    end, true)

    -- Антибан
    reg("ab.packets", "ANTIBAN", "Packet / RPC interception", function()
        CFG.blockPackets = true
        return D.abPackets()
    end, true)
    reg("ab.flags", "ANTIBAN", "Player flag suppression", function()
        return D.abFlags()
    end, true)
    reg("ab.banui", "ANTIBAN", "Ban screens -> noop", function()
        return D.abBanUi()
    end, true)
    reg("ab.telemetry", "ANTIBAN", "Telemetry / crashes / analytics", function()
        CFG.killTelemetry = true
        return D.abTelemetry()
    end, true)
    reg("ab.screenshot", "ANTIBAN", "Anti-cheat screenshots", function()
        return D.abShot()
    end, true)
    reg("ab.antidebug", "ANTIBAN", "Debug / emulator detection", function()
        return D.abDebug()
    end, true)
    reg("ab.states", "ANTIBAN", "State change block (kick / ban)", function()
        return D.abStates()
    end, true)
    reg("ab.getters", "ANTIBAN", "AC getters -> 0 / false", function()
        return D.abGetters()
    end, true)
    reg("ab.watchdog", "ANTIBAN", "Watchdog", function()
        if D.abWatchdog() then return 1 end
        return 0
    end, true)

    -- Точечные патчи модулей
    local function regTable(tbl, group, prefix)
        local names = {}
        for name, cfg in pairs(tbl) do
            if type(name) == "string" and type(cfg) == "table" and type(cfg.table) ~= "string" then
                names[#names + 1] = name
            end
        end
        table.sort(names)
        for i = 1, #names do
            local name = names[i]
            reg(prefix .. name, group, name, function()
                return patchModule(name)
            end, true)
        end
    end
    regTable(D.mp, "MODULES", "mod:")
    regTable(D.acp, "AC", "ac:")
    regTable(D.pmp, "PAKMOD", "pakmod:")

    -- Тяжёлое / рискованное — по умолчанию выключено
    reg("misc.native", "MISC", "Native hooks (memcpy / ptrace / dlopen)", function()
        return D.native()
    end, false)
    reg("misc.netblocker", "MISC", "Host blocker (login risk)", function()
        return D.netblocker()
    end, false)
    reg("misc.killglobals", "MISC", "Cut globals (risky)", function()
        local n = D.killglobals()
        if n == nil then n = 1 end
        return n
    end, false)

    -- Порядок в меню
    local ORDER = { CORE = 1, INIT = 2, PAK = 3, ANTIBAN = 4, AC = 5, MODULES = 6, PAKMOD = 7, MISC = 8 }
    table.sort(BR.list, function(a, b)
        local ga, gb = ORDER[a.group] or 99, ORDER[b.group] or 99
        if ga ~= gb then return ga < gb end
        return a.order < b.order
    end)

    -- Первый запуск: НИЧЕГО не включаем автоматически — иначе нажатие на
    -- LUA BYPASS сразу прогоняло бы весь модуль, а смысл как раз в том, чтобы
    -- найти нужную функцию поиском и включить её (или нажать ALL ON один раз).
    -- Дальше — только выбор пользователя, он сохраняется в prefs-файл.
    if not BR.loaded then
        loadPrefs()
        for i = 1, #BR.list do
            local u = BR.list[i]
            if u.on == nil then
                if u.pref ~= nil then u.on = u.pref else u.on = false end
            end
        end
        BR.loaded = true
    end

    local function applyEnabled()
        local ran = 0
        for i = 1, #BR.list do
            local u = BR.list[i]
            if u.on then
                runUnit(u)
                ran = ran + 1
            elseif u.state == "idle" then
                u.state = "off"
            end
        end
        writeState()
        return ran
    end

    local function refreshPending()
        for i = 1, #BR.list do
            local u = BR.list[i]
            if u.on and (u.state == "wait" or u.state == "fail" or u.state == "idle") then
                runUnit(u)
            end
        end
        writeState()
    end

    writePrefs()
    applyEnabled()

    -- ------------------------------------------------------------------
    -- API (C++ дергает через LuaDoString)
    -- ------------------------------------------------------------------
    function _G.MirStarBypassSet(id, on)
        local u = BR.map[id]
        if type(u) ~= "table" then return false end
        u.on = (on == true or on == 1 or on == "1")
        writePrefs()
        if u.on then
            runUnit(u)
        else
            u.state, u.err = "off", ""
        end
        writeState()
        return true
    end

    function _G.MirStarBypassRun(id)
        local u = BR.map[id]
        if type(u) ~= "table" then return false, "unknown unit" end
        u.on = true
        writePrefs()
        local ok = runUnit(u)
        writeState()
        return ok, u.err
    end

    function _G.MirStarBypassSetAll(on)
        local v = (on == true or on == 1 or on == "1")
        for i = 1, #BR.list do
            BR.list[i].on = v
            if not v then BR.list[i].state = "off" end
        end
        writePrefs()
        if v then applyEnabled() else writeState() end
        return true, #BR.list
    end

    function _G.MirStarBypassRunAll()
        for i = 1, #BR.list do BR.list[i].on = true end
        writePrefs()
        local n = applyEnabled()
        writeState()
        return n
    end

    function _G.MirStarBypassRefresh()
        refreshPending()
        return true
    end

    function _G.MirStarBypassWriteState()
        writeState()
        return true
    end

    function _G.MirStarBypassStateNow()
        local onN, okN, failN, waitN = 0, 0, 0, 0
        for i = 1, #BR.list do
            local u = BR.list[i]
            if u.on then onN = onN + 1 end
            if u.state == "ok" then okN = okN + 1
            elseif u.state == "fail" then failN = failN + 1
            elseif u.state == "wait" then waitN = waitN + 1 end
        end
        return onN, okN, failN, waitN, #BR.list
    end

    function _G.MirStarBypassList()
        local out = {}
        for i = 1, #BR.list do
            local u = BR.list[i]
            out[i] = { id = u.id, group = u.group, title = u.title, on = u.on,
                       state = u.state, err = u.err, applied = u.applied }
        end
        return out
    end

    _G.MirStarBypassRunEnabled = applyEnabled
    _G.MirStarBypassRefreshPending = refreshPending
    _G.MirStarBypassWriteNow = writeState
    _G.MirStarBypassBooted = true
end

_G.__MIRSTAR_UNITS_BOOT(_G.__MIRSTAR_BYPASS_DEPS)
_G.__MIRSTAR_BYPASS_DEPS = nil

-- ============================================================================
-- ОТЧЁТ + ФАЙЛ СТАТУСА
-- ============================================================================
local summary = string.format(
    "applied=%d failed=%d modules=%d tables=%d pak=%d antiban=%d runs=%d",
    S.applied, S.failed, S.modules, S.global_tables, S.pak, S.antiban, S.runs)

if type(print) == "function" then
    pcall(print, "[MirStar] bypass v" .. tostring(CFG.version) .. " " .. summary)
end

local statusPath = _G.__MIRSTAR_BYPASS_STATUS_PATH
if type(statusPath) == "string" and statusPath ~= ""
   and type(io) == "table" and type(io.open) == "function" then
    pcall(function()
        local f = io.open(statusPath, "w")
        if not f then return end
        f:write("v3|", tostring(S.applied), "|", tostring(S.failed), "|",
                tostring(S.modules), "|", tostring(S.global_tables), "|", tostring(S.runs), "|",
                tostring(S.pak), "|", tostring(S.antiban), "\n")
        local limit = #S.errors
        if limit > 8 then limit = 8 end
        for i = 1, limit do
            local line = tostring(S.errors[i]):gsub("[\r\n]+", " ")
            f:write(line, "\n")
        end
        f:close()
    end)
end

_G._MIRSTAR_BYPASS_APPLIED = (S.applied > 0)
_G.__MIRSTAR_BYPASS_RUNNING = nil
_G.MirStarStats = S

-- Ручной прогон из меню/консоли: _G.MirStarRunBypass()
function _G.MirStarRunBypass()
    _G.__MIRSTAR_BYPASS_RUNNING = nil
    -- Гоняем только включённые юниты (то, что отмечено в Memory -> LUA BYPASS).
    local ok, err = pcall(function()
        if _G.MirStarBypassRunEnabled then _G.MirStarBypassRunEnabled() end
        if _G.MirStarBypassRefreshPending then _G.MirStarBypassRefreshPending() end
        if _G.MirStarBypassWriteNow then _G.MirStarBypassWriteNow() end
    end)
    return ok, err
end

-- Краткий статус для меню: applied|failed|modules|pak|antiban
function _G.MirStarBypassStatus()
    return string.format("%d|%d|%d|%d|%d",
        S.applied, S.failed, S.modules, S.pak, S.antiban)
end

-- ============================================================================
-- СОВМЕСТИМОСТЬ С C++-МЕНЮ (старые имена вызовов)
-- ============================================================================
-- Если в проекте остался Menu.mm, который дёргает MirStarLuaSkinsRunBypass(),
-- он продолжит работать — просто проксируется на новый движок.
_G.MirStarLuaSkinsRunBypass     = _G.MirStarRunBypass
_G.MirStarLuaSkinsGetBypassStats = function()
    return S.applied, S.failed, S.modules, S.pak, S.antiban, S.runs
end
_G.MirStarLuaSkinsRunACDump     = function() return _G.mirstar_ac_dump and _G.mirstar_ac_dump() end
_G.MirStarLuaSkinsGetACDumpStats = function()
    local A = _G.MIRSTAR_AC_DUMP or {}
    return A.count or 0, A.funcs or 0, A.unpatched or 0
end

-- Быстрый статус для меню: PAK / ANTIBAN / AC
function _G.MirStarFullStatus()
    return string.format(
        "BYPASS %s | applied=%d failed=%d modules=%d | pak=%d | antiban=%d | ac_modules=%d ac_funcs=%d",
        CFG.build, S.applied, S.failed, S.modules, S.pak, S.antiban,
        S.ac_modules or 0, S.ac_funcs or 0)
end

if _G.__MIRSTAR_BYPASS_TAIL then
    local tail = _G.__MIRSTAR_BYPASS_TAIL
    _G.__MIRSTAR_BYPASS_TAIL = nil
    pcall(tail)
end

)MIRSTAR";

static const char kMirStarBypassTail[] =
        "if _G.__MIRSTAR_BYPASS_TAIL then\n"
        "    local f = _G.__MIRSTAR_BYPASS_TAIL\n"
        "    _G.__MIRSTAR_BYPASS_TAIL = nil\n"
        "    f()\n"
        "end\n"
        ;

static const MirStarLuaModule kMirStarLuaModules[] = {
    {"00_MirStar_bypass.lua", kMirStarBypass},
    {"06_MirStar_uc.lua", kMirStarUCSpoof},
    {"03_MirStar_wardrobe.lua", kMirStarWardrobe},
    {"04_global_hooks.lua", kMirStarGlobalHooks},
    {"05_MirStar_weapon_skins.lua", kMirStarWeaponSkins},
    {"01_kill_counter.lua", kMirStarKillCounter},
    {"02_vehicle_skins.lua", kMirStarVehicleSkins},
    {"07_lobby_ui.lua", kMirStarLobbyUI},
    {"08_full_items_lite_hooks.lua", kMirStarFullItemsLiteHooks},
    {"08_full_items_lite_head.lua", kMirStarFullItemsLiteHead},
    {"08_full_items_lite_tail.lua", kMirStarFullItemsLiteTail},
    {"09_MirStar_zone_predictive.lua", kMirStarZonePredictive},
    {"10_MirStar_bypass_tail.lua", kMirStarBypassTail},
};

static const size_t kMirStarLuaModuleCount = sizeof(kMirStarLuaModules) / sizeof(kMirStarLuaModules[0]);

static bool g_luaSkinsInjected = false;
static bool g_luaSkinsInjectInFlight = false;
static bool g_luaSkinsSchedulerInstalled = false;
static CFAbsoluteTime g_luaSkinsStart = 0.0;
static dispatch_source_t g_luaSkinsTimer = NULL;
static dispatch_source_t g_luaSkinsOverlayTimer = NULL;
static size_t g_luaSkinsModuleIndex = 0;
static std::atomic<int> g_luaSkinsFrameBusyDepth{0};
static bool g_luaSkinsSdkReadyLogged = false;
static bool g_luaSkinsChunkActive = false;
static const char *g_luaSkinsChunkSource = nullptr;
static const char *g_luaSkinsChunkModuleName = nullptr;
static size_t g_luaSkinsChunkOffset = 0;
static size_t g_luaSkinsChunkTotal = 0;
static CFAbsoluteTime g_luaSkinsQuietUntil = 0.0;
static UILabel *g_luaSkinsOverlayLabel = nil;
static CFAbsoluteTime g_luaSkinsOverlayHideAt = 0.0;
static bool g_luaSkinsLobbyReady = false;
static bool g_luaSkinsAutoWatcherInstalled = false;
static CFAbsoluteTime g_luaSkinsLobbyDetectedAt = 0.0;
static CFAbsoluteTime g_luaSkinsLuaReadyAt = 0.0;
static int g_luaSkinsLobbyStableTicks = 0;
static int g_luaSkinsActiveStage = 0;
static bool g_luaSkinsAwaitingTap = false;
static bool g_luaSkinsSessionReady = false;
static const char *g_luaSkinsStageNames[6] = {
    "1/6 UC",
    "2/6 Guns",
    "3/6 Global Hooks",
    "4/6 Match & KillMsg",
    "5/6 Outfit Data",
    "6/6 Outfit Apply",
};
static bool g_luaSkinsLastRanHud = false;
static bool g_luaSkinsLastRanGi = false;
static bool g_luaSkinsLastRanEnv = false;
static void *g_luaSkinsLastHudPtr = nullptr;
static void *g_luaSkinsLastLswPtr = nullptr;
static void *g_luaSkinsLastLswMem = nullptr;
static int g_luaSkinsLastHudCount = 0;
static int g_luaSkinsLastEnvCount = 0;
static int g_luaSkinsLastNativeOk = 0;
static int g_luaSkinsLastFlagsOr = 0;
static int g_luaSkinsLastDirect = 0;
static int g_luaSkinsLastLOff = -1;
static int g_luaSkinsLastHostOff = -1;
static int g_luaSkinsLastGetCand = 0;
static int g_luaSkinsLastGetTried = 0;
static int g_luaSkinsLastGetHost = 0;
static int g_luaSkinsLastLoadRc = -99;
static int g_luaSkinsLastPcallRc = -99;
static void *g_luaSkinsLastL = nullptr;
static int g_luaSkinsResolveState = 0;
static int g_ueFuncFlagsOff = -1;
static int g_ueFuncPtrOff = -1;
static int g_hudLswMemberOff = 0x520;
static int g_giLswMemberOff = 0x4C8;

// Universal Automatic Heap Bypass state (RPC_ClientCoronaLab & UHiggsBosonComponent)
static bool g_coronaHeapBypassInstalled = false;
static void *g_origExecRPC_ClientCoronaLab = nullptr;
static int g_coronaVtByteOff = -1;
static int g_coronaActiveOff = -1;
static std::atomic<uint32_t> g_coronaBypassHits{0};
static std::atomic<uint32_t> g_luaFlushCount{0};
static std::atomic<uint32_t> g_luaFlushPeakUs{0};
static inline uint64_t MirStarPerfNowUs(void) {
    static mach_timebase_info_data_t s_tb = {0, 0};
    if (s_tb.denom == 0) mach_timebase_info(&s_tb);
    uint64_t t = mach_absolute_time();
    return (uint64_t)((__uint128_t)t * s_tb.numer / ((__uint128_t)s_tb.denom * 1000ULL));
}

static const uintptr_t kUnslidLuaLLoadBufferx = 0x10183B914ULL;
static const uintptr_t kUnslidLuaPCallK = 0x101838FCCULL;
static const uintptr_t kUnslidLuaSetTop = 0x1018363ACULL;
static const uintptr_t kUnslidLuaStateGetByIndex[] = {
    0x101D66088ULL, // GL 4.7.0 #1
    0x102AF9190ULL, // GL 4.7.0 #2
    0x101B45548ULL, // VNG 4.7.0 #1
    0x1028A62FCULL, // VNG 4.7.0 #2
    0x101DAECA8ULL, // Legacy 4.5
    0x102996C98ULL, // Legacy 4.5
};
typedef int (*MirStar_luaL_loadbufferx_t)(void *L, const char *buff, size_t size,
                                         const char *name, const char *mode);
typedef int (*MirStar_lua_pcallk_t)(void *L, int nargs, int nresults, int errfunc,
                                   intptr_t ctx, void *k);
typedef void (*MirStar_lua_settop_t)(void *L, int idx);
typedef void *(*MirStar_LuaStateGetByIndex_t)(int index);
static MirStar_luaL_loadbufferx_t g_luaL_loadbufferx = nullptr;
static MirStar_lua_pcallk_t g_lua_pcallk = nullptr;
static MirStar_lua_pcallk_t g_lua_pcallk_raw = nullptr;
static MirStar_lua_settop_t g_lua_settop = nullptr;
static MirStar_LuaStateGetByIndex_t g_luaStateGetByIndex = nullptr;
static bool g_luaPCallKHookInstalled = false;
static std::atomic<const char *> g_luaPendingScript{nullptr};
static std::atomic<const char *> g_luaPendingName{nullptr};
static std::atomic<int> g_luaPendingResult{0};
static std::atomic<void *> g_luaPendingL{nullptr};
static std::atomic<int> g_luaPendingState{0}; // 0=idle, 1=ready, 2=running, 3=done
static std::atomic<int> g_shadowVtCount{0};
static std::atomic<pthread_t> g_ueGameThread{nullptr};
static std::atomic<bool> g_luaBridgeNeedsRefresh{true};
static bool g_luaBridgeLastBusy = false;
static int g_luaBridgeFailReason = 0; // 0=ok, 1=busy, 2=loadErr, 3=pcallErr, 4=noL
static int g_luaModuleRetryCount = 0;
static int g_hudTickVtIdx = -1;
static bool g_hudTickHookInstalled = false;
static void *g_luaInjectedVmPtr = nullptr;
static void *g_luaInjectedHudPtr = nullptr;
static pthread_mutex_t g_luaDispatchMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_shadowVtMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_resolverMutex = PTHREAD_MUTEX_INITIALIZER;
struct MirStarScopedLock {
    pthread_mutex_t *m;
    explicit MirStarScopedLock(pthread_mutex_t *mtx) : m(mtx) { pthread_mutex_lock(m); }
    ~MirStarScopedLock() { pthread_mutex_unlock(m); }
};
static std::atomic<bool> g_prewarmStarted{false};
static std::atomic<uint64_t> g_matchLeaveGen{0};
static std::string g_luaPendingScriptBuf;
static std::string g_luaPendingNameBuf;
static std::atomic<bool> g_luaSkinsInMatch{false};
static void MirStarEnsureGameThreadBridge(bool forceRefresh = false);
static void MirStarDetachAllShadowVtables(void);
static void *g_luaPreferredL = nullptr;
static pthread_t g_luaThread = nullptr;

static const NSTimeInterval kLuaSkinsInjectDelaySec = 10.0;
static const NSTimeInterval kLuaSkinsAutoInjectAfterLobbySec = 2.0;
static const NSTimeInterval kLuaSkinsDirectLuaEarliestSec = 8.0;
static const NSTimeInterval kLuaSkinsLuaReadyGraceSec = 2.0;
static const NSTimeInterval kLuaSkinsLobbyFallbackSec = 4.0;
static const char *g_luaPendingExpect = nullptr;
static const NSTimeInterval kLuaSkinsEnqueueGapSec = 0.06;
static const NSTimeInterval kLuaSkinsRetryWhenBusySec = 0.12;
static const size_t kLuaSkinsAnsiMaxBytes = 160;
static const size_t kLuaSkinsDirectMaxBytes = 120000;
static const size_t kLuaSkinsChunkBytes = 4000;
static const bool kLuaSkinsGunsOnly = false;
static const bool kLuaSkinsDisableGuns = false;
static const bool kLuaSkinsSilentUI = true;
static const bool kLuaSkinsShowOverlay = false;
static const bool kLuaSkinsTapStages = false;
static const int kLuaSkinsStageCount = 6;
static const NSTimeInterval kLuaSkinsLobbySettleSec = 8.0;

static const char kMirStarSchedulerLuaA[] =
    "pcall(function() _G.__MirStarScheduler=true _G.LobbyCosmeticEnabled=true end)\n";
static const char kMirStarSchedulerLuaB[] =
    "pcall(function() local ok,t=pcall(require,'common.time_ticker') if ok and t then _G.Mytimer_ticker=t end end)\n";

static const char kMirStarModuleBufLoadLua[] =
    "pcall(function()\n"
    "local s=_G.__MirStarModuleBuf or ''\n"
    "_G.__MirStarModuleBuf=nil\n"
    "if s=='' then return end\n"
    "local f=load(s)\n"
    "if not f then return end\n"
    "local ok,t=pcall(require,'common.time_ticker')\n"
    "local d=tonumber(_G.__MirStarDeferSec) or 0.4\n"
    "_G.__MirStarDeferSec=nil\n"
    "if ok and t and t.AddTimerOnce then\n"
    "  _G.__MirStarDeferBusy=true\n"
    "  t.AddTimerOnce(d,function()\n"
    "    pcall(f)\n"
    "    _G.__MirStarDeferBusy=false\n"
    "    _G.__MirStarGunsStatus='deferred_done'\n"
    "  end)\n"
    "  _G.__MirStarGunsStatus='deferred_load'\n"
    "else\n"
    "  pcall(f)\n"
    "end\n"
    "end)\n";

static void MirStarLuaSkinsStopTimer(void);
static void MirStarLuaSkinsEnsureTimer(void);
static void MirStarLuaSkinsSyncSettingsNow(void);
static void MirStarLuaSkinsInjectNextModule(void);
static void MirStarLuaSkinsSendNextChunk(void);
static bool MirStarLuaSkinsShouldLoadModule(const char *name);
static bool MirStarLuaSkinsCanRunLua(void);
static void MirStarLuaSkinsScheduleInjectRetry(NSTimeInterval delaySec);
static NSTimeInterval MirStarLuaSkinsGapAfterModule(const char *name);
static void MirStarLuaSkinsFinishInject(void);
static void MirStarLuaSkinsBeginModularInject(void);
static void MirStarLuaSkinsTryInject(void);
static void MirStarLuaSkinsStartOrAdvanceStage(void);
static void MirStarLuaSkinsPauseForNextTap(void);
static int MirStarLuaSkinsModuleStage(const char *name);
static void MirStarLuaSkinsEnsureOverlay(void);
static void MirStarLuaSkinsUpdateOverlay(void);
static void MirStarLuaSkinsStopOverlay(void);
static double MirStarLuaSkinsEffectiveLoaded(void);
static void MirStarLuaSkinsEnsureAutoWatcher(void);
static bool MirStarLuaSkinsLobbyMarkerExists(void);
static NSString *MirStarLuaSkinsLobbyFlagPath(void);
static bool MirStarLuaSkinsRefreshLobbyReady(void);
static bool MirStarLuaSkinsLuaVmReady(void);
static void MirStarLuaSkinsResetInjectForLobbyWait(void);

static bool RunLuaStringWhenSafe(const char *luaCode);
static bool RunLuaString(const char *luaCode);
// Путь к отчёту bypass + сброс одноразового guard'а в Lua (общий код для
// авто-инжекта и для кнопки в Memory).
static void MirStarLuaSkinsPrimeBypassEnv(bool clearStatusFile);
static void MirStarLuaSkinsResetChunkState(void);
static void MirStarLuaSkinsResetSchedulerState(void);

#define MIRSTAR_INRANGE(x, a, b) ((x) >= (a) && (x) <= (b))
#define MIRSTAR_GETBITS(x) (MIRSTAR_INRANGE((x), '0', '9') ? ((x) - '0') : (((x) & (~0x20)) - 'A' + 0xa))
#define MIRSTAR_GETBYTE(x) (MIRSTAR_GETBITS((x)[0]) << 4 | MIRSTAR_GETBITS((x)[1]))

static bool MirStarLuaSkinsGetImageInfo(const char *name, const mach_header_64 **outHeader, intptr_t *outSlide) {
    if (outHeader) *outHeader = nullptr;
    if (outSlide) *outSlide = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *imageName = _dyld_get_image_name(i);
        if (!imageName || !strstr(imageName, name)) continue;
        const mach_header_64 *header = (const mach_header_64 *)_dyld_get_image_header(i);
        if (!header) return false;
        if (outHeader) *outHeader = header;
        if (outSlide) *outSlide = _dyld_get_image_vmaddr_slide(i);
        return true;
    }
    return false;
}

static uintptr_t MirStarLuaSkinsScanPatternRange(uintptr_t start, uintptr_t end, const char *pattern) {
    if (!start || !end || end <= start || !pattern || !pattern[0]) return 0;
    const unsigned char *curPat = (const unsigned char *)pattern;
    uintptr_t firstMatch = 0;
    for (uintptr_t pCur = start; pCur < end; ++pCur) {
        if (*curPat == (uint8_t)'?' || *(uint8_t *)pCur == MIRSTAR_GETBYTE(curPat)) {
            if (!firstMatch) firstMatch = pCur;
            curPat += (((char)curPat[0] == '?' && (char)curPat[1] == '?') || *curPat != (uint8_t)'?') ? 2 : 1;
            if (!*curPat) return firstMatch;
            curPat++;
            if (!*curPat) return firstMatch;
        } else if (firstMatch) {
            pCur = firstMatch;
            curPat = (const unsigned char *)pattern;
            firstMatch = 0;
        }
    }
    return 0;
}

static uintptr_t MirStarLuaSkinsFindPatternLegacyRange(const char *imageName, const char *pattern) {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, imageName)) continue;
        const mach_header_64 *header = (const mach_header_64 *)_dyld_get_image_header(i);
        if (!header) return 0;

        const load_command *cmd = (const load_command *)((const uint8_t *)header + sizeof(mach_header_64));
        uintptr_t start = (uintptr_t)header;
        uintptr_t end = start;
        for (uint32_t j = 0; j < header->ncmds; j++) {
            if (cmd->cmd == LC_SEGMENT_64) {
                const segment_command_64 *seg = (const segment_command_64 *)cmd;
                uintptr_t segEnd = (uintptr_t)header + seg->vmaddr + seg->vmsize;
                if (segEnd > end) end = segEnd;
            }
            cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
        if (!end || end <= start) return 0;
        if ((end - start) > 0x20000000ULL) {
            return 0;
        }
        return MirStarLuaSkinsScanPatternRange(start, end, pattern);
    }
    return 0;
}

static uintptr_t MirStarLuaSkinsFindPatternInReadableSegments(const char *imageName, const char *pattern) {
    const mach_header_64 *header = nullptr;
    intptr_t slide = 0;
    if (!MirStarLuaSkinsGetImageInfo(imageName, &header, &slide) || !header) return 0;

    const load_command *cmd = (const load_command *)((const uint8_t *)header + sizeof(mach_header_64));
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (cmd->cmd == LC_SEGMENT_64) {
            const segment_command_64 *seg = (const segment_command_64 *)cmd;
            if (seg->vmsize > 0 && (seg->initprot & VM_PROT_READ)) {
                uintptr_t start = (uintptr_t)(slide + (intptr_t)seg->vmaddr);
                uintptr_t end = start + (uintptr_t)seg->vmsize;
                if (start && end > start) {
                    uintptr_t hit = MirStarLuaSkinsScanPatternRange(start, end, pattern);
                    if (hit) return hit;
                }
            }
        }
        cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return 0;
}

static uintptr_t MirStarLuaSkinsFindPattern(const char *imageName, const char *pattern) {
    uintptr_t hit = MirStarLuaSkinsFindPatternLegacyRange(imageName, pattern);
    if (hit) return hit;
    return MirStarLuaSkinsFindPatternInReadableSegments(imageName, pattern);
}

static bool MirStarPtrReadable(const void *p, size_t n) {
    if (!p || n == 0) return false;
    vm_address_t addr = (vm_address_t)(uintptr_t)p;
    vm_size_t size = 0;
    natural_t depth = 0;
    struct vm_region_submap_info_64 info;
    mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
    kern_return_t kr = vm_region_recurse_64(mach_task_self(), &addr, &size, &depth,
                                           (vm_region_info_t)&info, &count);
    if (kr != KERN_SUCCESS) return false;
    if (!(info.protection & VM_PROT_READ)) return false;
    const uintptr_t start = (uintptr_t)p;
    const uintptr_t end = start + n;
    return start >= (uintptr_t)addr && end <= ((uintptr_t)addr + (uintptr_t)size);
}

static bool MirStarLuaSkinsLuaRuntimeReady(void);

static bool MirStarDirectLuaAllowed(void) {
    return g_luaSkinsInjectInFlight || g_luaSkinsInjected || MirStarLuaSkinsLuaRuntimeReady();
}

static bool MirStarGetTextSegmentRange(const mach_header_64 *hdr, intptr_t slide,
                                       uintptr_t *outStart, uintptr_t *outEnd) {
    if (outStart) *outStart = 0;
    if (outEnd) *outEnd = 0;
    if (!hdr) return false;
    const load_command *cmd = (const load_command *)((const uint8_t *)hdr + sizeof(mach_header_64));
    for (uint32_t i = 0; i < hdr->ncmds; i++) {
        if (cmd->cmd == LC_SEGMENT_64) {
            const segment_command_64 *seg = (const segment_command_64 *)cmd;
            if (strncmp(seg->segname, "__TEXT", 16) == 0 && seg->vmsize > 0) {
                uintptr_t start = (uintptr_t)(slide + (intptr_t)seg->vmaddr);
                uintptr_t end = start + (uintptr_t)seg->vmsize;
                if (outStart) *outStart = start;
                if (outEnd) *outEnd = end;
                return end > start;
            }
        }
        cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return false;
}

static bool MirStarGetSectionRange(const mach_header_64 *hdr, intptr_t slide,
                                   const char *segName, const char *sectName,
                                   uintptr_t *outStart, uintptr_t *outEnd) {
    if (outStart) *outStart = 0;
    if (outEnd) *outEnd = 0;
    if (!hdr || !segName || !sectName) return false;
    const load_command *cmd = (const load_command *)((const uint8_t *)hdr + sizeof(mach_header_64));
    for (uint32_t i = 0; i < hdr->ncmds; i++) {
        if (cmd->cmd == LC_SEGMENT_64) {
            const segment_command_64 *seg = (const segment_command_64 *)cmd;
            if (strncmp(seg->segname, segName, 16) == 0) {
                const section_64 *sects = (const section_64 *)(seg + 1);
                for (uint32_t j = 0; j < seg->nsects; j++) {
                    if (strncmp(sects[j].sectname, sectName, 16) == 0 && sects[j].size > 0) {
                        uintptr_t start = (uintptr_t)(slide + (intptr_t)sects[j].addr);
                        uintptr_t end = start + (uintptr_t)sects[j].size;
                        if (outStart) *outStart = start;
                        if (outEnd) *outEnd = end;
                        return end > start;
                    }
                }
            }
        }
        cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return false;
}

static bool MirStarPtrInRange(const void *p, uintptr_t lo, uintptr_t hi) {
    const uintptr_t u = (uintptr_t)p;
    return p && lo && hi > lo && u >= lo && u < hi && MirStarPtrReadable(p, 4);
}

static uintptr_t MirStarResolveADRPAddAt(uintptr_t adrpPc, uintptr_t addPc) {
    const uint32_t adrp = *(const uint32_t *)adrpPc;
    const uint32_t addw = *(const uint32_t *)addPc;
    if ((adrp & 0x9F000000u) != 0x90000000u) return 0;
    if ((addw & 0xFFC00000u) != 0x91000000u) return 0;
    const uint32_t rd = adrp & 0x1Fu;
    const uint32_t rn = (addw >> 5) & 0x1Fu;
    if (rn != rd) return 0;
    int64_t immlo = (adrp >> 29) & 0x3;
    int64_t immhi = (adrp >> 5) & 0x7FFFF;
    int64_t imm = (immhi << 2) | immlo;
    if (imm & (1LL << 20)) imm -= (1LL << 21);
    const uintptr_t page = (adrpPc & ~0xFFFULL) + (uintptr_t)(imm << 12);
    return page + ((addw >> 10) & 0xFFFu);
}

static int MirStarResolveFrontendHUDTickVtIdx(uintptr_t *outTextStart, uintptr_t *outTextEnd) {
    static std::atomic<int> sCachedIdx{-1};
    static uintptr_t sTextStart = 0;
    static uintptr_t sTextEnd = 0;

    int cached = sCachedIdx.load(std::memory_order_acquire);
    if (cached != -1) {
        if (outTextStart) *outTextStart = sTextStart;
        if (outTextEnd) *outTextEnd = sTextEnd;
        return cached > 0 ? cached : -1;
    }

    MirStarScopedLock resolverLock(&g_resolverMutex);
    cached = sCachedIdx.load(std::memory_order_acquire);
    if (cached != -1) {
        if (outTextStart) *outTextStart = sTextStart;
        if (outTextEnd) *outTextEnd = sTextEnd;
        return cached > 0 ? cached : -1;
    }

    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (!MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
        return -1;
    }

    uintptr_t tStart = 0, tEnd = 0;
    if (!MirStarGetSectionRange(hdr, slide, "__TEXT", "__text", &tStart, &tEnd)) {
        if (!MirStarGetTextSegmentRange(hdr, slide, &tStart, &tEnd)) return -1;
    }
    sTextStart = tStart;
    sTextEnd = tEnd;
    if (outTextStart) *outTextStart = tStart;
    if (outTextEnd) *outTextEnd = tEnd;

    uintptr_t cStart = 0, cEnd = 0;
    if (!MirStarGetSectionRange(hdr, slide, "__TEXT", "__cstring", &cStart, &cEnd)) {
        MirStarGetTextSegmentRange(hdr, slide, &cStart, &cEnd);
    }
    if (!cStart || cEnd <= cStart) {
        sCachedIdx.store(-2, std::memory_order_release);
        return -1;
    }

    static const char kNeedle[] = "Client_BackendHUDTick";
    const void *strHit = memmem((const void *)cStart, (size_t)(cEnd - cStart), kNeedle, sizeof(kNeedle));
    if (!strHit) {
        sCachedIdx.store(-2, std::memory_order_release);
        return -1;
    }
    const uintptr_t strAddr = (uintptr_t)strHit;

    int resolved = -2;
    for (uintptr_t pc = tStart; pc + 48u <= tEnd && resolved < 0; pc += 4u) {
        const uint32_t w0 = *(const uint32_t *)pc;
        if ((w0 & 0x9F000000u) != 0x90000000u) continue;
        for (int k = 1; k <= 2 && (pc + (uintptr_t)k * 4u) < tEnd; k++) {
            const uintptr_t addPc = pc + (uintptr_t)k * 4u;
            if (MirStarResolveADRPAddAt(pc, addPc) != strAddr) continue;

            for (int j = 1; j <= 16 && (addPc + (uintptr_t)j * 4u) < tEnd; j++) {
                const uintptr_t blPc = addPc + (uintptr_t)j * 4u;
                const uint32_t bw = *(const uint32_t *)blPc;
                if ((bw & 0xFC000000u) != 0x94000000u) continue;
                int64_t imm26 = (int64_t)(bw & 0x03FFFFFFu);
                if (imm26 & (1LL << 25)) imm26 -= (1LL << 26);
                const uintptr_t callee = (uintptr_t)((int64_t)blPc + (imm26 << 2));
                if (callee < tStart || callee + 96u > tEnd) continue;

                const uint32_t *cw = (const uint32_t *)callee;
                for (int m = 0; m < 20 && resolved < 0; m++) {
                    if ((cw[m] & 0xFFFFFFE0u) != 0xF9400000u) continue; // ldr xN, [x0]
                    const uint32_t regN = cw[m] & 0x1Fu;
                    if (regN == 31u) continue;
                    for (int d1 = 1; d1 <= 2 && (m + d1) < 22 && resolved < 0; d1++) {
                        const uint32_t lw = cw[m + d1];
                        if ((lw & 0xFFC003E0u) != (0xF9400000u | (regN << 5))) continue;
                        const uint32_t regM = lw & 0x1Fu;
                        const uint32_t byteOff = ((lw >> 10) & 0xFFFu) * 8u;
                        if (byteOff < 0x200u || byteOff >= 0x1000u) continue;
                        for (int d2 = 1; d2 <= 2 && (m + d1 + d2) < 24; d2++) {
                            if (cw[m + d1 + d2] == (0xD63F0000u | (regM << 5))) {
                                resolved = (int)(byteOff / 8u);
                                break;
                            }
                        }
                    }
                }
                if (resolved > 0) break;
            }
        }
    }

    sCachedIdx.store(resolved, std::memory_order_release);
    if (resolved > 0) {
        g_hudTickVtIdx = resolved;
        NSLog(@"[MirStarLuaSkins] Dynamic FrontendHUD Tick vtable[%d] (+0x%x) resolved via Client_BackendHUDTick",
              resolved, resolved * 8);
        return resolved;
    }
    return -1;
}

static bool MirStarResolveLuaCApi(void) {
    if (g_luaL_loadbufferx && g_lua_pcallk_raw && g_lua_settop) return true;
    MirStarScopedLock resolverLock(&g_resolverMutex);
    if (g_luaL_loadbufferx && g_lua_pcallk_raw && g_lua_settop) return true;
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (!MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
        g_luaSkinsResolveState = 3;
        return false;
    }

    uintptr_t textStart = 0, textEnd = 0;
    if (!MirStarGetTextSegmentRange(hdr, slide, &textStart, &textEnd)) {
        g_luaSkinsResolveState = 3;
        return false;
    }

    void *pcall = nullptr;
    void *settop = nullptr;
    void *load = nullptr;

    // 1. Universal 100% unique signature for lua_pcallk across ALL regions (GL, VNG, TW, KR) & versions
    static const char kPatLuaPCallK[] =
        "FF 03 01 D1 F6 57 01 A9 F4 4F 02 A9 FD 7B 03 A9 FD C3 00 91 F4 03 02 AA F3 03 00 AA 83 01 00 34 68 12 40 F9 7F 04 00 71";
    uintptr_t hitPCall = MirStarLuaSkinsScanPatternRange(textStart, textEnd, kPatLuaPCallK);
    if (!hitPCall) {
        hitPCall = MirStarLuaSkinsScanPatternRange(
            textStart, textEnd,
            "FF 03 01 D1 F6 57 01 A9 F4 4F 02 A9 FD 7B 03 A9 FD C3 00 91 F4 03 02 AA F3 03 00 AA");
    }
    if (hitPCall) {
        pcall = (void *)hitPCall;
    }

    // 2. Universal 100% unique signature for lua_settop across ALL regions (GL, VNG, TW, KR) & versions
    static const char kPatLuaSetTop[] =
        "C1 04 F8 37 08 10 40 F9 09 01 40 F9 28 51 21 8B 08 41 00 91 0A 08 40 F9 5F 01 08 EB";
    if (hitPCall) {
        uintptr_t lo = (hitPCall > textStart + 0x10000) ? (hitPCall - 0x10000) : textStart;
        uintptr_t hi = (hitPCall + 0x10000 < textEnd) ? (hitPCall + 0x10000) : textEnd;
        uintptr_t hitSetTop = MirStarLuaSkinsScanPatternRange(lo, hi, kPatLuaSetTop);
        if (hitSetTop) settop = (void *)hitSetTop;
    }
    if (!settop) {
        uintptr_t hitSetTop = MirStarLuaSkinsScanPatternRange(textStart, textEnd, kPatLuaSetTop);
        if (hitSetTop) settop = (void *)hitSetTop;
    }

    // 3. Universal signature for luaL_loadbufferx via adjacent getS (+0x2C) near lua_pcallk
    static const char kPatLuaGetS[] =
        "28 04 40 F9 A8 00 00 B4 48 00 00 F9 3F 04 00 F9 20 00 40 F9 C0 03 5F D6 00 00 80 D2 C0 03 5F D6";
    if (hitPCall) {
        uintptr_t lo = (hitPCall > textStart + 0x4000) ? (hitPCall - 0x4000) : textStart;
        uintptr_t hi = (hitPCall + 0x10000 < textEnd) ? (hitPCall + 0x10000) : textEnd;
        uintptr_t hitGetS = MirStarLuaSkinsScanPatternRange(lo, hi, kPatLuaGetS);
        if (hitGetS && hitGetS >= textStart + 0x2C) {
            uintptr_t candLoad = hitGetS - 0x2C;
            if (MirStarPtrReadable((const void *)candLoad, 4) && *(const uint32_t *)candLoad == 0xD10083FFu) {
                load = (void *)candLoad;
            }
        }
        if (!load) {
            uintptr_t hitLoad = MirStarLuaSkinsScanPatternRange(
                hitPCall, hi, "FF 83 00 D1 FD 7B 01 A9 FD 43 00 91 E1 0B 00 A9");
            if (hitLoad) load = (void *)hitLoad;
        }
    }
    if (!load) {
        uintptr_t hitGetS = MirStarLuaSkinsScanPatternRange(textStart, textEnd, kPatLuaGetS);
        if (hitGetS && hitGetS >= textStart + 0x2C) {
            uintptr_t candLoad = hitGetS - 0x2C;
            if (MirStarPtrReadable((const void *)candLoad, 4) && *(const uint32_t *)candLoad == 0xD10083FFu) {
                load = (void *)candLoad;
            }
        }
    }

    // Fallback to 4.7.0 GL VAs only if pattern scan ever missed
    if (!load) load = (void *)(kUnslidLuaLLoadBufferx + (uintptr_t)slide);
    if (!pcall) pcall = (void *)(kUnslidLuaPCallK + (uintptr_t)slide);
    if (!settop) settop = (void *)(kUnslidLuaSetTop + (uintptr_t)slide);

    if (!MirStarPtrReadable(load, 4)) {
        NSLog(@"[MirStarLuaSkins] luaL_loadbufferx not readable at %p", load);
        g_luaSkinsResolveState = 4;
        return false;
    }
    if (!MirStarPtrReadable(pcall, 4)) {
        NSLog(@"[MirStarLuaSkins] lua_pcallk not readable at %p", pcall);
        g_luaSkinsResolveState = 5;
        return false;
    }
    if (!MirStarPtrReadable(settop, 4)) {
        NSLog(@"[MirStarLuaSkins] lua_settop not readable at %p", settop);
        g_luaSkinsResolveState = 6;
        return false;
    }
    const uint32_t loadWord = *(const uint32_t *)load;
    const uint32_t pcallWord = *(const uint32_t *)pcall;
    const bool prologueMatch = (loadWord == 0xD10083FFu) && (pcallWord == 0xD10103FFu);
    if (!prologueMatch) {
        NSLog(@"[MirStarLuaSkins] Lua C API prologue mismatch loadWord=%08x pcallWord=%08x",
              loadWord, pcallWord);
        g_luaSkinsResolveState = 2;
        return false;
    }
    g_luaL_loadbufferx = (MirStar_luaL_loadbufferx_t)load;
    g_lua_pcallk_raw = (MirStar_lua_pcallk_t)pcall;
    g_lua_pcallk = g_lua_pcallk_raw;
    g_lua_settop = (MirStar_lua_settop_t)settop;
    g_luaPCallKHookInstalled = false;
    g_luaSkinsResolveState = 1;
    NSLog(@"[MirStarLuaSkins] Lua C API resolved 100%% dynamically: load=%p pcallk=%p settop=%p slide=0x%lx",
          load, pcall, settop, (unsigned long)slide);
    return true;
}

static inline bool MirStarPtrFastHeap(const void *p) {
    const uintptr_t u = (uintptr_t)p;
    return p && ((u & 0x7ULL) == 0) && u >= 0x100000000ULL && u < 0x10000000000ULL;
}

static bool MirStarPtrLooksHeap(void *p) {
    const uintptr_t u = (uintptr_t)p;
    if (!p || (u & 0x7ULL)) return false;
    if (u < 0x100000000ULL || u >= 0x10000000000ULL) return false;
    return MirStarPtrReadable(p, 8);
}

static bool MirStarSaneLuaStack(void *stk, void *tp, void *lst) {
    const uintptr_t s = (uintptr_t)stk;
    const uintptr_t t = (uintptr_t)tp;
    const uintptr_t l = (uintptr_t)lst;
    return s && t && l && s <= t && t <= l && (l - s) < 0x4000000ULL;
}

static bool MirStarLooksLikeLuaStateStrict(void *L) {
    if (!MirStarPtrLooksHeap(L) || !MirStarPtrReadable(L, 0x60)) return false;
    if (*reinterpret_cast<uint8_t *>((uint8_t *)L + 0x8) != 8u) return false;
    void *top = *reinterpret_cast<void **>((uint8_t *)L + 0x10);
    void *lG = *reinterpret_cast<void **>((uint8_t *)L + 0x18);
    if (!MirStarPtrLooksHeap(top) || !MirStarPtrLooksHeap(lG)) return false;
    void *last53 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    void *stk53 = *reinterpret_cast<void **>((uint8_t *)L + 0x38);
    if (MirStarPtrLooksHeap(stk53) && MirStarPtrLooksHeap(last53) &&
        MirStarSaneLuaStack(stk53, top, last53)) {
        return true;
    }
    void *last54 = *reinterpret_cast<void **>((uint8_t *)L + 0x28);
    void *stk54 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    return MirStarPtrLooksHeap(stk54) && MirStarPtrLooksHeap(last54) &&
           MirStarSaneLuaStack(stk54, top, last54);
}

static bool MirStarLooksLikeLuaStateSoft(void *L) {
    if (!MirStarPtrLooksHeap(L) || !MirStarPtrReadable(L, 0x60)) return false;
    void *top = *reinterpret_cast<void **>((uint8_t *)L + 0x10);
    void *lG = *reinterpret_cast<void **>((uint8_t *)L + 0x18);
    if (!MirStarPtrLooksHeap(top) || !MirStarPtrLooksHeap(lG)) return false;
    int good = 0;
    for (int off = 0x10; off <= 0x48; off += 8) {
        if (MirStarPtrLooksHeap(*reinterpret_cast<void **>((uint8_t *)L + off))) good++;
    }
    if (good < 3) return false;
    void *last53 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    void *stk53 = *reinterpret_cast<void **>((uint8_t *)L + 0x38);
    if (MirStarPtrLooksHeap(stk53) && MirStarPtrLooksHeap(last53) &&
        MirStarSaneLuaStack(stk53, top, last53)) {
        return true;
    }
    void *last54 = *reinterpret_cast<void **>((uint8_t *)L + 0x28);
    void *stk54 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    return MirStarPtrLooksHeap(stk54) && MirStarPtrLooksHeap(last54) &&
           MirStarSaneLuaStack(stk54, top, last54);
}

static bool MirStarLooksLikeLuaState(void *L) {
    return MirStarLooksLikeLuaStateStrict(L) || MirStarLooksLikeLuaStateSoft(L);
}

static void *MirStarTryHostForL(void *host) {
    static const int kOffs[] = {0x50, 0x48, 0x58, 0x40, 0x60, 0x68, 0x70, 0x78, 0x80, 0x38};
    for (int off : kOffs) {
        if (!MirStarPtrReadable((uint8_t *)host + off, sizeof(void *))) continue;
        void *L = *reinterpret_cast<void **>((uint8_t *)host + off);
        if (MirStarLooksLikeLuaState(L)) {
            g_luaSkinsLastLOff = off;
            return L;
        }
    }
    return nullptr;
}

static bool MirStarDecodeGetByIndexFn(const uint32_t *w, uintptr_t fnVA, uintptr_t *outTable) {
    if ((w[0] & 0xFF80001F) != 0x7100001F) return false;
    const uint32_t imm = (w[0] >> 10) & 0xFFF;
    if (!(imm == 14 || imm == 16)) return false;
    if ((w[1] & 0xFF00001F) != 0x54000008) return false;
    if ((w[2] & 0x9F000000) != 0x90000000) return false;
    if ((w[3] & 0xFFC00000) != 0x91000000) return false;
    const uint32_t adrpRd = w[2] & 0x1F;
    const uint32_t addRn = (w[3] >> 5) & 0x1F;
    const uint32_t addRd = w[3] & 0x1F;
    if (adrpRd != addRn || addRd != adrpRd) return false;
    if ((w[4] & 0xFFE00C1F) != 0xF8600800 || (w[4] & 0x1F) != 0) return false;
    if (((w[4] >> 5) & 0x1F) != adrpRd) return false;
    if (w[5] != 0xD65F03C0) return false;

    const int64_t immlo = (w[2] >> 29) & 3;
    int64_t immhi = (w[2] >> 5) & 0x7FFFF;
    int64_t immPage = (immhi << 2) | immlo;
    if (immhi & (1 << 18)) immPage |= ~((1LL << 21) - 1);
    const uintptr_t page = (fnVA & ~0xFFFULL) + (uintptr_t)(immPage << 12);
    uint32_t imm12 = (w[3] >> 10) & 0xFFF;
    if ((w[3] >> 22) & 1) imm12 <<= 12;
    const uintptr_t table = page + imm12;
    if (!MirStarPtrReadable((const void *)table, 8 * (size_t)imm)) return false;
    int heapish = 0;
    for (uint32_t i = 0; i < imm && i < 16; i++) {
        void *e = *reinterpret_cast<void **>(table + (uintptr_t)i * 8);
        if (!e) continue;
        if (MirStarPtrLooksHeap(e)) heapish++;
    }
    if (heapish < 1) return false;
    if (outTable) *outTable = table;
    return true;
}

static void MirStarCollectGetByIndexCandidates(void **out, int maxOut, int *outCount) {
    *outCount = 0;
    if (!out || maxOut <= 0) return;
    MirStarScopedLock resolverLock(&g_resolverMutex);
    static const int kGetScanGen = 3;
    static int sCachedGen = 0;
    static void *sCached[24];
    static int sCachedN = -1;
    if (sCachedGen == kGetScanGen && sCachedN > 0) {
        for (int i = 0; i < sCachedN && i < maxOut; i++) out[i] = sCached[i];
        *outCount = sCachedN < maxOut ? sCachedN : maxOut;
        return;
    }
    sCachedGen = kGetScanGen;
    sCachedN = -1;

    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (!MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
        return;
    }

    void *tmp[24];
    int n = 0;
    auto push = [&](void *fn) {
        if (!fn || n >= 24) return;
        for (int i = 0; i < n; i++) if (tmp[i] == fn) return;
        tmp[n++] = fn;
    };

    for (uintptr_t unslid : kUnslidLuaStateGetByIndex) {
        void *fn = (void *)(unslid + (uintptr_t)slide);
        if (!MirStarPtrReadable(fn, 32)) continue;
        uintptr_t table = 0;
        if (!MirStarDecodeGetByIndexFn((const uint32_t *)fn, (uintptr_t)fn, &table)) continue;
        push(fn);
    }

    if (n == 0) {
        const load_command *cmd = (const load_command *)((const uint8_t *)hdr + sizeof(mach_header_64));
        for (uint32_t ci = 0; ci < hdr->ncmds; ci++) {
            if (cmd->cmd == LC_SEGMENT_64) {
                const segment_command_64 *seg = (const segment_command_64 *)cmd;
                if (strncmp(seg->segname, "__TEXT", 16) == 0 &&
                    (seg->initprot & VM_PROT_EXECUTE) && seg->vmsize > 64) {
                    uintptr_t start = (uintptr_t)(slide + (intptr_t)seg->vmaddr);
                    uintptr_t end = start + (uintptr_t)seg->vmsize;
                    for (uintptr_t p = start; p + 32 < end && n < 24; p += 4) {
                        uintptr_t table = 0;
                        if (!MirStarDecodeGetByIndexFn((const uint32_t *)p, p, &table)) continue;
                        push((void *)p);
                    }
                }
            }
            cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
    }

    if (n > 0) {
        sCachedN = n;
        for (int i = 0; i < n; i++) sCached[i] = tmp[i];
    }
    for (int i = 0; i < n && i < maxOut; i++) out[i] = tmp[i];
    *outCount = n < maxOut ? n : maxOut;
}

static void *MirStarTryGetFnForL(MirStar_LuaStateGetByIndex_t getFn) {
    if (!getFn) return nullptr;
    for (int i = 0; i < 16; i++) {
        void *host = nullptr;
        @try {
            host = getFn(i);
        } @catch (__unused NSException *e) {
            host = nullptr;
        }
        if (!host) continue;
        g_luaSkinsLastGetHost++;
        if (!MirStarPtrLooksHeap(host)) continue;
        if (void *L = MirStarTryHostForL(host)) {
            g_luaSkinsLastHostOff = -2;
            g_luaPreferredL = L;
            return L;
        }
        if (MirStarLooksLikeLuaState(host)) {
            g_luaSkinsLastLOff = 0;
            g_luaSkinsLastHostOff = -2;
            g_luaPreferredL = host;
            return host;
        }
    }
    return nullptr;
}

static void *MirStarGetLuaStateAndroidStyle(void) {
    if (g_luaStateGetByIndex) {
        if (void *L = MirStarTryGetFnForL(g_luaStateGetByIndex)) return L;
    }
    void *cands[24];
    int n = 0;
    MirStarCollectGetByIndexCandidates(cands, 24, &n);
    g_luaSkinsLastGetCand = n;
    g_luaSkinsLastGetTried = 0;
    g_luaSkinsLastGetHost = 0;
    NSLog(@"[MirStarLuaSkins] get(i) candidates=%d", n);
    for (int c = 0; c < n; c++) {
        g_luaSkinsLastGetTried++;
        auto getFn = (MirStar_LuaStateGetByIndex_t)cands[c];
        if (void *L = MirStarTryGetFnForL(getFn)) {
            g_luaStateGetByIndex = getFn;
            NSLog(@"[MirStarLuaSkins] Android-style L via cand#%d get=%p L=%p Loff=%d hosts=%d",
                  c, cands[c], L, g_luaSkinsLastLOff, g_luaSkinsLastGetHost);
            return L;
        }
    }
    return nullptr;
}

static void *MirStarGetLuaStateFromLsw(void *lsw) {
    if (!lsw) return nullptr;
    static void *sCachedL = nullptr;
    static void *sCachedLsw = nullptr;
    static int sCachedLOff = -1;
    static int sCachedHostOff = -1;
    if (sCachedL && sCachedLsw == lsw && sCachedLOff >= 0 && MirStarLooksLikeLuaState(sCachedL)) {
        g_luaSkinsLastLOff = sCachedLOff;
        g_luaSkinsLastHostOff = sCachedHostOff;
        g_luaPreferredL = sCachedL;
        return sCachedL;
    }

    if (void *L = MirStarTryHostForL(lsw)) {
        g_luaSkinsLastHostOff = 0;
        sCachedL = L;
        sCachedLsw = lsw;
        sCachedLOff = g_luaSkinsLastLOff;
        sCachedHostOff = 0;
        g_luaPreferredL = L;
        return L;
    }
    if (MirStarLooksLikeLuaState(lsw)) {
        g_luaSkinsLastLOff = 0;
        g_luaSkinsLastHostOff = 0;
        sCachedL = lsw;
        sCachedLsw = lsw;
        sCachedLOff = 0;
        sCachedHostOff = 0;
        g_luaPreferredL = lsw;
        return lsw;
    }

    for (int fo = 0x28; fo <= 0xF0; fo += 8) {
        if (!MirStarPtrReadable((uint8_t *)lsw + fo, sizeof(void *))) continue;
        void *inner = *reinterpret_cast<void **>((uint8_t *)lsw + fo);
        if (!MirStarPtrLooksHeap(inner) || inner == lsw) continue;
        if (MirStarLooksLikeLuaState(inner)) {
            g_luaSkinsLastLOff = fo;
            g_luaSkinsLastHostOff = fo;
            sCachedL = inner;
            sCachedLsw = lsw;
            sCachedLOff = fo;
            sCachedHostOff = fo;
            g_luaPreferredL = inner;
            return inner;
        }
        if (void *L = MirStarTryHostForL(inner)) {
            g_luaSkinsLastHostOff = fo;
            sCachedL = L;
            sCachedLsw = lsw;
            sCachedLOff = g_luaSkinsLastLOff;
            sCachedHostOff = fo;
            g_luaPreferredL = L;
            return L;
        }
    }

    sCachedL = nullptr;
    sCachedLsw = nullptr;
    sCachedLOff = -1;
    sCachedHostOff = -1;
    return nullptr;
}

static bool MirStarLuaStateSafeToRun(void *L) {
    if (!MirStarLooksLikeLuaState(L)) return false;
    void *top = *reinterpret_cast<void **>((uint8_t *)L + 0x10);
    void *last53 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    void *stk53 = *reinterpret_cast<void **>((uint8_t *)L + 0x38);
    if (MirStarPtrLooksHeap(stk53) && MirStarPtrLooksHeap(last53) &&
        MirStarSaneLuaStack(stk53, top, last53)) {
        return ((uintptr_t)last53 - (uintptr_t)top) >= 32ULL;
    }
    void *last54 = *reinterpret_cast<void **>((uint8_t *)L + 0x28);
    void *stk54 = *reinterpret_cast<void **>((uint8_t *)L + 0x30);
    if (MirStarPtrLooksHeap(stk54) && MirStarPtrLooksHeap(last54) &&
        MirStarSaneLuaStack(stk54, top, last54)) {
        return ((uintptr_t)last54 - (uintptr_t)top) >= 32ULL;
    }
    return false;
}

static bool MirStarExecuteLuaOnState(void *L, const char *script, const char *name) {
    if (!L || !script || !g_luaL_loadbufferx || !g_lua_pcallk_raw || !g_lua_settop) return false;
    if (!MirStarLuaStateSafeToRun(L)) return false;
    const size_t len = strlen(script);
    int lr = g_luaL_loadbufferx(L, script, len, name ? name : "MirStar", "t");
    g_luaSkinsLastLoadRc = lr;
    if (lr != 0) {
        g_lua_settop(L, -2);
        return false;
    }
    int pr = g_lua_pcallk_raw(L, 0, 0, 0, 0, nullptr);
    g_luaSkinsLastPcallRc = pr;
    if (pr != 0) g_lua_settop(L, -2);
    return pr == 0;
}

static bool MirStarExecuteLuaDirect(void *L, const char *script, const char *name) {
    g_luaBridgeLastBusy = false;
    if (!script || !MirStarDirectLuaAllowed()) return false;
    if (!MirStarResolveLuaCApi()) return false;
    if (!L) L = g_luaPreferredL;
    if (!L || !MirStarLooksLikeLuaState(L)) return false;
    if (g_luaSkinsLastLOff < 0) {
        NSLog(@"[MirStarLuaSkins] refuse direct Lua: unset Loff L=%p", L);
        return false;
    }
    g_luaSkinsLastL = L;
    g_luaPreferredL = L;

    bool ok = false;
    g_luaBridgeFailReason = 0;
    pthread_t gt = g_ueGameThread.load(std::memory_order_acquire);
    const bool isPinnedGameThread = (pthread_main_np() == 0) && gt && pthread_equal(pthread_self(), gt);
    if (isPinnedGameThread) {
        ok = MirStarExecuteLuaOnState(L, script, name);
    } else {
        // Called from Thread 0 or any non-GameThread (e.g. MTKView render thread):
        // MUST dispatch strictly to GameThread via Heap Shadow VTable.
        // Never fall back to running Lua directly off-GameThread!
        pthread_mutex_lock(&g_luaDispatchMutex);
        const bool wasAttachedBefore = (g_shadowVtCount.load(std::memory_order_acquire) > 0);
        if (!wasAttachedBefore ||
            !g_hudTickHookInstalled ||
            g_luaBridgeNeedsRefresh.exchange(false, std::memory_order_acq_rel)) {
            MirStarEnsureGameThreadBridge(true);
        }

        bool dispatched = false;
        if (g_shadowVtCount.load(std::memory_order_acquire) > 0 &&
            g_luaPendingState.load(std::memory_order_acquire) == 0) {
            g_luaPendingScriptBuf.assign(script);
            g_luaPendingNameBuf.assign(name ? name : "MirStar");
            g_luaPendingL.store(L, std::memory_order_release);
            g_luaPendingScript.store(g_luaPendingScriptBuf.c_str(), std::memory_order_release);
            g_luaPendingName.store(g_luaPendingNameBuf.c_str(), std::memory_order_release);
            g_luaPendingResult.store(0, std::memory_order_release);
            g_luaPendingState.store(1, std::memory_order_release);

            for (int i = 0; i < 800; i++) { // wait up to 400ms for GameThread Tick/ProcessEvent
                if (g_luaPendingState.load(std::memory_order_acquire) == 3) break;
                usleep(500);
            }
            int st = g_luaPendingState.load(std::memory_order_acquire);
            if (st == 3) {
                ok = (g_luaPendingResult.load(std::memory_order_acquire) != 0);
                g_luaPendingState.store(0, std::memory_order_release);
                dispatched = true;
            } else {
                int expected = 1;
                if (!g_luaPendingState.compare_exchange_strong(expected, 0, std::memory_order_acq_rel)) {
                    while (g_luaPendingState.load(std::memory_order_acquire) != 3) {
                        usleep(200);
                    }
                    ok = (g_luaPendingResult.load(std::memory_order_acquire) != 0);
                    g_luaPendingState.store(0, std::memory_order_release);
                    dispatched = true;
                }
            }
        }
        g_luaPendingExpect = nullptr;
        g_luaPendingScript.store(nullptr, std::memory_order_release);
        g_luaPendingResult.store(0, std::memory_order_release);
        g_luaPendingScriptBuf.clear();
        pthread_mutex_unlock(&g_luaDispatchMutex);

        if (!wasAttachedBefore && g_luaSkinsInjected && !g_luaSkinsInjectInFlight) {
            MirStarDetachAllShadowVtables();
        }

        if (!dispatched) {
            g_luaBridgeNeedsRefresh.store(true, std::memory_order_release);
            g_luaBridgeLastBusy = true;
            g_luaBridgeFailReason = 1;
            NSLog(@"[MirStarLuaSkins] GameThread bridge busy/pending (%s), deferring (no Thread-0 Lua)",
                  name ? name : "MirStar");
            return false;
        }
    }

    if (!ok) {
        if (g_luaSkinsLastLoadRc != 0 && g_luaSkinsLastLoadRc != -99) {
            g_luaBridgeFailReason = 2;
        } else if (g_luaSkinsLastPcallRc != 0 && g_luaSkinsLastPcallRc != -99) {
            g_luaBridgeFailReason = 3;
        }
    }
    g_luaSkinsLastDirect = ok ? 1 : ((g_luaSkinsLastLoadRc >= 0 || g_luaSkinsLastPcallRc >= 0) ? 1 : 0);
    return ok;
}

static bool MirStarDirectFlushPending(void) {
    return false;
}

static uintptr_t MirStarLuaSkinsResolveADRP(uintptr_t instr) {
    uint32_t adrp = *(const uint32_t *)instr;
    uint32_t next = *(const uint32_t *)(instr + 4);
    if ((adrp & 0x9F000000u) != 0x90000000u) return 0;
    int64_t immlo = (adrp >> 29) & 0x3;
    int64_t immhi = (adrp >> 5) & 0x7FFFF;
    int64_t imm = (immhi << 2) | immlo;
    if (imm & (1LL << 20)) imm -= (1LL << 21);
    uintptr_t page = (instr & ~0xFFFULL) + (uintptr_t)(imm << 12);
    if ((next & 0xFFC00000u) == 0x91000000u) return page + ((next >> 10) & 0xFFFu);
    if ((next & 0xFFC00000u) == 0xF9400000u) return page + (((next >> 10) & 0xFFFu) * 8u);
    return 0;
}

// 4.7.0 fallback VAs per region bundle (used only if dynamic __TEXT signature scan misses).
struct MirStarSdkOff {
    const char *region;
    uintptr_t guObject;
    uintptr_t gNamesFn;
};

static const MirStarSdkOff *MirStarSdkForBundle(NSString **outBundle) {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (outBundle) *outBundle = bid;
    NSString *low = [bid lowercaseString];

    // vn 4.7.0
    static const MirStarSdkOff kVn = {
        "vn", 0x10AAAC2E8ULL, 0x105231F04ULL
    };
    // rekoo (TW)
    static const MirStarSdkOff kRekoo = {
        "rekoo", 0x10AB65E18ULL, 0x1052EA1B0ULL
    };
    // krmobile (KR)
    static const MirStarSdkOff kKr = {
        "krmobile", 0x10AB86B98ULL, 0x105311120ULL
    };
    // ig (GL 4.7.0)
    static const MirStarSdkOff kIg = {
        "ig", 0x10AEEA7E8ULL, 0x105487F70ULL
    };

    if ([low isEqualToString:@"vn.vng.pubgmobile"] || [low isEqualToString:@"com.vng.pubgmobile"] || [low containsString:@"vng.pubg"])
        return &kVn;
    if ([low isEqualToString:@"com.rekoo.pubgm"] || [low containsString:@"rekoo"])
        return &kRekoo;
    if ([low isEqualToString:@"com.pubg.krmobile"] || [low containsString:@"krmobile"])
        return &kKr;
    if ([low isEqualToString:@"com.tencent.ig"] || [low hasSuffix:@".ig"] ||
        [low isEqualToString:@"com.pubg.imobile"])
        return &kIg;
    return &kIg;
}

static intptr_t MirStarGameSlide(void) {
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (!MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr)
        return 0;
    return slide;
}

static FUObjectArray *MirStarLuaSkinsFindGUObjectArray(void) {
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) && hdr) {
        uintptr_t textLo = 0, textHi = 0;
        if (MirStarGetTextSegmentRange(hdr, slide, &textLo, &textHi) && textHi > textLo + 0x1000000) {
            uintptr_t hit = MirStarLuaSkinsScanPatternRange(
                textLo + 0x1000000, textHi,
                "29 09 40 F9 0A 03 80 52 08 25 2A 9B 08 2D 40 39");
            if (hit && hit >= textLo + 8) {
                uintptr_t resolved = MirStarLuaSkinsResolveADRP(hit - 8);
                if (resolved > textHi && MirStarPtrReadable((const void *)resolved, sizeof(void *))) {
                    return (FUObjectArray *)resolved;
                }
            }
        }
    }

    NSString *bid = nil;
    const MirStarSdkOff *off = MirStarSdkForBundle(&bid);
    if (!off) return nullptr;
    void *addr = (void *)(off->guObject + (uintptr_t)MirStarGameSlide());
    if (!MirStarPtrReadable(addr, sizeof(void *))) return nullptr;
    return (FUObjectArray *)addr;
}

static TNameEntryArray *MirStarLuaSkinsFindGNames(void) {
    void *fn = nullptr;
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (MirStarLuaSkinsGetImageInfo("ShadowTrackerExtra", &hdr, &slide) && hdr) {
        uintptr_t textLo = 0, textHi = 0;
        if (MirStarGetTextSegmentRange(hdr, slide, &textLo, &textHi) && textHi > textLo + 0x3000000) {
            uintptr_t hit = MirStarLuaSkinsScanPatternRange(
                textLo + 0x3000000, textHi,
                "FF C3 01 D1 F4 4F 05 A9 FD 7B 06 A9 FD 83 01 91 ? ? ? ? ? ? ? ? 08 01 40 F9 A8 83 1E F8 ? ? ? ? ? ? ? ? 08 FD DF 08 A8 04 00 36");
            if (hit) fn = (void *)hit;
        }
    }

    if (!fn) {
        NSString *bid = nil;
        const MirStarSdkOff *off = MirStarSdkForBundle(&bid);
        if (off) {
            fn = (void *)(off->gNamesFn + (uintptr_t)MirStarGameSlide());
        }
    }
    if (!fn || !MirStarPtrReadable(fn, 16)) return nullptr;
    using GNamesFn = TNameEntryArray *(*)();
    TNameEntryArray *names = nullptr;
    @try {
        names = ((GNamesFn)fn)();
    } @catch (__unused NSException *e) {
        names = nullptr;
    }
    return names;
}

static bool MirStarLuaSkinsEnsureSDKGlobals(void) {
    if (FName::GNames && UObject::GUObjectArray) {
        if (!g_luaSkinsSdkReadyLogged) {
            g_luaSkinsSdkReadyLogged = true;
            NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
            NSLog(@"[MirStarLuaSkins] SDK globals ready (shared/dynamic) bundle=%@ GNames=%p GUObject=%p",
                  bid, FName::GNames, UObject::GUObjectArray);
        }
        return true;
    }

    static CFAbsoluteTime lastTry = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (lastTry > 0.0 && (now - lastTry) < 5.0) return false;
    lastTry = now;

    if (!FName::GNames) {
        FName::GNames = MirStarLuaSkinsFindGNames();
    }
    if (!UObject::GUObjectArray) {
        UObject::GUObjectArray = MirStarLuaSkinsFindGUObjectArray();
    }

    if (FName::GNames && UObject::GUObjectArray) {
        if (!g_luaSkinsSdkReadyLogged) {
            g_luaSkinsSdkReadyLogged = true;
            NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
            NSLog(@"[MirStarLuaSkins] SDK ready bundle=%@ GNames=%p GUObject=%p",
                  bid, FName::GNames, UObject::GUObjectArray);
        }
        return true;
    }
    return false;
}

static USTExtraGameInstance *MirStarLuaSkinsGameInstance(void) {
    if (!MirStarLuaSkinsEnsureSDKGlobals()) return nullptr;

    UClass *giCls = USTExtraGameInstance::StaticClass();
    static USTExtraGameInstance *sCachedGi = nullptr;
    if (sCachedGi && MirStarPtrLooksHeap(sCachedGi) &&
        MirStarPtrReadable(sCachedGi, 0x30) &&
        (!giCls || sCachedGi->ClassPrivate == giCls)) {
        return sCachedGi;
    }
    sCachedGi = nullptr;

    static UFunction *getInstanceFunc = nullptr;
    if (!getInstanceFunc) {
        getInstanceFunc = UObject::FindObject<UFunction>(
            "Function ShadowTrackerExtra.STExtraGameInstance.GetInstance");
    }
    if (!getInstanceFunc) return nullptr;

    static UFunction *luaFunc = nullptr;
    if (!luaFunc) {
        luaFunc = UObject::FindObject<UFunction>("Function Basic.UAEGameInstance.LuaDoString");
    }
    static UFunction *hudLuaFunc = nullptr;
    if (!hudLuaFunc) {
        hudLuaFunc = UObject::FindObject<UFunction>("Function Client.GameFrontendHUD.LuaDoString");
    }
    if (!luaFunc && !hudLuaFunc) return nullptr;

    if (giCls) {
        static UObject *sCachedCdo = nullptr;
        if (!sCachedCdo || !MirStarPtrLooksHeap(sCachedCdo)) {
            sCachedCdo = giCls->GetDefaultObject();
        }
        if (sCachedCdo) {
            USTExtraGameInstance *inst = ((USTExtraGameInstance *)sCachedCdo)->GetInstance();
            if (inst && MirStarPtrLooksHeap(inst)) {
                sCachedGi = inst;
                return inst;
            }
        }
        if (UObject::GUObjectArray) {
            const int n = UObject::GetGlobalObjects().Num();
            const int lim = n > 120000 ? 120000 : n;
            for (int i = 0; i < lim; i++) {
                UObject *o = UObject::GetGlobalObjects().GetByIndex(i);
                if (!o || !MirStarPtrLooksHeap(o) || !o->IsA(giCls)) continue;
                if (o->GetName().find("Default__") != std::string::npos) continue;
                sCachedGi = static_cast<USTExtraGameInstance *>(o);
                return sCachedGi;
            }
        }
    }
    return nullptr;
}

static UGameFrontendHUD *MirStarLuaSkinsResolveLobbyHUD(USTExtraGameInstance *gameInst);
static ULuaStateWrapper *MirStarLuaSkinsQueryHudLsw(UGameFrontendHUD *hud);

static bool MirStarLuaSkinsLuaRuntimeReady(void) {
    if (g_luaSkinsInMatch.load(std::memory_order_acquire)) return false;
    if (g_luaSkinsSessionReady) return MirStarLuaSkinsGameInstance() != nullptr;
    USTExtraGameInstance *gi = MirStarLuaSkinsGameInstance();
    if (!gi) return false;
    UGameFrontendHUD *hud = MirStarLuaSkinsResolveLobbyHUD(gi);
    if (!hud || !MirStarPtrLooksHeap(hud)) return false;
    if (MirStarLuaSkinsQueryHudLsw(hud) != nullptr) return true;
    if (g_hudLswMemberOff > 0 && MirStarPtrReadable((uint8_t *)hud + g_hudLswMemberOff, sizeof(void *))) {
        void *mem = *reinterpret_cast<void **>((uint8_t *)hud + g_hudLswMemberOff);
        if (MirStarPtrLooksHeap(mem)) return true;
    }
    return false;
}

static NSString *MirStarLuaSkinsLobbyFlagPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSHomeDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_auto_lobby_ready"];
}

static NSString *MirStarLuaSkinsConfirmFlagPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSHomeDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_guns_confirm"];
}

static NSString *MirStarLuaSkinsNativeConfirmAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_guns_confirm.txt"];
}

static NSString *MirStarLuaSkinsPrefsAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_skin_prefs.txt"];
}

static NSString *MirStarLuaSkinsPatchDumpAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_new_patch_skins.txt"];
}

static NSString *MirStarLuaSkinsCatalogCacheAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_auto_catalog_v4.txt"];
}

// Куда Lua-модуль bypass пишет итог прогона (v2|applied|failed|modules|tables|runs + ошибки).
// Читается кнопкой в Memory: счётчик применённых патчей прямо на кнопке.
static NSString *MirStarLuaSkinsBypassStatusAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_status.txt"];
}

// Реестр функций bypass: список юнитов (что можно включить по одному),
// выбор пользователя и журнал ошибок Lua. Пишет Lua-модуль, читает меню.
static NSString *MirStarLuaSkinsBypassUnitsAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_units.txt"];
}

static NSString *MirStarLuaSkinsBypassPrefsAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_prefs.txt"];
}

static NSString *MirStarLuaSkinsBypassLogAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_errors.txt"];
}

static NSString *MirStarLuaSkinsAppVersionKey(void) {
    static NSString * const kMirStarCatalogSchemaTag = @"s4";
    NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
    NSString *shortVer = [info[@"CFBundleShortVersionString"] isKindOfClass:[NSString class]]
                             ? info[@"CFBundleShortVersionString"]
                             : @"";
    NSString *bundleVer = [info[@"CFBundleVersion"] isKindOfClass:[NSString class]]
                              ? info[@"CFBundleVersion"]
                              : @"";
    NSString *raw = nil;
    if (shortVer.length && bundleVer.length) {
        raw = [NSString stringWithFormat:@"%@_%@", shortVer, bundleVer];
    } else if (shortVer.length) {
        raw = shortVer;
    } else if (bundleVer.length) {
        raw = bundleVer;
    } else {
        return [@"auto-" stringByAppendingString:kMirStarCatalogSchemaTag];
    }
    NSMutableString *clean = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') ||
            (c >= 'a' && c <= 'z') || c == '.' || c == '_' || c == '-') {
            [clean appendFormat:@"%C", c];
        }
    }
    NSString *base = clean.length ? clean : @"auto";
    return [NSString stringWithFormat:@"%@-%@", base, kMirStarCatalogSchemaTag];
}

static NSString *MirStarLuaSkinsFindFileNamed(NSString *fileName) {
    if (!fileName.length) return nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSString *> *roots = [NSMutableArray array];
    for (NSNumber *dir in @[ @(NSDocumentDirectory), @(NSLibraryDirectory), @(NSCachesDirectory) ]) {
        NSArray *p = NSSearchPathForDirectoriesInDomains((NSSearchPathDirectory)dir.unsignedIntegerValue, NSUserDomainMask, YES);
        if (p.count) [roots addObject:p[0]];
    }
    [roots addObject:NSHomeDirectory()];
    NSString *home = NSHomeDirectory();
    NSArray *extraRoots = @[
        [home stringByAppendingPathComponent:@"Documents/ShadowTrackerExtra/Saved"],
        [home stringByAppendingPathComponent:@"Library/ShadowTrackerExtra/Saved"],
        [home stringByAppendingPathComponent:@"Documents/Saved"],
        [home stringByAppendingPathComponent:@"Library/Caches/ShadowTrackerExtra/Saved"],
    ];
    for (NSString *er in extraRoots) {
        if ([fm fileExistsAtPath:er]) [roots addObject:er];
    }
    for (NSString *root in roots) {
        NSArray *cands = @[
            [root stringByAppendingPathComponent:fileName],
            [root stringByAppendingPathComponent:[@"SaveGames" stringByAppendingPathComponent:fileName]],
            [root stringByAppendingPathComponent:[@"Saved/SaveGames" stringByAppendingPathComponent:fileName]],
            [root stringByAppendingPathComponent:[@"Saved" stringByAppendingPathComponent:fileName]],
            [root stringByAppendingPathComponent:[@"ShadowTrackerExtra/Saved" stringByAppendingPathComponent:fileName]],
            [root stringByAppendingPathComponent:[@"ShadowTrackerExtra/Saved/SaveGames" stringByAppendingPathComponent:fileName]],
        ];
        for (NSString *p in cands) {
            if ([fm fileExistsAtPath:p]) return p;
        }
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:root];
        int n = 0;
        for (NSString *rel in en) {
            if (++n > 12000) break;
            if ([rel.lastPathComponent isEqualToString:fileName]) {
                return [root stringByAppendingPathComponent:rel];
            }
        }
    }
    return nil;
}

static void MirStarLuaSkinsShowAlert(NSString *title, NSString *message) {
    if (kLuaSkinsSilentUI) {
        NSLog(@"[MirStarLuaSkins][silent] %@ | %@", title ?: @"", message ?: @"");
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        UIViewController *root = nil;
        UIApplication *app = [UIApplication sharedApplication];
        if ([app respondsToSelector:@selector(connectedScenes)]) {
            for (UIScene *scene in app.connectedScenes) {
                if (scene.activationState != UISceneActivationStateForegroundActive) continue;
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { root = w.rootViewController; break; }
                }
                if (root) break;
            }
        }
        if (!root) root = app.keyWindow.rootViewController;
        while (root.presentedViewController) root = root.presentedViewController;
        if (root) [root presentViewController:alert animated:YES completion:nil];
    });
}

static bool MirStarLuaSkinsLobbyMarkerExists(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:MirStarLuaSkinsLobbyFlagPath()]) return true;
    @autoreleasepool {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        NSString *s = pb.string ?: @"";
        if ([s isEqualToString:@"MirStarLobbyReady_v45"] ||
            ([s hasPrefix:@"MirStarProbe|"] && [s containsString:@"ready=1"])) {
            [@"1" writeToFile:MirStarLuaSkinsLobbyFlagPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
            if ([s isEqualToString:@"MirStarLobbyReady_v45"]) pb.string = @"";
            return true;
        }
    }
    NSMutableArray<NSString *> *roots = [NSMutableArray array];
    for (NSNumber *dir in @[ @(NSDocumentDirectory), @(NSLibraryDirectory), @(NSCachesDirectory) ]) {
        NSArray *p = NSSearchPathForDirectoriesInDomains((NSSearchPathDirectory)dir.unsignedIntegerValue, NSUserDomainMask, YES);
        if (p.count) [roots addObject:p[0]];
    }
    for (NSString *root in roots) {
        NSArray *cands = @[
            [root stringByAppendingPathComponent:@"mirstar_lobby_ready.flag"],
            [root stringByAppendingPathComponent:@"Saved/mirstar_lobby_ready.flag"],
            [root stringByAppendingPathComponent:@"SaveGames/mirstar_lobby_ready.flag"],
            [root stringByAppendingPathComponent:@"Saved/SaveGames/mirstar_lobby_ready.flag"],
        ];
        for (NSString *p in cands) {
            if ([fm fileExistsAtPath:p]) return true;
        }
    }
    return false;
}

static bool MirStarLuaSkinsProbeLobbyViaLua(void) {
    if (!MirStarLuaSkinsLuaRuntimeReady()) return false;
    static const char kProbe[] =
        "pcall(function()\n"
        "local ready=false\n"
        "local uid=false\n"
        "local st='?'\n"
        "local ui=0\n"
        "pcall(function() uid=(DataMgr and DataMgr.roleData and DataMgr.roleData.uid) and true or false end)\n"
        "pcall(function()\n"
        " st=tostring(GameStatus and GameStatus.GetGameStatus and GameStatus.GetGameStatus() or '?')\n"
        "end)\n"
        "if uid then\n"
        " if st=='Lobby' or (GameStatus and st==tostring(GameStatus.Lobby)) then ready=true end\n"
        " if not ready then\n"
        "  pcall(function()\n"
        "   if GameStatus and GameStatus.IsInLobbyOrMainCity and GameStatus.IsInLobbyOrMainCity() then ready=true end\n"
        "  end)\n"
        " end\n"
        " if not ready then\n"
        "  pcall(function()\n"
        "   local mgr=require('client.slua_ui_framework.manager')\n"
        "   local cfg=mgr and mgr.UI_Config\n"
        "   cfg=cfg and (cfg.Lobby_Main_UIBP or cfg.lobby_main or cfg.LobbyUI or cfg.lobby)\n"
        "   if cfg and mgr.GetUI and mgr.GetUI(cfg) then ready=true; ui=1 end\n"
        "  end)\n"
        " end\n"
        " -- START/inventory only meaningful after login; treat as lobby if uid+st not Login/None/Fighting loading\n"
        " if not ready then\n"
        "  local bad=(st=='Login' or st=='None' or st=='CreateRole' or st=='Loading' or st=='?')\n"
        "  if (not bad) and st~='Fighting' then ready=true end\n"
        " end\n"
        "end\n"
        "_G.__MirStarLobbyReady=ready\n"
        "_G.__MirStarLobbyProbe=('MirStarProbe|uid='..tostring(uid and 1 or 0)..'|st='..tostring(st)..'|ui='..tostring(ui)..'|ready='..(ready and '1' or '0'))\n"
        "pcall(function() if Client and Client.ClipBoardCopy then Client.ClipBoardCopy(_G.__MirStarLobbyProbe) end end)\n"
        "if ready then\n"
        " pcall(function() if Client and Client.SaveStringToFile then Client.SaveStringToFile('1','mirstar_lobby_ready.flag') end end)\n"
        " pcall(function() if Client and Client.SaveStringToFile then Client.SaveStringToFile('1','SaveGames/mirstar_lobby_ready.flag') end end)\n"
        "end\n"
        "end)\n";
    if (!MirStarLuaSkinsCanRunLua()) return false;
    return RunLuaStringWhenSafe(kProbe);
}

static bool MirStarLuaSkinsRefreshLobbyReady(void) {
    if (g_luaSkinsLobbyReady) return true;
    if (MirStarLuaSkinsLobbyMarkerExists()) {
        g_luaSkinsLobbyReady = true;
        return true;
    }
    @autoreleasepool {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        NSString *s = pb.string ?: @"";
        BOOL lobbySt = [s hasPrefix:@"MirStarProbe|"] &&
                       ([s containsString:@"st=Lobby"] || [s containsString:@"ready=1"]);
        BOOL loading = [s containsString:@"st=Login"] || [s containsString:@"st=None"] ||
                       [s containsString:@"st=Loading"];
        if (lobbySt && !loading) {
            [@"1" writeToFile:MirStarLuaSkinsLobbyFlagPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
            g_luaSkinsLobbyReady = true;
            NSLog(@"[MirStarLuaSkins] Lobby ready via probe clip: %@", s);
            return true;
        }
    }
    return false;
}

static void MirStarLuaSkinsEnsureAutoWatcher(void) {
    if (g_luaSkinsAutoWatcherInstalled || !MirStarLuaSkinsLuaRuntimeReady()) return;
    static const char kWatcher[] =
        "pcall(function()\n"
        "if _G.__MirStarAutoLobbyWatcher then return end\n"
        "_G.__MirStarAutoLobbyWatcher=true\n"
        "local function mark()\n"
        " local ready=false\n"
        " local uid=false\n"
        " local st='?'\n"
        " pcall(function() uid=(DataMgr and DataMgr.roleData and DataMgr.roleData.uid) and true or false end)\n"
        " pcall(function() st=tostring(GameStatus and GameStatus.GetGameStatus and GameStatus.GetGameStatus() or '?') end)\n"
        " if uid then\n"
        "  if st=='Lobby' or (GameStatus and st==tostring(GameStatus.Lobby)) then ready=true end\n"
        "  if not ready then pcall(function() if GameStatus.IsInLobbyOrMainCity and GameStatus.IsInLobbyOrMainCity() then ready=true end end) end\n"
        "  if not ready then\n"
        "   pcall(function()\n"
        "    local mgr=require('client.slua_ui_framework.manager')\n"
        "    local cfg=mgr and mgr.UI_Config\n"
        "    cfg=cfg and (cfg.Lobby_Main_UIBP or cfg.lobby_main or cfg.LobbyUI or cfg.lobby)\n"
        "    if cfg and mgr.GetUI and mgr.GetUI(cfg) then ready=true end\n"
        "   end)\n"
        "  end\n"
        "  if not ready then\n"
        "   local bad=(st=='Login' or st=='None' or st=='CreateRole' or st=='Loading' or st=='?')\n"
        "   if (not bad) and st~='Fighting' then ready=true end\n"
        "  end\n"
        " end\n"
        " _G.__MirStarLobbyReady=ready\n"
        " _G.__MirStarLobbyProbe=('MirStarProbe|uid='..tostring(uid and 1 or 0)..'|st='..tostring(st)..'|ready='..(ready and '1' or '0'))\n"
        " pcall(function() if Client and Client.ClipBoardCopy then Client.ClipBoardCopy(_G.__MirStarLobbyProbe) end end)\n"
        " if ready then\n"
        "  pcall(function() if Client and Client.SaveStringToFile then Client.SaveStringToFile('1','mirstar_lobby_ready.flag') end end)\n"
        " end\n"
        "end\n"
        "local ok,t=pcall(require,'common.time_ticker')\n"
        "if ok and t and t.AddTimerLoop then t.AddTimerLoop(1.0,function() pcall(mark) end,-1,1.0) else mark() end\n"
        "end)\n";
    if (RunLuaStringWhenSafe(kWatcher)) {
        g_luaSkinsAutoWatcherInstalled = true;
        NSLog(@"[MirStarLuaSkins] Auto lobby watcher installed (no io.open)");
    }
}

static void MirStarLuaSkinsResetInjectForLobbyWait(void) {
    if (!g_luaSkinsInjectInFlight) return;
    g_luaSkinsInjectInFlight = false;
    g_luaSkinsModuleIndex = 0;
    g_luaSkinsSchedulerInstalled = false;
    MirStarLuaSkinsResetChunkState();
    MirStarLuaSkinsResetSchedulerState();
}

void MirStarLuaSkinsSetFrameBusy(bool busy) {
    if (busy) {
        g_luaSkinsFrameBusyDepth.fetch_add(1, std::memory_order_relaxed);
    } else {
        const int prev = g_luaSkinsFrameBusyDepth.fetch_sub(1, std::memory_order_relaxed);
        if (prev <= 1) {
            g_luaSkinsFrameBusyDepth.store(0, std::memory_order_relaxed);
        }
    }
}

void MirStarLuaSkinsSetInMatch(bool inMatch) {
    const bool prev = g_luaSkinsInMatch.exchange(inMatch, std::memory_order_acq_rel);
    if (prev && !inMatch) {
        // Returned from Match -> Lobby (debounced): restore chosen Outfit + Weapon + Vehicle!
        const uint64_t gen = g_matchLeaveGen.fetch_add(1, std::memory_order_acq_rel) + 1;
        for (double delaySec : {2.2, 5.0}) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delaySec * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (g_matchLeaveGen.load(std::memory_order_acquire) != gen) return;
                if (g_luaSkinsInjected && LuaSkinsEnabled && !g_luaSkinsInMatch.load(std::memory_order_acquire)) {
                    RunLuaStringWhenSafe("if _G.MirStarRestoreLobbyAll then pcall(_G.MirStarRestoreLobbyAll) end\n");
                }
            });
        }
    }
    if (inMatch) {
        g_matchLeaveGen.fetch_add(1, std::memory_order_acq_rel);
        if (g_shadowVtCount.load(std::memory_order_acquire) > 0) {
            MirStarDetachAllShadowVtables();
        }
        if (!prev && (g_luaSkinsInjectInFlight || g_luaSkinsChunkActive)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MirStarLuaSkinsResetInjectForLobbyWait();
                g_luaSkinsSessionReady = false;
                g_luaSkinsAwaitingTap = kLuaSkinsTapStages;
                if (LuaSkinsEnabled && !g_luaSkinsInjected) {
                    MirStarLuaSkinsEnsureTimer();
                }
            });
        }
    }
}

static void MirStarLuaSkinsMarkQuiet(NSTimeInterval sec) {
    if (sec <= 0) return;
    const CFAbsoluteTime until = CFAbsoluteTimeGetCurrent() + sec;
    if (until > g_luaSkinsQuietUntil) g_luaSkinsQuietUntil = until;
}

static NSTimeInterval MirStarLuaSkinsQuietRemaining(void) {
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now >= g_luaSkinsQuietUntil) return 0;
    return (NSTimeInterval)(g_luaSkinsQuietUntil - now);
}

static bool MirStarLuaSkinsCanRunLua(void) {
    if (g_luaSkinsFrameBusyDepth.load(std::memory_order_relaxed) > 0) return false;
    if (MirStarLuaSkinsQuietRemaining() > 0) return false;
    return true;
}

static void MirStarLuaSkinsScheduleInjectRetry(NSTimeInterval delaySec) {
    const NSTimeInterval quietLeft = MirStarLuaSkinsQuietRemaining();
    if (quietLeft > delaySec) delaySec = quietLeft + 0.05;
    if (delaySec < 0.05) delaySec = 0.05;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delaySec * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MirStarLuaSkinsInjectNextModule();
    });
}

static void *MirStarLuaSkinsMakeFString(FString *out, const char *luaCode, int mode) {
    if (!out || !luaCode) return nullptr;
    memset(out, 0, sizeof(FString));
    const size_t charLen = strlen(luaCode);
    struct RawFStr { void *D; int32_t C; int32_t M; };
    auto *raw = reinterpret_cast<RawFStr *>(out);
    if (mode == 1) {
        if (charLen > kLuaSkinsAnsiMaxBytes) return nullptr;
        char *buf = (char *)malloc(charLen + 1);
        if (!buf) return nullptr;
        memcpy(buf, luaCode, charLen + 1);
        raw->D = buf;
        raw->C = raw->M = (int32_t)(charLen + 1);
        return buf;
    }
    uint16_t *buf = (uint16_t *)malloc((charLen + 1) * sizeof(uint16_t));
    if (!buf) return nullptr;
    for (size_t i = 0; i < charLen; i++) buf[i] = (uint16_t)(unsigned char)luaCode[i];
    buf[charLen] = 0;
    raw->D = buf;
    raw->C = raw->M = (int32_t)(charLen + 1);
    return buf;
}

static void MirStarLuaSkinsDiscoverUFunctionLayout(UFunction *sampleNativeFn) {
    if (g_ueFuncPtrOff >= 0 || !sampleNativeFn) return;
    uint8_t *base = reinterpret_cast<uint8_t *>(sampleNativeFn);
    Dl_info di;
    for (int off = 0x48; off <= 0x150; off += 8) {
        void *cand = *reinterpret_cast<void **>(base + off);
        if (!cand) continue;
        memset(&di, 0, sizeof(di));
        if (!dladdr(cand, &di) || !di.dli_fname) continue;
        if (!strstr(di.dli_fname, "ShadowTrackerExtra")) continue;
        for (int fo = off - 0x48; fo < off; fo += 4) {
            if (fo < 0x28) continue;
            uint32_t fl = *reinterpret_cast<uint32_t *>(base + fo);
            if ((fl & 0x400u) == 0) continue;
            if (fl > 0x1FFFFFFFu) continue;
            if ((fl & 0x200u) == 0 && (fl & 0x4u) == 0) continue;
            g_ueFuncFlagsOff = fo;
            g_ueFuncPtrOff = off;
            NSLog(@"[MirStarLuaSkins] UFunction layout flags@+0x%x func@+0x%x fl=0x%08x",
                  fo, off, fl);
            return;
        }
    }
}

static void MirStarLuaSkinsEnsureUFunctionFlagsOff(UFunction *fn) {
    if (g_ueFuncFlagsOff >= 0 || !fn) return;
    static UFunction *sample = nullptr;
    if (!sample) {
        sample = UObject::FindObject<UFunction>(
            "Function Client.GameFrontendHUD.GetLuaStateWrapper");
    }
    MirStarLuaSkinsDiscoverUFunctionLayout(sample ? sample : fn);
    if (g_ueFuncFlagsOff >= 0) return;
    static const int kTry[] = {0x88, 0x80, 0x90, 0x98, 0xA0, 0x78, 0x70, 0xB0, 0x68};
    uint8_t *base = reinterpret_cast<uint8_t *>(fn);
    for (int fo : kTry) {
        uint32_t fl = *reinterpret_cast<uint32_t *>(base + fo);
        if (fl > 0x1FFFFFFFu) continue;
        if ((fl & 0x400u) || (fl & 0x04000000u)) {
            g_ueFuncFlagsOff = fo;
            NSLog(@"[MirStarLuaSkins] UFunction flags fallback @+0x%x fl=0x%08x", fo, fl);
            return;
        }
    }
}

// ===========================================================================
// Universal Automatic Heap Bypass for RPC_ClientCoronaLab & UHiggsBosonComponent
// Works 100% automatically across ALL regions (Global, VNG, Taiwan, Korea)
// and ALL versions with ZERO hardcoded offsets and ZERO __TEXT modifications!
// ===========================================================================
static void Hk_execRPC_ClientCoronaLab(UObject *Context, uint8_t *Stack, void *Result) {
    (void)Result;
    g_coronaBypassHits.fetch_add(1, std::memory_order_relaxed);

    // 1. Advance FFrame::PropertyChainForCompiledIn (3 parameters: b1, b2, b3)
    //    when Stack.Code == nullptr (standard UE4 ProcessEvent / NetDriver RPC path).
    if (Stack && MirStarPtrReadable(Stack, 0x90)) {
        void *code = *reinterpret_cast<void **>(Stack + 0x20);
        if (!code) {
            uint8_t *prop = *reinterpret_cast<uint8_t **>(Stack + 0x80);
            for (int i = 0; i < 3 && prop && MirStarPtrReadable(prop + 0x28, sizeof(void *)); i++) {
                prop = *reinterpret_cast<uint8_t **>(prop + 0x28);
            }
            *reinterpret_cast<uint8_t **>(Stack + 0x80) = prop;
        }
    }

    // 2. Dynamically decode bCoronaLabActive offset from Context's VTable if not decoded yet
    if (g_coronaActiveOff < 0 && g_coronaVtByteOff > 0 && Context && MirStarPtrReadable(Context, sizeof(void *))) {
        void **vt = *reinterpret_cast<void ***>(Context);
        if (vt && MirStarPtrReadable((uint8_t *)vt + g_coronaVtByteOff, sizeof(void *))) {
            const uint32_t *impl = *reinterpret_cast<const uint32_t **>((uint8_t *)vt + g_coronaVtByteOff);
            if (impl && MirStarPtrReadable(impl, 128)) {
                for (int i = 0; i < 32; i++) {
                    uint32_t insn = impl[i];
                    if ((insn & 0xFFC00000u) == 0x39000000u) {
                        uint32_t imm12 = (insn >> 10) & 0xFFFu;
                        if (imm12 >= 0x100u && imm12 <= 0x1000u) {
                            g_coronaActiveOff = (int)imm12;
                            break;
                        }
                    }
                }
            }
        }
    }

    // 3. Keep bCoronaLabActive = 0 on the UHiggsBosonComponent heap instance!
    if (Context && g_coronaActiveOff > 0 && MirStarPtrReadable((uint8_t *)Context + g_coronaActiveOff, 1)) {
        *reinterpret_cast<uint8_t *>((uint8_t *)Context + g_coronaActiveOff) = 0;
    }

    // 4. Return cleanly without invoking RPC_ClientCoronaLab_Implementation!
}

static void MirStarEnsureCoronaLabHeapBypass(void) {
    if (g_coronaHeapBypassInstalled) return;

    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (g_luaSkinsStart > 0.0 && (now - g_luaSkinsStart) < kLuaSkinsInjectDelaySec) return;

    static CFAbsoluteTime s_lastCoronaScan = 0.0;
    if (s_lastCoronaScan > 0.0 && (now - s_lastCoronaScan) < 8.0) return;
    s_lastCoronaScan = now;

    if (!MirStarLuaSkinsEnsureSDKGlobals()) return;

    static UFunction *fnCorona = nullptr;
    if (!fnCorona && UObject::GUObjectArray) {
        UClass *uFuncCls = UFunction::StaticClass();
        const int n = UObject::GetGlobalObjects().Num();
        const int lim = n > 250000 ? 250000 : n;
        for (int i = 0; i < lim; i++) {
            UObject *o = UObject::GetGlobalObjects().GetByIndex(i);
            if (!o) continue;
            if (uFuncCls && o->ClassPrivate != uFuncCls) continue;
            if (o->GetName() == "RPC_ClientCoronaLab") {
                fnCorona = static_cast<UFunction *>(o);
                break;
            }
        }
    }
    if (!fnCorona) return;

    MirStarLuaSkinsDiscoverUFunctionLayout(fnCorona);
    if (g_ueFuncPtrOff < 0) {
        static const int kFuncOffs[] = {0xB0, 0xA8, 0xB8, 0xC0};
        uint8_t *base = reinterpret_cast<uint8_t *>(fnCorona);
        Dl_info di;
        for (int off : kFuncOffs) {
            if (!MirStarPtrReadable(base + off, sizeof(void *))) continue;
            void *cand = *reinterpret_cast<void **>(base + off);
            if (!cand) continue;
            memset(&di, 0, sizeof(di));
            if (dladdr(cand, &di) && di.dli_fname && strstr(di.dli_fname, "ShadowTrackerExtra")) {
                g_ueFuncPtrOff = off;
                break;
            }
        }
    }
    if (g_ueFuncPtrOff < 0) return;

    void **funcSlot = reinterpret_cast<void **>(reinterpret_cast<uint8_t *>(fnCorona) + g_ueFuncPtrOff);
    if (!MirStarPtrReadable(funcSlot, sizeof(void *))) return;

    void *curFunc = *funcSlot;
    if (curFunc && curFunc != (void *)&Hk_execRPC_ClientCoronaLab) {
        g_origExecRPC_ClientCoronaLab = curFunc;

        // Dynamically decode VTable byte offset of RPC_ClientCoronaLab_Implementation from exec thunk
        if (g_coronaVtByteOff < 0 && MirStarPtrReadable(curFunc, 320)) {
            const uint32_t *insns = reinterpret_cast<const uint32_t *>(curFunc);
            for (int i = 0; i < 76; i++) {
                uint32_t w = insns[i];
                if ((w & 0xFFC003FFu) == 0xF9400108u) { // ldr x8, [x8, #imm]
                    uint32_t byteOff = ((w >> 10) & 0xFFFu) * 8u;
                    if (byteOff >= 0x200u && byteOff <= 0x2000u) {
                        for (int k = 1; k <= 4 && (i + k) < 80; k++) {
                            if (insns[i + k] == 0xD63F0100u || insns[i + k] == 0xD61F0100u) {
                                g_coronaVtByteOff = (int)byteOff;
                                break;
                            }
                        }
                    }
                }
                if (g_coronaVtByteOff > 0) break;
            }
        }

        // Redirect UFunction->Func in Heap RAM (Zero __TEXT or __DATA_CONST modifications!)
        *funcSlot = (void *)&Hk_execRPC_ClientCoronaLab;
        g_coronaHeapBypassInstalled = true;
        NSLog(@"[MirStarLuaSkins][HeapBypass] Universal Heap Hook active on RPC_ClientCoronaLab! "
              @"UFunc=%p funcOff=+0x%x orig=%p vtByteOff=+0x%x",
              fnCorona, g_ueFuncPtrOff, g_origExecRPC_ClientCoronaLab, g_coronaVtByteOff);
    }
}

static bool MirStarLuaSkinsProcessEventNative(UObject *obj, UFunction *fn, void *params) {
    if (!obj || !fn || !params) return false;
    MirStarLuaSkinsEnsureUFunctionFlagsOff(fn);
    @try {
        obj->ProcessEvent(fn, params);
    } @catch (__unused NSException *e) {
        return false;
    }
    return true;
}

static bool MirStarLuaSkinsProcessLuaDoString(UObject *obj, UFunction *fn, FString *fstr) {
    if (!obj || !fn || !fstr) return false;
    UUAEGameInstance_LuaDoString_Params params;
    memset(&params, 0, sizeof(params));
    memcpy(&params.LuaString, fstr, sizeof(FString));
    return MirStarLuaSkinsProcessEventNative(obj, fn, &params);
}


static ULuaStateWrapper *MirStarLuaSkinsQueryHudLsw(UGameFrontendHUD *hud) {
    if (!hud) return nullptr;
    static UFunction *getLsw = nullptr;
    if (!getLsw) {
        getLsw = UObject::FindObject<UFunction>("Function Client.GameFrontendHUD.GetLuaStateWrapper");
    }
    if (!getLsw) return nullptr;
    UGameFrontendHUD_GetLuaStateWrapper_Params lp;
    lp.ReturnValue = nullptr;
    @try {
        ((UObject *)hud)->ProcessEvent(getLsw, &lp);
    } @catch (__unused NSException *e) {
        return nullptr;
    }
    return lp.ReturnValue;
}

static ULuaStateWrapper *MirStarLuaSkinsQueryGiLsw(UUAEGameInstance *gi) {
    if (!gi) return nullptr;
    static UFunction *getLsw = nullptr;
    if (!getLsw) {
        getLsw = UObject::FindObject<UFunction>("Function Basic.UAEGameInstance.GetLuaStateWrapper");
    }
    if (!getLsw) return nullptr;
    UUAEGameInstance_GetLuaStateWrapper_Params lp;
    lp.ReturnValue = nullptr;
    @try {
        ((UObject *)gi)->ProcessEvent(getLsw, &lp);
    } @catch (__unused NSException *e) {
        return nullptr;
    }
    return lp.ReturnValue;
}

static UGameBackendHUD *MirStarLuaSkinsBackendHUD(void) {
    static UFunction *getInst = nullptr;
    if (!getInst) {
        getInst = UObject::FindObject<UFunction>("Function Client.GameBackendHUD.GetInstance");
    }
    static UClass *backendCls = nullptr;
    if (!backendCls) {
        backendCls = UObject::FindClass("Class Client.GameBackendHUD");
    }
    if (!getInst || !backendCls) return nullptr;
    static UObject *sCachedCdo = nullptr;
    if (!sCachedCdo || !MirStarPtrLooksHeap(sCachedCdo)) {
        @try {
            sCachedCdo = backendCls->GetDefaultObject();
        } @catch (__unused NSException *e) {
            sCachedCdo = nullptr;
        }
    }
    if (!sCachedCdo) return nullptr;
    UGameBackendHUD_GetInstance_Params params;
    params.ReturnValue = nullptr;
    @try {
        sCachedCdo->ProcessEvent(getInst, &params);
    } @catch (__unused NSException *e) {
        return nullptr;
    }
    return params.ReturnValue;
}

static UGameFrontendHUD *MirStarLuaSkinsResolveLobbyHUD(USTExtraGameInstance *gameInst) {
    if (!gameInst) return nullptr;
    static UClass *hudCls = nullptr;
    if (!hudCls) {
        hudCls = UObject::FindClass("Class Client.GameFrontendHUD");
    }
    UGameBackendHUD *backend = MirStarLuaSkinsBackendHUD();
    if (backend) {
        static UFunction *getByGi = nullptr;
        static UFunction *getFirst = nullptr;
        if (!getByGi) {
            getByGi = UObject::FindObject<UFunction>(
                "Function Client.GameBackendHUD.GetGameFrontendHUDByGameInstance");
        }
        if (!getFirst) {
            getFirst = UObject::FindObject<UFunction>(
                "Function Client.GameBackendHUD.GetFirstGameFrontendHUD");
        }
        if (getByGi) {
            UGameBackendHUD_GetGameFrontendHUDByGameInstance_Params params;
            params.GameInstance = (UGameInstance *)gameInst;
            params.ReturnValue = nullptr;
            @try {
                ((UObject *)backend)->ProcessEvent(getByGi, &params);
            } @catch (__unused NSException *e) {
                params.ReturnValue = nullptr;
            }
            if (params.ReturnValue && MirStarLuaSkinsQueryHudLsw(params.ReturnValue)) {
                return params.ReturnValue;
            }
            if (params.ReturnValue) return params.ReturnValue;
        }
        if (getFirst) {
            UGameBackendHUD_GetFirstGameFrontendHUD_Params params;
            params.WorldContextObject = (UObject *)gameInst;
            params.ReturnValue = nullptr;
            @try {
                ((UObject *)backend)->ProcessEvent(getFirst, &params);
            } @catch (__unused NSException *e) {
                params.ReturnValue = nullptr;
            }
            if (params.ReturnValue) return params.ReturnValue;
        }
    }
    UFrontendHUD *assoc = nullptr;
    @try {
        assoc = ((UUAEGameInstance *)gameInst)->GetAssociatedFrontendHUD();
    } @catch (__unused NSException *e) {
        assoc = nullptr;
    }
    if (assoc && hudCls && ((UObject *)assoc)->ClassPrivate == hudCls) {
        return (UGameFrontendHUD *)assoc;
    }
    return nullptr;
}

typedef void *(*MirStarProcessEvent_t)(UObject *, UFunction *, void *);
typedef void (*MirStarHudTick_t)(void *, float);
struct MirStarShadowVtEntry {
    void **origVt;
    void **shadowVt;
    MirStarProcessEvent_t origPE;
    MirStarHudTick_t origTick;
    int tickVtIdx;
    bool isSafeGameThreadObj;
    UObject *patchedObjs[16];
    int patchedObjCount;
};
static MirStarShadowVtEntry g_shadowVts[32];

static void MirStarTrackPatchedObjLocked(MirStarShadowVtEntry &e, UObject *obj) {
    if (!obj) return;
    for (int i = 0; i < e.patchedObjCount; i++) {
        if (e.patchedObjs[i] == obj) return;
    }
    if (e.patchedObjCount < 16) {
        e.patchedObjs[e.patchedObjCount++] = obj;
    }
}

static void MirStarDetachAllShadowVtables(void) {
    pthread_mutex_lock(&g_shadowVtMutex);
    const int cnt = g_shadowVtCount.load(std::memory_order_acquire);
    for (int i = 0; i < cnt; i++) {
        MirStarShadowVtEntry &e = g_shadowVts[i];
        if (!e.origVt || !e.shadowVt) continue;
        for (int j = 0; j < e.patchedObjCount; j++) {
            UObject *obj = e.patchedObjs[j];
            if (!obj || !MirStarPtrLooksHeap(obj) || !MirStarPtrReadable(obj, sizeof(void *))) continue;
            if (*reinterpret_cast<void ***>(obj) == e.shadowVt) {
                *reinterpret_cast<void ***>(obj) = e.origVt;
            }
        }
        e.patchedObjCount = 0;
    }
    g_hudTickHookInstalled = false;
    g_shadowVtCount.store(0, std::memory_order_release);
    pthread_mutex_unlock(&g_shadowVtMutex);
}

static void MirStarFlushPendingLuaOnGameThread(bool fromSafeObj, bool canPinGameThread = false) {
    const bool allowPin = canPinGameThread || (fromSafeObj && !g_hudTickHookInstalled);
    if (g_luaPendingState.load(std::memory_order_relaxed) != 1 &&
        (!allowPin || g_ueGameThread.load(std::memory_order_relaxed) != nullptr)) {
        return;
    }
    if (pthread_main_np() != 0) return;

    pthread_t self = pthread_self();
    pthread_t gt = g_ueGameThread.load(std::memory_order_acquire);
    if (allowPin && !gt) {
        pthread_t expectedGt = nullptr;
        g_ueGameThread.compare_exchange_strong(expectedGt, self, std::memory_order_acq_rel);
        gt = self;
    }
    if (gt && !pthread_equal(self, gt)) return;
    if (!fromSafeObj && !gt) return;

    int expected = 1;
    if (g_luaPendingState.compare_exchange_strong(expected, 2, std::memory_order_acq_rel)) {
        void *L = g_luaPendingL.load(std::memory_order_acquire);
        const char *script = g_luaPendingScript.load(std::memory_order_acquire);
        const char *name = g_luaPendingName.load(std::memory_order_acquire);
        uint64_t pfT0 = MirStarPerfNowUs();
        bool ok = (L && script) ? MirStarExecuteLuaOnState(L, script, name) : false;
        uint64_t pfDt = MirStarPerfNowUs() - pfT0;
        g_luaFlushCount.fetch_add(1, std::memory_order_relaxed);
        uint32_t dt32 = (pfDt > 0xFFFFFFFFULL) ? 0xFFFFFFFFu : (uint32_t)pfDt;
        uint32_t curPeak = g_luaFlushPeakUs.load(std::memory_order_relaxed);
        while (dt32 > curPeak && !g_luaFlushPeakUs.compare_exchange_weak(curPeak, dt32, std::memory_order_relaxed)) {}
        g_luaPendingResult.store(ok ? 1 : 0, std::memory_order_release);
        g_luaPendingState.store(3, std::memory_order_release);
    }
}

static bool MirStarExecuteLuaOnState(void *L, const char *script, const char *name);
static void MirStarZonePredictiveTick(void) {
    static CFAbsoluteTime s_lastZoneTick = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if ((now - s_lastZoneTick) < 0.25) return;
    s_lastZoneTick = now;
    if (!g_luaSkinsInjected) return;
    void *L = g_luaPreferredL ? g_luaPreferredL : g_luaInjectedVmPtr;
    if (!L) return;
    static const char kZoneTickLua[] =
        "if _G.ATTC_ZonePredictive and type(_G.ATTC_ZonePredictive.TickInMatch)=='function' then "
        "pcall(_G.ATTC_ZonePredictive.TickInMatch, true) end\n";
    (void)MirStarExecuteLuaOnState(L, kZoneTickLua, "MirStarZonePredictiveTick");
}

static void Hk_MirStarHudTick(void *pObj, float deltaTime) {
    MirStarHudTick_t origTick = nullptr;
    bool isSafeObj = false;
    const int cnt = g_shadowVtCount.load(std::memory_order_acquire);
    if (pObj && MirStarPtrFastHeap(pObj)) {
        void **vt = *reinterpret_cast<void ***>(pObj);
        for (int i = 0; i < cnt; i++) {
            if (vt == g_shadowVts[i].shadowVt) {
                origTick = g_shadowVts[i].origTick;
                isSafeObj = g_shadowVts[i].isSafeGameThreadObj;
                break;
            }
        }
    }
    if (!origTick) {
        for (int i = 0; i < cnt; i++) {
            if (g_shadowVts[i].origTick) {
                origTick = g_shadowVts[i].origTick;
                break;
            }
        }
    }
    if (isSafeObj) {
        MirStarFlushPendingLuaOnGameThread(true, true);
    }
    if (origTick) {
        origTick(pObj, deltaTime);
    }
    if (isSafeObj) {
        MirStarZonePredictiveTick();
    }
}

static void *Hk_MirStarProcessEvent(UObject *pObj, UFunction *pFunc, void *pArgs) {
    MirStarProcessEvent_t origPE = nullptr;
    bool isSafeObj = false;
    const int cnt = g_shadowVtCount.load(std::memory_order_acquire);
    if (pObj && MirStarPtrFastHeap(pObj)) {
        void **vt = *reinterpret_cast<void ***>(pObj);
        for (int i = 0; i < cnt; i++) {
            if (vt == g_shadowVts[i].shadowVt) {
                origPE = g_shadowVts[i].origPE;
                isSafeObj = g_shadowVts[i].isSafeGameThreadObj;
                break;
            }
        }
    }
    if (!origPE && cnt > 0) origPE = g_shadowVts[0].origPE;

    if (origPE) {
        MirStarFlushPendingLuaOnGameThread(isSafeObj, false);
        return origPE(pObj, pFunc, pArgs);
    }
    return nullptr;
}

static bool MirStarAttachShadowVtable(UObject *obj, bool isSafeGameThreadObj = false, bool hookFrontendTick = false) {
    if (!obj || !MirStarPtrLooksHeap(obj)) return false;
    void **curVt = *reinterpret_cast<void ***>(obj);
    if (!curVt || !MirStarPtrReadable(curVt, sizeof(void *) * 80)) return false;

    int tickIdx = -1;
    uintptr_t textStart = 0, textEnd = 0;
    if (hookFrontendTick) {
        tickIdx = MirStarResolveFrontendHUDTickVtIdx(&textStart, &textEnd);
    }

    pthread_mutex_lock(&g_shadowVtMutex);
    const int cnt = g_shadowVtCount.load(std::memory_order_acquire);
    for (int i = 0; i < cnt; i++) {
        if (curVt == g_shadowVts[i].shadowVt) {
            MirStarTrackPatchedObjLocked(g_shadowVts[i], obj);
            if (isSafeGameThreadObj) g_shadowVts[i].isSafeGameThreadObj = true;
            if (hookFrontendTick && !g_shadowVts[i].origTick && tickIdx >= 77 && tickIdx < 3072 &&
                MirStarPtrReadable(g_shadowVts[i].origVt + tickIdx, sizeof(void *)) &&
                MirStarPtrInRange(g_shadowVts[i].origVt[tickIdx], textStart, textEnd)) {
                g_shadowVts[i].origTick = reinterpret_cast<MirStarHudTick_t>(g_shadowVts[i].origVt[tickIdx]);
                g_shadowVts[i].tickVtIdx = tickIdx;
                g_shadowVts[i].shadowVt[tickIdx] = reinterpret_cast<void *>(&Hk_MirStarHudTick);
                std::atomic_thread_fence(std::memory_order_release);
                g_hudTickHookInstalled = true;
                NSLog(@"[MirStarLuaSkins] Upgraded Shadow VTable #%d with FrontendHUD Tick[%d]=%p",
                      i + 1, tickIdx, (void *)g_shadowVts[i].origTick);
            }
            pthread_mutex_unlock(&g_shadowVtMutex);
            return true;
        }
    }
    for (int i = 0; i < cnt; i++) {
        if (curVt == g_shadowVts[i].origVt && g_shadowVts[i].shadowVt) {
            MirStarTrackPatchedObjLocked(g_shadowVts[i], obj);
            if (isSafeGameThreadObj) g_shadowVts[i].isSafeGameThreadObj = true;
            if (hookFrontendTick && !g_shadowVts[i].origTick && tickIdx >= 77 && tickIdx < 3072 &&
                MirStarPtrReadable(curVt + tickIdx, sizeof(void *)) &&
                MirStarPtrInRange(curVt[tickIdx], textStart, textEnd)) {
                g_shadowVts[i].origTick = reinterpret_cast<MirStarHudTick_t>(curVt[tickIdx]);
                g_shadowVts[i].tickVtIdx = tickIdx;
                g_shadowVts[i].shadowVt[tickIdx] = reinterpret_cast<void *>(&Hk_MirStarHudTick);
                g_hudTickHookInstalled = true;
            }
            std::atomic_thread_fence(std::memory_order_release);
            *reinterpret_cast<void ***>(obj) = g_shadowVts[i].shadowVt;
            pthread_mutex_unlock(&g_shadowVtMutex);
            return true;
        }
    }
    if (cnt >= 32) {
        pthread_mutex_unlock(&g_shadowVtMutex);
        return false;
    }

    MirStarShadowVtEntry &e = g_shadowVts[cnt];
    void **existingHeapVt = e.shadowVt;
    memset(&e, 0, sizeof(e));
    e.shadowVt = existingHeapVt ? existingHeapVt : (void **)calloc(3072, sizeof(void *));
    if (!e.shadowVt) {
        pthread_mutex_unlock(&g_shadowVtMutex);
        return false;
    }
    memset(e.shadowVt, 0, 3072 * sizeof(void *));
    {
        const size_t maxCopyBytes = 3072 * sizeof(void *);
        size_t copied = 0;
        while (copied < maxCopyBytes) {
            vm_address_t qAddr = (vm_address_t)((uintptr_t)curVt + copied);
            vm_size_t qSize = 0;
            natural_t depth = 0;
            struct vm_region_submap_info_64 info;
            mach_msg_type_number_t qCnt = VM_REGION_SUBMAP_INFO_COUNT_64;
            if (vm_region_recurse_64(mach_task_self(), &qAddr, &qSize, &depth,
                                     (vm_region_info_t)&info, &qCnt) != KERN_SUCCESS) break;
            if (!(info.protection & VM_PROT_READ)) break;
            const uintptr_t curPtr = (uintptr_t)curVt + copied;
            const uintptr_t regEnd = (uintptr_t)qAddr + (uintptr_t)qSize;
            if (curPtr < (uintptr_t)qAddr || curPtr >= regEnd) break;
            size_t chunk = (size_t)(regEnd - curPtr);
            if (chunk > (maxCopyBytes - copied)) chunk = maxCopyBytes - copied;
            chunk &= ~(sizeof(void *) - 1);
            if (chunk == 0) break;
            memcpy((uint8_t *)e.shadowVt + copied, (const uint8_t *)curVt + copied, chunk);
            copied += chunk;
        }
    }
    e.origVt = curVt;
    e.origPE = reinterpret_cast<MirStarProcessEvent_t>(curVt[76]);
    e.tickVtIdx = -1;
    e.isSafeGameThreadObj = isSafeGameThreadObj;
    if (!e.origPE) {
        pthread_mutex_unlock(&g_shadowVtMutex);
        return false;
    }
    e.shadowVt[76] = reinterpret_cast<void *>(&Hk_MirStarProcessEvent);
    if (hookFrontendTick && tickIdx >= 77 && tickIdx < 3072 &&
        MirStarPtrReadable(curVt + tickIdx, sizeof(void *)) &&
        MirStarPtrInRange(curVt[tickIdx], textStart, textEnd)) {
        e.origTick = reinterpret_cast<MirStarHudTick_t>(curVt[tickIdx]);
        e.tickVtIdx = tickIdx;
        e.shadowVt[tickIdx] = reinterpret_cast<void *>(&Hk_MirStarHudTick);
        g_hudTickHookInstalled = true;
    }
    MirStarTrackPatchedObjLocked(e, obj);
    std::atomic_thread_fence(std::memory_order_release);
    g_shadowVtCount.store(cnt + 1, std::memory_order_release);
    *reinterpret_cast<void ***>(obj) = e.shadowVt;
    pthread_mutex_unlock(&g_shadowVtMutex);
    NSLog(@"[MirStarLuaSkins] Attached Heap Shadow VTable #%d to obj=%p origPE=%p tick[%d]=%p safeGT=%d",
          cnt + 1, obj, (void *)e.origPE, e.tickVtIdx, (void *)e.origTick, isSafeGameThreadObj ? 1 : 0);
    return true;
}

static void MirStarEnsureGameThreadBridge(bool forceRefresh) {
    (void)forceRefresh;
    if (g_luaSkinsInMatch.load(std::memory_order_acquire)) {
        MirStarDetachAllShadowVtables();
        return;
    }
    static UClass *frontendHudCls = nullptr;
    if (!frontendHudCls) frontendHudCls = UGameFrontendHUD::StaticClass();

    USTExtraGameInstance *gi = MirStarLuaSkinsGameInstance();
    if (gi) {
        if (ULuaStateWrapper *giLsw = MirStarLuaSkinsQueryGiLsw((UUAEGameInstance *)gi)) {
            MirStarAttachShadowVtable((UObject *)giLsw, true, false);
        }
    }
    UGameFrontendHUD *hud = MirStarLuaSkinsResolveLobbyHUD(gi);
    if (hud) {
        MirStarAttachShadowVtable((UObject *)hud, true, true);
        if (ULuaStateWrapper *hudLsw = MirStarLuaSkinsQueryHudLsw(hud)) {
            MirStarAttachShadowVtable((UObject *)hudLsw, true, false);
        }
    }
    UGameBackendHUD *backend = MirStarLuaSkinsBackendHUD();
    if (backend) {
        MirStarAttachShadowVtable((UObject *)backend, true, false);
        if (MirStarPtrReadable((const uint8_t *)backend + 0x40, sizeof(void *))) {
            UObject *front0 = *reinterpret_cast<UObject **>((uint8_t *)backend + 0x40);
            if (front0 && MirStarPtrLooksHeap(front0) && (!frontendHudCls || front0->IsA(frontendHudCls))) {
                MirStarAttachShadowVtable(front0, true, true);
            }
        }
    }
}

static ULuaStateWrapper *MirStarLuaSkinsGetLsw(UGameFrontendHUD *hud, UUAEGameInstance *gi) {
    if (ULuaStateWrapper *w = MirStarLuaSkinsQueryHudLsw(hud)) return w;
    return MirStarLuaSkinsQueryGiLsw(gi);
}

static bool RunLuaStringWithMode(const char *luaCode, int mode) {
    if (!luaCode || !luaCode[0]) return false;

    // Fast path during modular injection: use cached g_luaPreferredL directly without scanning GUObjectArray!
    void *triedPreferredL = nullptr;
    if (g_luaSkinsInjectInFlight && g_luaPreferredL && MirStarLooksLikeLuaState(g_luaPreferredL)) {
        triedPreferredL = g_luaPreferredL;
        if (MirStarExecuteLuaDirect(g_luaPreferredL, luaCode, "MirStar")) {
            g_luaSkinsLastDirect = 1;
            g_luaSkinsLastRanEnv = true;
            return true;
        }
        if (g_luaBridgeLastBusy) {
            return false;
        }
    }

    auto *gameInst = MirStarLuaSkinsGameInstance();
    if (!gameInst) return false;

    const size_t charLen = strlen(luaCode);
    if (mode == 1 && charLen > kLuaSkinsAnsiMaxBytes) return false;

    static UFunction *giFunc = nullptr;
    static UFunction *hudFunc = nullptr;
    if (!giFunc) giFunc = UObject::FindObject<UFunction>("Function Basic.UAEGameInstance.LuaDoString");
    if (!hudFunc) hudFunc = UObject::FindObject<UFunction>("Function Client.GameFrontendHUD.LuaDoString");

    UGameFrontendHUD *hud = MirStarLuaSkinsResolveLobbyHUD(gameInst);
    ULuaStateWrapper *hudLsw = MirStarLuaSkinsQueryHudLsw(hud);
    ULuaStateWrapper *giLsw = MirStarLuaSkinsQueryGiLsw((UUAEGameInstance *)gameInst);
    void *hudMem = nullptr;
    void *giMem = nullptr;
    if (hud && g_hudLswMemberOff > 0) {
        @try {
            hudMem = *reinterpret_cast<void **>(reinterpret_cast<uint8_t *>(hud) + g_hudLswMemberOff);
        } @catch (__unused NSException *e) {
            hudMem = nullptr;
        }
    }
    if (g_giLswMemberOff > 0) {
        @try {
            giMem = *reinterpret_cast<void **>(reinterpret_cast<uint8_t *>(gameInst) + g_giLswMemberOff);
        } @catch (__unused NSException *e) {
            giMem = nullptr;
        }
    }
    int hudMemOff = g_hudLswMemberOff;
    int giMemOff = g_giLswMemberOff;
    if (hud && hudLsw && hudMem != (void *)hudLsw) {
        uint8_t *base = reinterpret_cast<uint8_t *>(hud);
        for (int off = 0x28; off <= 0x800; off += 8) {
            if (*reinterpret_cast<void **>(base + off) == (void *)hudLsw) {
                hudMemOff = off;
                g_hudLswMemberOff = off;
                hudMem = (void *)hudLsw;
                break;
            }
        }
    }
    if (giLsw && giMem != (void *)giLsw) {
        uint8_t *base = reinterpret_cast<uint8_t *>(gameInst);
        for (int off = 0x28; off <= 0x600; off += 8) {
            if (*reinterpret_cast<void **>(base + off) == (void *)giLsw) {
                giMemOff = off;
                g_giLswMemberOff = off;
                giMem = (void *)giLsw;
                break;
            }
        }
    }

    ULuaStateWrapper *lsw = giLsw ? giLsw : hudLsw;
    g_luaSkinsLastHudPtr = (void *)hud;
    g_luaSkinsLastLswPtr = (void *)lsw;
    g_luaSkinsLastHudCount = hud ? 1 : 0;
    g_luaSkinsLastLswMem = giMem ? giMem : hudMem;
    g_luaSkinsLastEnvCount = (hudMemOff & 0xFFFF) | ((giMemOff & 0xFFFF) << 16);
    g_luaSkinsLastFlagsOr = 0;
    g_luaSkinsLastDirect = 0;

    if (!lsw && !hudMem && !giMem) {
        NSLog(@"[MirStarLuaSkins] skip inject: no LSW getter/member hud=%p", hud);
        g_luaSkinsLastRanHud = false;
        g_luaSkinsLastRanGi = false;
        g_luaSkinsLastRanEnv = false;
        return false;
    }

    void *triedL[6] = { triedPreferredL, nullptr, nullptr, nullptr, nullptr, nullptr };
    int triedCount = triedPreferredL ? 1 : 0;
    auto alreadyTriedL = [&](void *candL) -> bool {
        if (!candL) return true;
        for (int ti = 0; ti < triedCount; ++ti) {
            if (triedL[ti] == candL) return true;
        }
        if (triedCount < 6) triedL[triedCount++] = candL;
        return false;
    };

    void *Lreg = MirStarGetLuaStateAndroidStyle();
    if (Lreg && !alreadyTriedL(Lreg)) {
        if (MirStarExecuteLuaDirect(Lreg, luaCode, "MirStar")) {
            g_luaSkinsLastDirect = 1;
            g_luaSkinsLastRanEnv = true;
            return true;
        }
        if (g_luaBridgeLastBusy) {
            return false;
        }
    }
    void *lOwners[] = { hudMem, (void *)hudLsw, giMem, (void *)giLsw };
    for (void *owner : lOwners) {
        if (!owner) continue;
        void *L = MirStarGetLuaStateFromLsw(owner);
        if (!L || alreadyTriedL(L)) continue;
        g_luaSkinsLastL = L;
        if (MirStarExecuteLuaDirect(L, luaCode, "MirStar")) {
            g_luaSkinsLastDirect = 1;
            g_luaSkinsLastRanHud = (owner == hudMem || owner == (void *)hudLsw);
            g_luaSkinsLastRanGi = (owner == giMem || owner == (void *)giLsw);
            g_luaSkinsLastRanEnv = true;
            return true;
        }
        if (g_luaBridgeLastBusy) {
            return false;
        }
    }

    bool ranHud = false;
    bool ranGi = false;
    pthread_t gt = g_ueGameThread.load(std::memory_order_acquire);
    const bool onPinnedGameThread = (pthread_main_np() == 0) && gt && pthread_equal(pthread_self(), gt);
    if (g_luaSkinsInjectInFlight || !onPinnedGameThread) {
        NSLog(@"[MirStarLuaSkins] direct Lua miss (skip off-GameThread PE fallback) inflight=%d safeGT=%d Loff=%d host=%d get=%d/%d hosts=%d",
              g_luaSkinsInjectInFlight ? 1 : 0, onPinnedGameThread ? 1 : 0,
              g_luaSkinsLastLOff, g_luaSkinsLastHostOff, g_luaSkinsLastGetTried,
              g_luaSkinsLastGetCand, g_luaSkinsLastGetHost);
        g_luaSkinsLastRanHud = false;
        g_luaSkinsLastRanGi = false;
        g_luaSkinsLastRanEnv = false;
        return false;
    }
    if (giMem && giFunc) {
        FString fstr;
        void *keep = MirStarLuaSkinsMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranGi = MirStarLuaSkinsProcessLuaDoString((UObject *)gameInst, giFunc, &fstr);
            (void)keep;
        }
    }
    if (hudMem && hud && hudFunc) {
        FString fstr;
        void *keep = MirStarLuaSkinsMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranHud = MirStarLuaSkinsProcessLuaDoString((UObject *)hud, hudFunc, &fstr);
            (void)keep;
        }
    }
    if (!ranGi && !ranHud && giFunc) {
        FString fstr;
        void *keep = MirStarLuaSkinsMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranGi = MirStarLuaSkinsProcessLuaDoString((UObject *)gameInst, giFunc, &fstr);
            (void)keep;
        }
    }
    (void)charLen;

    g_luaSkinsLastRanHud = ranHud;
    g_luaSkinsLastRanGi = ranGi;
    g_luaSkinsLastRanEnv = false;
    return ranHud || ranGi;
}

static bool RunLuaString(const char *luaCode) {
    return RunLuaStringWithMode(luaCode, 0);
}

static bool RunLuaStringWhenSafe(const char *luaCode) {
    if (!luaCode || !luaCode[0]) return false;
    if (!MirStarLuaSkinsCanRunLua()) return false;
    return RunLuaString(luaCode);
}

static std::string EscapeLuaStringLiteral(const char *data, size_t len) {
    std::string out;
    out.reserve(len + 32);
    out.push_back('"');
    for (size_t i = 0; i < len; i++) {
        const char c = data[i];
        switch (c) {
            case '\\': out += "\\\\"; break;
            case '"':  out += "\\\""; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if ((unsigned char)c < 0x20) {
                    char hex[8];
                    snprintf(hex, sizeof(hex), "\\%03o", (unsigned char)c);
                    out += hex;
                } else {
                    out.push_back(c);
                }
                break;
        }
    }
    out.push_back('"');
    return out;
}

static void MirStarLuaSkinsResetChunkState(void) {
    g_luaSkinsChunkActive = false;
    g_luaSkinsChunkSource = nullptr;
    g_luaSkinsChunkModuleName = nullptr;
    g_luaSkinsChunkOffset = 0;
    g_luaSkinsChunkTotal = 0;
}

static size_t MirStarLuaSkinsChunkTakeBytes(size_t offset, size_t total) {
    if (offset >= total) return 0;
    const size_t remaining = total - offset;
    size_t take = remaining > kLuaSkinsChunkBytes ? kLuaSkinsChunkBytes : remaining;
    if (offset + take >= total) return take;
    while (take > 0 && g_luaSkinsChunkSource[offset + take - 1] != '\n') {
        take--;
    }
    if (take == 0) {
        take = remaining > kLuaSkinsChunkBytes ? kLuaSkinsChunkBytes : remaining;
    }
    return take;
}

static bool MirStarLuaSkinsBeginChunkedModule(const char *name, const char *code, size_t codeLen) {
    if (!code || codeLen == 0) return false;
    g_luaSkinsChunkActive = true;
    g_luaSkinsChunkSource = code;
    g_luaSkinsChunkModuleName = name;
    g_luaSkinsChunkOffset = 0;
    g_luaSkinsChunkTotal = codeLen;
    // Авто-инжект тоже должен оставлять отчёт для кнопки в Memory — раньше
    // статус-файл получали только после ручного нажатия.
    if (name && strcmp(name, "00_MirStar_bypass.lua") == 0) {
        MirStarLuaSkinsPrimeBypassEnv(true);
    }
    if (!RunLuaStringWhenSafe("pcall(function() _G.__MirStarModuleBuf='' end)\n")) {
        MirStarLuaSkinsResetChunkState();
        return false;
    }
    return true;
}

static void MirStarLuaSkinsSendNextChunk(void) {
    if (!g_luaSkinsChunkActive || !g_luaSkinsChunkSource || g_luaSkinsChunkTotal == 0) {
        MirStarLuaSkinsResetChunkState();
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        return;
    }

    if (!MirStarLuaSkinsCanRunLua()) {
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        return;
    }

    const size_t remaining = g_luaSkinsChunkTotal - g_luaSkinsChunkOffset;
    size_t take = MirStarLuaSkinsChunkTakeBytes(g_luaSkinsChunkOffset, g_luaSkinsChunkTotal);
    if (take == 0) {
        MirStarLuaSkinsResetChunkState();
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        return;
    }
    std::string appendCmd;
    const size_t kMaxAppendCmd = 12000;
    for (;;) {
        const std::string escaped =
            EscapeLuaStringLiteral(g_luaSkinsChunkSource + g_luaSkinsChunkOffset, take);
        appendCmd =
            "pcall(function() _G.__MirStarModuleBuf=(_G.__MirStarModuleBuf or '').." + escaped + " end)\n";
        if (appendCmd.size() <= kMaxAppendCmd || take <= 32) break;
        take = take / 2;
    }
    const bool isLast = (g_luaSkinsChunkOffset + take >= g_luaSkinsChunkTotal);
    if (!RunLuaStringWhenSafe(appendCmd.c_str())) {
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        return;
    }

    g_luaSkinsChunkOffset += take;
    MirStarLuaSkinsUpdateOverlay();

    if (!isLast) {
        MirStarLuaSkinsScheduleInjectRetry(0.12);
        return;
    }

    if (g_luaSkinsChunkModuleName && strstr(g_luaSkinsChunkModuleName, "wardrobe") != nullptr) {
        RunLuaStringWhenSafe("pcall(function() _G.__MirStarDeferSec=1.0 end)\n");
    } else if (g_luaSkinsChunkModuleName && strstr(g_luaSkinsChunkModuleName, "weapon_skins") != nullptr) {
        RunLuaStringWhenSafe("pcall(function() _G.__MirStarDeferSec=0.7 end)\n");
    }
    if (!RunLuaStringWhenSafe(kMirStarModuleBufLoadLua)) {
        g_luaSkinsChunkOffset = 0;
        RunLuaStringWhenSafe("pcall(function() _G.__MirStarModuleBuf=nil end)\n");
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        return;
    }

    NSLog(@"[MirStarLuaSkins] Loaded %s (chunked %zu bytes, deferred exec)",
          g_luaSkinsChunkModuleName ? g_luaSkinsChunkModuleName : "large-module",
          g_luaSkinsChunkTotal);
    const char *doneName = g_luaSkinsChunkModuleName;
    if (doneName && strstr(doneName, "wardrobe") != nullptr) {
        MirStarLuaSkinsMarkQuiet(16.0);
    } else if (doneName && strstr(doneName, "weapon_skins") != nullptr) {
        MirStarLuaSkinsMarkQuiet(4.5);
    } else if (doneName && strstr(doneName, "vehicle") != nullptr) {
        MirStarLuaSkinsMarkQuiet(3.5);
    } else if (doneName && strstr(doneName, "08_full_items_lite_hooks") != nullptr) {
        MirStarLuaSkinsMarkQuiet(3.0);
    } else if (doneName && strstr(doneName, "08_full_items_lite_tail") != nullptr) {
        MirStarLuaSkinsMarkQuiet(4.0);
    } else if (doneName && strstr(doneName, "08_full_items_lite_data_") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.28);
    } else if (doneName && strstr(doneName, "08_full_items_lite_head") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.20);
    } else if (doneName && strstr(doneName, "06_MirStar_uc") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.80);
    } else {
        MirStarLuaSkinsMarkQuiet(1.2);
    }
    MirStarLuaSkinsResetChunkState();
    g_luaSkinsModuleIndex++;

    if (g_luaSkinsModuleIndex < kMirStarLuaModuleCount) {
        MirStarLuaSkinsScheduleInjectRetry(MirStarLuaSkinsGapAfterModule(doneName));
        return;
    }
    MirStarLuaSkinsScheduleInjectRetry(MirStarLuaSkinsGapAfterModule(doneName));
}

static void MirStarLuaSkinsPushPathsToLua(void) {
    @autoreleasepool {
        NSString *prefsPath = MirStarLuaSkinsPrefsAbsPath() ?: @"";
        NSString *dumpPath = MirStarLuaSkinsPatchDumpAbsPath() ?: @"";
        NSString *catalogPath = MirStarLuaSkinsCatalogCacheAbsPath() ?: @"";
        NSString *appVer = MirStarLuaSkinsAppVersionKey() ?: @"auto";
        NSString *bootRaw = @"";
        NSFileManager *fm = [NSFileManager defaultManager];
        if (prefsPath.length && [fm fileExistsAtPath:prefsPath]) {
            bootRaw = [NSString stringWithContentsOfFile:prefsPath encoding:NSUTF8StringEncoding error:nil] ?: @"";
        }
        const char *pUtf = prefsPath.UTF8String ?: "";
        const char *dUtf = dumpPath.UTF8String ?: "";
        const char *cUtf = catalogPath.UTF8String ?: "";
        const char *vUtf = appVer.UTF8String ?: "auto";
        const char *bUtf = bootRaw.UTF8String ?: "";
        std::string code = "pcall(function() _G.__MirStarPrefsPath=" + EscapeLuaStringLiteral(pUtf, strlen(pUtf)) +
                           " _G.__MirStarPatchDumpPath=" + EscapeLuaStringLiteral(dUtf, strlen(dUtf)) +
                           " _G.__MirStarCatalogPath=" + EscapeLuaStringLiteral(cUtf, strlen(cUtf)) +
                           " _G.__MirStarAppVer=" + EscapeLuaStringLiteral(vUtf, strlen(vUtf));
        if (bUtf[0]) {
            code += " if not _G.__MirStarBootPrefsRaw then _G.__MirStarBootPrefsRaw=" +
                    EscapeLuaStringLiteral(bUtf, strlen(bUtf)) + " end";
        }
        code += " end)\n";
        RunLuaStringWhenSafe(code.c_str());

        // Pre-seed version-matched auto-discovery catalog cache so Stage 1 & Stage 5 load in <5ms
        if (catalogPath.length && [fm fileExistsAtPath:catalogPath]) {
            NSString *catRaw = [NSString stringWithContentsOfFile:catalogPath encoding:NSUTF8StringEncoding error:nil];
            NSString *expectedPrefix = [NSString stringWithFormat:@"ver=%@", appVer];
            if (catRaw.length > 0 && catRaw.length <= (512 * 1024) &&
                ([catRaw hasPrefix:[expectedPrefix stringByAppendingString:@"\n"]] ||
                 [catRaw hasPrefix:[expectedPrefix stringByAppendingString:@"\r\n"]])) {
                const char *catUtf = catRaw.UTF8String;
                if (catUtf && catUtf[0]) {
                    std::string catCode = "pcall(function() if not _G.__MirStarBootCatalogRaw then _G.__MirStarBootCatalogRaw=" +
                                          EscapeLuaStringLiteral(catUtf, strlen(catUtf)) + " end end)\n";
                    RunLuaStringWhenSafe(catCode.c_str());
                }
            }
        }
    }
}

static bool MirStarLuaSkinsInstallScheduler(void) {
    bool a = RunLuaStringWhenSafe(kMirStarSchedulerLuaA);
    bool b = RunLuaStringWhenSafe(kMirStarSchedulerLuaB);
    if (a || b) {
        MirStarLuaSkinsPushPathsToLua();
    }
    return a || b;
}

static bool MirStarLuaSkinsRunModuleCode(const char *name, const char *code) {
    if (!code || !code[0]) return false;
    if (!MirStarLuaSkinsCanRunLua()) return false;

    const size_t codeLen = strlen(code);
    const bool hasDirectC = (g_luaL_loadbufferx != nullptr && g_lua_pcallk_raw != nullptr);
    const bool isLite08 = (name && strstr(name, "08_full_items_lite") != nullptr);
    const bool forceChunk =
        !hasDirectC && !isLite08 &&
        ((name && (strstr(name, "wardrobe") != nullptr ||
                   strstr(name, "weapon_skins") != nullptr ||
                   strstr(name, "vehicle") != nullptr)) ||
         codeLen > kLuaSkinsDirectMaxBytes);
    if (forceChunk) {
        if (!MirStarLuaSkinsBeginChunkedModule(name, code, codeLen)) return false;
        MirStarLuaSkinsScheduleInjectRetry(0.12);
        return true;
    }
    return RunLuaStringWhenSafe(code);
}

static void MirStarLuaSkinsResetSchedulerState(void) {
    if (!g_luaPreferredL || !MirStarLooksLikeLuaState(g_luaPreferredL)) return;
    if (!g_luaSkinsInjectInFlight) return;
    RunLuaStringWhenSafe("_G.__MirStarScheduler=nil\n");
}

static NSTimeInterval MirStarLuaSkinsGapAfterModule(const char *name) {
    if (name && strstr(name, "wardrobe") != nullptr) {
        return 0.22;
    }
    if (name && strstr(name, "weapon_skins") != nullptr) {
        return 0.15;
    }
    if (name && strstr(name, "kill_counter") != nullptr) {
        return 0.12;
    }
    if (name && strstr(name, "global_hooks") != nullptr) {
        return 0.12;
    }
    if (name && strstr(name, "vehicle") != nullptr) {
        return 0.15;
    }
    if (name && strstr(name, "06_MirStar_uc") != nullptr) {
        return 0.12;
    }
    if (name && strstr(name, "08_full_items_lite_data_") == name) {
        return 0.06;
    }
    if (name && strcmp(name, "08_full_items_lite_head.lua") == 0) {
        return 0.06;
    }
    if (name && strcmp(name, "08_full_items_lite_tail.lua") == 0) {
        return 0.18;
    }
    if (name && strcmp(name, "08_full_items_lite_hooks.lua") == 0) {
        return 0.12;
    }
    return kLuaSkinsEnqueueGapSec;
}

static void MirStarLuaSkinsMarkQuietAfterDirectModule(const char *name) {
    if (!name) {
        MirStarLuaSkinsMarkQuiet(0.10);
        return;
    }
    if (strstr(name, "06_MirStar_uc") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.10);
        return;
    }
    if (strstr(name, "wardrobe") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.18);
        return;
    }
    if (strstr(name, "08_full_items_lite_data_") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.05);
        return;
    }
    if (strstr(name, "08_full_items_lite_head") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.05);
        return;
    }
    if (strstr(name, "08_full_items_lite_tail") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.15);
        return;
    }
    if (strstr(name, "08_full_items_lite_hooks") != nullptr) {
        MirStarLuaSkinsMarkQuiet(0.10);
        return;
    }
    MirStarLuaSkinsMarkQuiet(0.10);
}

static int MirStarLuaSkinsModuleStage(const char *name) {
    if (!name) return -1;
    // Раньше оба bypass-модуля возвращали -1, а InjectNextModule такие модули
    // просто пропускает -> код bypass никогда не исполнялся.
    if (strcmp(name, "00_MirStar_bypass.lua") == 0) return 0;
    if (strcmp(name, "10_MirStar_bypass_tail.lua") == 0) return 5;
    if (strcmp(name, "06_MirStar_uc.lua") == 0) return 0;
    if (strcmp(name, "03_MirStar_wardrobe.lua") == 0) return 1;
    if (strcmp(name, "04_global_hooks.lua") == 0) return 2;
    if (strcmp(name, "05_MirStar_weapon_skins.lua") == 0) return 3;
    if (strcmp(name, "01_kill_counter.lua") == 0) return 3;
    if (strcmp(name, "02_vehicle_skins.lua") == 0) return 3;
    if (strcmp(name, "08_full_items_lite_hooks.lua") == 0) return 4;
    if (strstr(name, "08_full_items_lite_head") != nullptr) return 4;
    if (strstr(name, "08_full_items_lite_data_") != nullptr) return 4;
    if (strcmp(name, "08_full_items_lite_tail.lua") == 0) return 5;
    if (strcmp(name, "09_MirStar_zone_predictive.lua") == 0) return 5;
    return -1;
}

static bool MirStarLuaSkinsModulePermanentlyEnabled(const char *name) {
    if (!name) return false;
    if (strcmp(name, "07_lobby_ui.lua") == 0) return false;
    const int st = MirStarLuaSkinsModuleStage(name);
    if (st < 0) return false;
    if (kLuaSkinsDisableGuns && (st == 1 || st == 2 || st == 3)) return false;
    if (kLuaSkinsGunsOnly) {
        return st == 0 || st == 1 || st == 3;
    }
    return true;
}

static bool MirStarLuaSkinsStageHasWork(int stage) {
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        const char *nm = kMirStarLuaModules[i].name;
        if (MirStarLuaSkinsModuleStage(nm) == stage &&
            MirStarLuaSkinsModulePermanentlyEnabled(nm)) {
            return true;
        }
    }
    return false;
}

static bool MirStarLuaSkinsShouldLoadModule(const char *name) {
    if (!MirStarLuaSkinsModulePermanentlyEnabled(name)) return false;
    const int st = MirStarLuaSkinsModuleStage(name);
    if (kLuaSkinsTapStages) {
        return st == g_luaSkinsActiveStage;
    }
    return true;
}

static void MirStarLuaSkinsSeekStageStart(int stage) {
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        if (MirStarLuaSkinsModuleStage(kMirStarLuaModules[i].name) == stage) {
            g_luaSkinsModuleIndex = i;
            return;
        }
    }
}

static void MirStarLuaSkinsPauseForNextTap(void) {
    g_luaSkinsInjectInFlight = false;
    g_luaSkinsAwaitingTap = true;
    g_luaSkinsOverlayHideAt = 0.0;
    int next = g_luaSkinsActiveStage + 1;
    while (next < kLuaSkinsStageCount && !MirStarLuaSkinsStageHasWork(next)) next++;
    if (next < kLuaSkinsStageCount) {
        MirStarLuaSkinsSeekStageStart(next);
    }
    MirStarLuaSkinsEnsureOverlay();
    MirStarLuaSkinsUpdateOverlay();
    NSLog(@"[MirStarLuaSkins] stage %d/%d done — waiting tap (next idx=%zu)",
          g_luaSkinsActiveStage + 1, kLuaSkinsStageCount, g_luaSkinsModuleIndex);
}

static void MirStarLuaSkinsStartOrAdvanceStage(void) {
    if (!LuaSkinsEnabled) return;
    if (g_luaSkinsInjected) return;
    if (g_luaSkinsInjectInFlight || g_luaSkinsChunkActive) {
        NSLog(@"[MirStarLuaSkins] tap ignored — load still running");
        return;
    }
    if (!g_luaSkinsAwaitingTap && g_luaSkinsSessionReady) return;

    if (!MirStarLuaSkinsLuaRuntimeReady()) {
        NSLog(@"[MirStarLuaSkins] tap ignored — Lua runtime not ready");
        return;
    }

    if (!g_luaSkinsSessionReady) {
        g_luaSkinsActiveStage = 0;
        g_luaSkinsAwaitingTap = false;
        MirStarLuaSkinsBeginModularInject();
        return;
    }

    if (g_luaSkinsActiveStage + 1 >= kLuaSkinsStageCount) {
        MirStarLuaSkinsFinishInject();
        return;
    }
    g_luaSkinsActiveStage++;
    while (g_luaSkinsActiveStage < kLuaSkinsStageCount &&
           !MirStarLuaSkinsStageHasWork(g_luaSkinsActiveStage)) {
        NSLog(@"[MirStarLuaSkins] skip empty stage %d/%d",
              g_luaSkinsActiveStage + 1, kLuaSkinsStageCount);
        g_luaSkinsActiveStage++;
    }
    if (g_luaSkinsActiveStage >= kLuaSkinsStageCount) {
        MirStarLuaSkinsFinishInject();
        return;
    }
    g_luaSkinsAwaitingTap = false;
    g_luaSkinsInjectInFlight = true;
    g_luaSkinsOverlayHideAt = 0.0;
    MirStarLuaSkinsSeekStageStart(g_luaSkinsActiveStage);
    NSLog(@"[MirStarLuaSkins] tap → start stage %d/%d idx=%zu",
          g_luaSkinsActiveStage + 1, kLuaSkinsStageCount, g_luaSkinsModuleIndex);
    MirStarLuaSkinsEnsureOverlay();
    MirStarLuaSkinsUpdateOverlay();
    MirStarLuaSkinsScheduleInjectRetry(0.25);
}

static size_t MirStarLuaSkinsActiveModuleCount(void) {
    size_t count = 0;
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        if (MirStarLuaSkinsShouldLoadModule(kMirStarLuaModules[i].name)) {
            count++;
        }
    }
    return count;
}

static size_t MirStarLuaSkinsLoadedModuleCount(void) {
    const size_t totalModules = kMirStarLuaModuleCount;
    const size_t iter = g_luaSkinsModuleIndex < totalModules ? g_luaSkinsModuleIndex : totalModules;
    size_t loaded = 0;
    for (size_t i = 0; i < iter; i++) {
        if (MirStarLuaSkinsShouldLoadModule(kMirStarLuaModules[i].name)) {
            loaded++;
        }
    }
    const size_t totalActive = MirStarLuaSkinsActiveModuleCount();
    if (loaded > totalActive) loaded = totalActive;
    return loaded;
}

static double MirStarLuaSkinsEffectiveLoaded(void) {
    const double base = (double)MirStarLuaSkinsLoadedModuleCount();
    if (g_luaSkinsChunkActive && g_luaSkinsChunkTotal > 0) {
        return base + ((double)g_luaSkinsChunkOffset / (double)g_luaSkinsChunkTotal);
    }
    return base;
}

static void MirStarLuaSkinsFormatProgressBar(char *out, size_t outSize, size_t loaded, size_t total) {
    if (!out || outSize == 0) return;
    const int slots = 12;
    const size_t safeTotal = total > 0 ? total : 1;
    int fill = (int)((loaded * slots) / safeTotal);
    if (fill < 0) fill = 0;
    if (fill > slots) fill = slots;
    int percent = (int)((loaded * 100) / safeTotal);
    if (percent < 0) percent = 0;
    if (percent > 100) percent = 100;

    char bar[20];
    int p = 0;
    bar[p++] = '[';
    for (int i = 0; i < slots && p < (int)sizeof(bar) - 2; i++) {
        bar[p++] = i < fill ? '#' : '-';
    }
    bar[p++] = ']';
    bar[p] = 0;

    snprintf(out, outSize, "%s %d%%", bar, percent);
}

static const char *MirStarLuaSkinsFindModuleCode(const char *name) {
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        if (strcmp(kMirStarLuaModules[i].name, name) == 0) {
            return kMirStarLuaModules[i].code;
        }
    }
    return nullptr;
}

static void MirStarLuaSkinsWardrobePassWatch(int attempt);
static NSString *MirStarLuaSkinsReadConfirmMessage(NSString *absPath);

static void MirStarLuaSkinsShowDiagAlert(NSString *title, NSString *tag) {
    const int hudOff = g_luaSkinsLastEnvCount & 0xFFFF;
    const int giOff = (g_luaSkinsLastEnvCount >> 16) & 0xFFFF;
    MirStarLuaSkinsShowAlert(title,
        [NSString stringWithFormat:
            @"%@|dir=%d|res=%d|Loff=%d|host=%d|get=%d/%d|gh=%d|lr=%d|pr=%d|hOff=%d|gOff=%d|%@",
            g_luaSkinsLastDirect ? @"PING|direct" : @"NATIVE|waiting",
            g_luaSkinsLastDirect,
            g_luaSkinsResolveState,
            g_luaSkinsLastLOff,
            g_luaSkinsLastHostOff,
            g_luaSkinsLastGetTried,
            g_luaSkinsLastGetCand,
            g_luaSkinsLastGetHost,
            g_luaSkinsLastLoadRc,
            g_luaSkinsLastPcallRc,
            hudOff,
            giOff,
            tag]);
}

static void MirStarLuaSkinsFailInject(NSString *reason) {
    g_luaSkinsInjectInFlight = false;
    g_luaSkinsSchedulerInstalled = false;
    g_luaSkinsSessionReady = false;
    g_luaSkinsAwaitingTap = true;
    MirStarDetachAllShadowVtables();
    MirStarLuaSkinsUpdateOverlay();
    NSLog(@"[MirStarLuaSkins] inject FAIL: %@ (will retry via timer)", reason);
    if (LuaSkinsEnabled) {
        MirStarLuaSkinsEnsureTimer();
    } else {
        MirStarLuaSkinsStopTimer();
    }
    if (!kLuaSkinsSilentUI) {
        MirStarLuaSkinsShowDiagAlert(@"LuaSkins 4.5", reason.length ? reason : @"FAIL");
    }
}

static void MirStarLuaSkinsFinishInject(void) {
    g_luaInjectedVmPtr = g_luaPreferredL ?: g_luaSkinsLastL;
    g_luaInjectedHudPtr = (void *)MirStarLuaSkinsResolveLobbyHUD(MirStarLuaSkinsGameInstance());
    g_luaSkinsInjected = true;
    MirStarLuaSkinsStopTimer();

    const int hudOff = g_luaSkinsLastEnvCount & 0xFFFF;
    const int giOff = (g_luaSkinsLastEnvCount >> 16) & 0xFFFF;
    NSString *absPath = MirStarLuaSkinsNativeConfirmAbsPath();
    [@"NATIVE|ok" writeToFile:absPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    bool poke = false;
    g_luaSkinsInjectInFlight = false;

    MirStarLuaSkinsSyncSettingsNow();
    MirStarDetachAllShadowVtables();
    g_luaSkinsAwaitingTap = false;
    g_luaSkinsOverlayHideAt = CFAbsoluteTimeGetCurrent() + (kLuaSkinsShowOverlay ? 6.0 : 0.1);
    MirStarLuaSkinsUpdateOverlay();
    NSLog(@"[MirStarLuaSkins] ALL 6 parts OK direct=%d L=%p lr=%d pr=%d poke=%d",
          g_luaSkinsLastDirect, g_luaSkinsLastL,
          g_luaSkinsLastLoadRc, g_luaSkinsLastPcallRc, poke ? 1 : 0);

    if (kLuaSkinsSilentUI) return;

    const int resState = g_luaSkinsResolveState;
    const int lastDirect = g_luaSkinsLastDirect;
    const int lastLOff = g_luaSkinsLastLOff;
    const int lastHostOff = g_luaSkinsLastHostOff;
    const int lastGetTried = g_luaSkinsLastGetTried;
    const int lastGetCand = g_luaSkinsLastGetCand;
    const int lastGetHost = g_luaSkinsLastGetHost;
    const int lastLoadRc = g_luaSkinsLastLoadRc;
    const int lastPcallRc = g_luaSkinsLastPcallRc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSString *msg = MirStarLuaSkinsReadConfirmMessage(absPath);
        NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
        if ([clip hasPrefix:@"PING|"]) msg = clip;
        MirStarLuaSkinsShowAlert(@"LuaSkins 4.5",
            [NSString stringWithFormat:
                @"%@|poke=%d|dir=%d|res=%d|Loff=%d|host=%d|get=%d/%d|gh=%d|lr=%d|pr=%d|hOff=%d|gOff=%d|FINISH",
                msg.length ? msg : @"FORCE|pending|no-lua",
                poke ? 1 : 0,
                lastDirect,
                resState,
                lastLOff,
                lastHostOff,
                lastGetTried,
                lastGetCand,
                lastGetHost,
                lastLoadRc,
                lastPcallRc,
                hudOff,
                giOff]);
    });
}

static NSString *MirStarLuaSkinsReadConfirmMessage(NSString *absPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (absPath.length && [fm fileExistsAtPath:absPath]) {
        NSString *t = [NSString stringWithContentsOfFile:absPath encoding:NSUTF8StringEncoding error:nil];
        if (t.length) return t;
    }
    NSString *found = MirStarLuaSkinsFindFileNamed(@"mirstar_guns_confirm.txt");
    if (found.length) {
        NSString *t = [NSString stringWithContentsOfFile:found encoding:NSUTF8StringEncoding error:nil];
        if (t.length) return t;
    }
    @autoreleasepool {
        NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
        if ([clip containsString:@"FORCE|"] || [clip containsString:@"PING|"] ||
            [clip containsString:@"hooked="] || [clip containsString:@"ok45"] ||
            [clip containsString:@"PASS"]) {
            return clip;
        }
    }
    return nil;
}

static void MirStarLuaSkinsWardrobePassWatch(int attempt) {
    (void)attempt;
}

static bool MirStarLuaSkinsLuaVmReady(void) {
    USTExtraGameInstance *gi = MirStarLuaSkinsGameInstance();
    if (!gi) return false;
    if (g_giLswMemberOff > 0) {
        void *mem = *reinterpret_cast<void **>((uint8_t *)gi + g_giLswMemberOff);
        if (mem && MirStarPtrReadable(mem, sizeof(void *))) return true;
    }
    return true;
}

static void MirStarLuaSkinsTryInject(void) {
    if (g_luaSkinsInjected) {
        MirStarLuaSkinsStopTimer();
        return;
    }
    if (!LuaSkinsEnabled) return;
    if (g_luaSkinsInjectInFlight || g_luaSkinsChunkActive) return;
    if (g_luaSkinsStart == 0.0) {
        g_luaSkinsStart = CFAbsoluteTimeGetCurrent();
        return;
    }
    if ((CFAbsoluteTimeGetCurrent() - g_luaSkinsStart) < kLuaSkinsInjectDelaySec) return;
    if (!MirStarLuaSkinsLuaRuntimeReady()) return;

    // Only install CoronaLab Heap Bypass once Lobby Lua/SDK runtime is ready (zero boot lag!)
    MirStarEnsureCoronaLabHeapBypass();
    if (g_luaSkinsLuaReadyAt == 0.0) {
        g_luaSkinsLuaReadyAt = CFAbsoluteTimeGetCurrent();
        NSLog(@"[MirStarLuaSkins] Lobby Lua runtime ready — waiting %.1fs before auto-inject", kLuaSkinsLuaReadyGraceSec);
        return;
    }
    if ((CFAbsoluteTimeGetCurrent() - g_luaSkinsLuaReadyAt) < kLuaSkinsLuaReadyGraceSec) return;

    if (!kLuaSkinsTapStages) {
        MirStarLuaSkinsBeginModularInject();
        return;
    }
    if (kLuaSkinsShowOverlay) {
        MirStarLuaSkinsEnsureOverlay();
        MirStarLuaSkinsUpdateOverlay();
    }
}

static void MirStarLuaSkinsInjectNextModule(void) {
    if (!MirStarLuaSkinsLuaRuntimeReady()) {
        g_luaSkinsInjectInFlight = false;
        return;
    }
    if (!MirStarLuaSkinsLuaVmReady()) {
        MirStarLuaSkinsScheduleInjectRetry(0.5);
        return;
    }

    if (!MirStarLuaSkinsCanRunLua()) {
        const NSTimeInterval wait = MirStarLuaSkinsQuietRemaining();
        MirStarLuaSkinsScheduleInjectRetry(wait > 0 ? wait + 0.05 : kLuaSkinsRetryWhenBusySec);
        return;
    }

    if (g_luaPreferredL && !MirStarLooksLikeLuaState(g_luaPreferredL)) {
        g_luaPreferredL = nullptr;
        g_luaSkinsLastL = nullptr;
    }

    if (g_luaSkinsChunkActive) {
        MirStarLuaSkinsSendNextChunk();
        return;
    }

    static int sSchedRetries = 0;
    if (!g_luaSkinsSchedulerInstalled) {
        if (!MirStarLuaSkinsInstallScheduler()) {
            if (sSchedRetries < 24) {
                sSchedRetries++;
                MirStarLuaSkinsScheduleInjectRetry(0.30);
                return;
            }
            sSchedRetries = 0;
            MirStarLuaSkinsFailInject(@"NO_SCHED");
            return;
        }
        sSchedRetries = 0;
        g_luaSkinsSchedulerInstalled = true;
        NSLog(@"[MirStarLuaSkins] Installed Lua globals scheduler");
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsEnqueueGapSec);
        return;
    }

    while (g_luaSkinsModuleIndex < kMirStarLuaModuleCount) {
        const char *nm = kMirStarLuaModules[g_luaSkinsModuleIndex].name;
        const int st = MirStarLuaSkinsModuleStage(nm);
        if (st < 0) {
            g_luaSkinsModuleIndex++;
            continue;
        }
        if (kLuaSkinsTapStages && st > g_luaSkinsActiveStage) {
            break;
        }
        if (MirStarLuaSkinsShouldLoadModule(nm)) break;
        g_luaSkinsModuleIndex++;
    }

    if (g_luaSkinsModuleIndex >= kMirStarLuaModuleCount) {
        if (kLuaSkinsTapStages && g_luaSkinsActiveStage + 1 < kLuaSkinsStageCount) {
            MirStarLuaSkinsPauseForNextTap();
            return;
        }
        MirStarLuaSkinsFinishInject();
        return;
    }

    if (kLuaSkinsTapStages) {
        const int nextSt = MirStarLuaSkinsModuleStage(kMirStarLuaModules[g_luaSkinsModuleIndex].name);
        if (nextSt > g_luaSkinsActiveStage) {
            MirStarLuaSkinsPauseForNextTap();
            return;
        }
        if (nextSt < g_luaSkinsActiveStage) {
            MirStarLuaSkinsSeekStageStart(g_luaSkinsActiveStage);
            MirStarLuaSkinsScheduleInjectRetry(0.05);
            return;
        }
    }

    const MirStarLuaModule &mod = kMirStarLuaModules[g_luaSkinsModuleIndex];
    g_luaSkinsActiveStage = MirStarLuaSkinsModuleStage(mod.name);
    if (g_luaSkinsActiveStage < 0) g_luaSkinsActiveStage = 0;

    if (!MirStarLuaSkinsRunModuleCode(mod.name, mod.code)) {
        g_luaModuleRetryCount++;
        MirStarLuaSkinsScheduleInjectRetry(kLuaSkinsRetryWhenBusySec);
        NSLog(@"[MirStarLuaSkins] Load %s failed (try=%d reason=%d lr=%d pr=%d tk=%d), retry later",
              mod.name, g_luaModuleRetryCount, g_luaBridgeFailReason,
              g_luaSkinsLastLoadRc, g_luaSkinsLastPcallRc, g_hudTickHookInstalled ? 1 : 0);
        return;
    }
    g_luaModuleRetryCount = 0;

    if (g_luaSkinsChunkActive) {
        MirStarLuaSkinsUpdateOverlay();
        return;
    }

    g_luaSkinsModuleIndex++;
    NSLog(@"[MirStarLuaSkins] Loaded %s (stage %d)", mod.name, g_luaSkinsActiveStage + 1);
    MirStarLuaSkinsMarkQuietAfterDirectModule(mod.name);
    MirStarLuaSkinsUpdateOverlay();

    if (g_luaSkinsModuleIndex < kMirStarLuaModuleCount) {
        size_t peek = g_luaSkinsModuleIndex;
        while (peek < kMirStarLuaModuleCount) {
            const char *pn = kMirStarLuaModules[peek].name;
            const int pst = MirStarLuaSkinsModuleStage(pn);
            if (pst < 0) { peek++; continue; }
            if (pst > g_luaSkinsActiveStage) {
                NSTimeInterval gap = MirStarLuaSkinsGapAfterModule(mod.name);
                if (!kLuaSkinsTapStages && gap < 0.22) gap = 0.22;
                MirStarLuaSkinsScheduleInjectRetry(gap);
                return;
            }
            break;
        }
        MirStarLuaSkinsScheduleInjectRetry(MirStarLuaSkinsGapAfterModule(mod.name));
        return;
    }

    if (kLuaSkinsTapStages && g_luaSkinsActiveStage + 1 < kLuaSkinsStageCount) {
        MirStarLuaSkinsScheduleInjectRetry(MirStarLuaSkinsGapAfterModule(mod.name));
        return;
    }
    MirStarLuaSkinsFinishInject();
}

static void MirStarLuaSkinsBeginModularInject(void) {
    if (g_luaSkinsInjected) return;
    if (g_luaSkinsInjectInFlight) return;
    if (g_luaSkinsInMatch.load(std::memory_order_acquire)) return;
    MirStarEnsureCoronaLabHeapBypass();
    if (!MirStarLuaSkinsGameInstance()) {
        g_luaSkinsAwaitingTap = kLuaSkinsTapStages;
        return;
    }

    g_luaSkinsInjectInFlight = true;
    g_luaSkinsAwaitingTap = false;
    if (!g_luaSkinsSessionReady) {
        g_luaSkinsModuleIndex = 0;
        g_luaSkinsActiveStage = 0;
        g_luaSkinsSchedulerInstalled = false;
    }
    g_luaSkinsQuietUntil = 0.0;
    g_luaSkinsLastLOff = -1;
    g_luaSkinsLastHostOff = -1;
    g_luaSkinsLastGetCand = 0;
    g_luaSkinsLastGetTried = 0;
    g_luaSkinsLastGetHost = 0;
    g_luaSkinsLastLoadRc = -99;
    g_luaSkinsLastPcallRc = -99;
    g_luaSkinsLastDirect = 0;
    g_luaPreferredL = nullptr;
    g_luaSkinsLastL = nullptr;
    g_luaStateGetByIndex = nullptr;
    (void)MirStarResolveLuaCApi();

    void *L = nullptr;
    {
        auto *gi = MirStarLuaSkinsGameInstance();
        UGameFrontendHUD *hud = gi ? MirStarLuaSkinsResolveLobbyHUD(gi) : nullptr;
        void *owners[] = {
            hud && g_hudLswMemberOff > 0
                ? *reinterpret_cast<void **>((uint8_t *)hud + g_hudLswMemberOff) : nullptr,
            (void *)MirStarLuaSkinsQueryHudLsw(hud),
            gi && g_giLswMemberOff > 0
                ? *reinterpret_cast<void **>((uint8_t *)gi + g_giLswMemberOff) : nullptr,
            (void *)MirStarLuaSkinsQueryGiLsw((UUAEGameInstance *)gi),
        };
        for (void *owner : owners) {
            if (!owner) continue;
            L = MirStarGetLuaStateFromLsw(owner);
            if (L) break;
        }
    }
    if (!L) {
        L = MirStarGetLuaStateAndroidStyle();
    }
    if (!L) {
        g_luaSkinsInjectInFlight = false;
        g_luaSkinsAwaitingTap = kLuaSkinsTapStages;
        g_luaSkinsSessionReady = false;
        return;
    }
    g_luaSkinsLastL = L;
    g_luaPreferredL = L;
    g_luaSkinsSessionReady = true;
    g_luaSkinsAwaitingTap = false;
    g_luaSkinsActiveStage = 0;

    MirStarLuaSkinsResetChunkState();
    if (kLuaSkinsShowOverlay) MirStarLuaSkinsEnsureOverlay();
    NSLog(@"[MirStarLuaSkins] Auto-injecting all stages L=%p Loff=%d...",
          L, g_luaSkinsLastLOff);
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarLuaSkinsInjectNextModule();
    });
}

static void MirStarLuaSkinsSyncSettingsNow(void) {
    if (!g_luaSkinsInjected && !LuaSkinsEnabled) return;

    if (!LuaSkinsEnabled) {
        RunLuaStringWhenSafe("_G.LobbyCosmeticEnabled = false\n"
                             "_G.KillCounterFileIOEnabled = false\n"
                             "_G.isFileWatcherActive = false\n");
        return;
    }

    char snippet[768];
    snprintf(snippet, sizeof(snippet),
             "_G.LobbyCosmeticEnabled = %s\n"
             "_G.BanClubEnabled = %s\n"
             "_G.__MirStarEnableKillMsg = %s\n"
             "_G.__MirStarEnableDeadBox = %s\n"
             "_G.__MirStarEnableAutoDiscover = %s\n"
             "_G.KillCounterFileIOEnabled = false\n"
             "_G.isFileWatcherActive = false\n",
             LuaSkinsLobbyCosmetics ? "true" : "false",
             LuaSkinsBanClub ? "true" : "false",
             LuaSkinsKillMsg ? "true" : "false",
             LuaSkinsDeadBox ? "true" : "false",
             LuaSkinsAutoDiscover ? "true" : "false");

    if (LuaSkinsPlayerLevel > 0) {
        char levelSnippet[128];
        snprintf(levelSnippet, sizeof(levelSnippet),
                 "_G.PlayerLevel = %d\n"
                 "if _G.ApplyPlayerLevel then _G.ApplyPlayerLevel() end\n",
                 LuaSkinsPlayerLevel);
        strlcat(snippet, levelSnippet, sizeof(snippet));
    }

    if (LuaSkinsCollectLevel > 0 && LuaSkinsCollectScore > 0) {
        char collectSnippet[160];
        snprintf(collectSnippet, sizeof(collectSnippet),
                 "_G.CollectLevel = %d\n"
                 "_G.CollectScore = %d\n"
                 "if _G.ApplyCollectLevel then _G.ApplyCollectLevel() end\n",
                 LuaSkinsCollectLevel, LuaSkinsCollectScore);
        strlcat(snippet, collectSnippet, sizeof(snippet));
    }

    MirStarLuaSkinsPushPathsToLua();
    RunLuaStringWhenSafe(snippet);
}

static void MirStarLuaSkinsStopOverlay(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MirStarLuaSkinsStopOverlay();
        });
        return;
    }
    if (g_luaSkinsOverlayTimer) {
        dispatch_source_cancel(g_luaSkinsOverlayTimer);
        g_luaSkinsOverlayTimer = NULL;
    }
    if (g_luaSkinsOverlayLabel) {
        [g_luaSkinsOverlayLabel removeFromSuperview];
        g_luaSkinsOverlayLabel = nil;
    }
}

static UIWindow *MirStarLuaSkinsKeyWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *window = nil;
    if ([app respondsToSelector:@selector(connectedScenes)]) {
        for (UIScene *scene in app.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive) continue;
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) return w;
                if (!window) window = w;
            }
        }
    }
    for (UIWindow *w in app.windows) {
        if (w.isKeyWindow) return w;
        if (!window) window = w;
    }
    return window;
}

@interface MirStarLuaSkinsOverlayActions : NSObject
+ (void)onOverlayTap;
@end
@implementation MirStarLuaSkinsOverlayActions
+ (void)onOverlayTap {
    NSLog(@"[MirStarLuaSkins] overlay tapped → stage advance");
    MirStarLuaSkinsStartOrAdvanceStage();
}
@end

static void MirStarLuaSkinsEnsureOverlay(void) {
    if (!kLuaSkinsShowOverlay) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MirStarLuaSkinsEnsureOverlay();
        });
        return;
    }
    if (g_luaSkinsOverlayTimer) return;

    g_luaSkinsOverlayTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(g_luaSkinsOverlayTimer,
                              dispatch_time(DISPATCH_TIME_NOW, 0),
                              (uint64_t)(250 * NSEC_PER_MSEC),
                              (uint64_t)(50 * NSEC_PER_MSEC));
    dispatch_source_set_event_handler(g_luaSkinsOverlayTimer, ^{
        MirStarLuaSkinsUpdateOverlay();
    });
    dispatch_resume(g_luaSkinsOverlayTimer);
}

static void MirStarLuaSkinsFormatWaitStatus(char *out, size_t outSize) {
    if (!out || outSize == 0) return;
    if (g_luaSkinsLobbyDetectedAt > 0.0) {
        NSTimeInterval left = kLuaSkinsAutoInjectAfterLobbySec - (CFAbsoluteTimeGetCurrent() - g_luaSkinsLobbyDetectedAt);
        if (left < 0.0) left = 0.0;
        snprintf(out, outSize, "MirStar lobby ready | auto %.0fs", left);
        return;
    }
    if (g_luaSkinsStart > 0.0) {
        NSTimeInterval lived = CFAbsoluteTimeGetCurrent() - g_luaSkinsStart;
        if (lived < kLuaSkinsInjectDelaySec) {
            snprintf(out, outSize, "MirStar boot wait %.0fs (safe)", kLuaSkinsInjectDelaySec - lived);
            return;
        }
    }
    if (g_luaSkinsLuaReadyAt > 0.0) {
        snprintf(out, outSize, "MirStar ready — TAP HERE to inject");
        return;
    }
    snprintf(out, outSize, "MirStar waiting Lua/SDK...");
}

static void MirStarLuaSkinsUpdateOverlay(void) {
    if (!LuaSkinsEnabled || !kLuaSkinsShowOverlay) {
        if (g_luaSkinsOverlayTimer || g_luaSkinsOverlayLabel) {
            MirStarLuaSkinsStopOverlay();
        }
        return;
    }
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MirStarLuaSkinsUpdateOverlay();
        });
        return;
    }

    if (g_luaSkinsOverlayHideAt > 0.0 && CFAbsoluteTimeGetCurrent() >= g_luaSkinsOverlayHideAt) {
        MirStarLuaSkinsStopOverlay();
        return;
    }

    UIWindow *window = MirStarLuaSkinsKeyWindow();
    if (!window) return;

    if (!g_luaSkinsOverlayLabel) {
        const CGFloat width = window.bounds.size.width;
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(10, 52, width - 20, 48)];
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        label.backgroundColor = [[UIColor colorWithRed:0.05 green:0.05 blue:0.08 alpha:1.0] colorWithAlphaComponent:0.82];
        label.textColor = [UIColor colorWithRed:0.95 green:0.85 blue:1.0 alpha:1.0];
        label.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightSemibold];
        label.numberOfLines = 2;
        label.textAlignment = NSTextAlignmentCenter;
        label.layer.cornerRadius = 8;
        label.clipsToBounds = YES;
        label.userInteractionEnabled = YES;
        label.layer.zPosition = 100000;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:[MirStarLuaSkinsOverlayActions class]
                    action:@selector(onOverlayTap)];
        [label addGestureRecognizer:tap];
        [window addSubview:label];
        [window bringSubviewToFront:label];
        g_luaSkinsOverlayLabel = label;
    } else if (g_luaSkinsOverlayLabel.superview != window) {
        [g_luaSkinsOverlayLabel removeFromSuperview];
        [window addSubview:g_luaSkinsOverlayLabel];
        [window bringSubviewToFront:g_luaSkinsOverlayLabel];
    }

    const char *text = MirStarLuaSkinsStatusText();
    if (text && text[0]) {
        g_luaSkinsOverlayLabel.text = [NSString stringWithUTF8String:text];
    }
}

static void MirStarLuaSkinsStopTimer(void) {
    if (!g_luaSkinsTimer) return;
    dispatch_source_cancel(g_luaSkinsTimer);
    g_luaSkinsTimer = NULL;
}

static void MirStarLuaSkinsEnsureTimer(void) {
    if (g_luaSkinsTimer || g_luaSkinsInjected || g_luaSkinsInjectInFlight) return;

    g_luaSkinsTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(g_luaSkinsTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)),
                              (uint64_t)(1 * NSEC_PER_SEC),
                              (uint64_t)(100 * NSEC_PER_MSEC));
    dispatch_source_set_event_handler(g_luaSkinsTimer, ^{
        MirStarLuaSkinsTryInject();
    });
    dispatch_resume(g_luaSkinsTimer);
}

static void MirStarPrewarmResolversAsync(void) {
    if (g_prewarmStarted.exchange(true, std::memory_order_acq_rel)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (!LuaSkinsEnabled) return;
        (void)MirStarResolveLuaCApi();
        (void)MirStarResolveFrontendHUDTickVtIdx(nullptr, nullptr);
    });
}

// ============================================================================
// Manual bypass control — используется кнопкой в Memory
// ============================================================================
static std::atomic<int> g_luaSkinsBypassState{0}; // 0 не запускали, 1 применён, 2 ошибка, 3 нет Lua

// ---------------------------------------------------------------------------
// Счётчики прогона bypass. Lua кладёт отчёт в файл, C++ его читает и отдаёт
// кнопке в Memory: сколкьо патчей легло, сколько модулей/таблиц задето.
// ---------------------------------------------------------------------------
namespace {
struct MirStarBypassStatSnapshot {
    int applied = 0;
    int failed = 0;
    int modules = 0;
    int tables = 0;
    int runs = 0;
    bool parsed = false;
    char firstError[160] = {0};
};
}

static MirStarBypassStatSnapshot g_bypassStats;
static std::mutex g_bypassStatsLock;

static void MirStarLuaSkinsResetBypassStats(void) {
    std::lock_guard<std::mutex> lock(g_bypassStatsLock);
    g_bypassStats = MirStarBypassStatSnapshot();
}

// Готовит Lua-сторону перед прогоном bypass:
//  * отдаёт путь статус-файла (его пишет модуль, его же читает кнопка);
//  * снимает одноразовый guard _BYPASS_LOADED — без этого второй прогон
//    молча выходил по return и ничего не делал;
//  * снимает «протухший» флаг параллельного прогона.
static void MirStarLuaSkinsPrimeBypassEnv(bool clearStatusFile) {
    NSString *statusPath = MirStarLuaSkinsBypassStatusAbsPath();
    if (clearStatusFile) {
        [[NSFileManager defaultManager] removeItemAtPath:statusPath error:nil];
        MirStarLuaSkinsResetBypassStats();
    }
    const char *pathUtf = statusPath.UTF8String ?: "";
    NSString *unitsPath = MirStarLuaSkinsBypassUnitsAbsPath();
    NSString *prefsPath = MirStarLuaSkinsBypassPrefsAbsPath();
    NSString *logPath = MirStarLuaSkinsBypassLogAbsPath();
    const char *unitsUtf = unitsPath.UTF8String ?: "";
    const char *prefsUtf = prefsPath.UTF8String ?: "";
    const char *logUtf = logPath.UTF8String ?: "";
    std::string pre = "pcall(function() _G.__MIRSTAR_BYPASS_STATUS_PATH=" +
                      EscapeLuaStringLiteral(pathUtf, strlen(pathUtf)) +
                      " _G.__MIRSTAR_BYPASS_UNITS_PATH=" +
                      EscapeLuaStringLiteral(unitsUtf, strlen(unitsUtf)) +
                      " _G.__MIRSTAR_BYPASS_PREFS_PATH=" +
                      EscapeLuaStringLiteral(prefsUtf, strlen(prefsUtf)) +
                      " _G.__MIRSTAR_BYPASS_LOG_PATH=" +
                      EscapeLuaStringLiteral(logUtf, strlen(logUtf)) +
                      " _G._BYPASS_LOADED=nil _G.__MIRSTAR_BYPASS_RUNNING=nil end)\n";
    RunLuaStringWhenSafe(pre.c_str());
}

static void MirStarLuaSkinsLoadBypassStats(void) {
    MirStarBypassStatSnapshot snap;
    NSString *path = MirStarLuaSkinsBypassStatusAbsPath();
    NSString *raw = path ? [NSString stringWithContentsOfFile:path
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil]
                                : nil;
    if (raw.length > 0) {
        NSArray<NSString *> *lines =
            [raw componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (lines.count > 0) {
            NSArray<NSString *> *f = [lines[0] componentsSeparatedByString:@"|"];
            if (f.count >= 6) {
                snap.applied = f[1].intValue;
                snap.failed  = f[2].intValue;
                snap.modules = f[3].intValue;
                snap.tables  = f[4].intValue;
                snap.runs    = f[5].intValue;
                snap.parsed  = true;
                for (NSUInteger i = 1; i < lines.count; i++) {
                    NSString *ln = [lines[i] stringByTrimmingCharactersInSet:
                                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (ln.length == 0) continue;
                    strncpy(snap.firstError, ln.UTF8String ?: "", sizeof(snap.firstError) - 1);
                    break;
                }
            }
        }
    }
    std::lock_guard<std::mutex> lock(g_bypassStatsLock);
    g_bypassStats = snap;
}


// ---------------------------------------------------------------------------
// Ручной прогон bypass. Сам модуль ~120 КБ, а отдавать такой кусок в Lua
// одним вызовом на игровом потоке нельзя (в авто-инжекте для этого есть
// отдельный чанкер). Поэтому кнопка гонит его теми же кусками по 4 КБ,
// но со своим состоянием — очередь авто-инжекта не трогаем.
// ---------------------------------------------------------------------------
static std::atomic<int> g_bypassPumpGen{0};
static const char *g_bypassPumpSrc = nullptr;
static size_t g_bypassPumpTotal = 0;
static size_t g_bypassPumpOff = 0;
static int g_bypassPumpStall = 0;

static const size_t kBypassPumpChunkBytes = 4000;
static const size_t kBypassPumpMaxCmd = 12000;

static const char kBypassPumpLoad[] =
    "pcall(function()\n"
    // Отдельный буфер: авто-инжект и кнопка могут идти одновременно, и общий
    // __MirStarModuleBuf склеил бы два разных модуля в один битый чанк.
    "local s=_G.__MirStarBypassBuf or ''\n"
    "_G.__MirStarBypassBuf=nil\n"
    "if s=='' then return end\n"
    // Любая ошибка компиляции/исполнения модуля попадает в журнал ошибок Lua,
    // его показывает окно LUA BYPASS (вкладка ERRORS).
    "local function logerr(where,e)\n"
    "  local p=_G.__MIRSTAR_BYPASS_LOG_PATH\n"
    "  if type(p)~='string' or p=='' then return end\n"
    "  if type(io)~='table' or type(io.open)~='function' then return end\n"
    "  pcall(function()\n"
    "    local h=io.open(p,'a')\n"
    "    if not h then return end\n"
    "    local t=tostring((os and os.time and os.time()) or 0)\n"
    "    local m=tostring(e):gsub('[\\r\\n]+',' ')\n"
    "    h:write(t..'|'..where..'|'..m..'\\n')\n"
    "    h:close()\n"
    "  end)\n"
    "end\n"
    "local f,err=load(s)\n"
    "if not f then _G.__MIRSTAR_BYPASS_LOAD_ERR=tostring(err) logerr('module',err) return end\n"
    "local ok,t=pcall(require,'common.time_ticker')\n"
    "if ok and t and t.AddTimerOnce then\n"
    "  t.AddTimerOnce(0.2,function() local o,e=pcall(f) if not o then logerr('module.run',e) end end)\n"
    "else\n"
    "  local o,e=pcall(f) if not o then logerr('module.run',e) end\n"
    "end\n"
    "end)\n";

static void MirStarLuaSkinsBypassPump(int gen);

static size_t MirStarLuaSkinsBypassPumpTake(size_t off, size_t total) {
    const size_t remaining = total - off;
    size_t take = remaining > kBypassPumpChunkBytes ? kBypassPumpChunkBytes : remaining;
    if (off + take >= total) return take;
    while (take > 0 && g_bypassPumpSrc[off + take - 1] != '\n') take--;
    if (take == 0) take = remaining > kBypassPumpChunkBytes ? kBypassPumpChunkBytes : remaining;
    return take;
}

static void MirStarLuaSkinsBypassPumpLater(int gen, NSTimeInterval delay, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (gen != g_bypassPumpGen.load(std::memory_order_acquire)) return;
        block();
    });
}

static void MirStarLuaSkinsBypassPump(int gen) {
    if (gen != g_bypassPumpGen.load(std::memory_order_acquire)) return;
    if (!g_bypassPumpSrc || g_bypassPumpTotal == 0 || g_bypassPumpOff >= g_bypassPumpTotal) return;

    if (!MirStarLuaSkinsCanRunLua()) {
        // Lua ещё не готова (лобби грузится) — ждём, но не бесконечно.
        if (++g_bypassPumpStall > 900) {
            g_bypassPumpStall = 0;
            g_luaSkinsBypassState.store(3, std::memory_order_release);
            return;
        }
        MirStarLuaSkinsBypassPumpLater(gen, 0.3, ^{ MirStarLuaSkinsBypassPump(gen); });
        return;
    }
    g_bypassPumpStall = 0;

    size_t take = MirStarLuaSkinsBypassPumpTake(g_bypassPumpOff, g_bypassPumpTotal);
    if (take == 0) {
        g_luaSkinsBypassState.store(2, std::memory_order_release);
        return;
    }

    std::string cmd;
    for (;;) {
        const std::string escaped =
            EscapeLuaStringLiteral(g_bypassPumpSrc + g_bypassPumpOff, take);
        cmd = "pcall(function() _G.__MirStarBypassBuf=(_G.__MirStarBypassBuf or '').." +
              escaped + " end)\n";
        if (cmd.size() <= kBypassPumpMaxCmd || take <= 32) break;
        take /= 2;
    }

    const bool isLast = (g_bypassPumpOff + take >= g_bypassPumpTotal);
    if (!RunLuaString(cmd.c_str())) {
        // Игровой поток занят — повторяем этот же кусок, счётчик офсета не двигаем.
        if (++g_bypassPumpStall > 900) {
            g_bypassPumpStall = 0;
            RunLuaString("pcall(function() _G.__MirStarBypassBuf=nil end)\n");
            g_luaSkinsBypassState.store(2, std::memory_order_release);
            return;
        }
        MirStarLuaSkinsBypassPumpLater(gen, 0.25, ^{ MirStarLuaSkinsBypassPump(gen); });
        return;
    }

    g_bypassPumpOff += take;

    if (!isLast) {
        MirStarLuaSkinsBypassPumpLater(gen, 0.05, ^{ MirStarLuaSkinsBypassPump(gen); });
        return;
    }

    const bool loaded = RunLuaString(kBypassPumpLoad);
    if (!loaded) {
        g_luaSkinsBypassState.store(2, std::memory_order_release);
        return;
    }

    // Все куски ушли и сборочный чанк принят — считаем прогон выполненным.
    // Цифры патчей подтянутся сами, как только модуль допишет отчёт.
    g_luaSkinsBypassState.store(1, std::memory_order_release);
    MirStarLuaSkinsBypassPumpLater(gen, 1.5, ^{
        MirStarLuaSkinsLoadBypassStats();
        int applied = 0, failed = 0, modules = 0, tables = 0, runs = 0;
        const bool have = MirStarLuaSkinsGetBypassStats(&applied, &failed, &modules,
                                                        &tables, &runs, nullptr);
        NSLog(@"[MirStarLuaSkins] bypass manual run done (stats=%d applied=%d failed=%d modules=%d)",
              have ? 1 : 0, applied, failed, modules);
    });
}

bool MirStarLuaSkinsRunBypass(void) {
    if (pthread_main_np() == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MirStarLuaSkinsRunBypass();
        });
        return true;
    }

    // Раньше здесь стоял жёсткий запрет на запуск в матче, из-за него bypass
    // работал только если включить его в главном меню/лобби. Теперь запускать
    // можно в любой момент: достаточно живого GameInstance (Lua-машина игры
    // во время матча никуда не девается).
    if (!MirStarLuaSkinsGameInstance()) {
        g_luaSkinsBypassState.store(3, std::memory_order_release);
        NSLog(@"[MirStarLuaSkins] bypass skipped: game instance not ready (match=%d)",
              g_luaSkinsInMatch.load(std::memory_order_acquire) ? 1 : 0);
        return false;
    }

    (void)MirStarResolveLuaCApi();

    // Чистим прошлый отчёт, чтобы старые цифры не выдавались за новый прогон,
    // и снимаем одноразовый guard модуля (иначе второй прогон ничего не делает).
    MirStarLuaSkinsPrimeBypassEnv(true);

    // Раньше весь модуль (120 КБ) уходил одним вызовом — на игровом потоке
    // это либо обрыв, либо зависание. Теперь гоняем кусками, статус кнопки
    // доезжает сам, когда модуль допишет отчёт.
    g_bypassPumpSrc = kMirStarBypass;
    g_bypassPumpTotal = strlen(kMirStarBypass);
    g_bypassPumpOff = 0;
    g_bypassPumpStall = 0;
    const int gen = g_bypassPumpGen.fetch_add(1, std::memory_order_acq_rel) + 1;
    RunLuaString("pcall(function() _G.__MirStarBypassBuf='' _G.__MIRSTAR_BYPASS_LOAD_ERR=nil end)\n");
    MirStarLuaSkinsBypassPumpLater(gen, 0.05, ^{ MirStarLuaSkinsBypassPump(gen); });
    NSLog(@"[MirStarLuaSkins] bypass manual run queued (%zu bytes, %d chunks)",
          g_bypassPumpTotal, (int)((g_bypassPumpTotal + kBypassPumpChunkBytes - 1) / kBypassPumpChunkBytes));
    return true;
}

bool MirStarLuaSkinsGetBypassStats(int *outApplied, int *outFailed, int *outModules,
                                   int *outTables, int *outRuns, const char **outFirstError) {
    // Кнопка в Memory спрашивает статистику каждый кадр, а отчёт модуль пишет
    // с задержкой (выполнение отложено таймером игры). Поэтому сверяем mtime
    // файла — иначе счётчик патчей навсегда остался бы нулевым.
    static CFAbsoluteTime lastCheck = 0.0;
    static NSTimeInterval lastMTime = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastCheck > 0.5) {
        lastCheck = now;
        NSString *path = MirStarLuaSkinsBypassStatusAbsPath();
        NSDictionary *attrs = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] : nil;
        NSDate *mdate = attrs ? attrs[NSFileModificationDate] : nil;
        const NSTimeInterval mt = mdate ? mdate.timeIntervalSince1970 : 0.0;
        if (mt != lastMTime) {
            lastMTime = mt;
            MirStarLuaSkinsLoadBypassStats();
        }
    }
    std::lock_guard<std::mutex> lock(g_bypassStatsLock);
    if (outApplied) *outApplied = g_bypassStats.applied;
    if (outFailed)  *outFailed  = g_bypassStats.failed;
    if (outModules) *outModules = g_bypassStats.modules;
    if (outTables)  *outTables  = g_bypassStats.tables;
    if (outRuns)    *outRuns    = g_bypassStats.runs;
    if (outFirstError) *outFirstError = g_bypassStats.firstError[0] ? g_bypassStats.firstError : nullptr;
    return g_bypassStats.parsed;
}

int MirStarLuaSkinsBypassState(void) {
    return g_luaSkinsBypassState.load(std::memory_order_acquire);
}

// ============================================================================
// LUA BYPASS: реестр функций (включение по одной из меню Memory)
// ============================================================================
namespace {
struct MirStarBypassUnitRow {
    std::string id, group, title, state, err;
    int on = 0;
    int applied = 0;
};
}

static std::vector<MirStarBypassUnitRow> g_bypassUnitRows;
static std::mutex g_bypassUnitLock;
static NSTimeInterval g_bypassUnitMTime = -1.0;
static CFAbsoluteTime g_bypassUnitCheckAt = 0.0;

static void MirStarBypassUnitsReloadNow(void) {
    std::vector<MirStarBypassUnitRow> rows;
    NSString *path = MirStarLuaSkinsBypassUnitsAbsPath();
    NSString *raw = path ? [NSString stringWithContentsOfFile:path
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil]
                         : nil;
    if (raw.length > 0) {
        NSArray<NSString *> *lines =
            [raw componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        rows.reserve(lines.count);
        for (NSString *line in lines) {
            if (line.length == 0) continue;
            if ([line hasPrefix:@"v1"]) continue;
            NSArray<NSString *> *f = [line componentsSeparatedByString:@"|"];
            if (f.count < 7) continue;
            MirStarBypassUnitRow r;
            r.id      = f[0].UTF8String ?: "";
            r.group   = f[1].UTF8String ?: "";
            r.title   = f[2].UTF8String ?: "";
            r.on      = f[3].intValue;
            r.state   = f[4].UTF8String ?: "";
            r.applied = f[5].intValue;
            r.err     = f[6].UTF8String ?: "";
            if (!r.id.empty()) rows.push_back(std::move(r));
        }
    }
    std::lock_guard<std::mutex> lock(g_bypassUnitLock);
    g_bypassUnitRows = std::move(rows);
}

static void MirStarMaybeReloadBypassUnits(void) {
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - g_bypassUnitCheckAt < 0.4) return;
    g_bypassUnitCheckAt = now;
    NSString *path = MirStarLuaSkinsBypassUnitsAbsPath();
    NSDictionary *attrs = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] : nil;
    NSDate *md = attrs ? attrs[NSFileModificationDate] : nil;
    const NSTimeInterval mt = md ? md.timeIntervalSince1970 : 0.0;
    if (mt != g_bypassUnitMTime) {
        g_bypassUnitMTime = mt;
        MirStarBypassUnitsReloadNow();
    }
}

// Сколько функций в списке (0 = модуль ещё не отдал список).
int MirStarLuaSkinsBypassUnitCount(void) {
    MirStarMaybeReloadBypassUnits();
    std::lock_guard<std::mutex> lock(g_bypassUnitLock);
    return (int)g_bypassUnitRows.size();
}

// Одна строка для меню, поля через TAB:
// id, group, title, on, state, applied, err
bool MirStarLuaSkinsBypassUnitRowAt(int idx, char *out, int cap) {
    if (!out || cap <= 0) return false;
    out[0] = 0;
    MirStarMaybeReloadBypassUnits();
    std::lock_guard<std::mutex> lock(g_bypassUnitLock);
    if (idx < 0 || idx >= (int)g_bypassUnitRows.size()) return false;
    const MirStarBypassUnitRow &r = g_bypassUnitRows[(size_t)idx];
    snprintf(out, (size_t)cap, "%s\t%s\t%s\t%d\t%s\t%d\t%s",
             r.id.c_str(), r.group.c_str(), r.title.c_str(), r.on,
             r.state.c_str(), r.applied, r.err.c_str());
    return true;
}

int MirStarLuaSkinsBypassUnitsRevision(void) {
    NSString *path = MirStarLuaSkinsBypassUnitsAbsPath();
    NSDictionary *attrs = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] : nil;
    NSDate *md = attrs ? attrs[NSFileModificationDate] : nil;
    return (int)((md ? md.timeIntervalSince1970 : 0.0) * 1000.0) ^ (int)g_bypassUnitRows.size();
}

static bool MirStarLuaSkinsBypassEvalCommand(const std::string &code) {
    if (code.empty()) return false;
    if (pthread_main_np() == 0) {
        const std::string copy = code;
        dispatch_async(dispatch_get_main_queue(), ^{
            (void)MirStarLuaSkinsBypassEvalCommand(copy);
        });
        return true;
    }
    (void)MirStarResolveLuaCApi();
    return RunLuaString(code.c_str());
}

bool MirStarLuaSkinsBypassSetUnit(const char *unitId, bool on) {
    if (!unitId || !unitId[0]) return false;
    const std::string lit = EscapeLuaStringLiteral(unitId, strlen(unitId));
    const std::string cmd =
        "pcall(function() local f=_G.MirStarBypassSet if f then f(" + lit + "," +
        (on ? "true" : "false") + ") end end)\n";
    return MirStarLuaSkinsBypassEvalCommand(cmd);
}

bool MirStarLuaSkinsBypassRunUnit(const char *unitId) {
    if (!unitId || !unitId[0]) return false;
    const std::string lit = EscapeLuaStringLiteral(unitId, strlen(unitId));
    return MirStarLuaSkinsBypassEvalCommand(
        "pcall(function() local f=_G.MirStarBypassRun if f then f(" + lit + ") end end)\n");
}

bool MirStarLuaSkinsBypassSetAllUnits(bool on) {
    return MirStarLuaSkinsBypassEvalCommand(
        on ? "pcall(function() local f=_G.MirStarBypassSetAll if f then f(true) end end)\n"
           : "pcall(function() local f=_G.MirStarBypassSetAll if f then f(false) end end)\n");
}

bool MirStarLuaSkinsBypassRunAllUnits(void) {
    return MirStarLuaSkinsBypassEvalCommand(
        "pcall(function() local f=_G.MirStarBypassRunAll if f then f() end end)\n");
}

bool MirStarLuaSkinsBypassRescan(void) {
    return MirStarLuaSkinsBypassEvalCommand(
        "pcall(function() local f=_G.MirStarBypassRefresh if f then f() end end)\n");
}

// Кнопка LUA BYPASS: если модуль ещё не отдал список — запускаем инжект.
// Сам прогон ничего не применяет сверх выбранного в меню.
bool MirStarLuaSkinsBypassEnsureReady(void) {
    MirStarMaybeReloadBypassUnits();
    if (MirStarLuaSkinsBypassUnitCount() > 0) return true;
    return MirStarLuaSkinsRunBypass();
}

// Последние строки журнала ошибок Lua (какая функция упала и почему).
int MirStarLuaSkinsBypassErrorLog(char *out, int cap) {
    if (!out || cap <= 0) return 0;
    out[0] = 0;
    NSString *path = MirStarLuaSkinsBypassLogAbsPath();
    NSString *raw = path ? [NSString stringWithContentsOfFile:path
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil]
                         : nil;
    if (raw.length == 0) return 0;
    NSArray<NSString *> *lines =
        [raw componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    const NSUInteger keep = 40;
    const NSUInteger start = lines.count > keep ? lines.count - keep : 0;
    NSMutableString *tail = [NSMutableString string];
    for (NSUInteger i = start; i < lines.count; i++) {
        NSString *ln = lines[i];
        if (ln.length == 0) continue;
        [tail appendString:ln];
        [tail appendString:@"\n"];
    }
    const char *utf = tail.UTF8String ?: "";
    const size_t n = strlen(utf);
    const size_t take = n < (size_t)(cap - 1) ? n : (size_t)(cap - 1);
    memcpy(out, utf, take);
    out[take] = 0;
    return (int)take;
}

void MirStarLuaSkinsBypassClearErrorLog(void) {
    NSString *path = MirStarLuaSkinsBypassLogAbsPath();
    if (path) [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

void MirStarLuaSkinsStart(void) {
    if (!LuaSkinsEnabled) return;
    MirStarPrewarmResolversAsync();
    if (g_luaSkinsInjected || g_luaSkinsInjectInFlight) return;
    if (g_luaSkinsStart == 0.0) {
        g_luaSkinsStart = CFAbsoluteTimeGetCurrent();
        [[NSFileManager defaultManager] removeItemAtPath:MirStarLuaSkinsLobbyFlagPath() error:nil];
        g_luaSkinsLobbyReady = false;
        g_luaSkinsLobbyDetectedAt = 0.0;
        g_luaSkinsLuaReadyAt = 0.0;
        g_luaSkinsLobbyStableTicks = 0;
        g_luaSkinsActiveStage = 0;
        g_luaSkinsAwaitingTap = true;
        g_luaSkinsSessionReady = false;
        g_luaSkinsAutoWatcherInstalled = false;
    }
    MirStarLuaSkinsEnsureTimer();
}

void MirStarLuaSkinsSyncSettings(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarLuaSkinsSyncSettingsNow();
    });
}

void MirStarLuaSkinsTick(void) {
    if (!LuaSkinsEnabled) return;
    static CFAbsoluteTime s_lastBypassCheck = 0.0;
    static std::atomic<bool> s_bgTickBusy{false};
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if ((now - s_lastBypassCheck) < 5.0) return;
    if (g_coronaHeapBypassInstalled && !g_luaSkinsInjected) return;
    if (s_bgTickBusy.exchange(true, std::memory_order_acq_rel)) return;
    s_lastBypassCheck = now;

    if (!g_coronaHeapBypassInstalled) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (LuaSkinsEnabled && !g_coronaHeapBypassInstalled) {
                MirStarEnsureCoronaLabHeapBypass();
            }
            s_bgTickBusy.store(false, std::memory_order_release);
        });
        return;
    }

    if (g_luaSkinsInjected && !g_luaSkinsInMatch.load(std::memory_order_acquire)) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (g_luaSkinsInjected && LuaSkinsEnabled && !g_luaSkinsInMatch.load(std::memory_order_acquire)) {
                bool vmStale = (g_luaInjectedVmPtr && !MirStarLooksLikeLuaState(g_luaInjectedVmPtr));
                if (vmStale) {
                    USTExtraGameInstance *gi = MirStarLuaSkinsGameInstance();
                    UGameFrontendHUD *hud = gi ? MirStarLuaSkinsResolveLobbyHUD(gi) : nullptr;
                    void *newL = nullptr;
                    if (hud && g_hudLswMemberOff > 0) {
                        void *hudMem = nullptr;
                        @try {
                            hudMem = *reinterpret_cast<void **>((uint8_t *)hud + g_hudLswMemberOff);
                        } @catch (__unused NSException *e) {
                            hudMem = nullptr;
                        }
                        if (hudMem) newL = MirStarGetLuaStateFromLsw(hudMem);
                    }
                    if (!newL && hud) {
                        if (ULuaStateWrapper *hudLsw = MirStarLuaSkinsQueryHudLsw(hud)) {
                            newL = MirStarGetLuaStateFromLsw((void *)hudLsw);
                        }
                    }
                    if (!newL && gi) {
                        if (ULuaStateWrapper *giLsw = MirStarLuaSkinsQueryGiLsw((UUAEGameInstance *)gi)) {
                            newL = MirStarGetLuaStateFromLsw((void *)giLsw);
                        }
                    }
                    if (newL && MirStarLooksLikeLuaState(newL) && newL != g_luaInjectedVmPtr) {
                        NSLog(@"[MirStarLuaSkins] Detected new Lua VM on Account switch oldL=%p newL=%p -> re-injecting",
                              g_luaInjectedVmPtr, newL);
                        g_luaInjectedHudPtr = (void *)hud;
                        g_hudTickHookInstalled = false;
                        g_luaSkinsInjected = false;
                        g_luaSkinsSessionReady = false;
                        g_luaSkinsInjectInFlight = false;
                        g_luaSkinsModuleIndex = 0;
                        g_luaSkinsActiveStage = 0;
                        g_luaSkinsSchedulerInstalled = false;
                        g_luaModuleRetryCount = 0;
                        g_luaPreferredL = newL;
                        g_luaInjectedVmPtr = nullptr;
                        MirStarLuaSkinsBeginModularInject();
                    }
                }
            }
            s_bgTickBusy.store(false, std::memory_order_release);
        });
        return;
    }

    s_bgTickBusy.store(false, std::memory_order_release);
}

void MirStarLuaSkinsForceInject(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!LuaSkinsEnabled) LuaSkinsEnabled = true;
        MirStarEnsureCoronaLabHeapBypass();
        if (!g_luaSkinsInjected && !g_luaSkinsInjectInFlight && !kLuaSkinsTapStages) {
            g_luaSkinsSessionReady = false;
            g_luaSkinsAwaitingTap = true;
        }
        MirStarLuaSkinsStartOrAdvanceStage();
    });
}

void MirStarLuaSkinsRefreshNow(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarLuaSkinsSyncSettingsNow();
        if (g_luaSkinsInjected && LuaSkinsEnabled) {
            RunLuaStringWhenSafe("if _G.MirStarApplyAll then pcall(_G.MirStarApplyAll) end\n");
        } else if (LuaSkinsEnabled && !g_luaSkinsInjectInFlight) {
            MirStarLuaSkinsEnsureTimer();
            MirStarLuaSkinsStartOrAdvanceStage();
        }
    });
}

void MirStarLuaSkinsOnEnabledChanged(void) {
    static int s_lastNotifiedEnabled = -1;
    int curEnabled = LuaSkinsEnabled ? 1 : 0;
    if (s_lastNotifiedEnabled == curEnabled && (g_luaSkinsInjected || g_luaSkinsTimer || !LuaSkinsEnabled)) {
        return;
    }
    s_lastNotifiedEnabled = curEnabled;
    if (g_luaSkinsInjected || !LuaSkinsEnabled) {
        MirStarLuaSkinsSyncSettings();
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (LuaSkinsEnabled && !g_luaSkinsInjected && !g_luaSkinsInjectInFlight) {
            if (g_luaSkinsStart == 0.0 && MirStarLuaSkinsLuaRuntimeReady()) {
                g_luaSkinsStart = CFAbsoluteTimeGetCurrent() - kLuaSkinsInjectDelaySec;
            }
            MirStarLuaSkinsStart();
        } else if (!LuaSkinsEnabled) {
            MirStarLuaSkinsStopTimer();
        }
    });
}

static dispatch_source_t g_luaSkinsMaintenanceTimer = NULL;

__attribute__((constructor)) static void MirStarLuaSkinsAutoStart(void) {
    CFBooleanRef stored = (CFBooleanRef)CFPreferencesCopyAppValue(CFSTR("HMOODLuaSkins"),
                                                                  kCFPreferencesCurrentApplication);
    if (stored) {
        if (CFGetTypeID(stored) == CFBooleanGetTypeID())
            LuaSkinsEnabled = CFBooleanGetValue(stored);
        CFRelease(stored);
    }

    g_luaSkinsStart = CFAbsoluteTimeGetCurrent();
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarLuaSkinsStart();
        if (!g_luaSkinsMaintenanceTimer) {
            g_luaSkinsMaintenanceTimer = dispatch_source_create(
                DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
            if (g_luaSkinsMaintenanceTimer) {
                dispatch_source_set_timer(
                    g_luaSkinsMaintenanceTimer,
                    dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                    (uint64_t)(5 * NSEC_PER_SEC),
                    (uint64_t)(500 * NSEC_PER_MSEC));
                dispatch_source_set_event_handler(g_luaSkinsMaintenanceTimer, ^{
                    MirStarLuaSkinsTick();
                });
                dispatch_resume(g_luaSkinsMaintenanceTimer);
            }
        }
    });
}

const char *MirStarLuaSkinsStatusText(void) {
    static char status[192];
    const char *hbTag = g_coronaHeapBypassInstalled ? " [HB:ON]" : "";
    if (!LuaSkinsEnabled) {
        snprintf(status, sizeof(status), "MirStar Skins paused%s", hbTag);
        return status;
    }

    if (g_luaSkinsInjected) {
        snprintf(status, sizeof(status), "MirStar ready [############] 100%%%s", hbTag);
        return status;
    }

    if ((g_luaSkinsStart > 0.0) &&
        (CFAbsoluteTimeGetCurrent() - g_luaSkinsStart) < kLuaSkinsInjectDelaySec) {
        NSTimeInterval left = kLuaSkinsInjectDelaySec - (CFAbsoluteTimeGetCurrent() - g_luaSkinsStart);
        snprintf(status, sizeof(status), "MirStar boot wait %.0fs%s", left, hbTag);
        return status;
    }

    if (!MirStarLuaSkinsLuaRuntimeReady()) {
        if (g_luaSkinsInMatch.load(std::memory_order_acquire)) {
            snprintf(status, sizeof(status), "MirStar paused in match (waits for Lobby)%s", hbTag);
        } else {
            snprintf(status, sizeof(status), "MirStar waiting lobby...%s", hbTag);
        }
        return status;
    }

    if (g_luaSkinsAwaitingTap || !g_luaSkinsSessionReady) {
        if (!g_luaSkinsSessionReady) {
            snprintf(status, sizeof(status), "MirStar TAP → Part 1/6 (UC)%s", hbTag);
        } else {
            int next = g_luaSkinsActiveStage + 1;
            while (next < kLuaSkinsStageCount && !MirStarLuaSkinsStageHasWork(next)) next++;
            if (next < kLuaSkinsStageCount) {
                snprintf(status, sizeof(status), "MirStar Part %d/6 DONE — TAP → %s%s",
                         g_luaSkinsActiveStage + 1,
                         g_luaSkinsStageNames[next],
                         hbTag);
            } else {
                snprintf(status, sizeof(status), "MirStar Part 6/6 DONE — TAP to finish%s", hbTag);
            }
        }
        return status;
    }

    if (g_luaSkinsInjectInFlight || g_luaSkinsChunkActive) {
        const char *sn = (g_luaSkinsActiveStage >= 0 && g_luaSkinsActiveStage < kLuaSkinsStageCount)
            ? g_luaSkinsStageNames[g_luaSkinsActiveStage] : "load";
        int packDone = 0, packTotal = 0;
        for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
            if (MirStarLuaSkinsModuleStage(kMirStarLuaModules[i].name) != g_luaSkinsActiveStage) continue;
            packTotal++;
            if (i < g_luaSkinsModuleIndex) packDone++;
        }
        char diagTag[32];
        diagTag[0] = 0;
        if (g_luaModuleRetryCount >= 3) {
            if (g_luaBridgeFailReason == 1) snprintf(diagTag, sizeof(diagTag), " [BUSY]");
            else if (g_luaBridgeFailReason == 2) snprintf(diagTag, sizeof(diagTag), " [LERR:%d]", g_luaSkinsLastLoadRc);
            else if (g_luaBridgeFailReason == 3) snprintf(diagTag, sizeof(diagTag), " [PERR:%d]", g_luaSkinsLastPcallRc);
        }
        if (g_luaSkinsChunkActive && g_luaSkinsChunkTotal > 0) {
            const int pct = (int)((g_luaSkinsChunkOffset * 100) / g_luaSkinsChunkTotal);
            snprintf(status, sizeof(status), "MirStar loading %s %d%%%s%s", sn, pct, diagTag, hbTag);
        } else if (packTotal > 1) {
            snprintf(status, sizeof(status), "MirStar loading %s %d/%d%s%s", sn, packDone + 1, packTotal, diagTag, hbTag);
        } else {
            snprintf(status, sizeof(status), "MirStar loading %s...%s%s", sn, diagTag, hbTag);
        }
        return status;
    }

    snprintf(status, sizeof(status), "MirStar TAP → Part %d/6%s", g_luaSkinsActiveStage + 1, hbTag);
    return status;
}

void MirStarLuaSkinsGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10) {
    if (outInjected) *outInjected = g_luaSkinsInjected ? 1 : 0;
    if (outShadowVt) *outShadowVt = g_shadowVtCount.load(std::memory_order_relaxed);
    if (outCoronaHits) *outCoronaHits = g_coronaBypassHits.load(std::memory_order_relaxed);
    if (outLuaFlushCount) *outLuaFlushCount = g_luaFlushCount.load(std::memory_order_relaxed);
    if (outLuaFlushPeakMsX10) {
        uint32_t peakUs = g_luaFlushPeakUs.exchange(0, std::memory_order_relaxed);
        *outLuaFlushPeakMsX10 = peakUs / 100u;
    }
}

#endif // MIRSTAR_SKINS_FEATURE_ENABLED

#pragma clang diagnostic pop
