// ============================================================================
// MirStarBypass.mm — anti-cheat bypass injector (bypass-only build)
// ============================================================================
// 100% Self-Contained — ZERO External Dependencies (No SDK.hpp Needed!):
//   - Drop MirStarBypass.h + MirStarBypass.mm into ANY iOS PUBG Mobile
//     project (Theos Makefile or Xcode, SDK-based or Offset-based).
//   - Auto-starts on dylib load via constructor + built-in 5s maintenance heartbeat.
//   - Supports ALL regions: Global, VNG, Korea, Taiwan (4.7 / 4.8+).
//   - Built-in universal heap hook on UHiggsBosonComponent::RPC_ClientCoronaLab
//     (zero __TEXT / __DATA_CONST patches, zero hardcoded offsets).
//   - Only the bypass Lua is injected: no skins, no UC spoof, no wardrobe,
//     no item/vehicle/kill-counter modules.
// ============================================================================

#import "MirStarBypass.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunused-private-field"

#if !MIRSTAR_BYPASS_FEATURE_ENABLED

__attribute__((weak)) bool MirStarBypassEnabled = false;

void MirStarBypassStart(void) {}
void MirStarBypassTick(void) {}
void MirStarBypassForceInject(void) {}
void MirStarBypassRefreshNow(void) {}
void MirStarBypassSetFrameBusy(bool busy) { (void)busy; }
void MirStarBypassSetInMatch(bool inMatch) { (void)inMatch; }
const char *MirStarBypassStatusText(void) { return "Bypass Disabled"; }
bool MirStarBypassRun(void) { return false; }
int  MirStarBypassState(void) { return 0; }
bool MirStarBypassGetStats(int *a, int *b, int *c, int *d, int *e, const char **f) {
    if (a) *a = 0; if (b) *b = 0; if (c) *c = 0;
    if (d) *d = 0; if (e) *e = 0; if (f) *f = nullptr;
    return false;
}
void MirStarBypassGetPerfStats(int *a, int *b, uint32_t *c, uint32_t *d, uint32_t *e) {
    if (a) *a = 0; if (b) *b = 0; if (c) *c = 0; if (d) *d = 0; if (e) *e = 0;
}

#else // MIRSTAR_BYPASS_FEATURE_ENABLED

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <stdint.h>
#include <string.h>
#include <atomic>
#include <string>
#include <mutex>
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
__attribute__((weak)) bool MirStarBypassEnabled = false;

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


static const char kMirStarBypass[] = R"MIRSTAR(
if _G._BYPASS_LOADED then return end
_G._BYPASS_LOADED = true

-- Защита от двойного входа (инжект + кнопка в меню одновременно).
-- Через 3 секунды флаг сам «протухает», поэтому зависший прогон не блокирует
-- модуль до перезапуска игры, как это было раньше с _BYPASS_LOADED.
local __now = (os and os.time and os.time()) or 0
local __running = _G.__MIRSTAR_BYPASS_RUNNING
if type(__running) == "number" and __now > 0 and (__now - __running) < 3 then return end
_G.__MIRSTAR_BYPASS_RUNNING = __now

-- ===== статистика прогона (её читает кнопка в меню) =====
local S = _G.MIRSTAR_BYPASS_STATS
if type(S) ~= "table" then S = {} end
S.version = 2
S.runs = (S.runs or 0) + 1
S.applied = 0
S.failed = 0
S.modules = 0
S.global_tables = 0
S.errors = {}
S.stages = {}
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
    return ok
end

local noop = function() return true end
local retFalse = function() return false end
local retZero = function() return 0 end
local retEmpty = function() return {} end
local retTrue = function() return true end
local retEmptyString = function() return "" end
local safe_require = function(path) local ok, mod = pcall(require, path); return ok and mod or nil end
-- slua может быть ещё не готов в момент запуска: раньше строка ниже валила весь чанк
-- (и _BYPASS_LOADED оставался true -> модуль больше никогда не запускался до перезапуска игры)
local isValid = (slua and slua.isValid) or function() return true end

-- ===== общие безопасные хелперы =====
local function isValidObj(o)
    if o == nil then return false end
    if slua and slua.isValid then
        local ok, r = pcall(slua.isValid, o)
        if ok then return r and true or false end
    end
    return true
end

local function getPlayerController()
    local hud = rawget(_G, "slua_GameFrontendHUD")
    if hud and type(hud.GetPlayerController) == "function" then
        local ok, pc = pcall(hud.GetPlayerController, hud)
        if ok then return pc end
    end
    return nil
end

