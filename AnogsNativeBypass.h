#pragma once

// ============================================================================
// AnogsNativeBypass.h — нативный байпас anogs (Tencent ACE / AnoSDK) для iOS
// ============================================================================
// Работает БЕЗ джейлбрейка: dylib внедряется в IPA (eSign), грузится dyld'ом
// вместе с приложением, перехватывает нужные точки уже после загрузки anogs.
//
// Что делает (4 слоя, каждый можно выключить отдельно):
//   1) REPORT   — глушит канал отчётов AnoSDK (GetReportData* / OnRecvData /
//                 Ioctl / DelReportData). Именно по этому каналу уходит
//                 вердикт "client side error".
//   2) HIDE     — прячет наш dylib из перечисления образов dyld внутри anogs.
//   3) SYSCALL  — снимает анти-дебаг (P_TRACED в sysctl, ptrace, kill(getpid)).
//   4) SCAN     — точечно гасит сканер VM-регионов anogs (поиск инжекта/JIT).
//                 Это единственный слой, который трогает байты __TEXT в памяти
//                 (файл на диске не меняется -> подпись/CDHash остаются целыми).
// ============================================================================

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Главный выключатель — можно повесить на чекбокс в меню. */
extern bool ANBypassEnabled;

/* Запуск/остановка. Start идемпотентен, Stop откатывает текстовые патчи. */
void ANBypassStart(void);
void ANBypassStop(void);
void ANBypassTick(void);              /* звать из меню/рендера: доустановит хуки,
                                         если anogs загрузился позже */

bool ANBypassSetEnabled(bool on);
bool ANBypassIsEnabled(void);

/* Загружен ли уже образ anogs в процесс. */
bool ANBypassIsAnogsLoaded(void);

/* Статистика. */
int      ANBypassPatchedCount(void);  /* сколько точек реально перехвачено */
uint32_t ANBypassHits(void);          /* сколько вызовов погашено */
void     ANBypassResetHits(void);

/* "ACTIVE r4/5 s1 | hits 128" / "WAIT (anogs not loaded)" / "OFF" */
const char *ANBypassStatusText(void);

/* Точечные переключатели слоёв (по умолчанию всё включено, кроме SCAN-патча
   в режиме "только чтение" — см. README). */
void ANBypassSetKillReport(bool on);   /* слой 1 */
void ANBypassSetHideSelf(bool on);     /* слой 2 */
void ANBypassSetHookSysctl(bool on);   /* слой 3 */
void ANBypassSetKillRegionScan(bool on); /* слой 4 (трогает __TEXT в памяти) */

/* Диагностика: дамп ключевых оффсетов текущего образа anogs в лог. */
void ANBypassDumpLayout(void);

#ifdef __cplusplus
}
#endif
