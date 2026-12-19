// ============================================================================
// MirStarACBypass.mm — Anti-Cheat (SDK) Bypass / V2
// ============================================================================
// V2 (в дополнение к V1):
//   Категория 4 (SendLog) расширена до полного семейства отгрузки логов:
//     Client.ScriptHelperClient.SendClientLog      <- основная "sendclientlog"
//     Client.BugReporter.SendLog / SendScreenShot / CompressLog / ReadZipLog
//     Client.IntlHelper.HelpshiftUploadLog
//     Client.ScriptHelperClient.CrashReportLogInfo / ReportCrashLogWithFDNum
//                                    / UploadGainCrashLogBackground
//   Плюс новый API: счётчики по категориям (MirStarACBypassCategoryHits),
//   сброс счётчиков и проверка "пропатчена ли конкретная функция по имени".
// ============================================================================
// Принцип:
//   Находим нужные UFunction по ПОЛНОМУ имени ("Function Class.Func") в GObjects
//   и подменяем у них указатель Func на свою заглушку. Это heap-патч одного
//   поля объекта — __TEXT / __DATA_CONST не трогаются, оффсеты не хардкодятся
//   (смещение поля Func определяется на рантайме по трём эталонным функциям).
//
// Что НЕ делается:
//   Не глушим урон/стрельбу/скиллы/движение/зоны/UI — только отчёты и
//   проверки античита.
// ============================================================================

#include "MirStarACBypass.h"

#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <string>
#include <unordered_map>
#include <vector>

#include <dlfcn.h>

#include "SDK/Dolphin-Plus_Basic.hpp"
#include "SDK/Dolphin-Plus_CoreUObject_structs.hpp"
#include "SDK/Dolphin-Plus_CoreUObject_classes.hpp"

using namespace SDK;

