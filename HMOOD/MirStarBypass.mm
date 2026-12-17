// ============================================================================
// MirStarBypass.mm — Standalone Lua Anti-Ban Bypass (V6)
// ============================================================================
// Полностью отдельный модуль: НЕ зависит от LuaSkins RISKBAN.
//
//   * Своя кнопка в меню (справа от LuaSkins) + свой ключ NSUserDefaults.
//   * Свой инжектор: гонит Lua-модуль кусками по 4 КБ поверх общего Lua-моста
//     (MirStarLuaBridge*), поэтому тумблер скинов на него не влияет.
//   * Каждая функция антибана включается отдельно; по умолчанию ВСЕ выключены.
//   * Сохраняется после перезапуска: и сама кнопка, и набор фич.
//   * Статус «что загрузилось, а что нет» — из файла отчёта модуля.
//
// Подключение: добавить MirStarBypass.h/.mm в таргет рядом с MirStarLuaSkins.
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <atomic>
#include <mutex>
#include <string>

#include "MirStarBypass.h"
#include "MirStarLuaSkins.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunused-function"

#if !MIRSTAR_BYPASS_FEATURE_ENABLED

bool MirStarBypassEnabled = false;

void        MirStarBypassStart(void) {}
void        MirStarBypassStop(void) {}
void        MirStarBypassTick(void) {}
void        MirStarBypassOnEnabledChanged(void) { MirStarBypassEnabled = false; }
bool        MirStarBypassRun(void) { return false; }
int         MirStarBypassState(void) { return 0; }
const char *MirStarBypassStatusText(void) { return "Bypass Disabled"; }
bool        MirStarBypassGetStats(int *a, int *b, int *c, int *d, int *e, const char **f) {
    if (a) *a = 0; if (b) *b = 0; if (c) *c = 0; if (d) *d = 0; if (e) *e = 0;
    if (f) *f = nullptr;
    return false;
}
int         MirStarBypassFeatureCount(void) { return 0; }
const char *MirStarBypassFeatureId(int) { return ""; }
const char *MirStarBypassFeatureLabel(int) { return ""; }
const char *MirStarBypassFeatureGroup(int) { return ""; }
const char *MirStarBypassFeatureHint(int) { return ""; }
bool        MirStarBypassFeatureDefault(int) { return false; }
bool        MirStarBypassFeatureGet(int) { return false; }
void        MirStarBypassFeatureSet(int, bool) {}
void        MirStarBypassFeaturesLoad(void) {}
void        MirStarBypassFeaturesSave(void) {}
void        MirStarBypassEnableAll(bool) {}
int         MirStarBypassEnabledCount(void) { return 0; }
const char *MirStarBypassFeatureStatus(int) { return "off"; }

#else // MIRSTAR_BYPASS_FEATURE_ENABLED

// ============================================================================
// 1) СПИСОК ФУНКЦИЙ АНТИБАНА
// ============================================================================
// id      — ключ, который понимает Lua-модуль (FEAT.ids[id]);
// group   — вкладка/раздел в меню;
// label   — подпись галочки;
// hint    — подсказка при наведении;
// def     — состояние по умолчанию (ВСЕ выключены).

struct MirStarBypassFeatureDef {
    const char *id;
    const char *group;
    const char *label;
    const char *hint;
    bool        def;
};

