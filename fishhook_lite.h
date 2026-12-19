#pragma once

// Минимальный rebind символов в GOT/lazy-ptr ОДНОГО образа (по подстроке пути).
// Нужен, чтобы перехватывать импорты anogs (open/sysctl/dyld_*/AnoSDK*),
// не трогая остальные библиотеки процесса.

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

struct ab_rebinding {
    const char *name;      /* имя символа как в strtab, например "_sysctl" */
    void       *replacement;
    void      **replaced;  /* сюда вернётся оригинал (может быть NULL) */
};

/* Возвращает число переписаных слотов. */
int ab_rebind_image(const char *image_substr, struct ab_rebinding *binds, int count);

#ifdef __cplusplus
}
#endif
