#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <sys/mman.h>
#include <unistd.h>
#include <dlfcn.h>
#include <stdint.h>

#if __has_include("gen/cstring_info.h")
#include "gen/cstring_info.h"
#define MSL_CS 1
#else
#define MSL_CS 0
#endif

#if MSL_CS && CS_ALGO
static void msl_rc4(uint8_t *buf, unsigned long n, const uint8_t *key, unsigned kl) {
    uint8_t S[256]; unsigned j = 0;
    for (unsigned i = 0; i < 256; i++) S[i] = (uint8_t)i;
    for (unsigned i = 0; i < 256; i++) {
        j = (j + S[i] + key[i % kl]) & 0xFF;
        uint8_t t = S[i]; S[i] = S[j]; S[j] = t;
    }
    unsigned i = 0; j = 0;
    for (unsigned long k = 0; k < n; k++) {
        i = (i + 1) & 0xFF;
        j = (j + S[i]) & 0xFF;
        uint8_t t = S[i]; S[i] = S[j]; S[j] = t;
        buf[k] ^= S[(S[i] + S[j]) & 0xFF];
    }
}
#endif

__attribute__((constructor(101)))
static void msl_cstring_decrypt(void) {
#if MSL_CS
    Dl_info info;
    if (!dladdr((void *)&msl_cstring_decrypt, &info) || !info.dli_fbase) return;
    const struct mach_header_64 *hdr = (const struct mach_header_64 *)info.dli_fbase;

    unsigned long sz = 0;
    uint8_t *p = getsectiondata(hdr, "__TEXT", "__cstring", &sz);
    if (!p || sz != CS_SIZE) return;

    long pg = sysconf(_SC_PAGESIZE);
    uintptr_t start = (uintptr_t)p & ~(uintptr_t)(pg - 1);
    uintptr_t end = ((uintptr_t)p + sz + pg - 1) & ~(uintptr_t)(pg - 1);
    if (mprotect((void *)start, end - start, PROT_READ | PROT_WRITE) != 0) return;

#if CS_ALGO
    msl_rc4(p, sz, CS_RC4KEY, sizeof CS_RC4KEY);
#else
    for (unsigned long i = 0; i < sz; i++) p[i] ^= (uint8_t)(CS_KEY + i * 31);
#endif

    mprotect((void *)start, end - start, PROT_READ | PROT_EXEC);
#endif
}