static const MirStarBypassFeatureDef kMirStarBypassDefs[] = {
    // ---------------------------- CORE ----------------------------
    {"core.hookRequire",  "CORE", "Hook require / import",
     "Перехватывает загрузку Lua-модулей игры, чтобы патчить их на входе", false},
    {"core.sweepLoaded",  "CORE", "Sweep loaded modules",
     "Проходит по уже загруженным модулям и применяет патчи к ним", false},
    {"core.globalTables", "CORE", "Patch global tables",
     "Подменяет функции в глобальных таблицах (_G)", false},
    {"core.advanced",     "CORE", "Advanced patches",
     "Расширенные патчи: подмена методов и защита от повторного применения", false},
    {"core.crc",          "CORE", "CRC / hash faker",
     "Подменяет контрольные суммы и хеши файлов на нулевые", false},
    {"core.legacyNative", "CORE", "Legacy native patches",
     "Старые нативные патчи (для 4.5 и ниже)", false},

    // -------------------------- ANTICHEAT --------------------------
    {"ac.tss",            "ANTICHEAT", "TssSdk kill",
     "Глушит TssSdk: antiDataQueue, GetAntiData3, PushAntiData3", false},
    {"ac.anosdk",         "ANTICHEAT", "AnoSDK kill",
     "Глушит AnoSDK (репорт безопасности)", false},
    {"ac.manager",        "ANTICHEAT", "AntiCheatManager",
     "Отключает PlayerAntiCheatManager: OnTick, CheckAbnormalStatus, ReportSecurityData", false},
    {"ac.pak",            "ANTICHEAT", "PAK checks bypass",
     "Обходит проверки pak-файлов (подмена хешей и списков)", false},
    {"ac.antiban",        "ANTICHEAT", "Anti-ban layer",
     "Основной слой антибана: чистит флаги и счётчики подозрений", false},
    {"ac.selfheal",       "ANTICHEAT", "Self-heal (re-apply)",
     "Периодически переприменяет патчи, если игра их вернула", false},
    {"ac.watchdog",       "ANTICHEAT", "Anti-ban watchdog",
     "Сторож: следит за состоянием античита и восстанавливает обход", false},
    {"ac.netblocker",     "ANTICHEAT", "Hosts blocker (net)",
     "Блокирует репорт-хосты (тяжёлый, может влиять на сеть)", false},
    {"ac.killGlobals",    "ANTICHEAT", "Kill global flags",
     "Обнуляет глобальные флаги ENABLE_* (осторожно, ломает часть UI)", false},
    {"ac.autodump",       "ANTICHEAT", "Auto dump at start",
     "Складывает дамп AC-модулей на диск при старте", false},
    {"ac.packets",        "ANTICHEAT", "Packet guard (modifier)",
     "Флаг для mod.net_packet: перехват сетевых пакетов", false},
    {"ac.telemetry",      "ANTICHEAT", "Telemetry sinks (modifier)",
     "Флаг для mod.log_blocker: глушит TLog / CrashSight / Bugly", false},

    // --------------------------- MODULES ---------------------------
    {"mod.slua",            "MODULES", "SLUA bypass",
     "Подмена slua-обёрток (isValid, вызовы UObject)", false},
    {"mod.md5",             "MODULES", "MD5 faker",
     "Подменяет MD5-функции на нулевой хеш", false},
    {"mod.skin",            "MODULES", "Skin validator",
     "Обходит проверку валидности скинов на клиенте", false},
    {"mod.log_blocker",     "MODULES", "Log blocker",
     "Глушит логи и отчёты об ошибках", false},
    {"mod.scanner",         "MODULES", "Scanner blocker",
     "Блокирует сканеры памяти и сигнатур", false},
    {"mod.replay",          "MODULES", "Replay / telemetry",
     "Отключает запись реплеев и отправку телеметрии", false},
    {"mod.report_flow",     "MODULES", "Report flow blocker",
     "Режет поток отчётов ReportFlow", false},
    {"mod.player_security", "MODULES", "Player security",
     "Обход PlayerSecurityInfoSubsystem", false},
    {"mod.client_flow",     "MODULES", "Client flow",
     "Обход ClientCircleFlowSubsystem", false},
    {"mod.heartbeat",       "MODULES", "Heartbeat",
     "Обход проверок heartbeat (осторожно: сервер ждёт ответа)", false},
    {"mod.swift_hawk",      "MODULES", "SwiftHawk",
     "Обход SwiftHawk-отчётов", false},
    {"mod.corona",          "MODULES", "CoronaLab",
     "Обход CoronaLabSubsystem", false},
    {"mod.modifier",        "MODULES", "Modifier exception",
     "Обход ModifierExceptionSubsystem", false},
    {"mod.simulate_loc",    "MODULES", "Simulated location",
     "Подмена SimulateCharacterLocation", false},
    {"mod.shoot_verify",    "MODULES", "Shoot verify",
     "Обход ShootVerifySubSystemClient (проверка выстрелов)", false},
    {"mod.net_packet",      "MODULES", "Network packet block",
     "Блокировка пакетов отчётов (см. ac.packets)", false},
    {"mod.ac_hooks",        "MODULES", "Anti-cheat hooks",
     "Ставит хуки на методы античита", false},
    {"mod.anti_report",     "MODULES", "Anti report",
     "Глушит систему репортов", false},
    {"mod.gameplay",        "MODULES", "Gameplay bypass",
     "Игровые обходы (урон, зона, радиация)", false},
    {"mod.kill_all",        "MODULES", "Kill all subsystems",
     "Гасит все найденные security-подсистемы разом", false},
    {"mod.final",           "MODULES", "Final protection",
     "Финальная защита: флаги ENABLE_* и блокировка опасных require", false},

    // ---------------------------- EXTRA ----------------------------
    {"extra.verbose",       "EXTRA", "Verbose log",
     "Подробный лог в консоль (для отладки)", false},
};

static const int kMirStarBypassDefCount =
    (int)(sizeof(kMirStarBypassDefs) / sizeof(kMirStarBypassDefs[0]));

static const char *kMirStarBypassPrefsKey       = "HMOODLuaBypass";
static const char *kMirStarBypassFeaturesKey    = "HMOODLuaBypassFeatures";

// ============================================================================
// 2) СОСТОЯНИЕ
// ============================================================================
bool MirStarBypassEnabled = false;

static bool          g_bypassFeatOn[kMirStarBypassDefCount] = {false};
static char          g_bypassFeatStatus[kMirStarBypassDefCount][96];
static std::mutex    g_bypassFeatMutex;
static std::atomic<bool> g_bypassPrefsLoaded{false};

// 0 = ещё не запускали, 1 = применён, 2 = ошибка, 3 = Lua ещё не готова
static std::atomic<int>  g_bypassState{0};
static std::atomic<bool> g_bypassInFlight{false};
static std::atomic<int>  g_bypassGen{0};
static dispatch_source_t g_bypassTimer = NULL;

