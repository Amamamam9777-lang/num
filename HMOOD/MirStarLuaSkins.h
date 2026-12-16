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

// Ручной запуск anti-cheat bypass (кнопка в Memory).
// Возвращает true, если чанк был отдан в Lua-машину игры.
bool MirStarLuaSkinsRunBypass(void);
// 0 = ещё не запускали, 1 = применён, 2 = ошибка запуска, 3 = Lua ещё не готов
int  MirStarLuaSkinsBypassState(void);
// Итог последнего прогона bypass (читается из отчёта Lua-модуля).
// Возвращает true, если отчёт удалось разобрать.
bool MirStarLuaSkinsGetBypassStats(int *outApplied, int *outFailed, int *outModules,
                                   int *outTables, int *outRuns, const char **outFirstError);
void MirStarLuaSkinsGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10);

// ---------------------------------------------------------------------------
// LUA BYPASS: реестр функций bypass (кнопка в Memory -> отдельное окно).
// Каждый блок модуля (ядро, инициализаторы, pak, антибан, точечные патчи
// модулей) — отдельный юнит: его можно найти поиском, включить/выключить
// по одному и увидеть состояние (ok / wait / fail + текст ошибки).
// ---------------------------------------------------------------------------
// Сколько функций в списке (0 = модуль ещё не отдал список).
int  MirStarLuaSkinsBypassUnitCount(void);
// Строка списка, поля через TAB: id, group, title, on, state, applied, err.
bool MirStarLuaSkinsBypassUnitRowAt(int idx, char *out, int cap);
// Монотонный номер версии списка — меню по нему понимает, что пора перечитать.
int  MirStarLuaSkinsBypassUnitsRevision(void);
bool MirStarLuaSkinsBypassSetUnit(const char *unitId, bool on);
bool MirStarLuaSkinsBypassRunUnit(const char *unitId);
bool MirStarLuaSkinsBypassSetAllUnits(bool on);
bool MirStarLuaSkinsBypassRunAllUnits(void);
bool MirStarLuaSkinsBypassRescan(void);
// Если модуль ещё не отдал список — запускает инжект bypass в Lua.
bool MirStarLuaSkinsBypassEnsureReady(void);
// Журнал ошибок Lua: последние строки (функция + текст ошибки).
int  MirStarLuaSkinsBypassErrorLog(char *out, int cap);
void MirStarLuaSkinsBypassClearErrorLog(void);

#ifdef __cplusplus
}
#endif
