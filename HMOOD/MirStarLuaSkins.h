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

void MirStarLuaSkinsGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                                 uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10);

// ---------------------------------------------------------------------------
// Shared Lua VM bridge — используется отдельным модулем MirStarBypass.mm.
// ---------------------------------------------------------------------------
// Это ТОЛЬКО доступ к Lua-машине игры (резолв luaL_loadbufferx / pcall /
// setTop и запуск чанка на игровом потоке). От тумблера LuaSkins RISKBAN
// мост не зависит: bypass работает и при выключенных скинах.
//
// Все вызовы — с главного потока (или через dispatch_async на main).
bool MirStarLuaBridgePrewarm(void);       // прогреть резолверы (можно из фона)
bool MirStarLuaBridgeRuntimeReady(void);  // Lua-машина игры уже доступна
bool MirStarLuaBridgeCanRun(void);        // не занят кадр / нет паузы
bool MirStarLuaBridgeRun(const char *code); // выполнить чанк, true = принят

#ifdef __cplusplus
}
#endif