static const char  *g_bypassSrc = nullptr;
static size_t       g_bypassTotal = 0;
static size_t       g_bypassOff = 0;
static int          g_bypassStall = 0;

static const size_t kMirStarBypassChunkBytes = 4000;
static const size_t kMirStarBypassMaxCmd = 12000;

// ---- статистика последнего прогона ----
namespace {
struct MirStarBypassStats {
    int  applied = 0;
    int  failed = 0;
    int  modules = 0;
    int  tables = 0;
    int  runs = 0;
    int  featOn = 0;
    int  featTotal = 0;
    bool parsed = false;
    char firstError[160] = {0};
};
}
static MirStarBypassStats g_bypassStats;
static std::mutex         g_bypassStatsLock;

static const char kMirStarBypassLua[] = R"MSBYPASS(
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

CFG.version              = cfgGet("version", "3.1")
CFG.build                = cfgGet("build", "12-17 BYPASS-V1")

-- ============================================================================
-- 1.1) ФИЧИ АНТИБАНА (таблица FEAT)
-- ============================================================================
-- Меню кладёт в _G.MirStarBypassFeatures таблицу id -> true/false ПЕРЕД
-- загрузкой модуля. По умолчанию ВСЁ ВЫКЛЮЧЕНО: пока пользователь не включит
-- галочку, модуль не трогает ни один игровой объект. Каждая строка списка в
-- меню — отдельная функция, включается/выключается независимо.
local FEAT = {
    ids    = type(_G.MirStarBypassFeatures) == "table" and _G.MirStarBypassFeatures or {},
    status = {},
}
_G.MirStarBypassFeatures        = FEAT.ids
_G.MirStarBypassFeatureStatus   = FEAT.status

function FEAT.on(id) return FEAT.ids[id] == true end
function FEAT.countOn()
    local n = 0
    for _, v in pairs(FEAT.ids) do if v == true then n = n + 1 end end
    return n
end
function FEAT.countAll()
    local n = 0
    for _ in pairs(FEAT.ids) do n = n + 1 end
    return n
end

CFG.killAntiCheat        = FEAT.on("ac.manager")     -- весь античит
CFG.killPakChecks        = FEAT.on("ac.pak")         -- проверки pak-файлов
CFG.antiBan              = FEAT.on("ac.antiban")     -- антибан-слой
CFG.blockPackets         = FEAT.on("ac.packets")     -- гасить пакеты отчётов
CFG.killTelemetry        = FEAT.on("ac.telemetry")   -- TLog/CrashSight/Bugly...
CFG.selfHeal             = FEAT.on("ac.selfheal")    -- переприменение
CFG.selfHealInterval     = cfgGet("selfHealInterval", 45)    -- сек
CFG.netBlocker           = FEAT.on("ac.netblocker")  -- тяжёлый блокер хостов
CFG.killGlobals          = FEAT.on("ac.killGlobals") -- резать глобалы (опасно)
CFG.nativeHooks          = FEAT.on("ac.nativeHooks") -- memcpy/strstr и т.п.
CFG.autoDump             = FEAT.on("ac.autodump")    -- авто-дамп Lua при старте
CFG.verbose              = FEAT.on("extra.verbose")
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
    FEAT.status[name] = ok and "ok" or ("fail: " .. tostring(err))
    if CFG.verbose and not ok then log("stage failed", name, err) end
    return ok
end

-- Запускает фичу ТОЛЬКО если её включили в меню.
-- Выключенная фича вообще не вызывает код — просто помечается "off".
function FEAT.run(id, fn, ...)
    if not FEAT.on(id) then
        FEAT.status[id] = "off"
        return false
    end
    local ok, err = pcall(fn, ...)
    note(id, ok, err)
    FEAT.status[id] = ok and "ok" or ("fail: " .. tostring(err))
    if CFG.verbose and not ok then log("feature failed", id, err) end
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

-- Каждая инициализация — отдельная галочка в меню.
-- Порядок сохранён исходный: часть патчей опирается на предыдущие.
local function ApplyNewBypasses()
  local list = {
    {"mod.slua",            InitializeSLUABypass},
    {"mod.md5",             InitializeMD5Bypass},
    {"mod.skin",            InitializeSkinBypass},
    {"mod.log_blocker",     InitializeLogBlocker},
    {"mod.scanner",         InitializeScannerBlocker},
    {"mod.replay",          InitializeReplayTelemetryBlocker},
    {"mod.report_flow",     InitializeReportFlowBlocker},
    {"mod.player_security", InitializePlayerSecurityBypass},
    {"mod.client_flow",     InitializeClientFlowBypass},
    {"mod.heartbeat",       InitializeHeartbeatBypass},
    {"mod.swift_hawk",      InitializeSwiftHawkBypass},
    {"mod.corona",          InitializeCoronaLabBypass},
    {"mod.modifier",        InitializeModifierExceptionBypass},
    {"mod.simulate_loc",    InitializeSimulateCharacterLocationBypass},
    {"mod.shoot_verify",    InitializeShootVerificationBypass},
    {"mod.net_packet",      InitializeNetworkPacketBlock},
    {"mod.ac_hooks",        InitializeAntiCheatHooks},
    {"mod.anti_report",     InitializeAntiReport},
    {"mod.gameplay",        InitializeGameplayBypass},
    {"mod.kill_all",        InitializeKillAllSubsystems},
    {"mod.final",           InitializeFinalProtection},
  }
  local n = 0
  for i = 1, #list do
    local entry = list[i]
    if FEAT.on(entry[1]) then
      if FEAT.run(entry[1], entry[2]) then n = n + 1 end
    else
      FEAT.status[entry[1]] = "off"
    end
  end
  return n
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