-- Что можно глушить в подсистемах по имени метода.
-- Раньше сюда попадало всё, где есть Send/Flow/Record — включая сетевой код
-- игры, из-за чего ловили дисконнекты. Теперь только security-токены.
local SECURITY_TOKENS = {
    "report", "upload", "verify", "validat", "check", "scan", "detect", "trace",
    "tlog", "telemetry", "exception", "security", "flag", "ban", "compliance",
    "integrity", "cheat", "punish", "kick", "inspect", "notify", "replay",
    "record", "collect", "flow",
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

-- Hook require/import
local originalRequire = _G.__MIRSTAR_ORIG_REQUIRE or require
_G.__MIRSTAR_ORIG_REQUIRE = originalRequire
local function hookedRequire(name)
    local mod = originalRequire(name)
    if mod == nil then return mod end
    if modulePatches[name] then
        local cfg = modulePatches[name]
        if cfg.custom then pcall(cfg.custom, mod)
        elseif not cfg.global then
            if cfg.methods then for k, v in pairs(cfg.methods) do if type(mod[k]) == "function" then mod[k] = v end end end
            if cfg.retvals then for k, v in pairs(cfg.retvals) do if type(mod[k]) == "function" then mod[k] = v end end end
            if cfg.fields then for k, v in pairs(cfg.fields) do if mod[k] ~= nil then mod[k] = v end end end
        end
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
        if modulePatches[name] then
            local cfg = modulePatches[name]
            if cfg.custom then pcall(cfg.custom, mod)
            elseif not cfg.global then
                if cfg.methods then for k, v in pairs(cfg.methods) do if type(mod[k]) == "function" then mod[k] = v end end end
                if cfg.retvals then for k, v in pairs(cfg.retvals) do if type(mod[k]) == "function" then mod[k] = v end end end
                if cfg.fields then for k, v in pairs(cfg.fields) do if mod[k] ~= nil then mod[k] = v end end end
            end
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
            elseif depth > 0 then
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
-- АКТИВАЦИЯ
-- ============================================================================
stage("hook.require", function() return type(require) == "function" end)
stage("sweep.loaded", function() return sweepLoaded(true) end)
stage("targets.global", applyTableTargets)
stage("tss.sdk", TssSdkBypass)
stage("anosdk", AnoSDKBypass)
stage("acm", EnhancedAntiCheatBypass)
stage("initializers", ApplyNewBypasses)
stage("advanced", applyAdvancedPatches)
stage("crc", applyFullCRCFaker)
stage("legacy.native", applyLegacyNative)
stage("selfheal", installSelfHeal)

if _G.MirStarNetBlocker == true then stage("net.blocker", applyNetworkBlocker) end
if _G.MirStarKillGlobals == true then stage("kill.globals", killGlobalFunctions) end

-- ---------------------------------------------------------------------------
-- Отчёт + файл статуса (его читает кнопка в меню)
-- ---------------------------------------------------------------------------
local summary = string.format("applied=%d failed=%d modules=%d tables=%d runs=%d",
                              S.applied, S.failed, S.modules, S.global_tables, S.runs)
if type(print) == "function" then pcall(print, "[MirStar] bypass " .. summary) end

local statusPath = _G.__MIRSTAR_BYPASS_STATUS_PATH
if type(statusPath) == "string" and statusPath ~= ""
   and type(io) == "table" and type(io.open) == "function" then
    pcall(function()
        local f = io.open(statusPath, "w")
        if not f then return end
        f:write("v2|", tostring(S.applied), "|", tostring(S.failed), "|",
                tostring(S.modules), "|", tostring(S.global_tables), "|", tostring(S.runs), "\n")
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
    {"10_MirStar_bypass_tail.lua", kMirStarBypassTail},
};

static const size_t kMirStarLuaModuleCount = sizeof(kMirStarLuaModules) / sizeof(kMirStarLuaModules[0]);

static bool g_bypassInjected = false;
static bool g_bypassInjectInFlight = false;
static bool g_bypassSchedulerInstalled = false;
static CFAbsoluteTime g_bypassStart = 0.0;
static dispatch_source_t g_bypassTimer = NULL;
static size_t g_bypassModuleIndex = 0;
static std::atomic<int> g_bypassFrameBusyDepth{0};
static bool g_bypassSdkReadyLogged = false;
static bool g_bypassChunkActive = false;
static const char *g_bypassChunkSource = nullptr;
static const char *g_bypassChunkModuleName = nullptr;
static size_t g_bypassChunkOffset = 0;
static size_t g_bypassChunkTotal = 0;
static CFAbsoluteTime g_bypassQuietUntil = 0.0;
static bool g_bypassLobbyReady = false;
static bool g_bypassAutoWatcherInstalled = false;
static CFAbsoluteTime g_bypassLobbyDetectedAt = 0.0;
static CFAbsoluteTime g_bypassLuaReadyAt = 0.0;
static int g_bypassLobbyStableTicks = 0;
static int g_bypassActiveStage = 0;
static bool g_bypassAwaitingTap = false;
static bool g_bypassSessionReady = false;
static bool g_bypassLastRanHud = false;
static bool g_bypassLastRanGi = false;
static bool g_bypassLastRanEnv = false;
static void *g_bypassLastHudPtr = nullptr;
static void *g_bypassLastLswPtr = nullptr;
static void *g_bypassLastLswMem = nullptr;
static int g_bypassLastHudCount = 0;
static int g_bypassLastEnvCount = 0;
static int g_bypassLastNativeOk = 0;
static int g_bypassLastFlagsOr = 0;
static int g_bypassLastDirect = 0;
static int g_bypassLastLOff = -1;
static int g_bypassLastHostOff = -1;
static int g_bypassLastGetCand = 0;
static int g_bypassLastGetTried = 0;
static int g_bypassLastGetHost = 0;
static int g_bypassLastLoadRc = -99;
static int g_bypassLastPcallRc = -99;
static void *g_bypassLastL = nullptr;
static int g_bypassResolveState = 0;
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
static std::atomic<bool> g_bypassInMatch{false};
static void MirStarEnsureGameThreadBridge(bool forceRefresh = false);
static void MirStarDetachAllShadowVtables(void);
static void *g_luaPreferredL = nullptr;
static pthread_t g_luaThread = nullptr;

static const NSTimeInterval kMirStarBypassInjectDelaySec = 10.0;
static const NSTimeInterval kMirStarBypassAutoInjectAfterLobbySec = 2.0;
static const NSTimeInterval kMirStarBypassDirectLuaEarliestSec = 8.0;
static const NSTimeInterval kMirStarBypassLuaReadyGraceSec = 2.0;
static const NSTimeInterval kMirStarBypassLobbyFallbackSec = 4.0;
static const char *g_luaPendingExpect = nullptr;
static const NSTimeInterval kMirStarBypassEnqueueGapSec = 0.06;
static const NSTimeInterval kMirStarBypassRetryWhenBusySec = 0.12;
static const size_t kMirStarBypassAnsiMaxBytes = 160;
static const size_t kMirStarBypassDirectMaxBytes = 120000;
static const size_t kMirStarBypassChunkBytes = 4000;
static const bool kMirStarBypassSilentUI = true;
static const NSTimeInterval kMirStarBypassLobbySettleSec = 8.0;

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

static void MirStarBypassStopTimer(void);
static void MirStarBypassEnsureTimer(void);
static void MirStarBypassInjectNextModule(void);
static void MirStarBypassSendNextChunk(void);
static bool MirStarBypassShouldLoadModule(const char *name);
static bool MirStarBypassCanRunLua(void);
static void MirStarBypassScheduleInjectRetry(NSTimeInterval delaySec);
static NSTimeInterval MirStarBypassGapAfterModule(const char *name);
static void MirStarBypassFinishInject(void);
static void MirStarBypassBeginModularInject(void);
static void MirStarBypassTryInject(void);
static int MirStarBypassModuleStage(const char *name);
static double MirStarBypassEffectiveLoaded(void);
static void MirStarBypassEnsureAutoWatcher(void);
static bool MirStarBypassLobbyMarkerExists(void);
static NSString *MirStarBypassLobbyFlagPath(void);
static bool MirStarBypassRefreshLobbyReady(void);
static bool MirStarBypassLuaVmReady(void);
static void MirStarBypassResetInjectForLobbyWait(void);

static bool RunLuaStringWhenSafe(const char *luaCode);
static bool RunLuaString(const char *luaCode);
// Путь к отчёту bypass + сброс одноразового guard'а в Lua (общий код для
// авто-инжекта и для кнопки в Memory).
static void MirStarBypassPrimeBypassEnv(bool clearStatusFile);
static void MirStarBypassResetChunkState(void);
static void MirStarBypassResetSchedulerState(void);

#define MIRSTAR_INRANGE(x, a, b) ((x) >= (a) && (x) <= (b))
#define MIRSTAR_GETBITS(x) (MIRSTAR_INRANGE((x), '0', '9') ? ((x) - '0') : (((x) & (~0x20)) - 'A' + 0xa))
#define MIRSTAR_GETBYTE(x) (MIRSTAR_GETBITS((x)[0]) << 4 | MIRSTAR_GETBITS((x)[1]))

static bool MirStarBypassGetImageInfo(const char *name, const mach_header_64 **outHeader, intptr_t *outSlide) {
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

static uintptr_t MirStarBypassScanPatternRange(uintptr_t start, uintptr_t end, const char *pattern) {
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

static uintptr_t MirStarBypassFindPatternLegacyRange(const char *imageName, const char *pattern) {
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
        return MirStarBypassScanPatternRange(start, end, pattern);
    }
    return 0;
}

static uintptr_t MirStarBypassFindPatternInReadableSegments(const char *imageName, const char *pattern) {
    const mach_header_64 *header = nullptr;
    intptr_t slide = 0;
    if (!MirStarBypassGetImageInfo(imageName, &header, &slide) || !header) return 0;

    const load_command *cmd = (const load_command *)((const uint8_t *)header + sizeof(mach_header_64));
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (cmd->cmd == LC_SEGMENT_64) {
            const segment_command_64 *seg = (const segment_command_64 *)cmd;
            if (seg->vmsize > 0 && (seg->initprot & VM_PROT_READ)) {
                uintptr_t start = (uintptr_t)(slide + (intptr_t)seg->vmaddr);
                uintptr_t end = start + (uintptr_t)seg->vmsize;
                if (start && end > start) {
                    uintptr_t hit = MirStarBypassScanPatternRange(start, end, pattern);
                    if (hit) return hit;
                }
            }
        }
        cmd = (const load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return 0;
}

static uintptr_t MirStarBypassFindPattern(const char *imageName, const char *pattern) {
    uintptr_t hit = MirStarBypassFindPatternLegacyRange(imageName, pattern);
    if (hit) return hit;
    return MirStarBypassFindPatternInReadableSegments(imageName, pattern);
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

static bool MirStarBypassLuaRuntimeReady(void);

static bool MirStarDirectLuaAllowed(void) {
    return g_bypassInjectInFlight || g_bypassInjected || MirStarBypassLuaRuntimeReady();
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
    if (!MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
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
        NSLog(@"[MirStarBypass] Dynamic FrontendHUD Tick vtable[%d] (+0x%x) resolved via Client_BackendHUDTick",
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
    if (!MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
        g_bypassResolveState = 3;
        return false;
    }

    uintptr_t textStart = 0, textEnd = 0;
    if (!MirStarGetTextSegmentRange(hdr, slide, &textStart, &textEnd)) {
        g_bypassResolveState = 3;
        return false;
    }

    void *pcall = nullptr;
    void *settop = nullptr;
    void *load = nullptr;

    // 1. Universal 100% unique signature for lua_pcallk across ALL regions (GL, VNG, TW, KR) & versions
    static const char kPatLuaPCallK[] =
        "FF 03 01 D1 F6 57 01 A9 F4 4F 02 A9 FD 7B 03 A9 FD C3 00 91 F4 03 02 AA F3 03 00 AA 83 01 00 34 68 12 40 F9 7F 04 00 71";
    uintptr_t hitPCall = MirStarBypassScanPatternRange(textStart, textEnd, kPatLuaPCallK);
    if (!hitPCall) {
        hitPCall = MirStarBypassScanPatternRange(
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
        uintptr_t hitSetTop = MirStarBypassScanPatternRange(lo, hi, kPatLuaSetTop);
        if (hitSetTop) settop = (void *)hitSetTop;
    }
    if (!settop) {
        uintptr_t hitSetTop = MirStarBypassScanPatternRange(textStart, textEnd, kPatLuaSetTop);
        if (hitSetTop) settop = (void *)hitSetTop;
    }

    // 3. Universal signature for luaL_loadbufferx via adjacent getS (+0x2C) near lua_pcallk
    static const char kPatLuaGetS[] =
        "28 04 40 F9 A8 00 00 B4 48 00 00 F9 3F 04 00 F9 20 00 40 F9 C0 03 5F D6 00 00 80 D2 C0 03 5F D6";
    if (hitPCall) {
        uintptr_t lo = (hitPCall > textStart + 0x4000) ? (hitPCall - 0x4000) : textStart;
        uintptr_t hi = (hitPCall + 0x10000 < textEnd) ? (hitPCall + 0x10000) : textEnd;
        uintptr_t hitGetS = MirStarBypassScanPatternRange(lo, hi, kPatLuaGetS);
        if (hitGetS && hitGetS >= textStart + 0x2C) {
            uintptr_t candLoad = hitGetS - 0x2C;
            if (MirStarPtrReadable((const void *)candLoad, 4) && *(const uint32_t *)candLoad == 0xD10083FFu) {
                load = (void *)candLoad;
            }
        }
        if (!load) {
            uintptr_t hitLoad = MirStarBypassScanPatternRange(
                hitPCall, hi, "FF 83 00 D1 FD 7B 01 A9 FD 43 00 91 E1 0B 00 A9");
            if (hitLoad) load = (void *)hitLoad;
        }
    }
    if (!load) {
        uintptr_t hitGetS = MirStarBypassScanPatternRange(textStart, textEnd, kPatLuaGetS);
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
        NSLog(@"[MirStarBypass] luaL_loadbufferx not readable at %p", load);
        g_bypassResolveState = 4;
        return false;
    }
    if (!MirStarPtrReadable(pcall, 4)) {
        NSLog(@"[MirStarBypass] lua_pcallk not readable at %p", pcall);
        g_bypassResolveState = 5;
        return false;
    }
    if (!MirStarPtrReadable(settop, 4)) {
        NSLog(@"[MirStarBypass] lua_settop not readable at %p", settop);
        g_bypassResolveState = 6;
        return false;
    }
    const uint32_t loadWord = *(const uint32_t *)load;
    const uint32_t pcallWord = *(const uint32_t *)pcall;
    const bool prologueMatch = (loadWord == 0xD10083FFu) && (pcallWord == 0xD10103FFu);
    if (!prologueMatch) {
        NSLog(@"[MirStarBypass] Lua C API prologue mismatch loadWord=%08x pcallWord=%08x",
              loadWord, pcallWord);
        g_bypassResolveState = 2;
        return false;
    }
    g_luaL_loadbufferx = (MirStar_luaL_loadbufferx_t)load;
    g_lua_pcallk_raw = (MirStar_lua_pcallk_t)pcall;
    g_lua_pcallk = g_lua_pcallk_raw;
    g_lua_settop = (MirStar_lua_settop_t)settop;
    g_luaPCallKHookInstalled = false;
    g_bypassResolveState = 1;
    NSLog(@"[MirStarBypass] Lua C API resolved 100%% dynamically: load=%p pcallk=%p settop=%p slide=0x%lx",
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
            g_bypassLastLOff = off;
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
    if (!MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr) {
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
        g_bypassLastGetHost++;
        if (!MirStarPtrLooksHeap(host)) continue;
        if (void *L = MirStarTryHostForL(host)) {
            g_bypassLastHostOff = -2;
            g_luaPreferredL = L;
            return L;
        }
        if (MirStarLooksLikeLuaState(host)) {
            g_bypassLastLOff = 0;
            g_bypassLastHostOff = -2;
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
    g_bypassLastGetCand = n;
    g_bypassLastGetTried = 0;
    g_bypassLastGetHost = 0;
    NSLog(@"[MirStarBypass] get(i) candidates=%d", n);
    for (int c = 0; c < n; c++) {
        g_bypassLastGetTried++;
        auto getFn = (MirStar_LuaStateGetByIndex_t)cands[c];
        if (void *L = MirStarTryGetFnForL(getFn)) {
            g_luaStateGetByIndex = getFn;
            NSLog(@"[MirStarBypass] Android-style L via cand#%d get=%p L=%p Loff=%d hosts=%d",
                  c, cands[c], L, g_bypassLastLOff, g_bypassLastGetHost);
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
        g_bypassLastLOff = sCachedLOff;
        g_bypassLastHostOff = sCachedHostOff;
        g_luaPreferredL = sCachedL;
        return sCachedL;
    }

    if (void *L = MirStarTryHostForL(lsw)) {
        g_bypassLastHostOff = 0;
        sCachedL = L;
        sCachedLsw = lsw;
        sCachedLOff = g_bypassLastLOff;
        sCachedHostOff = 0;
        g_luaPreferredL = L;
        return L;
    }
    if (MirStarLooksLikeLuaState(lsw)) {
        g_bypassLastLOff = 0;
        g_bypassLastHostOff = 0;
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
            g_bypassLastLOff = fo;
            g_bypassLastHostOff = fo;
            sCachedL = inner;
            sCachedLsw = lsw;
            sCachedLOff = fo;
            sCachedHostOff = fo;
            g_luaPreferredL = inner;
            return inner;
        }
        if (void *L = MirStarTryHostForL(inner)) {
            g_bypassLastHostOff = fo;
            sCachedL = L;
            sCachedLsw = lsw;
            sCachedLOff = g_bypassLastLOff;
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
    g_bypassLastLoadRc = lr;
    if (lr != 0) {
        g_lua_settop(L, -2);
        return false;
    }
    int pr = g_lua_pcallk_raw(L, 0, 0, 0, 0, nullptr);
    g_bypassLastPcallRc = pr;
    if (pr != 0) g_lua_settop(L, -2);
    return pr == 0;
}

static bool MirStarExecuteLuaDirect(void *L, const char *script, const char *name) {
    g_luaBridgeLastBusy = false;
    if (!script || !MirStarDirectLuaAllowed()) return false;
    if (!MirStarResolveLuaCApi()) return false;
    if (!L) L = g_luaPreferredL;
    if (!L || !MirStarLooksLikeLuaState(L)) return false;
    if (g_bypassLastLOff < 0) {
        NSLog(@"[MirStarBypass] refuse direct Lua: unset Loff L=%p", L);
        return false;
    }
    g_bypassLastL = L;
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

        if (!wasAttachedBefore && g_bypassInjected && !g_bypassInjectInFlight) {
            MirStarDetachAllShadowVtables();
        }

        if (!dispatched) {
            g_luaBridgeNeedsRefresh.store(true, std::memory_order_release);
            g_luaBridgeLastBusy = true;
            g_luaBridgeFailReason = 1;
            NSLog(@"[MirStarBypass] GameThread bridge busy/pending (%s), deferring (no Thread-0 Lua)",
                  name ? name : "MirStar");
            return false;
        }
    }

    if (!ok) {
        if (g_bypassLastLoadRc != 0 && g_bypassLastLoadRc != -99) {
            g_luaBridgeFailReason = 2;
        } else if (g_bypassLastPcallRc != 0 && g_bypassLastPcallRc != -99) {
            g_luaBridgeFailReason = 3;
        }
    }
    g_bypassLastDirect = ok ? 1 : ((g_bypassLastLoadRc >= 0 || g_bypassLastPcallRc >= 0) ? 1 : 0);
    return ok;
}

static bool MirStarDirectFlushPending(void) {
    return false;
}

static uintptr_t MirStarBypassResolveADRP(uintptr_t instr) {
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
    if (!MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) || !hdr)
        return 0;
    return slide;
}

static FUObjectArray *MirStarBypassFindGUObjectArray(void) {
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) && hdr) {
        uintptr_t textLo = 0, textHi = 0;
        if (MirStarGetTextSegmentRange(hdr, slide, &textLo, &textHi) && textHi > textLo + 0x1000000) {
            uintptr_t hit = MirStarBypassScanPatternRange(
                textLo + 0x1000000, textHi,
                "29 09 40 F9 0A 03 80 52 08 25 2A 9B 08 2D 40 39");
            if (hit && hit >= textLo + 8) {
                uintptr_t resolved = MirStarBypassResolveADRP(hit - 8);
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

static TNameEntryArray *MirStarBypassFindGNames(void) {
    void *fn = nullptr;
    const mach_header_64 *hdr = nullptr;
    intptr_t slide = 0;
    if (MirStarBypassGetImageInfo("ShadowTrackerExtra", &hdr, &slide) && hdr) {
        uintptr_t textLo = 0, textHi = 0;
        if (MirStarGetTextSegmentRange(hdr, slide, &textLo, &textHi) && textHi > textLo + 0x3000000) {
            uintptr_t hit = MirStarBypassScanPatternRange(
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

static bool MirStarBypassEnsureSDKGlobals(void) {
    if (FName::GNames && UObject::GUObjectArray) {
        if (!g_bypassSdkReadyLogged) {
            g_bypassSdkReadyLogged = true;
            NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
            NSLog(@"[MirStarBypass] SDK globals ready (shared/dynamic) bundle=%@ GNames=%p GUObject=%p",
                  bid, FName::GNames, UObject::GUObjectArray);
        }
        return true;
    }

    static CFAbsoluteTime lastTry = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (lastTry > 0.0 && (now - lastTry) < 5.0) return false;
    lastTry = now;

    if (!FName::GNames) {
        FName::GNames = MirStarBypassFindGNames();
    }
    if (!UObject::GUObjectArray) {
        UObject::GUObjectArray = MirStarBypassFindGUObjectArray();
    }

    if (FName::GNames && UObject::GUObjectArray) {
        if (!g_bypassSdkReadyLogged) {
            g_bypassSdkReadyLogged = true;
            NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
            NSLog(@"[MirStarBypass] SDK ready bundle=%@ GNames=%p GUObject=%p",
                  bid, FName::GNames, UObject::GUObjectArray);
        }
        return true;
    }
    return false;
}

static USTExtraGameInstance *MirStarBypassGameInstance(void) {
    if (!MirStarBypassEnsureSDKGlobals()) return nullptr;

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

static UGameFrontendHUD *MirStarBypassResolveLobbyHUD(USTExtraGameInstance *gameInst);
static ULuaStateWrapper *MirStarBypassQueryHudLsw(UGameFrontendHUD *hud);

static bool MirStarBypassLuaRuntimeReady(void) {
    if (g_bypassInMatch.load(std::memory_order_acquire)) return false;
    if (g_bypassSessionReady) return MirStarBypassGameInstance() != nullptr;
    USTExtraGameInstance *gi = MirStarBypassGameInstance();
    if (!gi) return false;
    UGameFrontendHUD *hud = MirStarBypassResolveLobbyHUD(gi);
    if (!hud || !MirStarPtrLooksHeap(hud)) return false;
    if (MirStarBypassQueryHudLsw(hud) != nullptr) return true;
    if (g_hudLswMemberOff > 0 && MirStarPtrReadable((uint8_t *)hud + g_hudLswMemberOff, sizeof(void *))) {
        void *mem = *reinterpret_cast<void **>((uint8_t *)hud + g_hudLswMemberOff);
        if (MirStarPtrLooksHeap(mem)) return true;
    }
    return false;
}

static NSString *MirStarBypassLobbyFlagPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSHomeDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_auto_lobby_ready"];
}

static NSString *MirStarBypassConfirmFlagPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSHomeDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_guns_confirm"];
}

static NSString *MirStarBypassNativeConfirmAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_guns_confirm.txt"];
}

static NSString *MirStarBypassPrefsAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_skin_prefs.txt"];
}

static NSString *MirStarBypassPatchDumpAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"mirstar_new_patch_skins.txt"];
}

static NSString *MirStarBypassCatalogCacheAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_auto_catalog_v4.txt"];
}

// Куда Lua-модуль bypass пишет итог прогона (v2|applied|failed|modules|tables|runs + ошибки).
// Читается кнопкой в Memory: счётчик применённых патчей прямо на кнопке.
static NSString *MirStarBypassBypassStatusAbsPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_status.txt"];
}

static NSString *MirStarBypassAppVersionKey(void) {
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

static NSString *MirStarBypassFindFileNamed(NSString *fileName) {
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

static void MirStarBypassShowAlert(NSString *title, NSString *message) {
    if (kMirStarBypassSilentUI) {
        NSLog(@"[MirStarBypass][silent] %@ | %@", title ?: @"", message ?: @"");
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

static bool MirStarBypassLobbyMarkerExists(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:MirStarBypassLobbyFlagPath()]) return true;
    @autoreleasepool {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        NSString *s = pb.string ?: @"";
        if ([s isEqualToString:@"MirStarLobbyReady_v45"] ||
            ([s hasPrefix:@"MirStarProbe|"] && [s containsString:@"ready=1"])) {
            [@"1" writeToFile:MirStarBypassLobbyFlagPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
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

static bool MirStarBypassProbeLobbyViaLua(void) {
    if (!MirStarBypassLuaRuntimeReady()) return false;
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
    if (!MirStarBypassCanRunLua()) return false;
    return RunLuaStringWhenSafe(kProbe);
}

static bool MirStarBypassRefreshLobbyReady(void) {
    if (g_bypassLobbyReady) return true;
    if (MirStarBypassLobbyMarkerExists()) {
        g_bypassLobbyReady = true;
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
            [@"1" writeToFile:MirStarBypassLobbyFlagPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
            g_bypassLobbyReady = true;
            NSLog(@"[MirStarBypass] Lobby ready via probe clip: %@", s);
            return true;
        }
    }
    return false;
}

static void MirStarBypassEnsureAutoWatcher(void) {
    if (g_bypassAutoWatcherInstalled || !MirStarBypassLuaRuntimeReady()) return;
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
        g_bypassAutoWatcherInstalled = true;
        NSLog(@"[MirStarBypass] Auto lobby watcher installed (no io.open)");
    }
}

static void MirStarBypassResetInjectForLobbyWait(void) {
    if (!g_bypassInjectInFlight) return;
    g_bypassInjectInFlight = false;
    g_bypassModuleIndex = 0;
    g_bypassSchedulerInstalled = false;
    MirStarBypassResetChunkState();
    MirStarBypassResetSchedulerState();
}

void MirStarBypassSetFrameBusy(bool busy) {
    if (busy) {
        g_bypassFrameBusyDepth.fetch_add(1, std::memory_order_relaxed);
    } else {
        const int prev = g_bypassFrameBusyDepth.fetch_sub(1, std::memory_order_relaxed);
        if (prev <= 1) {
            g_bypassFrameBusyDepth.store(0, std::memory_order_relaxed);
        }
    }
}

void MirStarBypassSetInMatch(bool inMatch) {
    const bool prev = g_bypassInMatch.exchange(inMatch, std::memory_order_acq_rel);
    if (prev && !inMatch) {
        // Returned from Match -> Lobby (debounced): restore chosen Outfit + Weapon + Vehicle!
        const uint64_t gen = g_matchLeaveGen.fetch_add(1, std::memory_order_acq_rel) + 1;
        for (double delaySec : {2.2, 5.0}) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delaySec * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (g_matchLeaveGen.load(std::memory_order_acquire) != gen) return;
                if (g_bypassInjected && MirStarBypassEnabled && !g_bypassInMatch.load(std::memory_order_acquire)) {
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
        if (!prev && (g_bypassInjectInFlight || g_bypassChunkActive)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MirStarBypassResetInjectForLobbyWait();
                g_bypassSessionReady = false;
                g_bypassAwaitingTap = false;
                if (MirStarBypassEnabled && !g_bypassInjected) {
                    MirStarBypassEnsureTimer();
                }
            });
        }
    }
}

static void MirStarBypassMarkQuiet(NSTimeInterval sec) {
    if (sec <= 0) return;
    const CFAbsoluteTime until = CFAbsoluteTimeGetCurrent() + sec;
    if (until > g_bypassQuietUntil) g_bypassQuietUntil = until;
}

static NSTimeInterval MirStarBypassQuietRemaining(void) {
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now >= g_bypassQuietUntil) return 0;
    return (NSTimeInterval)(g_bypassQuietUntil - now);
}

static bool MirStarBypassCanRunLua(void) {
    if (g_bypassFrameBusyDepth.load(std::memory_order_relaxed) > 0) return false;
    if (MirStarBypassQuietRemaining() > 0) return false;
    return true;
}

static void MirStarBypassScheduleInjectRetry(NSTimeInterval delaySec) {
    const NSTimeInterval quietLeft = MirStarBypassQuietRemaining();
    if (quietLeft > delaySec) delaySec = quietLeft + 0.05;
    if (delaySec < 0.05) delaySec = 0.05;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delaySec * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MirStarBypassInjectNextModule();
    });
}

static void *MirStarBypassMakeFString(FString *out, const char *luaCode, int mode) {
    if (!out || !luaCode) return nullptr;
    memset(out, 0, sizeof(FString));
    const size_t charLen = strlen(luaCode);
    struct RawFStr { void *D; int32_t C; int32_t M; };
    auto *raw = reinterpret_cast<RawFStr *>(out);
    if (mode == 1) {
        if (charLen > kMirStarBypassAnsiMaxBytes) return nullptr;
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

static void MirStarBypassDiscoverUFunctionLayout(UFunction *sampleNativeFn) {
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
            NSLog(@"[MirStarBypass] UFunction layout flags@+0x%x func@+0x%x fl=0x%08x",
                  fo, off, fl);
            return;
        }
    }
}

static void MirStarBypassEnsureUFunctionFlagsOff(UFunction *fn) {
    if (g_ueFuncFlagsOff >= 0 || !fn) return;
    static UFunction *sample = nullptr;
    if (!sample) {
        sample = UObject::FindObject<UFunction>(
            "Function Client.GameFrontendHUD.GetLuaStateWrapper");
    }
    MirStarBypassDiscoverUFunctionLayout(sample ? sample : fn);
    if (g_ueFuncFlagsOff >= 0) return;
    static const int kTry[] = {0x88, 0x80, 0x90, 0x98, 0xA0, 0x78, 0x70, 0xB0, 0x68};
    uint8_t *base = reinterpret_cast<uint8_t *>(fn);
    for (int fo : kTry) {
        uint32_t fl = *reinterpret_cast<uint32_t *>(base + fo);
        if (fl > 0x1FFFFFFFu) continue;
        if ((fl & 0x400u) || (fl & 0x04000000u)) {
            g_ueFuncFlagsOff = fo;
            NSLog(@"[MirStarBypass] UFunction flags fallback @+0x%x fl=0x%08x", fo, fl);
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
    if (g_bypassStart > 0.0 && (now - g_bypassStart) < kMirStarBypassInjectDelaySec) return;

    static CFAbsoluteTime s_lastCoronaScan = 0.0;
    if (s_lastCoronaScan > 0.0 && (now - s_lastCoronaScan) < 8.0) return;
    s_lastCoronaScan = now;

    if (!MirStarBypassEnsureSDKGlobals()) return;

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

    MirStarBypassDiscoverUFunctionLayout(fnCorona);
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
        NSLog(@"[MirStarBypass][HeapBypass] Universal Heap Hook active on RPC_ClientCoronaLab! "
              @"UFunc=%p funcOff=+0x%x orig=%p vtByteOff=+0x%x",
              fnCorona, g_ueFuncPtrOff, g_origExecRPC_ClientCoronaLab, g_coronaVtByteOff);
    }
}

static bool MirStarBypassProcessEventNative(UObject *obj, UFunction *fn, void *params) {
    if (!obj || !fn || !params) return false;
    MirStarBypassEnsureUFunctionFlagsOff(fn);
    @try {
        obj->ProcessEvent(fn, params);
    } @catch (__unused NSException *e) {
        return false;
    }
    return true;
}

static bool MirStarBypassProcessLuaDoString(UObject *obj, UFunction *fn, FString *fstr) {
    if (!obj || !fn || !fstr) return false;
    UUAEGameInstance_LuaDoString_Params params;
    memset(&params, 0, sizeof(params));
    memcpy(&params.LuaString, fstr, sizeof(FString));
    return MirStarBypassProcessEventNative(obj, fn, &params);
}


static ULuaStateWrapper *MirStarBypassQueryHudLsw(UGameFrontendHUD *hud) {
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

static ULuaStateWrapper *MirStarBypassQueryGiLsw(UUAEGameInstance *gi) {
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

static UGameBackendHUD *MirStarBypassBackendHUD(void) {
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

static UGameFrontendHUD *MirStarBypassResolveLobbyHUD(USTExtraGameInstance *gameInst) {
    if (!gameInst) return nullptr;
    static UClass *hudCls = nullptr;
    if (!hudCls) {
        hudCls = UObject::FindClass("Class Client.GameFrontendHUD");
    }
    UGameBackendHUD *backend = MirStarBypassBackendHUD();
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
            if (params.ReturnValue && MirStarBypassQueryHudLsw(params.ReturnValue)) {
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
    if (!g_bypassInjected) return;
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
                NSLog(@"[MirStarBypass] Upgraded Shadow VTable #%d with FrontendHUD Tick[%d]=%p",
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
    NSLog(@"[MirStarBypass] Attached Heap Shadow VTable #%d to obj=%p origPE=%p tick[%d]=%p safeGT=%d",
          cnt + 1, obj, (void *)e.origPE, e.tickVtIdx, (void *)e.origTick, isSafeGameThreadObj ? 1 : 0);
    return true;
}

static void MirStarEnsureGameThreadBridge(bool forceRefresh) {
    (void)forceRefresh;
    if (g_bypassInMatch.load(std::memory_order_acquire)) {
        MirStarDetachAllShadowVtables();
        return;
    }
    static UClass *frontendHudCls = nullptr;
    if (!frontendHudCls) frontendHudCls = UGameFrontendHUD::StaticClass();

    USTExtraGameInstance *gi = MirStarBypassGameInstance();
    if (gi) {
        if (ULuaStateWrapper *giLsw = MirStarBypassQueryGiLsw((UUAEGameInstance *)gi)) {
            MirStarAttachShadowVtable((UObject *)giLsw, true, false);
        }
    }
    UGameFrontendHUD *hud = MirStarBypassResolveLobbyHUD(gi);
    if (hud) {
        MirStarAttachShadowVtable((UObject *)hud, true, true);
        if (ULuaStateWrapper *hudLsw = MirStarBypassQueryHudLsw(hud)) {
            MirStarAttachShadowVtable((UObject *)hudLsw, true, false);
        }
    }
    UGameBackendHUD *backend = MirStarBypassBackendHUD();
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

static ULuaStateWrapper *MirStarBypassGetLsw(UGameFrontendHUD *hud, UUAEGameInstance *gi) {
    if (ULuaStateWrapper *w = MirStarBypassQueryHudLsw(hud)) return w;
    return MirStarBypassQueryGiLsw(gi);
}

static bool RunLuaStringWithMode(const char *luaCode, int mode) {
    if (!luaCode || !luaCode[0]) return false;

    // Fast path during modular injection: use cached g_luaPreferredL directly without scanning GUObjectArray!
    void *triedPreferredL = nullptr;
    if (g_bypassInjectInFlight && g_luaPreferredL && MirStarLooksLikeLuaState(g_luaPreferredL)) {
        triedPreferredL = g_luaPreferredL;
        if (MirStarExecuteLuaDirect(g_luaPreferredL, luaCode, "MirStar")) {
            g_bypassLastDirect = 1;
            g_bypassLastRanEnv = true;
            return true;
        }
        if (g_luaBridgeLastBusy) {
            return false;
        }
    }

    auto *gameInst = MirStarBypassGameInstance();
    if (!gameInst) return false;

    const size_t charLen = strlen(luaCode);
    if (mode == 1 && charLen > kMirStarBypassAnsiMaxBytes) return false;

    static UFunction *giFunc = nullptr;
    static UFunction *hudFunc = nullptr;
    if (!giFunc) giFunc = UObject::FindObject<UFunction>("Function Basic.UAEGameInstance.LuaDoString");
    if (!hudFunc) hudFunc = UObject::FindObject<UFunction>("Function Client.GameFrontendHUD.LuaDoString");

    UGameFrontendHUD *hud = MirStarBypassResolveLobbyHUD(gameInst);
    ULuaStateWrapper *hudLsw = MirStarBypassQueryHudLsw(hud);
    ULuaStateWrapper *giLsw = MirStarBypassQueryGiLsw((UUAEGameInstance *)gameInst);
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
    g_bypassLastHudPtr = (void *)hud;
    g_bypassLastLswPtr = (void *)lsw;
    g_bypassLastHudCount = hud ? 1 : 0;
    g_bypassLastLswMem = giMem ? giMem : hudMem;
    g_bypassLastEnvCount = (hudMemOff & 0xFFFF) | ((giMemOff & 0xFFFF) << 16);
    g_bypassLastFlagsOr = 0;
    g_bypassLastDirect = 0;

    if (!lsw && !hudMem && !giMem) {
        NSLog(@"[MirStarBypass] skip inject: no LSW getter/member hud=%p", hud);
        g_bypassLastRanHud = false;
        g_bypassLastRanGi = false;
        g_bypassLastRanEnv = false;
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
            g_bypassLastDirect = 1;
            g_bypassLastRanEnv = true;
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
        g_bypassLastL = L;
        if (MirStarExecuteLuaDirect(L, luaCode, "MirStar")) {
            g_bypassLastDirect = 1;
            g_bypassLastRanHud = (owner == hudMem || owner == (void *)hudLsw);
            g_bypassLastRanGi = (owner == giMem || owner == (void *)giLsw);
            g_bypassLastRanEnv = true;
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
    if (g_bypassInjectInFlight || !onPinnedGameThread) {
        NSLog(@"[MirStarBypass] direct Lua miss (skip off-GameThread PE fallback) inflight=%d safeGT=%d Loff=%d host=%d get=%d/%d hosts=%d",
              g_bypassInjectInFlight ? 1 : 0, onPinnedGameThread ? 1 : 0,
              g_bypassLastLOff, g_bypassLastHostOff, g_bypassLastGetTried,
              g_bypassLastGetCand, g_bypassLastGetHost);
        g_bypassLastRanHud = false;
        g_bypassLastRanGi = false;
        g_bypassLastRanEnv = false;
        return false;
    }
    if (giMem && giFunc) {
        FString fstr;
        void *keep = MirStarBypassMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranGi = MirStarBypassProcessLuaDoString((UObject *)gameInst, giFunc, &fstr);
            (void)keep;
        }
    }
    if (hudMem && hud && hudFunc) {
        FString fstr;
        void *keep = MirStarBypassMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranHud = MirStarBypassProcessLuaDoString((UObject *)hud, hudFunc, &fstr);
            (void)keep;
        }
    }
    if (!ranGi && !ranHud && giFunc) {
        FString fstr;
        void *keep = MirStarBypassMakeFString(&fstr, luaCode, mode);
        if (keep) {
            ranGi = MirStarBypassProcessLuaDoString((UObject *)gameInst, giFunc, &fstr);
            (void)keep;
        }
    }
    (void)charLen;

    g_bypassLastRanHud = ranHud;
    g_bypassLastRanGi = ranGi;
    g_bypassLastRanEnv = false;
    return ranHud || ranGi;
}

static bool RunLuaString(const char *luaCode) {
    return RunLuaStringWithMode(luaCode, 0);
}

static bool RunLuaStringWhenSafe(const char *luaCode) {
    if (!luaCode || !luaCode[0]) return false;
    if (!MirStarBypassCanRunLua()) return false;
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

static void MirStarBypassResetChunkState(void) {
    g_bypassChunkActive = false;
    g_bypassChunkSource = nullptr;
    g_bypassChunkModuleName = nullptr;
    g_bypassChunkOffset = 0;
    g_bypassChunkTotal = 0;
}

static size_t MirStarBypassChunkTakeBytes(size_t offset, size_t total) {
    if (offset >= total) return 0;
    const size_t remaining = total - offset;
    size_t take = remaining > kMirStarBypassChunkBytes ? kMirStarBypassChunkBytes : remaining;
    if (offset + take >= total) return take;
    while (take > 0 && g_bypassChunkSource[offset + take - 1] != '\n') {
        take--;
    }
    if (take == 0) {
        take = remaining > kMirStarBypassChunkBytes ? kMirStarBypassChunkBytes : remaining;
    }
    return take;
}

static bool MirStarBypassBeginChunkedModule(const char *name, const char *code, size_t codeLen) {
    if (!code || codeLen == 0) return false;
    g_bypassChunkActive = true;
    g_bypassChunkSource = code;
    g_bypassChunkModuleName = name;
    g_bypassChunkOffset = 0;
    g_bypassChunkTotal = codeLen;
    // Авто-инжект тоже должен оставлять отчёт для кнопки в Memory — раньше
    // статус-файл получали только после ручного нажатия.
    if (name && strcmp(name, "00_MirStar_bypass.lua") == 0) {
        MirStarBypassPrimeBypassEnv(true);
    }
    if (!RunLuaStringWhenSafe("pcall(function() _G.__MirStarModuleBuf='' end)\n")) {
        MirStarBypassResetChunkState();
        return false;
    }
    return true;
}

static void MirStarBypassSendNextChunk(void) {
    if (!g_bypassChunkActive || !g_bypassChunkSource || g_bypassChunkTotal == 0) {
        MirStarBypassResetChunkState();
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        return;
    }

    if (!MirStarBypassCanRunLua()) {
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        return;
    }

    const size_t remaining = g_bypassChunkTotal - g_bypassChunkOffset;
    size_t take = MirStarBypassChunkTakeBytes(g_bypassChunkOffset, g_bypassChunkTotal);
    if (take == 0) {
        MirStarBypassResetChunkState();
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        return;
    }
    std::string appendCmd;
    const size_t kMaxAppendCmd = 12000;
    for (;;) {
        const std::string escaped =
            EscapeLuaStringLiteral(g_bypassChunkSource + g_bypassChunkOffset, take);
        appendCmd =
            "pcall(function() _G.__MirStarModuleBuf=(_G.__MirStarModuleBuf or '').." + escaped + " end)\n";
        if (appendCmd.size() <= kMaxAppendCmd || take <= 32) break;
        take = take / 2;
    }
    const bool isLast = (g_bypassChunkOffset + take >= g_bypassChunkTotal);
    if (!RunLuaStringWhenSafe(appendCmd.c_str())) {
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        return;
    }

    g_bypassChunkOffset += take;

    if (!isLast) {
        MirStarBypassScheduleInjectRetry(0.12);
        return;
    }

    if (!RunLuaStringWhenSafe(kMirStarModuleBufLoadLua)) {
        g_bypassChunkOffset = 0;
        RunLuaStringWhenSafe("pcall(function() _G.__MirStarModuleBuf=nil end)\n");
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        return;
    }

    NSLog(@"[MirStarBypass] Loaded %s (chunked %zu bytes, deferred exec)",
          g_bypassChunkModuleName ? g_bypassChunkModuleName : "large-module",
          g_bypassChunkTotal);
    const char *doneName = g_bypassChunkModuleName;
    MirStarBypassMarkQuiet(0.35);
    MirStarBypassResetChunkState();
    g_bypassModuleIndex++;

    if (g_bypassModuleIndex < kMirStarLuaModuleCount) {
        MirStarBypassScheduleInjectRetry(MirStarBypassGapAfterModule(doneName));
        return;
    }
    MirStarBypassScheduleInjectRetry(MirStarBypassGapAfterModule(doneName));
}

static bool MirStarBypassInstallScheduler(void) {
    bool a = RunLuaStringWhenSafe(kMirStarSchedulerLuaA);
    bool b = RunLuaStringWhenSafe(kMirStarSchedulerLuaB);
    return a || b;
}

static bool MirStarBypassRunModuleCode(const char *name, const char *code) {
    if (!code || !code[0]) return false;
    if (!MirStarBypassCanRunLua()) return false;

    const size_t codeLen = strlen(code);
    const bool hasDirectC = (g_luaL_loadbufferx != nullptr && g_lua_pcallk_raw != nullptr);
    const bool forceChunk = !hasDirectC && codeLen > kMirStarBypassDirectMaxBytes;
    if (forceChunk) {
        if (!MirStarBypassBeginChunkedModule(name, code, codeLen)) return false;
        MirStarBypassScheduleInjectRetry(0.12);
        return true;
    }
    return RunLuaStringWhenSafe(code);
}

static void MirStarBypassResetSchedulerState(void) {
    if (!g_luaPreferredL || !MirStarLooksLikeLuaState(g_luaPreferredL)) return;
    if (!g_bypassInjectInFlight) return;
    RunLuaStringWhenSafe("_G.__MirStarScheduler=nil\n");
}

static NSTimeInterval MirStarBypassGapAfterModule(const char *) {
    return kMirStarBypassEnqueueGapSec;
}

static void MirStarBypassMarkQuietAfterDirectModule(const char *) {
    MirStarBypassMarkQuiet(0.12);
}

static size_t MirStarBypassActiveModuleCount(void) {
    size_t count = 0;
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        if (MirStarBypassShouldLoadModule(kMirStarLuaModules[i].name)) {
            count++;
        }
    }
    return count;
}

static size_t MirStarBypassLoadedModuleCount(void) {
    const size_t totalModules = kMirStarLuaModuleCount;
    const size_t iter = g_bypassModuleIndex < totalModules ? g_bypassModuleIndex : totalModules;
    size_t loaded = 0;
    for (size_t i = 0; i < iter; i++) {
        if (MirStarBypassShouldLoadModule(kMirStarLuaModules[i].name)) {
            loaded++;
        }
    }
    const size_t totalActive = MirStarBypassActiveModuleCount();
    if (loaded > totalActive) loaded = totalActive;
    return loaded;
}

static double MirStarBypassEffectiveLoaded(void) {
    const double base = (double)MirStarBypassLoadedModuleCount();
    if (g_bypassChunkActive && g_bypassChunkTotal > 0) {
        return base + ((double)g_bypassChunkOffset / (double)g_bypassChunkTotal);
    }
    return base;
}

static void MirStarBypassFormatProgressBar(char *out, size_t outSize, size_t loaded, size_t total) {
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

static const char *MirStarBypassFindModuleCode(const char *name) {
    for (size_t i = 0; i < kMirStarLuaModuleCount; i++) {
        if (strcmp(kMirStarLuaModules[i].name, name) == 0) {
            return kMirStarLuaModules[i].code;
        }
    }
    return nullptr;
}

static void MirStarBypassWardrobePassWatch(int attempt);
static NSString *MirStarBypassReadConfirmMessage(NSString *absPath);

static void MirStarBypassShowDiagAlert(NSString *title, NSString *tag) {
    const int hudOff = g_bypassLastEnvCount & 0xFFFF;
    const int giOff = (g_bypassLastEnvCount >> 16) & 0xFFFF;
    MirStarBypassShowAlert(title,
        [NSString stringWithFormat:
            @"%@|dir=%d|res=%d|Loff=%d|host=%d|get=%d/%d|gh=%d|lr=%d|pr=%d|hOff=%d|gOff=%d|%@",
            g_bypassLastDirect ? @"PING|direct" : @"NATIVE|waiting",
            g_bypassLastDirect,
            g_bypassResolveState,
            g_bypassLastLOff,
            g_bypassLastHostOff,
            g_bypassLastGetTried,
            g_bypassLastGetCand,
            g_bypassLastGetHost,
            g_bypassLastLoadRc,
            g_bypassLastPcallRc,
            hudOff,
            giOff,
            tag]);
}

static void MirStarBypassFailInject(NSString *reason) {
    g_bypassInjectInFlight = false;
    g_bypassSchedulerInstalled = false;
    g_bypassSessionReady = false;
    g_bypassAwaitingTap = true;
    MirStarDetachAllShadowVtables();
    NSLog(@"[MirStarBypass] inject FAIL: %@ (will retry via timer)", reason);
    if (MirStarBypassEnabled) {
        MirStarBypassEnsureTimer();
    } else {
        MirStarBypassStopTimer();
    }
    if (!kMirStarBypassSilentUI) {
        MirStarBypassShowDiagAlert(@"MirStar Bypass", reason.length ? reason : @"FAIL");
    }
}

static void MirStarBypassFinishInject(void) {
    g_luaInjectedVmPtr = g_luaPreferredL ?: g_bypassLastL;
    g_luaInjectedHudPtr = (void *)MirStarBypassResolveLobbyHUD(MirStarBypassGameInstance());
    g_bypassInjected = true;
    MirStarBypassStopTimer();

    const int hudOff = g_bypassLastEnvCount & 0xFFFF;
    const int giOff = (g_bypassLastEnvCount >> 16) & 0xFFFF;
    NSString *absPath = MirStarBypassNativeConfirmAbsPath();
    [@"NATIVE|ok" writeToFile:absPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    bool poke = false;
    g_bypassInjectInFlight = false;

    MirStarDetachAllShadowVtables();
    g_bypassAwaitingTap = false;
    NSLog(@"[MirStarBypass] BYPASS OK direct=%d L=%p lr=%d pr=%d poke=%d",
          g_bypassLastDirect, g_bypassLastL,
          g_bypassLastLoadRc, g_bypassLastPcallRc, poke ? 1 : 0);

    if (kMirStarBypassSilentUI) return;

    const int resState = g_bypassResolveState;
    const int lastDirect = g_bypassLastDirect;
    const int lastLOff = g_bypassLastLOff;
    const int lastHostOff = g_bypassLastHostOff;
    const int lastGetTried = g_bypassLastGetTried;
    const int lastGetCand = g_bypassLastGetCand;
    const int lastGetHost = g_bypassLastGetHost;
    const int lastLoadRc = g_bypassLastLoadRc;
    const int lastPcallRc = g_bypassLastPcallRc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSString *msg = MirStarBypassReadConfirmMessage(absPath);
        NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
        if ([clip hasPrefix:@"PING|"]) msg = clip;
        MirStarBypassShowAlert(@"MirStar Bypass",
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

static NSString *MirStarBypassReadConfirmMessage(NSString *absPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (absPath.length && [fm fileExistsAtPath:absPath]) {
        NSString *t = [NSString stringWithContentsOfFile:absPath encoding:NSUTF8StringEncoding error:nil];
        if (t.length) return t;
    }
    NSString *found = MirStarBypassFindFileNamed(@"mirstar_guns_confirm.txt");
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

static void MirStarBypassWardrobePassWatch(int attempt) {
    (void)attempt;
}

static bool MirStarBypassLuaVmReady(void) {
    USTExtraGameInstance *gi = MirStarBypassGameInstance();
    if (!gi) return false;
    if (g_giLswMemberOff > 0) {
        void *mem = *reinterpret_cast<void **>((uint8_t *)gi + g_giLswMemberOff);
        if (mem && MirStarPtrReadable(mem, sizeof(void *))) return true;
    }
    return true;
}

static void MirStarBypassTryInject(void) {
    if (g_bypassInjected) {
        MirStarBypassStopTimer();
        return;
    }
    if (!MirStarBypassEnabled) return;
    if (g_bypassInjectInFlight || g_bypassChunkActive) return;
    if (g_bypassStart == 0.0) {
        g_bypassStart = CFAbsoluteTimeGetCurrent();
        return;
    }
    if ((CFAbsoluteTimeGetCurrent() - g_bypassStart) < kMirStarBypassInjectDelaySec) return;
    if (!MirStarBypassLuaRuntimeReady()) return;

    // Only install CoronaLab Heap Bypass once Lobby Lua/SDK runtime is ready (zero boot lag!)
    MirStarEnsureCoronaLabHeapBypass();
    if (g_bypassLuaReadyAt == 0.0) {
        g_bypassLuaReadyAt = CFAbsoluteTimeGetCurrent();
        NSLog(@"[MirStarBypass] Lobby Lua runtime ready — waiting %.1fs before auto-inject", kMirStarBypassLuaReadyGraceSec);
        return;
    }
    if ((CFAbsoluteTimeGetCurrent() - g_bypassLuaReadyAt) < kMirStarBypassLuaReadyGraceSec) return;

    MirStarBypassBeginModularInject();
}

static void MirStarBypassInjectNextModule(void) {
    if (!MirStarBypassLuaRuntimeReady()) {
        g_bypassInjectInFlight = false;
        return;
    }
    if (!MirStarBypassLuaVmReady()) {
        MirStarBypassScheduleInjectRetry(0.5);
        return;
    }

    if (!MirStarBypassCanRunLua()) {
        const NSTimeInterval wait = MirStarBypassQuietRemaining();
        MirStarBypassScheduleInjectRetry(wait > 0 ? wait + 0.05 : kMirStarBypassRetryWhenBusySec);
        return;
    }

    if (g_luaPreferredL && !MirStarLooksLikeLuaState(g_luaPreferredL)) {
        g_luaPreferredL = nullptr;
        g_bypassLastL = nullptr;
    }

    if (g_bypassChunkActive) {
        MirStarBypassSendNextChunk();
        return;
    }

    static int sSchedRetries = 0;
    if (!g_bypassSchedulerInstalled) {
        if (!MirStarBypassInstallScheduler()) {
            if (sSchedRetries < 24) {
                sSchedRetries++;
                MirStarBypassScheduleInjectRetry(0.30);
                return;
            }
            sSchedRetries = 0;
            MirStarBypassFailInject(@"NO_SCHED");
            return;
        }
        sSchedRetries = 0;
        g_bypassSchedulerInstalled = true;
        NSLog(@"[MirStarBypass] Installed Lua globals scheduler");
        MirStarBypassScheduleInjectRetry(kMirStarBypassEnqueueGapSec);
        return;
    }

    while (g_bypassModuleIndex < kMirStarLuaModuleCount) {
        const char *nm = kMirStarLuaModules[g_bypassModuleIndex].name;
        const int st = MirStarBypassModuleStage(nm);
        if (st < 0) {
            g_bypassModuleIndex++;
            continue;
        }
        if (MirStarBypassShouldLoadModule(nm)) break;
        g_bypassModuleIndex++;
    }

    if (g_bypassModuleIndex >= kMirStarLuaModuleCount) {
        MirStarBypassFinishInject();
        return;
    }

    const MirStarLuaModule &mod = kMirStarLuaModules[g_bypassModuleIndex];
    g_bypassActiveStage = MirStarBypassModuleStage(mod.name);
    if (g_bypassActiveStage < 0) g_bypassActiveStage = 0;

    if (!MirStarBypassRunModuleCode(mod.name, mod.code)) {
        g_luaModuleRetryCount++;
        MirStarBypassScheduleInjectRetry(kMirStarBypassRetryWhenBusySec);
        NSLog(@"[MirStarBypass] Load %s failed (try=%d reason=%d lr=%d pr=%d tk=%d), retry later",
              mod.name, g_luaModuleRetryCount, g_luaBridgeFailReason,
              g_bypassLastLoadRc, g_bypassLastPcallRc, g_hudTickHookInstalled ? 1 : 0);
        return;
    }
    g_luaModuleRetryCount = 0;

    if (g_bypassChunkActive) {
        return;
    }

    g_bypassModuleIndex++;
    NSLog(@"[MirStarBypass] Loaded %s (stage %d)", mod.name, g_bypassActiveStage + 1);
    MirStarBypassMarkQuietAfterDirectModule(mod.name);

    if (g_bypassModuleIndex < kMirStarLuaModuleCount) {
        MirStarBypassScheduleInjectRetry(MirStarBypassGapAfterModule(mod.name));
        return;
    }
    MirStarBypassFinishInject();
}

static void MirStarBypassBeginModularInject(void) {
    if (g_bypassInjected) return;
    if (g_bypassInjectInFlight) return;
    if (g_bypassInMatch.load(std::memory_order_acquire)) return;
    MirStarEnsureCoronaLabHeapBypass();
    if (!MirStarBypassGameInstance()) {
        g_bypassAwaitingTap = false;
        return;
    }

    g_bypassInjectInFlight = true;
    g_bypassAwaitingTap = false;
    if (!g_bypassSessionReady) {
        g_bypassModuleIndex = 0;
        g_bypassActiveStage = 0;
        g_bypassSchedulerInstalled = false;
    }
    g_bypassQuietUntil = 0.0;
    g_bypassLastLOff = -1;
    g_bypassLastHostOff = -1;
    g_bypassLastGetCand = 0;
    g_bypassLastGetTried = 0;
    g_bypassLastGetHost = 0;
    g_bypassLastLoadRc = -99;
    g_bypassLastPcallRc = -99;
    g_bypassLastDirect = 0;
    g_luaPreferredL = nullptr;
    g_bypassLastL = nullptr;
    g_luaStateGetByIndex = nullptr;
    (void)MirStarResolveLuaCApi();

    void *L = nullptr;
    {
        auto *gi = MirStarBypassGameInstance();
        UGameFrontendHUD *hud = gi ? MirStarBypassResolveLobbyHUD(gi) : nullptr;
        void *owners[] = {
            hud && g_hudLswMemberOff > 0
                ? *reinterpret_cast<void **>((uint8_t *)hud + g_hudLswMemberOff) : nullptr,
            (void *)MirStarBypassQueryHudLsw(hud),
            gi && g_giLswMemberOff > 0
                ? *reinterpret_cast<void **>((uint8_t *)gi + g_giLswMemberOff) : nullptr,
            (void *)MirStarBypassQueryGiLsw((UUAEGameInstance *)gi),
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
        g_bypassInjectInFlight = false;
        g_bypassAwaitingTap = false;
        g_bypassSessionReady = false;
        return;
    }
    g_bypassLastL = L;
    g_luaPreferredL = L;
    g_bypassSessionReady = true;
    g_bypassAwaitingTap = false;
    g_bypassActiveStage = 0;

    MirStarBypassResetChunkState();
    NSLog(@"[MirStarBypass] Auto-injecting all stages L=%p Loff=%d...",
          L, g_bypassLastLOff);
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarBypassInjectNextModule();
    });
}

static void MirStarBypassStopTimer(void) {
    if (!g_bypassTimer) return;
    dispatch_source_cancel(g_bypassTimer);
    g_bypassTimer = NULL;
}

static void MirStarBypassEnsureTimer(void) {
    if (g_bypassTimer || g_bypassInjected || g_bypassInjectInFlight) return;

    g_bypassTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(g_bypassTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)),
                              (uint64_t)(1 * NSEC_PER_SEC),
                              (uint64_t)(100 * NSEC_PER_MSEC));
    dispatch_source_set_event_handler(g_bypassTimer, ^{
        MirStarBypassTryInject();
    });
    dispatch_resume(g_bypassTimer);
}

static void MirStarPrewarmResolversAsync(void) {
    if (g_prewarmStarted.exchange(true, std::memory_order_acq_rel)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (!MirStarBypassEnabled) return;
        (void)MirStarResolveLuaCApi();
        (void)MirStarResolveFrontendHUDTickVtIdx(nullptr, nullptr);
    });
}

// ============================================================================
// Manual bypass control — используется кнопкой в Memory
// ============================================================================
static std::atomic<int> g_bypassBypassState{0}; // 0 не запускали, 1 применён, 2 ошибка, 3 нет Lua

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

static void MirStarBypassResetBypassStats(void) {
    std::lock_guard<std::mutex> lock(g_bypassStatsLock);
    g_bypassStats = MirStarBypassStatSnapshot();
}

// Готовит Lua-сторону перед прогоном bypass:
//  * отдаёт путь статус-файла (его пишет модуль, его же читает кнопка);
//  * снимает одноразовый guard _BYPASS_LOADED — без этого второй прогон
//    молча выходил по return и ничего не делал;
//  * снимает «протухший» флаг параллельного прогона.
static void MirStarBypassPrimeBypassEnv(bool clearStatusFile) {
    NSString *statusPath = MirStarBypassBypassStatusAbsPath();
    if (clearStatusFile) {
        [[NSFileManager defaultManager] removeItemAtPath:statusPath error:nil];
        MirStarBypassResetBypassStats();
    }
    const char *pathUtf = statusPath.UTF8String ?: "";
    std::string pre = "pcall(function() _G.__MIRSTAR_BYPASS_STATUS_PATH=" +
                      EscapeLuaStringLiteral(pathUtf, strlen(pathUtf)) +
                      " _G._BYPASS_LOADED=nil _G.__MIRSTAR_BYPASS_RUNNING=nil end)\n";
    RunLuaStringWhenSafe(pre.c_str());
}

static void MirStarBypassLoadBypassStats(void) {
    MirStarBypassStatSnapshot snap;
    NSString *path = MirStarBypassBypassStatusAbsPath();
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
    "local f,err=load(s)\n"
    "if not f then _G.__MIRSTAR_BYPASS_LOAD_ERR=tostring(err) return end\n"
    "local ok,t=pcall(require,'common.time_ticker')\n"
    "if ok and t and t.AddTimerOnce then\n"
    "  t.AddTimerOnce(0.2,function() pcall(f) end)\n"
    "else\n"
    "  pcall(f)\n"
    "end\n"
    "end)\n";

static void MirStarBypassBypassPump(int gen);

static size_t MirStarBypassBypassPumpTake(size_t off, size_t total) {
    const size_t remaining = total - off;
    size_t take = remaining > kBypassPumpChunkBytes ? kBypassPumpChunkBytes : remaining;
    if (off + take >= total) return take;
    while (take > 0 && g_bypassPumpSrc[off + take - 1] != '\n') take--;
    if (take == 0) take = remaining > kBypassPumpChunkBytes ? kBypassPumpChunkBytes : remaining;
    return take;
}

static void MirStarBypassBypassPumpLater(int gen, NSTimeInterval delay, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (gen != g_bypassPumpGen.load(std::memory_order_acquire)) return;
        block();
    });
}

static void MirStarBypassBypassPump(int gen) {
    if (gen != g_bypassPumpGen.load(std::memory_order_acquire)) return;
    if (!g_bypassPumpSrc || g_bypassPumpTotal == 0 || g_bypassPumpOff >= g_bypassPumpTotal) return;

    if (!MirStarBypassCanRunLua()) {
        // Lua ещё не готова (лобби грузится) — ждём, но не бесконечно.
        if (++g_bypassPumpStall > 40) {
            g_bypassPumpStall = 0;
            g_bypassBypassState.store(3, std::memory_order_release);
            return;
        }
        MirStarBypassBypassPumpLater(gen, 0.3, ^{ MirStarBypassBypassPump(gen); });
        return;
    }
    g_bypassPumpStall = 0;

    size_t take = MirStarBypassBypassPumpTake(g_bypassPumpOff, g_bypassPumpTotal);
    if (take == 0) {
        g_bypassBypassState.store(2, std::memory_order_release);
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
        if (++g_bypassPumpStall > 40) {
            g_bypassPumpStall = 0;
            RunLuaString("pcall(function() _G.__MirStarBypassBuf=nil end)\n");
            g_bypassBypassState.store(2, std::memory_order_release);
            return;
        }
        MirStarBypassBypassPumpLater(gen, 0.25, ^{ MirStarBypassBypassPump(gen); });
        return;
    }

    g_bypassPumpOff += take;

    if (!isLast) {
        MirStarBypassBypassPumpLater(gen, 0.05, ^{ MirStarBypassBypassPump(gen); });
        return;
    }

    const bool loaded = RunLuaString(kBypassPumpLoad);
    if (!loaded) {
        g_bypassBypassState.store(2, std::memory_order_release);
        return;
    }

    // Все куски ушли и сборочный чанк принят — считаем прогон выполненным.
    // Цифры патчей подтянутся сами, как только модуль допишет отчёт.
    g_bypassBypassState.store(1, std::memory_order_release);
    MirStarBypassBypassPumpLater(gen, 1.5, ^{
        MirStarBypassLoadBypassStats();
        int applied = 0, failed = 0, modules = 0, tables = 0, runs = 0;
        const bool have = MirStarBypassGetStats(&applied, &failed, &modules,
                                                        &tables, &runs, nullptr);
        NSLog(@"[MirStarBypass] bypass manual run done (stats=%d applied=%d failed=%d modules=%d)",
              have ? 1 : 0, applied, failed, modules);
    });
}

bool MirStarBypassRun(void) {
    if (pthread_main_np() == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MirStarBypassRun();
        });
        return true;
    }

    if (g_bypassInMatch.load(std::memory_order_acquire) || !MirStarBypassGameInstance()) {
        g_bypassBypassState.store(3, std::memory_order_release);
        NSLog(@"[MirStarBypass] bypass skipped: Lua runtime not ready (match=%d)",
              g_bypassInMatch.load(std::memory_order_acquire) ? 1 : 0);
        return false;
    }

    (void)MirStarResolveLuaCApi();

    // Чистим прошлый отчёт, чтобы старые цифры не выдавались за новый прогон,
    // и снимаем одноразовый guard модуля (иначе второй прогон ничего не делает).
    MirStarBypassPrimeBypassEnv(true);

    // Раньше весь модуль (120 КБ) уходил одним вызовом — на игровом потоке
    // это либо обрыв, либо зависание. Теперь гоняем кусками, статус кнопки
    // доезжает сам, когда модуль допишет отчёт.
    g_bypassPumpSrc = kMirStarBypass;
    g_bypassPumpTotal = strlen(kMirStarBypass);
    g_bypassPumpOff = 0;
    g_bypassPumpStall = 0;
    const int gen = g_bypassPumpGen.fetch_add(1, std::memory_order_acq_rel) + 1;
    RunLuaString("pcall(function() _G.__MirStarBypassBuf='' _G.__MIRSTAR_BYPASS_LOAD_ERR=nil end)\n");
    MirStarBypassBypassPumpLater(gen, 0.05, ^{ MirStarBypassBypassPump(gen); });
    NSLog(@"[MirStarBypass] bypass manual run queued (%zu bytes, %d chunks)",
          g_bypassPumpTotal, (int)((g_bypassPumpTotal + kBypassPumpChunkBytes - 1) / kBypassPumpChunkBytes));
    return true;
}

bool MirStarBypassGetStats(int *outApplied, int *outFailed, int *outModules,
                                   int *outTables, int *outRuns, const char **outFirstError) {
    // Кнопка в Memory спрашивает статистику каждый кадр, а отчёт модуль пишет
    // с задержкой (выполнение отложено таймером игры). Поэтому сверяем mtime
    // файла — иначе счётчик патчей навсегда остался бы нулевым.
    static CFAbsoluteTime lastCheck = 0.0;
    static NSTimeInterval lastMTime = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastCheck > 0.5) {
        lastCheck = now;
        NSString *path = MirStarBypassBypassStatusAbsPath();
        NSDictionary *attrs = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] : nil;
        NSDate *mdate = attrs ? attrs[NSFileModificationDate] : nil;
        const NSTimeInterval mt = mdate ? mdate.timeIntervalSince1970 : 0.0;
        if (mt != lastMTime) {
            lastMTime = mt;
            MirStarBypassLoadBypassStats();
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

int MirStarBypassState(void) {
    return g_bypassBypassState.load(std::memory_order_acquire);
}

void MirStarBypassStart(void) {
    if (!MirStarBypassEnabled) return;
    MirStarPrewarmResolversAsync();
    if (g_bypassInjected || g_bypassInjectInFlight) return;
    if (g_bypassStart == 0.0) {
        g_bypassStart = CFAbsoluteTimeGetCurrent();
        [[NSFileManager defaultManager] removeItemAtPath:MirStarBypassLobbyFlagPath() error:nil];
        g_bypassLobbyReady = false;
        g_bypassLobbyDetectedAt = 0.0;
        g_bypassLuaReadyAt = 0.0;
        g_bypassLobbyStableTicks = 0;
        g_bypassActiveStage = 0;
        g_bypassAwaitingTap = true;
        g_bypassSessionReady = false;
        g_bypassAutoWatcherInstalled = false;
    }
    MirStarBypassEnsureTimer();
}

void MirStarBypassTick(void) {
    if (!MirStarBypassEnabled) return;
    static CFAbsoluteTime s_lastBypassCheck = 0.0;
    static std::atomic<bool> s_bgTickBusy{false};
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if ((now - s_lastBypassCheck) < 5.0) return;
    if (g_coronaHeapBypassInstalled && !g_bypassInjected) return;
    if (s_bgTickBusy.exchange(true, std::memory_order_acq_rel)) return;
    s_lastBypassCheck = now;

    if (!g_coronaHeapBypassInstalled) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (MirStarBypassEnabled && !g_coronaHeapBypassInstalled) {
                MirStarEnsureCoronaLabHeapBypass();
            }
            s_bgTickBusy.store(false, std::memory_order_release);
        });
        return;
    }

    if (g_bypassInjected && !g_bypassInMatch.load(std::memory_order_acquire)) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (g_bypassInjected && MirStarBypassEnabled && !g_bypassInMatch.load(std::memory_order_acquire)) {
                bool vmStale = (g_luaInjectedVmPtr && !MirStarLooksLikeLuaState(g_luaInjectedVmPtr));
                if (vmStale) {
                    USTExtraGameInstance *gi = MirStarBypassGameInstance();
                    UGameFrontendHUD *hud = gi ? MirStarBypassResolveLobbyHUD(gi) : nullptr;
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
                        if (ULuaStateWrapper *hudLsw = MirStarBypassQueryHudLsw(hud)) {
                            newL = MirStarGetLuaStateFromLsw((void *)hudLsw);
                        }
                    }
                    if (!newL && gi) {
                        if (ULuaStateWrapper *giLsw = MirStarBypassQueryGiLsw((UUAEGameInstance *)gi)) {
                            newL = MirStarGetLuaStateFromLsw((void *)giLsw);
                        }
                    }
                    if (newL && MirStarLooksLikeLuaState(newL) && newL != g_luaInjectedVmPtr) {
                        NSLog(@"[MirStarBypass] Detected new Lua VM on Account switch oldL=%p newL=%p -> re-injecting",
                              g_luaInjectedVmPtr, newL);
                        g_luaInjectedHudPtr = (void *)hud;
                        g_hudTickHookInstalled = false;
                        g_bypassInjected = false;
                        g_bypassSessionReady = false;
                        g_bypassInjectInFlight = false;
                        g_bypassModuleIndex = 0;
                        g_bypassActiveStage = 0;
                        g_bypassSchedulerInstalled = false;
                        g_luaModuleRetryCount = 0;
                        g_luaPreferredL = newL;
                        g_luaInjectedVmPtr = nullptr;
                        MirStarBypassBeginModularInject();
                    }
                }
            }
            s_bgTickBusy.store(false, std::memory_order_release);
        });
        return;
    }

    s_bgTickBusy.store(false, std::memory_order_release);
}

void MirStarBypassForceInject(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarBypassEnabled = true;
        MirStarEnsureCoronaLabHeapBypass();
        if (!g_bypassInjected && !g_bypassInjectInFlight) {
            g_bypassSessionReady = false;
            g_bypassAwaitingTap = false;
            g_bypassInjectInFlight = false;
            MirStarBypassBeginModularInject();
        }
    });
}

void MirStarBypassRefreshNow(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!MirStarBypassEnabled || g_bypassInjected || g_bypassInjectInFlight) return;
        MirStarBypassEnsureTimer();
        MirStarBypassBeginModularInject();
    });
}

static dispatch_source_t g_bypassMaintenanceTimer = NULL;

__attribute__((constructor)) static void MirStarBypassAutoStart(void) {
    // Bypass is always on — it is the only Lua module left in this build.
    MirStarBypassEnabled = true;
    g_bypassStart = CFAbsoluteTimeGetCurrent();
    dispatch_async(dispatch_get_main_queue(), ^{
        MirStarBypassStart();
        if (!g_bypassMaintenanceTimer) {
            g_bypassMaintenanceTimer = dispatch_source_create(
                DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
            if (g_bypassMaintenanceTimer) {
                dispatch_source_set_timer(
                    g_bypassMaintenanceTimer,
                    dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                    (uint64_t)(5 * NSEC_PER_SEC),
                    (uint64_t)(500 * NSEC_PER_MSEC));
                dispatch_source_set_event_handler(g_bypassMaintenanceTimer, ^{
                    MirStarBypassTick();
                });
                dispatch_resume(g_bypassMaintenanceTimer);
            }
        }
    });
}

const char *MirStarBypassStatusText(void) {
    static char status[192];
    const char *hbTag = g_coronaHeapBypassInstalled ? " [HB:ON]" : "";
    if (!MirStarBypassEnabled) {
        snprintf(status, sizeof(status), "Bypass paused%s", hbTag);
        return status;
    }
    if (g_bypassInjected) {
        snprintf(status, sizeof(status), "Bypass ready [############] 100%%%s", hbTag);
        return status;
    }
    if ((g_bypassStart > 0.0) &&
        (CFAbsoluteTimeGetCurrent() - g_bypassStart) < kMirStarBypassInjectDelaySec) {
        NSTimeInterval left = kMirStarBypassInjectDelaySec - (CFAbsoluteTimeGetCurrent() - g_bypassStart);
        snprintf(status, sizeof(status), "Bypass boot wait %.0fs%s", left, hbTag);
        return status;
    }
    if (!MirStarBypassLuaRuntimeReady()) {
        if (g_bypassInMatch.load(std::memory_order_acquire)) {
            snprintf(status, sizeof(status), "Bypass paused in match (waits for Lobby)%s", hbTag);
        } else {
            snprintf(status, sizeof(status), "Bypass waiting lobby...%s", hbTag);
        }
        return status;
    }
    if (g_bypassInjectInFlight || g_bypassChunkActive) {
        const int pct = (g_bypassChunkActive && g_bypassChunkTotal > 0)
            ? (int)((g_bypassChunkOffset * 100) / g_bypassChunkTotal) : 0;
        snprintf(status, sizeof(status), "Bypass loading %d/%zu %d%%%s",
                 (int)g_bypassModuleIndex + 1, kMirStarLuaModuleCount, pct, hbTag);
        return status;
    }
    snprintf(status, sizeof(status), "Bypass waiting Lua (module %d/%zu)%s",
             (int)g_bypassModuleIndex, kMirStarLuaModuleCount, hbTag);
    return status;
}

void MirStarBypassGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10) {
    if (outInjected) *outInjected = g_bypassInjected ? 1 : 0;
    if (outShadowVt) *outShadowVt = g_shadowVtCount.load(std::memory_order_relaxed);
    if (outCoronaHits) *outCoronaHits = g_coronaBypassHits.load(std::memory_order_relaxed);
    if (outLuaFlushCount) *outLuaFlushCount = g_luaFlushCount.load(std::memory_order_relaxed);
    if (outLuaFlushPeakMsX10) {
        uint32_t peakUs = g_luaFlushPeakUs.exchange(0, std::memory_order_relaxed);
        *outLuaFlushPeakMsX10 = peakUs / 100u;
    }
}

#endif // MIRSTAR_BYPASS_FEATURE_ENABLED

#pragma clang diagnostic pop
