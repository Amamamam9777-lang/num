#pragma once

// ============================================================================
// MirStarACBypass.h — Anti-Cheat (SDK) Bypass for PUBG Mobile iOS — V2
// ============================================================================
// Что делает:
//   Гасит клиентскую часть античита на уровне UFunction->Func (heap-патч,
//   НЕ трогает __TEXT / __DATA_CONST, без хардкод-оффсетов).
//   Игровая логика (стрельба, урон, скиллы, движение, зоны, UI) НЕ отключается.
//
// Категории (битовая маска):
//   0 CoronaLab (RPC_ClientCoronaLab / C2SSendAlert / PakLite list)
//   1 HiggsBoson RPC-мосты (Capbo / GlueHia / SwiftHawk / control-хуки)
//   2 ShootVerify (RecordShootVerifyFailed / MarkCurrentVerifyFail ...)
//   3 BulletHitInfo (BulletHitInfoUploadComponent + ServerHandleBulletHitData)
//   4 SendLog / SendClientLog (логи в лобби + BugReporter + crash-log upload)
//   5 File checks / integrity (PakLite, CRC, TickEncrypt, ShootVerify enable)
//   6 SecuryInfo flows (Report*Flow — атака/аим/урон/прыжок/килл/круг)
//   7 Telemetry (PlayerAntiCheatManager, SecurityLogWeaponCollector, MoveAC)
//   8 Event samplers (OnStartFire/OnTouch/OnGyro/OnBulletImpact/скиллы) — вкл.
//   9 Risky (IsRunningForAnticheat, ReportCharacterState/Setting, PositionFlow) — выкл.
//
// Интеграция: добавить MirStarACBypass.h/.mm в проект (Makefile wildcard HMOOD/*.mm
// подхватит сам), в меню вызвать MirStarACBypassSetEnabled() и MirStarACBypassTick().
// ============================================================================

#include <stdbool.h>
#include <stdint.h>

/* Глобальный флаг (можно биндить прямо в ImGui-чекбокс). */
extern bool ACBypassEnabled;

#ifdef __cplusplus
extern "C" {
#endif

enum {
    MIRSTAR_AC_CAT_CORONA    = 1u << 0,
    MIRSTAR_AC_CAT_HIGGS     = 1u << 1,
    MIRSTAR_AC_CAT_SHOOT     = 1u << 2,
    MIRSTAR_AC_CAT_BULLET    = 1u << 3,
    MIRSTAR_AC_CAT_LOGS      = 1u << 4,
    MIRSTAR_AC_CAT_FILES     = 1u << 5,
    MIRSTAR_AC_CAT_SECURY    = 1u << 6,
    MIRSTAR_AC_CAT_TELEMETRY = 1u << 7,
    MIRSTAR_AC_CAT_SAMPLERS  = 1u << 8,
    MIRSTAR_AC_CAT_RISKY     = 1u << 9
};

#define MIRSTAR_AC_MASK_DEFAULT 0x1FFu   /* всё кроме RISKY */

void     MirStarACBypassStart(void);      /* применить текущее состояние */
void     MirStarACBypassStop(void);       /* снять все патчи (полный откат) */
void     MirStarACBypassTick(void);       /* звать из меню/рендера — сам троттлит */

bool     MirStarACBypassSetEnabled(bool enabled);
bool     MirStarACBypassIsEnabled(void);
bool     MirStarACBypassIsActive(void);   /* включён И хотя бы 1 UFunction пропатчен */

void     MirStarACBypassSetMask(uint32_t mask);
uint32_t MirStarACBypassGetMask(void);

int      MirStarACBypassHookedCount(void);
int      MirStarACBypassTotalCount(void);
uint32_t MirStarACBypassBlockedCount(void);

void     MirStarACBypassGetStats(int *outHooked, int *outTotal, uint32_t *outBlocked,
                                 uint32_t *outMask, bool *outActive);

/* Готовая строка статуса: "ACTIVE 63/78 | blocked 1024" / "WAIT 0/78" / "OFF" */
const char *MirStarACBypassStatusText(void);

/* Короткое имя категории для UI (0..9), nullptr если нет */
const char *MirStarACBypassCategoryName(int index);

/* --- V2 API --------------------------------------------------------------- */
/* Заглушка SendClientLog и всего семейства upload-логов входит в категорию 4. */

/* Сколько вызовов перехвачено по категории 0..9 (0 если индекс вне диапазона) */
uint32_t MirStarACBypassCategoryHits(int index);

/* Обнулить счётчики (общий + по категориям). Патчи не снимает. */
void     MirStarACBypassResetHits(void);

/* Пропатчена ли конкретная функция по полному имени
   ("Function Client.ScriptHelperClient.SendClientLog"). */
bool     MirStarACBypassIsHooked(const char *fullName);

#ifdef __cplusplus
}
#endif