-- --- 4.3 Гашение флагов игрока ---------------------------------------------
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

-- --- 4.7 Анти-детект отладки / эмулятора / хуков ---------------------------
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
-- АКТИВАЦИЯ
-- ============================================================================
-- Порядок важен: сначала хуки (чтобы ловить всё, что грузится дальше), потом
-- точечные патчи, потом pak/antiban, потом сторож.
-- Каждая строка — отдельная галочка в меню; выключенные просто пропускаются.
FEAT.run("core.hookRequire",  function() return type(require) == "function" end)
FEAT.run("core.sweepLoaded",  function() return sweepLoaded(true) end)
FEAT.run("core.globalTables", applyTableTargets)
FEAT.run("ac.tss",            TssSdkBypass)
FEAT.run("ac.anosdk",         AnoSDKBypass)
FEAT.run("ac.manager",        EnhancedAntiCheatBypass)
ApplyNewBypasses()
FEAT.run("core.advanced",     applyAdvancedPatches)
FEAT.run("core.crc",          applyFullCRCFaker)
FEAT.run("ac.pak",            applyPakBypass)
FEAT.run("ac.antiban",        applyAntiBan)
FEAT.run("core.legacyNative", applyLegacyNative)
FEAT.run("ac.selfheal",       installSelfHeal)
FEAT.run("ac.watchdog",       installAntiBanWatchdog)

-- Флаги-модификаторы своей стадии не имеют (они включаются внутри модулей
-- mod.net_packet / mod.log_blocker / ac.autodump): отмечаем их по факту.
FEAT.status["ac.packets"]    = FEAT.on("ac.packets")    and "ok" or "off"
FEAT.status["ac.telemetry"]  = FEAT.on("ac.telemetry")  and "ok" or "off"
FEAT.status["ac.autodump"]   = FEAT.on("ac.autodump")   and "ok" or "off"
FEAT.status["extra.verbose"] = FEAT.on("extra.verbose") and "ok" or "off"

-- AC-дамп при старте — только по флагу (пишет мегабайты на диск)
if CFG.autoDump == true then
    stage("ac.autodump", acActivate)
    if _G.mirstar_lua_dump then
        stage("core.luaDump", function() return _G.mirstar_lua_dump() end)
    end
end

FEAT.run("ac.netblocker",  applyNetworkBlocker)
FEAT.run("ac.killGlobals", killGlobalFunctions)

-- ============================================================================
-- ОТЧЁТ + ФАЙЛ СТАТУСА
-- ============================================================================
local summary = string.format(
    "applied=%d failed=%d modules=%d tables=%d pak=%d antiban=%d runs=%d features=%d/%d",
    S.applied, S.failed, S.modules, S.global_tables, S.pak, S.antiban, S.runs,
    FEAT.countOn(), FEAT.countAll())

if type(print) == "function" then
    pcall(print, "[MirStar] bypass v" .. tostring(CFG.version) .. " " .. summary)
end

local statusPath = _G.__MIRSTAR_BYPASS_STATUS_PATH
if type(statusPath) == "string" and statusPath ~= ""
   and type(io) == "table" and type(io.open) == "function" then
    pcall(function()
        local f = io.open(statusPath, "w")
        if not f then return end
        f:write("v4|", tostring(S.applied), "|", tostring(S.failed), "|",
                tostring(S.modules), "|", tostring(S.global_tables), "|", tostring(S.runs), "|",
                tostring(S.pak), "|", tostring(S.antiban), "|",
                tostring(FEAT.countOn()), "|", tostring(FEAT.countAll()), "\n")
        -- Построчный статус каждой фичи: feat|<id>|<ok|fail: ...|off>
        -- Меню читает его и показывает результат напротив галочки.
        local ids = {}
        for id in pairs(FEAT.ids) do ids[#ids + 1] = tostring(id) end
        table.sort(ids)
        for i = 1, #ids do
            local id = ids[i]
            local st = tostring(FEAT.status[id] or "pending")
            st = st:gsub("[\r\n]+", " ")
            f:write("feat|", id, "|", st, "\n")
        end
        local limit = #S.errors
        if limit > 8 then limit = 8 end
        for i = 1, limit do
            local line = tostring(S.errors[i]):gsub("[\r\n]+", " ")
            f:write("err|", line, "\n")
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
    local ok, err = pcall(function()
        FEAT.run("core.sweepLoaded",  function() return sweepLoaded(true) end)
        FEAT.run("core.globalTables", applyTableTargets)
        FEAT.run("ac.tss",            TssSdkBypass)
        FEAT.run("ac.anosdk",         AnoSDKBypass)
        FEAT.run("ac.manager",        EnhancedAntiCheatBypass)
        ApplyNewBypasses()
        FEAT.run("core.advanced",     applyAdvancedPatches)
        FEAT.run("core.crc",          applyFullCRCFaker)
        FEAT.run("ac.pak",            applyPakBypass)
        FEAT.run("ac.antiban",        applyAntiBan)
    end)
    return ok, err
end

-- Отчёт по фичам для меню/консоли: "id=on(ok)" построчно.
function _G.MirStarBypassFeatureReport()
    local out = {}
    for id, v in pairs(FEAT.ids) do
        out[#out + 1] = string.format("%s=%s(%s)", tostring(id),
            v == true and "on" or "off", tostring(FEAT.status[id] or "pending"))
    end
    table.sort(out)
    return table.concat(out, "\n")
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

)MSBYPASS";

// ============================================================================
// 5) ОТЧЁТ (файл, который пишет Lua-модуль)
// ============================================================================
static NSString *MirStarBypassStatusPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@".mirstar_bypass_status.txt"];
}

