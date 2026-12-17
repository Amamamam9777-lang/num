#pragma once

// ============================================================================
// MirStarBypass.h — Standalone Lua Anti-Ban Bypass (V6)
// ============================================================================
// Отдельный модуль. НЕ зависит от LuaSkins RISKBAN:
//   * своя кнопка в меню (справа от LuaSkins) и свой ключ в NSUserDefaults;
//   * свой инжектор (кусками по 4 КБ) поверх общего Lua-моста;
//   * каждая функция антибана включается/выключается отдельно, по умолчанию
//     выключены ВСЕ;
//   * после перезапуска игры сохраняется и сама кнопка, и набор фич;
//   * статус «что применилось, а что нет» читается из файла отчёта.
// ============================================================================

#include <stdbool.h>
#include <stdint.h>

#ifndef MIRSTAR_BYPASS_FEATURE_ENABLED
#define MIRSTAR_BYPASS_FEATURE_ENABLED 1
#endif

#ifdef __cplusplus
extern "C" {
#endif

// Главный тумблер (кнопка LUA BYPASS в меню).
extern bool MirStarBypassEnabled;

// ---- Жизненный цикл ----
void        MirStarBypassStart(void);          // запуск, если включён
void        MirStarBypassStop(void);           // остановить и сбросить состояние
void        MirStarBypassTick(void);           // периодический вызов (heartbeat)
void        MirStarBypassOnEnabledChanged(void); // тумблер переключили
bool        MirStarBypassRun(void);            // ручной прогон (кнопка)
int         MirStarBypassState(void);          // 0 нет прогона, 1 применён,
                                               // 2 ошибка, 3 нет Lua
const char *MirStarBypassStatusText(void);     // строка для меню

// ---- Статистика последнего прогона ----
// Возвращает true, если отчёт модуля удалось прочитать.
bool MirStarBypassGetStats(int *outApplied, int *outFailed, int *outModules,
                           int *outTables, int *outRuns, const char **outFirstError);

// ---- Фичи (каждая функция антибана включается отдельно) ----
int         MirStarBypassFeatureCount(void);
const char *MirStarBypassFeatureId(int index);
const char *MirStarBypassFeatureLabel(int index);
const char *MirStarBypassFeatureGroup(int index);
const char *MirStarBypassFeatureHint(int index);
bool        MirStarBypassFeatureDefault(int index);
bool        MirStarBypassFeatureGet(int index);
void        MirStarBypassFeatureSet(int index, bool value);
void        MirStarBypassFeaturesLoad(void);   // из NSUserDefaults
void        MirStarBypassFeaturesSave(void);   // в NSUserDefaults
void        MirStarBypassEnableAll(bool enabled);
int         MirStarBypassEnabledCount(void);

// Статус фичи из последнего отчёта: "off" / "ok" / "fail: ..." / "pending"
const char *MirStarBypassFeatureStatus(int index);

#ifdef __cplusplus
}
#endif