// ---------------------------------------------------------------------------
// Таблица целей: полное имя UFunction + категория + размер возвращаемого
// значения, которое надо обнулить.
//   retSize = 0  -> void, ничего не трогаем
//   retSize = 1  -> bool / uint8
//   retSize = 4  -> int32 / float
//   retSize = 16 -> TArray<T> / FString (ptr + num + max)
// ---------------------------------------------------------------------------
namespace {

struct ACEntry {
    const char *fullName;
    uint32_t    cat;
    uint8_t     retSize;
};

#define AC_ENTRY(cls, fn) { "Function " cls "." fn, 0, 0 }
#define AC_RET(cls, fn, cat, rs) { "Function " cls "." fn, cat, rs }

static const ACEntry kEntries[] = {
    // --- 0. CoronaLab -------------------------------------------------------
    {"Function HiggsBoson.HiggsBosonComponent.RPC_ClientCoronaLab", MIRSTAR_AC_CAT_CORONA, 0},
    {"Function HiggsBoson.HiggsBosonComponent.C2SSendAlert",        MIRSTAR_AC_CAT_CORONA, 0},
    {"Function HiggsBoson.HiggsBosonComponent.RPC_ServerAddInvalidFilesInPakLite", MIRSTAR_AC_CAT_CORONA, 0},

    // --- 1. HiggsBoson RPC-мосты / control ----------------------------------
    {"Function HiggsBoson.HiggsBosonComponent.RPC_ServerCapbo",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.RPC_ServerGlueHiaPark", MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.S2CNuoro",              MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ServerPoPo",            MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnCapboReturn",         MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.Zanwu",                 MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientReceiveEx",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientSwiftHawk",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientSwiftHawkWithParams", MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.SwiftHawk",             MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientAccom",           MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientDoJT",            MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ClientCloseBaziUI",     MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.SendMoveStatusToServer", MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ControlMHActive",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ControlRoofTouch",      MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ControlPalmRest",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.ControlMoveInputRecord", MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.SetSchemeForGet",       MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.SetSchemeForInitialize", MIRSTAR_AC_CAT_HIGGS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.SyncServerParam",       MIRSTAR_AC_CAT_HIGGS, 0},

    // --- 2. ShootVerify -----------------------------------------------------
    {"Function ShadowTrackerExtra.LagCompensationComponent.RecordShootVerifyFailed", MIRSTAR_AC_CAT_SHOOT, 0},
    {"Function ShadowTrackerExtra.LagCompensationComponent.RecordShootVerifyStatType", MIRSTAR_AC_CAT_SHOOT, 0},
    {"Function ShadowTrackerExtra.LagCompensationSubSystem.MarkCurrentVerifyFail", MIRSTAR_AC_CAT_SHOOT, 0},
    {"Function ShadowTrackerExtra.STExtraBaseCharacter.HandleMoveAntiShootVerifyMiss", MIRSTAR_AC_CAT_SHOOT, 0},

    // --- 3. BulletHitInfo ---------------------------------------------------
    {"Function ShadowTrackerExtra.BulletHitInfoUploadComponent.HandleOnWeaponStartFire", MIRSTAR_AC_CAT_BULLET, 0},
    {"Function ShadowTrackerExtra.BulletHitInfoUploadComponent.HandleOnWeaponStopFire",  MIRSTAR_AC_CAT_BULLET, 0},
    {"Function ShadowTrackerExtra.BulletHitInfoUploadComponent.CheckCloseDSTick",        MIRSTAR_AC_CAT_BULLET, 1},
    {"Function ShadowTrackerExtra.STExtraBaseCharacter.ServerHandleBulletHitData",       MIRSTAR_AC_CAT_BULLET, 0},
    {"Function ShadowTrackerExtra.WeaponOwnerInterface.ServerHandleBulletHitData",      MIRSTAR_AC_CAT_BULLET, 0},

    // --- 4. SendLog / ReportAntiCheatInfo / отгрузка клиентских логов --------
    {"Function ShadowTrackerExtra.STExtraPlayerController.RPC_Server_SendLog",   MIRSTAR_AC_CAT_LOGS, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.ServerSendLogToLobby", MIRSTAR_AC_CAT_LOGS, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.SendLogToLobbyOnece",  MIRSTAR_AC_CAT_LOGS, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.ReportAntiCheatInfo",  MIRSTAR_AC_CAT_LOGS, 0},
    // V2: SendClientLog и всё семейство BugReporter / crash-log upload
    {"Function Client.ScriptHelperClient.SendClientLog",                MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.BugReporter.SendLog",                             MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.BugReporter.SendScreenShot",                      MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.BugReporter.CompressLog",                         MIRSTAR_AC_CAT_LOGS, 16},
    {"Function Client.BugReporter.ReadZipLog",                          MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.IntlHelper.HelpshiftUploadLog",                   MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.ScriptHelperClient.CrashReportLogInfo",           MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.ScriptHelperClient.ReportCrashLogWithFDNum",      MIRSTAR_AC_CAT_LOGS, 0},
    {"Function Client.ScriptHelperClient.UploadGainCrashLogBackground", MIRSTAR_AC_CAT_LOGS, 0},

    // --- 5. File checks / integrity -----------------------------------------
    {"Function HiggsBoson.HiggsBosonComponent.EnableCheckFilesInPakLite",     MIRSTAR_AC_CAT_FILES, 4},
    {"Function HiggsBoson.HiggsBosonComponent.DispatchIntegrityCheckItem",    MIRSTAR_AC_CAT_FILES, 0},
    {"Function HiggsBoson.HiggsBosonComponent.EnableTickEncrypt",             MIRSTAR_AC_CAT_FILES, 4},
    {"Function HiggsBoson.HiggsBosonComponent.EnablePeekShootVerify",         MIRSTAR_AC_CAT_FILES, 4},
    {"Function HiggsBoson.HiggsBosonScriptHelper.FileCRCGuard_RegisterFile",  MIRSTAR_AC_CAT_FILES, 1},

    // --- 6. SecuryInfo flows ------------------------------------------------
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportVerifyInfoFlow",  MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportSecAttackFlow",   MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportAttackFlow",      MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportAimFlow",         MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportHurtFlow",        MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportJumpFlow",        MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportMrpcsFlow",       MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportCircleFlow",      MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportDSCircleFlow",    MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportPlayerKillFlow",  MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportGameBaseInfo",    MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportGameStartFlow",   MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportGameEndFlow",     MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportGameSetting",     MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportVoiceTeamCreate", MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ReportVoiceTeamQuit",   MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ServerSendGameStartFlow", MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.ServerSendGameEndFlow",   MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.CheckSendGameStartFlow",  MIRSTAR_AC_CAT_SECURY, 0},
    {"Function ShadowTrackerExtra.SecuryInfoComponent.CheckSendGameEndFlow",    MIRSTAR_AC_CAT_SECURY, 0},

    // --- 7. Telemetry -------------------------------------------------------
    {"Function ShadowTrackerExtra.PlayerAntiCheatManager.ReportAntiCheatDetailData", MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerAntiCheatManager.PushWeaponAntiData",        MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerAntiCheatManager.Cofew",                     MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerAntiCheatManager.Cofey",                     MIRSTAR_AC_CAT_TELEMETRY, 4},
    {"Function ShadowTrackerExtra.WeaponAntiCheatComp.OnWeaponShootHit",             MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.MoveAntiCheatComponent.SendShovelDataToServer",    MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.OnCharacterWeaponStartFire", MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.OnCharacterWeaponShootHit",  MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.OnCharacterShootTarget",     MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.OnCharacterAimModeChanged",  MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.OnCharacterUsingWeaponChanged", MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.CheckReportSecAttackFlow",   MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.SecurityLogWeaponCollector.CheckReportSecAttackFlowWithAttackFlow", MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerSecurityInfoCollector.ReportDSPlayerDieCircleFlow", MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerSecurityInfoCollector.CalculatePlayerMoveData",     MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerSecurityInfoCollector.RecordAirDropCount",          MIRSTAR_AC_CAT_TELEMETRY, 0},
    {"Function ShadowTrackerExtra.PlayerSecurityInfoCollector.AddRecoveryItemFlow",         MIRSTAR_AC_CAT_TELEMETRY, 0},

    // --- 8. Event samplers (не влияют на саму игру) -------------------------
    {"Function HiggsBoson.HiggsBosonComponent.OnStartFireEvent",          MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnStopFireEvent",           MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnTouchInput",              MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnGyroInput",               MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnWeaponAimInput",          MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnPlayerScopeIn",           MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnPlayerScopeOut",          MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnBulletImpactEvent",       MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnRecoilCurveCheckFailed",  MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnClientAdjustPosition",    MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnKillSomeOneEvent",        MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnMyPawnRespawn",           MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnSkillBeginVisual",        MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnSkillEndVisual",          MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnSkillBeginTrans",         MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnSkillEndTrans",           MIRSTAR_AC_CAT_SAMPLERS, 0},
    {"Function HiggsBoson.HiggsBosonComponent.OnSkillInteruptVisual",     MIRSTAR_AC_CAT_SAMPLERS, 0},

    // --- 9. Risky (по умолчанию ВЫКЛ) --------------------------------------
    {"Function ShadowTrackerExtra.STExtraBlueprintFunctionLibrary.IsRunningForAnticheat", MIRSTAR_AC_CAT_RISKY, 1},
    {"Function ShadowTrackerExtra.STExtraBlueprintFunctionLibrary.VerifySwitchRecAndCheck", MIRSTAR_AC_CAT_RISKY, 1},
    {"Function ShadowTrackerExtra.STExtraPlayerController.RPC_Server_ReportCharacterStateData", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.RPC_Server_ReportPeerVisualFieldActorList", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.RPC_Server_ReportSettingData", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.ReportPlayerPositionFlow", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraPlayerController.ReportVehicleMoveFlow", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraBaseCharacter.ReportAutonomousMoveSpeedParam", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraBaseCharacter.ReportExceptionOnVehicle", MIRSTAR_AC_CAT_RISKY, 0},
    {"Function ShadowTrackerExtra.STExtraBaseCharacter.RPC_Server_ReportSimulateCharacterLocation", MIRSTAR_AC_CAT_RISKY, 0},
};

constexpr int kEntryCount = (int)(sizeof(kEntries) / sizeof(kEntries[0]));

// ---------------------------------------------------------------------------
// Состояние
// ---------------------------------------------------------------------------
std::atomic<bool>     g_enabled{false};
std::atomic<uint32_t> g_mask{MIRSTAR_AC_MASK_DEFAULT};
std::atomic<uint32_t> g_blocked{0};

std::atomic<UFunction*> g_fn[kEntryCount] = {};
void*                   g_orig[kEntryCount] = {};
std::atomic<uint32_t>   g_hits[kEntryCount] = {};

int    g_funcOffset   = -1;
int    g_patched      = 0;
int    g_retryBudget  = 0;
double g_lastAttempt  = 0.0;
bool   g_scanned      = false;

bool ACBypassEnabledStorage = false;

double NowSeconds() {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0;
}

bool PointerInImage(void *p, void *base) {
    if (!p || !base) return false;
    Dl_info info;
    memset(&info, 0, sizeof(info));
    if (!dladdr(p, &info)) return false;
    return info.dli_fbase == base;
}

// База главного игрового образа (iOS PUBG — один исполняемый файл).
void *GameImageBase() {
    if (!UObject::GUObjectArray) return nullptr;
    const int n = UObject::GetGlobalObjects().Num();
    const int lim = n > 512 ? 512 : n;
    for (int i = 0; i < lim; ++i) {
        UObject *o = UObject::GetGlobalObjects().GetByIndex(i);
        if (!o) continue;
        void *vt = nullptr;
        memcpy(&vt, o, sizeof(vt));
        Dl_info info;
        memset(&info, 0, sizeof(info));
        if (vt && dladdr(vt, &info) && info.dli_fbase) return info.dli_fbase;
    }
    return nullptr;
}

// Один проход по GObjects: находим все нужные UFunction по полному имени.
// UFunction-объекты живут весь сеанс, поэтому скан нужен один раз.
void ScanAll() {
    if (g_scanned) return;
    if (!UObject::GUObjectArray || !FName::GNames) return;

    static UClass *uFunctionClass = nullptr;
    if (!uFunctionClass) uFunctionClass = UFunction::StaticClass();
    if (!uFunctionClass) return;

    static std::unordered_map<std::string, int> wanted;
    if (wanted.empty()) {
        wanted.reserve(kEntryCount * 2);
        for (int i = 0; i < kEntryCount; ++i) wanted[kEntries[i].fullName] = i;
    }

    const int n = UObject::GetGlobalObjects().Num();
    const int lim = n > 400000 ? 400000 : n;
    int found = 0;

    for (int i = 0; i < lim; ++i) {
        UObject *o = UObject::GetGlobalObjects().GetByIndex(i);
        if (!o || o->ClassPrivate != uFunctionClass) continue;

        auto it = wanted.find(o->GetFullName());
        if (it != wanted.end() && !g_fn[it->second].load(std::memory_order_relaxed)) {
            g_fn[it->second].store(static_cast<UFunction *>(o));
            ++found;
        }
    }

    if (found > 0) g_scanned = true;
}

// Определяем смещение поля UFunction::Func на рантайме (без хардкода).
bool DiscoverFuncOffset() {
    if (g_funcOffset > 0) return true;

    void *base = GameImageBase();
    if (!base) return false;

    UFunction *samples[8] = {};
    int sampleCount = 0;
    for (int i = 0; i < kEntryCount && sampleCount < 8; ++i) {
        UFunction *fn = g_fn[i].load();
        if (fn) samples[sampleCount++] = fn;
    }
    if (sampleCount < 2) return false;

    int bestOffset = -1;
    int bestScore = 0;
    for (int off = 0x80; off <= 0x160; off += 8) {
        int score = 0;
        for (int s = 0; s < sampleCount; ++s) {
            void *cand = nullptr;
            memcpy(&cand, (const uint8_t *)samples[s] + off, sizeof(cand));
            if (PointerInImage(cand, base)) ++score;
        }
        if (score > bestScore) {
            bestScore = score;
            bestOffset = off;
        }
    }

    if (bestOffset <= 0 || bestScore < 2) return false;
    g_funcOffset = bestOffset;
    return true;
}

// Заглушка вместо античит-функции: считает вызовы и обнуляет возврат.
void ACStub(void *self, void *stack, void *result) {
    (void)self;
    g_blocked.fetch_add(1, std::memory_order_relaxed);

    int idx = -1;
    if (stack) {
        UFunction *node = nullptr;
        memcpy(&node, (const uint8_t *)stack + 0x10, sizeof(node)); // FFrame::Node
        if (node) {
            for (int i = 0; i < kEntryCount; ++i) {
                if (g_fn[i].load(std::memory_order_relaxed) == node) {
                    idx = i;
                    break;
                }
            }
        }
    }

    if (result) {
        const uint8_t rs = (idx >= 0) ? kEntries[idx].retSize : 1;
        if (rs) memset(result, 0, rs);
    }
    if (idx >= 0) g_hits[idx].fetch_add(1, std::memory_order_relaxed);
}

void PatchOne(int idx) {
    if (g_funcOffset <= 0) return;
    if (g_orig[idx]) return; // уже патчен

    UFunction *fn = g_fn[idx].load();
    if (!fn) return;

    void **slot = (void **)((uint8_t *)fn + g_funcOffset);
    void *cur = nullptr;
    memcpy(&cur, slot, sizeof(cur));
    if (!cur) return;
    if (cur == (void *)&ACStub) { ++g_patched; return; }

    g_orig[idx] = cur;
    void *repl = (void *)&ACStub;
    memcpy(slot, &repl, sizeof(repl));
    ++g_patched;
}

void RestoreAll() {
    if (g_funcOffset > 0) {
        for (int i = 0; i < kEntryCount; ++i) {
            UFunction *fn = g_fn[i].load();
            if (!fn || !g_orig[i]) continue;
            void **slot = (void **)((uint8_t *)fn + g_funcOffset);
            void *orig = g_orig[i];
            memcpy(slot, &orig, sizeof(orig));
        }
    }
    // g_fn НЕ очищаем: UFunction-объекты живут весь сеанс, а по ним мы
    // повторно патчим при включении обратно (иначе нужен новый скан).
    for (int i = 0; i < kEntryCount; ++i) g_orig[i] = nullptr;
    g_patched = 0;
}

void InstallAll() {
    if (!g_enabled.load()) return;
    if (!UObject::GUObjectArray || !FName::GNames) return;

    ScanAll();
    if (!DiscoverFuncOffset()) return;

    const uint32_t mask = g_mask.load();
    for (int i = 0; i < kEntryCount; ++i) {
        if ((kEntries[i].cat & mask) == 0) continue;
        PatchOne(i);
    }
}

// Полный перескан (например, объекты появились позже) — сбрасываем флаг.
void Rescan() {
    g_scanned = false;
    ScanAll();
}

} // namespace

// ---------------------------------------------------------------------------
// Публичный API
// ---------------------------------------------------------------------------
bool ACBypassEnabled = false;

extern "C" void MirStarACBypassStart(void) { InstallAll(); }

extern "C" void MirStarACBypassStop(void) {
    g_enabled.store(false);
    ACBypassEnabled = false;
    RestoreAll();
    g_blocked.store(0);
    for (int i = 0; i < kEntryCount; ++i) g_hits[i].store(0);
}

extern "C" void MirStarACBypassTick(void) {
    if (!g_enabled.load()) return;

    // Уже что-то пропатчили — считаем установку состоявшейся (UFunction живут
    // весь сеанс, повторный патч не нужен). Иначе ждём загрузки объектов:
    // до 24 попыток по 5 секунд (2 минуты), потом не тратим кадры.
    if (g_patched > 0) return;
    if (g_retryBudget <= 0) return;

    const double now = NowSeconds();
    if (now - g_lastAttempt < 5.0) return;

    g_lastAttempt = now;
    --g_retryBudget;
    Rescan();
    InstallAll();
}

extern "C" bool MirStarACBypassSetEnabled(bool enabled) {
    ACBypassEnabled = enabled;
    if (enabled == g_enabled.load()) {
        if (enabled && g_patched == 0) {
            g_retryBudget = 60;
            g_lastAttempt = 0.0;
            InstallAll();
        }
        return g_enabled.load();
    }

    g_enabled.store(enabled);
    ACBypassEnabled = enabled;
    if (enabled) {
        g_retryBudget = 60;
        g_lastAttempt = 0.0;
        InstallAll();
    } else {
        RestoreAll();
        g_blocked.store(0);
        for (int i = 0; i < kEntryCount; ++i) g_hits[i].store(0);
    }
    return g_enabled.load();
}

extern "C" bool MirStarACBypassIsEnabled(void) { return g_enabled.load(); }

extern "C" bool MirStarACBypassIsActive(void) {
    return g_enabled.load() && g_patched > 0;
}

extern "C" void MirStarACBypassSetMask(uint32_t mask) {
    if (mask == g_mask.load()) return;
    const bool wasEnabled = g_enabled.load();
    if (wasEnabled) RestoreAll();
    g_mask.store(mask);
    if (wasEnabled) {
        g_retryBudget = 60;
        g_lastAttempt = 0.0;
        InstallAll();
    }
}

extern "C" uint32_t MirStarACBypassGetMask(void) { return g_mask.load(); }

extern "C" int MirStarACBypassHookedCount(void) { return g_patched; }

extern "C" int MirStarACBypassTotalCount(void) {
    const uint32_t mask = g_mask.load();
    int total = 0;
    for (int i = 0; i < kEntryCount; ++i)
        if (kEntries[i].cat & mask) ++total;
    return total;
}

extern "C" uint32_t MirStarACBypassBlockedCount(void) { return g_blocked.load(); }

extern "C" void MirStarACBypassGetStats(int *outHooked, int *outTotal, uint32_t *outBlocked,
                                        uint32_t *outMask, bool *outActive) {
    if (outHooked) *outHooked = g_patched;
    if (outTotal) *outTotal = MirStarACBypassTotalCount();
    if (outBlocked) *outBlocked = g_blocked.load();
    if (outMask) *outMask = g_mask.load();
    if (outActive) *outActive = MirStarACBypassIsActive();
}

extern "C" const char *MirStarACBypassStatusText(void) {
    static char text[96];
    const bool enabled = g_enabled.load();
    const int hooked = g_patched;
    const int total = MirStarACBypassTotalCount();
    if (!enabled) snprintf(text, sizeof(text), "OFF");
    else if (hooked <= 0) snprintf(text, sizeof(text), "WAIT %d/%d", hooked, total);
    else snprintf(text, sizeof(text), "ACTIVE %d/%d | block %u", hooked, total, g_blocked.load());
    return text;
}

extern "C" const char *MirStarACBypassCategoryName(int index) {
    static const char *names[] = {"CoronaLab", "HiggsBoson RPC", "ShootVerify", "BulletHitInfo",
                                  "SendLog", "Files / CRC", "SecuryInfo", "Telemetry",
                                  "Event samplers", "Risky (extra)"};
    if (index < 0 || index > 9) return nullptr;
    return names[index];
}

// Сколько вызовов перехвачено по конкретной категории (0..9).
// Удобно для строки в меню: "SendLog: blocked 42".
extern "C" uint32_t MirStarACBypassCategoryHits(int index) {
    if (index < 0 || index > 9) return 0;
    const uint32_t bit = 1u << index;
    uint32_t sum = 0;
    for (int i = 0; i < kEntryCount; ++i) {
        if (kEntries[i].cat & bit) sum += g_hits[i].load(std::memory_order_relaxed);
    }
    return sum;
}

// Обнулить счётчики (общий и по категориям) — не трогает сами патчи.
extern "C" void MirStarACBypassResetHits(void) {
    g_blocked.store(0);
    for (int i = 0; i < kEntryCount; ++i) g_hits[i].store(0);
}

// Пропатчена ли конкретная функция (полное имя вида
// "Function Client.ScriptHelperClient.SendClientLog").
extern "C" bool MirStarACBypassIsHooked(const char *fullName) {
    if (!fullName) return false;
    for (int i = 0; i < kEntryCount; ++i) {
        if (strcmp(kEntries[i].fullName, fullName) != 0) continue;
        return g_orig[i] != nullptr;
    }
    return false;
}