static void MirStarBypassLoadStats(void) {
    MirStarBypassStats snap;
    NSMutableDictionary<NSString *, NSString *> *featStates = [NSMutableDictionary dictionary];

    NSString *path = MirStarBypassStatusPath();
    NSString *raw = path ? [NSString stringWithContentsOfFile:path
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil]
                         : nil;
    if (raw.length > 0) {
        NSArray<NSString *> *lines =
            [raw componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        bool headerDone = false;
        for (NSString *rawLine in lines) {
            NSString *ln = [rawLine stringByTrimmingCharactersInSet:
                                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (ln.length == 0) continue;
            if (!headerDone) {
                headerDone = true;
                NSArray<NSString *> *f = [ln componentsSeparatedByString:@"|"];
                if (f.count >= 6 && [f[0] hasPrefix:@"v"]) {
                    snap.applied = f[1].intValue;
                    snap.failed  = f[2].intValue;
                    snap.modules = f[3].intValue;
                    snap.tables  = f[4].intValue;
                    snap.runs    = f[5].intValue;
                    if (f.count >= 10) {
                        snap.featOn    = f[8].intValue;
                        snap.featTotal = f[9].intValue;
                    }
                    snap.parsed = true;
                }
                continue;
            }
            if ([ln hasPrefix:@"feat|"]) {
                NSArray<NSString *> *f = [ln componentsSeparatedByString:@"|"];
                if (f.count >= 3) featStates[f[1]] = f[2];
                continue;
            }
            if ([ln hasPrefix:@"err|"]) {
                if (snap.firstError[0] == 0) {
                    strncpy(snap.firstError, (ln.UTF8String ?: "") , sizeof(snap.firstError) - 1);
                }
            }
        }
    }

    {
        std::lock_guard<std::mutex> lock(g_bypassStatsLock);
        g_bypassStats = snap;
    }
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) {
            NSString *st = featStates[@(kMirStarBypassDefs[i].id)];
            strncpy(g_bypassFeatStatus[i], st ? st.UTF8String : "pending",
                    sizeof(g_bypassFeatStatus[i]) - 1);
        }
    }
}

// ============================================================================
// 6) ИНЖЕКТОР (кусками по 4 КБ, поверх общего Lua-моста)
// ============================================================================
static const char kMirStarBypassLoadChunk[] =
    "pcall(function()\n"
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

static void MirStarBypassPump(int gen);
static void MirStarBypassStopTimer(void);

static void MirStarBypassLater(int gen, NSTimeInterval delay, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (gen != g_bypassGen.load(std::memory_order_acquire)) return;
        block();
    });
}

static size_t MirStarBypassTake(size_t off, size_t total) {
    const size_t remaining = total - off;
    size_t take = remaining > kMirStarBypassChunkBytes ? kMirStarBypassChunkBytes : remaining;
    if (off + take >= total) return take;
    while (take > 0 && g_bypassSrc[off + take - 1] != '\n') take--;
    if (take == 0) take = remaining > kMirStarBypassChunkBytes ? kMirStarBypassChunkBytes : remaining;
    return take;
}

