#pragma once

// ============================================================================
// MirStarLuaSkins.h — Standalone Universal Drop-In Edition (V5)
// ============================================================================
// Zero external dependencies (does NOT even require SDK.hpp!).
// Just add MirStarLuaSkins.mm to your Makefile / Xcode target:
//   - Auto-starts on dylib load via constructor + background maintenance timer.
//   - Works on ALL regions (Global, VNG, Korea, Taiwan) & versions (4.7 / 4.8+).
//   - Optional ImGui controls & status text declared below.
// ============================================================================

#include <stdbool.h>
#include <stdint.h>

#ifndef MIRSTAR_SKINS_FEATURE_ENABLED
#define MIRSTAR_SKINS_FEATURE_ENABLED 1
#endif

// Optional runtime toggles (defined as weak symbols in MirStarLuaSkins.mm,
// enabled by default — override or bind directly to ImGui checkboxes).
extern bool LuaSkinsEnabled;
extern bool LuaSkinsLobbyCosmetics;
extern bool LuaSkinsKillCounter;
extern bool LuaSkinsBanClub;
extern bool LuaSkinsKillMsg;
extern bool LuaSkinsDeadBox;
extern bool LuaSkinsAutoDiscover;
extern int  LuaSkinsPlayerLevel;
extern int  LuaSkinsCollectLevel;
extern int  LuaSkinsCollectScore;

#ifdef __cplusplus
extern "C" {
#endif

void MirStarLuaSkinsStart(void);
void MirStarLuaSkinsTick(void);
void MirStarLuaSkinsForceInject(void);
void MirStarLuaSkinsRefreshNow(void);
void MirStarLuaSkinsSyncSettings(void);
void MirStarLuaSkinsOnEnabledChanged(void);
void MirStarLuaSkinsSetFrameBusy(bool busy);
void MirStarLuaSkinsSetInMatch(bool inMatch);
const char *MirStarLuaSkinsStatusText(void);

#define MIRSTAR_BYPASS_API 1

// Ручной запуск anti-cheat bypass (кнопка в Memory).
// Возвращает true, если чанк был отдан в Lua-машину игры.
bool MirStarLuaSkinsRunBypass(void);
// 0 = ещё не запускали, 1 = применён, 2 = ошибка запуска, 3 = Lua ещё не готов
int  MirStarLuaSkinsBypassState(void);
// Итог последнего прогона bypass (читается из отчёта Lua-модуля).
// Возвращает true, если отчёт удалось разобрать.
bool MirStarLuaSkinsGetBypassStats(int *outApplied, int *outFailed, int *outModules,
                                   int *outTables, int *outRuns, const char **outFirstError);

// AC-дампер (логгер античита): ищет модули/функции античита по токенам
// (tss, anosdk, corona, shootverify, bullettss, tssmanager, higgs, hawkeye,
// anticheat, security, integrity, ...) и пишет полный отчёт в файл.
// Ручной прогон — кнопка AC DUMP в Memory.
bool MirStarLuaSkinsRunACDump(void);
// Счётчики последнего прогона дампера: модулей античита найдено, функций
// разобрано, путь к файлу отчёта. Возвращает true, если отчёт разобран.
bool MirStarLuaSkinsGetACDumpStats(int *outModules, int *outFuncs, const char **outPath);

// Полный дамп Lua: выгружает ВЕСЬ код игры (все модули и функции, а не только
// античит) в Documents/MirStar_LuaDump. bytecode=true дополнительно пишет
// .luac каждой функции (для unluac). Ручной запуск — кнопка FULL LUA DUMP.
bool MirStarLuaSkinsRunLuaDump(bool bytecode);
bool MirStarLuaSkinsStopLuaDump(void);
// state: 0 = не запускали, 1 = идёт, 2 = готово, 3 = ошибка/остановлено.
// walked/total — прогресс в модулях, outDir — куда сложены файлы.
bool MirStarLuaSkinsGetLuaDumpStats(int *outModules, int *outFuncs, int *outState,
                                    int *outWalked, int *outTotal, const char **outDir);
void MirStarLuaSkinsGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10);

#ifdef __cplusplus
}
#endif
