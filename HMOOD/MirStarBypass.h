#pragma once

// ============================================================================
// MirStarBypass.h — standalone anti-cheat bypass injector
// ============================================================================
// Zero external dependencies (does NOT require SDK.hpp).
// Add MirStarBypass.mm to your Makefile / Xcode target:
//   - Auto-starts on dylib load via constructor + background maintenance timer.
//   - Works on ALL regions (Global, VNG, Korea, Taiwan) & versions (4.7 / 4.8+).
//   - Hooks UHiggsBosonComponent::RPC_ClientCoronaLab in heap (no binary patches)
//     and runs the bypass Lua inside the game's Lua VM.
// ============================================================================

#include <stdbool.h>
#include <stdint.h>

#ifndef MIRSTAR_BYPASS_FEATURE_ENABLED
#define MIRSTAR_BYPASS_FEATURE_ENABLED 1
#endif

// Runtime switch (weak symbol in MirStarBypass.mm, enabled by default).
extern bool MirStarBypassEnabled;

#ifdef __cplusplus
extern "C" {
#endif

void MirStarBypassStart(void);
void MirStarBypassTick(void);
void MirStarBypassForceInject(void);
void MirStarBypassRefreshNow(void);
void MirStarBypassSetFrameBusy(bool busy);
void MirStarBypassSetInMatch(bool inMatch);
const char *MirStarBypassStatusText(void);

// Ручной прогон bypass (без перезапуска игры).
// Возвращает true, если чанк был отдан в Lua-машину игры.
bool MirStarBypassRun(void);
// 0 = ещё не запускали, 1 = применён, 2 = ошибка запуска, 3 = Lua ещё не готов
int  MirStarBypassState(void);
// Итог последнего прогона bypass (читается из отчёта Lua-модуля).
// Возвращает true, если отчёт удалось разобрать.
bool MirStarBypassGetStats(int *outApplied, int *outFailed, int *outModules,
                           int *outTables, int *outRuns, const char **outFirstError);
void MirStarBypassGetPerfStats(int *outInjected, int *outShadowVt, uint32_t *outCoronaHits,
                               uint32_t *outLuaFlushCount, uint32_t *outLuaFlushPeakMsX10);

#ifdef __cplusplus
}
#endif