static std::string MirStarBypassEscape(const char *data, size_t len) {
    std::string out;
    out.reserve(len + 32);
    out.push_back('"');
    for (size_t i = 0; i < len; i++) {
        const char c = data[i];
        switch (c) {
            case '\\': out += "\\\\"; break;
            case '"':  out += "\\\""; break;
            case '\n': out += "\\n";  break;
            case '\r': out += "\\r";  break;
            case '\t': out += "\\t";  break;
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

static void MirStarBypassFail(void) {
    g_bypassState.store(2, std::memory_order_release);
    g_bypassInFlight.store(false, std::memory_order_release);
    MirStarLuaBridgeRun("pcall(function() _G.__MirStarBypassBuf=nil end)\n");
}

static void MirStarBypassPump(int gen) {
    if (gen != g_bypassGen.load(std::memory_order_acquire)) return;
    if (!g_bypassSrc || g_bypassTotal == 0 || g_bypassOff >= g_bypassTotal) return;

    size_t take = MirStarBypassTake(g_bypassOff, g_bypassTotal);
    if (take == 0) {
        MirStarBypassFail();
        return;
    }

    std::string cmd;
    for (;;) {
        const std::string escaped = MirStarBypassEscape(g_bypassSrc + g_bypassOff, take);
        cmd = "pcall(function() _G.__MirStarBypassBuf=(_G.__MirStarBypassBuf or '').." +
              escaped + " end)\n";
        if (cmd.size() <= kMirStarBypassMaxCmd || take <= 32) break;
        take /= 2;
    }

    const bool isLast = (g_bypassOff + take >= g_bypassTotal);
    if (!MirStarLuaBridgeRun(cmd.c_str())) {
        // Игровой поток занят — повторяем этот же кусок, офсет не двигаем.
        if (++g_bypassStall > 40) {
            g_bypassStall = 0;
            MirStarBypassFail();
            return;
        }
        MirStarBypassLater(gen, 0.25, ^{ MirStarBypassPump(gen); });
        return;
    }
    g_bypassStall = 0;
    g_bypassOff += take;

    if (!isLast) {
        MirStarBypassLater(gen, 0.05, ^{ MirStarBypassPump(gen); });
        return;
    }

    if (!MirStarLuaBridgeRun(kMirStarBypassLoadChunk)) {
        MirStarBypassFail();
        return;
    }

    g_bypassState.store(1, std::memory_order_release);
    g_bypassInFlight.store(false, std::memory_order_release);
    MirStarBypassStopTimer();   // прогон закончен — heartbeat больше не нужен
    MirStarBypassLater(gen, 1.5, ^{
        MirStarBypassLoadStats();
        int applied = 0, failed = 0, modules = 0, tables = 0, runs = 0;
        const bool have = MirStarBypassGetStats(&applied, &failed, &modules, &tables, &runs, nullptr);
        NSLog(@"[MirStarBypass] run done (stats=%d applied=%d failed=%d modules=%d)",
              have ? 1 : 0, applied, failed, modules);
    });
}

// Собирает Lua-таблицу фич, чтобы модуль знал, что включать.
static std::string MirStarBypassFeaturesLua(void) {
    std::string s = "pcall(function() _G.MirStarBypassFeatures={";
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) {
            if (i) s += ",";
            s += "[\"";
            s += kMirStarBypassDefs[i].id;
            s += "\"]=";
            s += g_bypassFeatOn[i] ? "true" : "false";
        }
    }
    s += "} end)\n";
    return s;
}

// Готовит Lua-сторону: путь отчёта, таблица фич и снятие одноразовых guard'ов
// (_BYPASS_LOADED и «протухший» флаг параллельного прогона) — иначе второй
// прогон молча выходил бы по return.
static void MirStarBypassPrimeEnv(void) {
    NSString *statusPath = MirStarBypassStatusPath();
    [[NSFileManager defaultManager] removeItemAtPath:statusPath error:nil];
    {
        std::lock_guard<std::mutex> lock(g_bypassStatsLock);
        g_bypassStats = MirStarBypassStats();
    }
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) {
            strncpy(g_bypassFeatStatus[i], "pending", sizeof(g_bypassFeatStatus[i]) - 1);
        }
    }
    const char *pathUtf = statusPath.UTF8String ?: "";
    std::string pre = "pcall(function() _G.__MIRSTAR_BYPASS_STATUS_PATH=" +
                      MirStarBypassEscape(pathUtf, strlen(pathUtf)) +
                      " _G._BYPASS_LOADED=nil _G.__MIRSTAR_BYPASS_RUNNING=nil"
                      " _G.__MirStarBypassBuf='' _G.__MIRSTAR_BYPASS_LOAD_ERR=nil end)\n";
    MirStarLuaBridgeRun(pre.c_str());
    MirStarLuaBridgeRun(MirStarBypassFeaturesLua().c_str());
}

static bool MirStarBypassLaunch(bool force) {
    if (!MirStarBypassEnabled) return false;
    if (!force && g_bypassState.load(std::memory_order_acquire) == 1) return true;
    if (g_bypassInFlight.exchange(true, std::memory_order_acq_rel)) return true;
    if (!MirStarLuaBridgeRuntimeReady()) {
        g_bypassInFlight.store(false, std::memory_order_release);
        g_bypassState.store(3, std::memory_order_release);
        return false;
    }

    (void)MirStarLuaBridgePrewarm();
    MirStarBypassPrimeEnv();

    g_bypassSrc = kMirStarBypassLua;
    g_bypassTotal = strlen(kMirStarBypassLua);
    g_bypassOff = 0;
    g_bypassStall = 0;
    g_bypassState.store(0, std::memory_order_release);

    const int gen = g_bypassGen.fetch_add(1, std::memory_order_acq_rel) + 1;
    MirStarBypassLater(gen, 0.05, ^{ MirStarBypassPump(gen); });
    NSLog(@"[MirStarBypass] queued (%zu bytes, %d chunks)",
          g_bypassTotal,
          (int)((g_bypassTotal + kMirStarBypassChunkBytes - 1) / kMirStarBypassChunkBytes));
    return true;
}

static void MirStarBypassTimerHandler(void) {
    MirStarBypassTick();
}

static void MirStarBypassEnsureTimer(void) {
    if (g_bypassTimer) return;
    g_bypassTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                           dispatch_get_main_queue());
    if (!g_bypassTimer) return;
    dispatch_source_set_timer(g_bypassTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                              (uint64_t)(1.5 * NSEC_PER_SEC),
                              (uint64_t)(200 * NSEC_PER_MSEC));
    dispatch_source_set_event_handler(g_bypassTimer, ^{
        MirStarBypassTimerHandler();
    });
    dispatch_resume(g_bypassTimer);
}

static void MirStarBypassStopTimer(void) {
    if (!g_bypassTimer) return;
    dispatch_source_cancel(g_bypassTimer);
    g_bypassTimer = NULL;
}

// ============================================================================
// 7) ПУБЛИЧНЫЙ API
// ============================================================================
void MirStarBypassTick(void) {
    if (!MirStarBypassEnabled) return;
    if (g_bypassState.load(std::memory_order_acquire) == 1) return;
    if (g_bypassInFlight.load(std::memory_order_acquire)) return;
    if (!MirStarLuaBridgeRuntimeReady()) {
        g_bypassState.store(3, std::memory_order_release);
        return;
    }
    (void)MirStarBypassLaunch(false);
}

void MirStarBypassStart(void) {
    if (!MirStarBypassEnabled) return;
    (void)MirStarLuaBridgePrewarm();
    MirStarBypassEnsureTimer();
    if (MirStarLuaBridgeRuntimeReady()) {
        (void)MirStarBypassLaunch(false);
    }
}

void MirStarBypassStop(void) {
    g_bypassGen.fetch_add(1, std::memory_order_acq_rel);   // отменяем очередь
    g_bypassInFlight.store(false, std::memory_order_release);
    g_bypassOff = 0;
    g_bypassTotal = 0;
    g_bypassStall = 0;
    MirStarBypassStopTimer();
    g_bypassState.store(0, std::memory_order_release);
}

void MirStarBypassOnEnabledChanged(void) {
    MirStarBypassFeaturesSave();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (MirStarBypassEnabled) {
            g_bypassState.store(0, std::memory_order_release);
            MirStarBypassStart();
        } else {
            MirStarBypassStop();
        }
    });
}

bool MirStarBypassRun(void) {
    if (pthread_main_np() == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            (void)MirStarBypassRun();
        });
        return true;
    }
    MirStarBypassFeaturesLoad();
    if (!MirStarLuaBridgeRuntimeReady()) {
        g_bypassState.store(3, std::memory_order_release);
        NSLog(@"[MirStarBypass] run skipped: Lua runtime not ready");
        return false;
    }
    return MirStarBypassLaunch(true);
}

int MirStarBypassState(void) {
    return g_bypassState.load(std::memory_order_acquire);
}

bool MirStarBypassGetStats(int *outApplied, int *outFailed, int *outModules,
                           int *outTables, int *outRuns, const char **outFirstError) {
    // Кнопка спрашивает статистику каждый кадр, а модуль пишет отчёт с задержкой.
    static CFAbsoluteTime s_lastCheck = 0.0;
    static NSTimeInterval  s_lastMTime = 0.0;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - s_lastCheck > 0.5) {
        s_lastCheck = now;
        NSString *path = MirStarBypassStatusPath();
        NSDictionary *attrs = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path
                                                                                      error:nil]
                                   : nil;
        NSDate *mdate = attrs ? attrs[NSFileModificationDate] : nil;
        const NSTimeInterval mt = mdate ? mdate.timeIntervalSince1970 : 0.0;
        if (mt != s_lastMTime) {
            s_lastMTime = mt;
            MirStarBypassLoadStats();
        }
    }
    std::lock_guard<std::mutex> lock(g_bypassStatsLock);
    if (outApplied)    *outApplied    = g_bypassStats.applied;
    if (outFailed)     *outFailed     = g_bypassStats.failed;
    if (outModules)    *outModules    = g_bypassStats.modules;
    if (outTables)     *outTables     = g_bypassStats.tables;
    if (outRuns)       *outRuns       = g_bypassStats.runs;
    if (outFirstError) *outFirstError = g_bypassStats.firstError[0] ? g_bypassStats.firstError
                                                                    : nullptr;
    return g_bypassStats.parsed;
}

const char *MirStarBypassStatusText(void) {
    static char status[192];
    const int state = g_bypassState.load(std::memory_order_acquire);
    int on = MirStarBypassEnabledCount();
    int applied = 0, failed = 0, modules = 0, tables = 0, runs = 0;
    const bool have = MirStarBypassGetStats(&applied, &failed, &modules, &tables, &runs, nullptr);

    if (!MirStarBypassEnabled) {
        snprintf(status, sizeof(status), "BYPASS: OFF  (%d/%d)", on, kMirStarBypassDefCount);
        return status;
    }
    if (state == 3) {
        snprintf(status, sizeof(status), "BYPASS: WAIT LUA  (%d ON)", on);
        return status;
    }
    if (state == 2) {
        snprintf(status, sizeof(status), "BYPASS: FAILED  (%d ON)", on);
        return status;
    }
    if (state == 1) {
        if (have && failed > 0)
            snprintf(status, sizeof(status), "BYPASS: %d PATCHES · %d FAIL", applied, failed);
        else if (have && applied > 0)
            snprintf(status, sizeof(status), "BYPASS: %d PATCHES  (%d ON)", applied, on);
        else
            snprintf(status, sizeof(status), "BYPASS: ON  (%d ON, 0 PATCH)", on);
        return status;
    }
    snprintf(status, sizeof(status), "BYPASS: LOADING  (%d ON)", on);
    return status;
}

// ---------------------------- фичи ------------------------------------------
int MirStarBypassFeatureCount(void) { return kMirStarBypassDefCount; }

const char *MirStarBypassFeatureId(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return "";
    return kMirStarBypassDefs[index].id;
}
const char *MirStarBypassFeatureLabel(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return "";
    return kMirStarBypassDefs[index].label;
}
const char *MirStarBypassFeatureGroup(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return "";
    return kMirStarBypassDefs[index].group;
}
const char *MirStarBypassFeatureHint(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return "";
    return kMirStarBypassDefs[index].hint;
}
bool MirStarBypassFeatureDefault(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return false;
    return kMirStarBypassDefs[index].def;
}
bool MirStarBypassFeatureGet(int index) {
    if (index < 0 || index >= kMirStarBypassDefCount) return false;
    std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
    return g_bypassFeatOn[index];
}
void MirStarBypassFeatureSet(int index, bool value) {
    if (index < 0 || index >= kMirStarBypassDefCount) return;
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        g_bypassFeatOn[index] = value;
    }
    MirStarBypassFeaturesSave();
    // Включение применяем сразу (перегоняем модуль с новым набором галочек).
    // Выключение применится при следующем запуске игры: уже наложенные патчи
    // из памяти не откатить.
    if (value && MirStarBypassEnabled) {
        g_bypassState.store(0, std::memory_order_release);
        dispatch_async(dispatch_get_main_queue(), ^{
            (void)MirStarBypassRun();
        });
    }
}

int MirStarBypassEnabledCount(void) {
    std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
    int n = 0;
    for (int i = 0; i < kMirStarBypassDefCount; i++) if (g_bypassFeatOn[i]) n++;
    return n;
}

void MirStarBypassEnableAll(bool enabled) {
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) g_bypassFeatOn[i] = enabled;
    }
    MirStarBypassFeaturesSave();
    if (enabled && MirStarBypassEnabled) {
        g_bypassState.store(0, std::memory_order_release);
        dispatch_async(dispatch_get_main_queue(), ^{
            (void)MirStarBypassRun();
        });
    }
}

const char *MirStarBypassFeatureStatus(int index) {
    static const char *kPending = "pending";
    if (index < 0 || index >= kMirStarBypassDefCount) return kPending;
    std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
    return g_bypassFeatStatus[index][0] ? g_bypassFeatStatus[index] : kPending;
}

// ---------------------------- настройки -------------------------------------
void MirStarBypassFeaturesLoad(void) {
    if (g_bypassPrefsLoaded.exchange(true, std::memory_order_acq_rel)) return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    NSNumber *stored = [defaults objectForKey:@(kMirStarBypassPrefsKey)];
    if ([stored isKindOfClass:[NSNumber class]]) {
        MirStarBypassEnabled = stored.boolValue;
    }

    NSDictionary *feats = [defaults objectForKey:@(kMirStarBypassFeaturesKey)];
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) {
            g_bypassFeatOn[i] = kMirStarBypassDefs[i].def;
        }
        if ([feats isKindOfClass:[NSDictionary class]]) {
            for (int i = 0; i < kMirStarBypassDefCount; i++) {
                id v = feats[@(kMirStarBypassDefs[i].id)];
                if ([v isKindOfClass:[NSNumber class]]) g_bypassFeatOn[i] = [v boolValue];
            }
        }
    }
}

void MirStarBypassFeaturesSave(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *feats = [NSMutableDictionary dictionary];
    {
        std::lock_guard<std::mutex> lock(g_bypassFeatMutex);
        for (int i = 0; i < kMirStarBypassDefCount; i++) {
            feats[@(kMirStarBypassDefs[i].id)] = @(g_bypassFeatOn[i]);
        }
    }
    [defaults setObject:feats forKey:@(kMirStarBypassFeaturesKey)];
    [defaults setBool:MirStarBypassEnabled forKey:@(kMirStarBypassPrefsKey)];
    [defaults synchronize];
}

// ============================================================================
// 8) АВТОСТАРТ (после перезапуска игры состояние восстанавливается из префов)
// ============================================================================
__attribute__((constructor)) static void MirStarBypassAutoStart(void) {
    MirStarBypassFeaturesLoad();
    MirStarBypassLoadStats();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (MirStarBypassEnabled) {
            MirStarBypassStart();
        }
    });
}

#endif // MIRSTAR_BYPASS_FEATURE_ENABLED

#pragma clang diagnostic pop
