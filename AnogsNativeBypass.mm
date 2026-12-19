// ============================================================================
// AnogsNativeBypass.mm — нативный байпас anogs (Tencent ACE / AnoSDK), iOS
// ============================================================================
// Без джейлбрейка. dylib грузится dyld'ом приложения (eSign).
// Ничего не пишет на диск: anogs на диске остаётся байт-в-байт оригинальным,
// поэтому CDHash/подпись и «эталонный» хеш файла не меняются.
//
// Слои:
//   1) REPORT  — AnoSDKGetReportData{2,3,4} / AnoSDKOnRecvData / AnoSDKIoctl
//                возвращают 0 => канал отчётов на сервер пустой.
//   2) HIDE    — внутри anogs _dyld_image_count/name/header/vmaddr_slide
//                отфильтровывают наш dylib.
//   3) SYSCALL — sysctl(KERN_PROC) без P_TRACED, ptrace()/kill(getpid()) = 0.
//   4) SCAN    — по сигнатуре находится сканер VM-регионов anogs и глушится
//                (RET в прологе). Единственный слой, трогающий __TEXT в RAM.
// ============================================================================

#include "AnogsNativeBypass.h"
#include "fishhook_lite.h"

#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <libkern/OSCacheControl.h>
#import <sys/mman.h>
#import <sys/sysctl.h>
#import <sys/proc.h>
#import <sys/syscall.h>
#import <signal.h>
#import <unistd.h>
#import <string.h>
#import <stdlib.h>
#import <stdarg.h>

#include <atomic>
#include <mutex>

// ---------------------------------------------------------------------------
// Состояние
// ---------------------------------------------------------------------------
bool ANBypassEnabled = false;

static std::atomic<bool>     gKillReport{true};
static std::atomic<bool>     gHideSelf{true};
static std::atomic<bool>     gHookSysctl{true};
static std::atomic<bool>     gKillScan{true};
static std::atomic<bool>     gApplied{false};
static std::atomic<uint32_t> gHits{0};
static std::atomic<int>      gPatched{0};
static std::atomic<bool>     gReportInstalled{false};
static std::atomic<bool>     gHideInstalled{false};
static std::atomic<bool>     gSysInstalled{false};
static std::atomic<bool>     gScanInstalled{false};

#ifndef LC_DYLD_EXPORTS_TRIE
#define LC_DYLD_EXPORTS_TRIE 0x80000033
#endif

static uintptr_t gAnoBase = 0;
static intptr_t  gAnoSlide = 0;
static char      gAnoPath[512] = {0};

#define AB_LOG(fmt, ...) NSLog(@"[AnogsBypass] " fmt, ##__VA_ARGS__)

// ---------------------------------------------------------------------------
// Память / патчи
// ---------------------------------------------------------------------------
struct PatchRec {
    uintptr_t addr;
    uint8_t   orig[16];
    size_t    len;
};
static PatchRec gPatches[8];
static int      gPatchCount = 0;

static size_t ab_page_size(void) {
    vm_size_t ps = 0;
    host_page_size(mach_host_self(), &ps);
    return ps ? ps : 0x4000;
}

static kern_return_t ab_mem_write(uintptr_t addr, const void *src, size_t len, bool exec) {
    size_t ps = ab_page_size();
    uintptr_t start = addr & ~(uintptr_t)(ps - 1);
    uintptr_t end   = (addr + len + ps - 1) & ~(uintptr_t)(ps - 1);

    kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)start,
                                  (vm_size_t)(end - start), false,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    if (kr != KERN_SUCCESS) return kr;

    memcpy((void *)addr, src, len);

    kr = vm_protect(mach_task_self(), (vm_address_t)start, (vm_size_t)(end - start),
                    false,
                    exec ? (VM_PROT_READ | VM_PROT_EXECUTE) : (VM_PROT_READ | VM_PROT_WRITE));
    if (exec) sys_icache_invalidate((void *)addr, len);
    return kr;
}

static bool ab_patch_save(uintptr_t addr, const void *bytes, size_t len) {
    if (gPatchCount >= (int)(sizeof(gPatches) / sizeof(gPatches[0]))) return false;
    if (len > 16) return false;
    memcpy(gPatches[gPatchCount].orig, (const void *)addr, len);
    if (ab_mem_write(addr, bytes, len, true) != KERN_SUCCESS) return false;
    PatchRec *r = &gPatches[gPatchCount++];
    r->addr = addr;
    r->len  = len;
    return true;
}

// MOV W0,#0 ; RET
static bool ab_patch_ret0_32(uintptr_t addr) {
    uint32_t ins[2] = { 0x52800000u, 0xD65F03C0u };
    return ab_patch_save(addr, ins, sizeof(ins));
}
// MOV X0,#0 ; RET
static bool ab_patch_ret0_64(uintptr_t addr) {
    uint32_t ins[2] = { 0xD2800000u, 0xD65F03C0u };
    return ab_patch_save(addr, ins, sizeof(ins));
}
// RET
static bool ab_patch_ret(uintptr_t addr) {
    uint32_t ins[1] = { 0xD65F03C0u };
    return ab_patch_save(addr, ins, sizeof(ins));
}

static uintptr_t ab_scan_sig(uintptr_t start, size_t size, const uint8_t *sig, size_t siglen) {
    if (!start || size < siglen) return 0;
    uintptr_t end = start + size - siglen;
    for (uintptr_t p = start; p <= end; p += 4) {
        if (memcmp((const void *)p, sig, siglen) == 0) return p;
    }
    return 0;
}

// ---------------------------------------------------------------------------
// Разбор образа
// ---------------------------------------------------------------------------
static bool ab_is_anogs(const char *name) {
    if (!name) return false;
    const char *base = strrchr(name, '/');
    base = base ? base + 1 : name;
    return strstr(base, "anogs") != NULL;
}

static void ab_text_range(const struct mach_header_64 *mh, intptr_t slide,
                          uintptr_t *out_addr, size_t *out_size) {
    *out_addr = 0;
    *out_size = 0;
    const uint8_t *p = (const uint8_t *)mh + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmdsize < sizeof(struct load_command)) break;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, "__TEXT") == 0) {
                *out_addr = (uintptr_t)(slide + (intptr_t)seg->vmaddr);
                *out_size = (size_t)seg->vmsize;
                return;
            }
        }
        p += lc->cmdsize;
    }
}

// --- разбор trie экспортов (LC_DYLD_EXPORTS_TRIE / LC_DYLD_INFO_ONLY) -------
static uint64_t ab_uleb(const uint8_t **pp) {
    const uint8_t *p = *pp;
    uint64_t v = 0;
    unsigned shift = 0;
    uint8_t b;
    do {
        b = *p++;
        v |= (uint64_t)(b & 0x7f) << shift;
        shift += 7;
    } while (b & 0x80);
    *pp = p;
    return v;
}

static void ab_trie_walk(const uint8_t *trie, size_t tsize, const uint8_t *node,
                         char *prefix, size_t plen, const char *want, uintptr_t *out) {
    if (*out) return;
    if (!node || node < trie || node >= trie + tsize) return;

    const uint8_t *p = node;
    uint64_t term_size = ab_uleb(&p);
    const uint8_t *terminal_end = p + term_size;

    if (term_size > 0) {
        uint64_t flags = ab_uleb(&p);
        if (!(flags & 0x08)) {                 // не reexport
            uint64_t off = ab_uleb(&p);
            if (strcmp(prefix, want) == 0) {
                *out = (uintptr_t)off;
                return;
            }
        }
    }
    if (terminal_end >= trie + tsize) return;

    const uint8_t *c = terminal_end;
    uint8_t child_count = *c++;
    for (uint8_t i = 0; i < child_count && !*out; i++) {
        const char *edge = (const char *)c;
        size_t elen = strlen(edge);
        c += elen + 1;
        uint64_t child_off = ab_uleb(&c);
        if (plen + elen >= 500) continue;
        char buf[512];
        memcpy(buf, prefix, plen);
        memcpy(buf + plen, edge, elen);
        buf[plen + elen] = 0;
        ab_trie_walk(trie, tsize, trie + child_off, buf, plen + elen, want, out);
    }
}

static uintptr_t ab_export_addr(const struct mach_header_64 *mh, intptr_t slide, const char *want) {
    const uint8_t *p = (const uint8_t *)mh + sizeof(struct mach_header_64);
    const uint8_t *trie = NULL;
    size_t trie_size = 0;

    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmdsize < sizeof(struct load_command)) break;

        if (lc->cmd == LC_DYLD_EXPORTS_TRIE) {
            const struct linkedit_data_command *ld = (const struct linkedit_data_command *)lc;
            trie = (const uint8_t *)((uintptr_t)mh + ld->dataoff);
            trie_size = ld->datasize;
        } else if (lc->cmd == LC_DYLD_INFO || lc->cmd == LC_DYLD_INFO_ONLY) {
            const struct dyld_info_command *di = (const struct dyld_info_command *)lc;
            if (di->export_size) {
                trie = (const uint8_t *)((uintptr_t)mh + di->export_off);
                trie_size = di->export_size;
            }
        }
        p += lc->cmdsize;
    }
    if (!trie || !trie_size) return 0;

    uintptr_t off = 0;
    char root[1] = {0};
    ab_trie_walk(trie, trie_size, trie, root, 0, want, &off);
    return off ? (uintptr_t)(slide + (intptr_t)off) : 0;
}

// ---------------------------------------------------------------------------
// Слой 3: анти-дебаг
// ---------------------------------------------------------------------------
static int (*orig_sysctl)(int *, u_int, void *, size_t *, void *, size_t) = NULL;
static int (*orig_kill)(pid_t, int) = NULL;
static int (*orig_syscall)(int, ...) = NULL;

static int ab_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp,
                     void *newp, size_t newlen) {
    int r = orig_sysctl ? orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen) : -1;
    if (r == 0 && oldp && oldlenp && *oldlenp >= sizeof(struct kinfo_proc) &&
        namelen >= 4 && name[0] == CTL_KERN && name[1] == KERN_PROC) {
        struct kinfo_proc *kp = (struct kinfo_proc *)oldp;
        if (kp->kp_proc.p_flag & P_TRACED) {
            kp->kp_proc.p_flag &= ~P_TRACED;
            gHits.fetch_add(1);
        }
    }
    return r;
}

static int ab_kill(pid_t pid, int sig) {
    if (pid == getpid() || pid == 0) {
        gHits.fetch_add(1);
        return 0;
    }
    return orig_kill ? orig_kill(pid, sig) : -1;
}

static int ab_syscall(int number, ...) {
    va_list ap;
    va_start(ap, number);
    long a1 = va_arg(ap, long);
    long a2 = va_arg(ap, long);
    long a3 = va_arg(ap, long);
    long a4 = va_arg(ap, long);
    long a5 = va_arg(ap, long);
    long a6 = va_arg(ap, long);
    va_end(ap);

#ifdef SYS_ptrace
    if (number == SYS_ptrace) {
        gHits.fetch_add(1);
        return 0;
    }
#endif
    return orig_syscall ? orig_syscall(number, a1, a2, a3, a4, a5, a6) : -1;
}

// ---------------------------------------------------------------------------
// Слой 2: прячем себя из перечисления образов внутри anogs
// ---------------------------------------------------------------------------
static uint32_t (*orig_image_count)(void) = NULL;
static const char *(*orig_image_name)(uint32_t) = NULL;
static const struct mach_header *(*orig_image_header)(uint32_t) = NULL;
static intptr_t (*orig_image_slide)(uint32_t) = NULL;

static const char *kHiddenNames[] = { "AnogsNativeBypass", "MirStarACBypass", NULL };

static bool ab_hidden(const char *name) {
    if (!name) return false;
    for (int i = 0; kHiddenNames[i]; i++) {
        if (strstr(name, kHiddenNames[i])) return true;
    }
    return false;
}

static uint32_t ab_map_index(uint32_t idx) {
    uint32_t total = orig_image_count ? orig_image_count() : 0;
    uint32_t k = 0;
    for (uint32_t i = 0; i < total; i++) {
        const char *n = orig_image_name ? orig_image_name(i) : NULL;
        if (ab_hidden(n)) continue;
        if (k == idx) return i;
        k++;
    }
    return total;
}

static uint32_t ab_image_count(void) {
    uint32_t total = orig_image_count ? orig_image_count() : 0;
    uint32_t visible = 0;
    for (uint32_t i = 0; i < total; i++) {
        const char *n = orig_image_name ? orig_image_name(i) : NULL;
        if (!ab_hidden(n)) visible++;
    }
    return visible;
}

static const char *ab_image_name(uint32_t idx) {
    uint32_t i = ab_map_index(idx);
    const char *n = orig_image_name ? orig_image_name(i) : NULL;
    return ab_hidden(n) ? NULL : n;
}

static const struct mach_header *ab_image_header(uint32_t idx) {
    uint32_t i = ab_map_index(idx);
    return orig_image_header ? orig_image_header(i) : NULL;
}

static intptr_t ab_image_slide(uint32_t idx) {
    uint32_t i = ab_map_index(idx);
    return orig_image_slide ? orig_image_slide(i) : 0;
}

// ---------------------------------------------------------------------------
// Слой 1: канал отчётов
// ---------------------------------------------------------------------------
static void *ab_report_null(void) {
    gHits.fetch_add(1);
    return NULL;
}
static long ab_report_zero(void) {
    gHits.fetch_add(1);
    return 0;
}

// ---------------------------------------------------------------------------
// Установка слоёв
// ---------------------------------------------------------------------------
static void ab_install_report_hooks(void) {
    if (gReportInstalled.exchange(true)) return;
    // Эти символы импортирует сам клиент (ShadowTrackerExtra), поэтому ребейним
    // по всем образам — имена уникальные.
    static void *r1 = NULL, *r2 = NULL, *r3 = NULL, *r4 = NULL, *r5 = NULL, *r6 = NULL;
    struct ab_rebinding binds[] = {
        { "_AnoSDKGetReportData",  (void *)ab_report_null, &r1 },
        { "_AnoSDKGetReportData2", (void *)ab_report_null, &r2 },
        { "_AnoSDKGetReportData3", (void *)ab_report_null, &r3 },
        { "_AnoSDKGetReportData4", (void *)ab_report_null, &r4 },
        { "_AnoSDKOnRecvData",     (void *)ab_report_zero, &r5 },
        { "_AnoSDKIoctl",          (void *)ab_report_zero, &r6 },
    };
    int n = ab_rebind_image("", binds, (int)(sizeof(binds) / sizeof(binds[0])));
    AB_LOG("report hooks: %d", n);
    if (n > 0) gPatched.fetch_add(n);
}

static void ab_install_hide_hooks(void) {
    if (gHideInstalled.exchange(true)) return;
    static void *o1 = NULL, *o2 = NULL, *o3 = NULL, *o4 = NULL;
    struct ab_rebinding binds[] = {
        { "_dyld_image_count",            (void *)ab_image_count,  &o1 },
        { "_dyld_get_image_name",         (void *)ab_image_name,   &o2 },
        { "_dyld_get_image_header",       (void *)ab_image_header, &o3 },
        { "_dyld_get_image_vmaddr_slide", (void *)ab_image_slide,  &o4 },
    };
    orig_image_count  = (uint32_t (*)(void))o1;
    orig_image_name   = (const char *(*)(uint32_t))o2;
    orig_image_header = (const struct mach_header *(*)(uint32_t))o3;
    orig_image_slide  = (intptr_t (*)(uint32_t))o4;

    int n = ab_rebind_image("anogs", binds, (int)(sizeof(binds) / sizeof(binds[0])));
    AB_LOG("hide hooks: %d", n);
    if (n > 0) gPatched.fetch_add(n);
}

static void ab_install_syscall_hooks(void) {
    if (gSysInstalled.exchange(true)) return;
    struct ab_rebinding binds[] = {
        { "_sysctl",     (void *)ab_sysctl,  (void **)&orig_sysctl },
        { "_kill",       (void *)ab_kill,    (void **)&orig_kill },
        { "_syscall",    (void *)ab_syscall, (void **)&orig_syscall },
    };
    int n = ab_rebind_image("anogs", binds, (int)(sizeof(binds) / sizeof(binds[0])));
    AB_LOG("syscall hooks: %d", n);
    if (n > 0) gPatched.fetch_add(n);
}

// Сканер VM-регионов anogs: пролог из 40 байт (снят с дампа 8.0.46.x).
static const uint8_t kSigRegionScan[40] = {
    0xfc,0x6f,0xba,0xa9, 0xfa,0x67,0x01,0xa9, 0xf8,0x5f,0x02,0xa9, 0xf6,0x57,0x03,0xa9,
    0xf4,0x4f,0x04,0xa9, 0xfd,0x7b,0x05,0xa9, 0xfd,0x43,0x01,0x91, 0xff,0x07,0x40,0xd1,
    0xff,0xc3,0x03,0xd1, 0xf3,0x03,0x00,0xaa
};

static void ab_install_scan_patch(void) {
    if (gScanInstalled.exchange(true)) return;
    if (!gAnoBase) return;
    const struct mach_header_64 *mh = (const struct mach_header_64 *)gAnoBase;
    uintptr_t text = 0;
    size_t size = 0;
    ab_text_range(mh, gAnoSlide, &text, &size);

    uintptr_t hit = ab_scan_sig(text, size, kSigRegionScan, sizeof(kSigRegionScan));
    if (!hit) {
        AB_LOG("region scanner: signature not found (другая версия anogs)");
        return;
    }
    // void-функция -> просто RET, вызывающий получит "пустую" карту регионов.
    if (ab_patch_ret(hit)) {
        gPatched.fetch_add(1);
        AB_LOG("region scanner patched @ 0x%lx", (unsigned long)(hit - gAnoBase));
    }
}

// ---------------------------------------------------------------------------
// Точка входа в образ anogs
// ---------------------------------------------------------------------------
static void ab_on_anogs(const struct mach_header *mh, intptr_t slide) {
    if (!mh) return;
    if (mh->magic != MH_MAGIC_64) return;

    gAnoBase  = (uintptr_t)mh;
    gAnoSlide = slide;

    const char *path = NULL;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        if (_dyld_get_image_header(i) == mh) {
            path = _dyld_get_image_name(i);
            break;
        }
    }
    if (path) {
        strncpy(gAnoPath, path, sizeof(gAnoPath) - 1);
        gAnoPath[sizeof(gAnoPath) - 1] = 0;
    }
    AB_LOG("anogs loaded: %s base=0x%lx slide=0x%lx",
           gAnoPath[0] ? gAnoPath : "?", (unsigned long)gAnoBase, (unsigned long)gAnoSlide);

    if (!ANBypassEnabled) return;

    if (gHookSysctl.load())  ab_install_syscall_hooks();
    if (gHideSelf.load())    ab_install_hide_hooks();
    if (gKillScan.load())    ab_install_scan_patch();
}

static void ab_image_added(const struct mach_header *mh, intptr_t slide) {
    const char *name = NULL;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        if (_dyld_get_image_header(i) == mh) {
            name = _dyld_get_image_name(i);
            break;
        }
    }
    if (ab_is_anogs(name)) ab_on_anogs(mh, slide);
}

// ---------------------------------------------------------------------------
// Публичный API
// ---------------------------------------------------------------------------
void ANBypassStart(void) {
    if (!ANBypassEnabled) return;

    if (gKillReport.load()) ab_install_report_hooks();

    // Если anogs уже в процессе — ставим сразу.
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (ab_is_anogs(name)) {
            ab_on_anogs(_dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i));
            break;
        }
    }
    gApplied.store(true);
    AB_LOG("started, patched=%d", gPatched.load());
}

void ANBypassStop(void) {
    for (int i = gPatchCount - 1; i >= 0; i--) {
        ab_mem_write(gPatches[i].addr, gPatches[i].orig, gPatches[i].len, true);
    }
    gPatchCount = 0;
    gScanInstalled.store(false);
    gApplied.store(false);
    AB_LOG("stopped");
}

void ANBypassTick(void) {
    if (!ANBypassEnabled || gApplied.load()) return;
    ANBypassStart();
}

bool ANBypassSetEnabled(bool on) {
    ANBypassEnabled = on;
    if (on) ANBypassStart();
    else    ANBypassStop();
    return on;
}

bool ANBypassIsEnabled(void) { return ANBypassEnabled; }

bool ANBypassIsAnogsLoaded(void) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        if (ab_is_anogs(_dyld_get_image_name(i))) return true;
    }
    return false;
}

int      ANBypassPatchedCount(void) { return gPatched.load(); }
uint32_t ANBypassHits(void)         { return gHits.load(); }
void     ANBypassResetHits(void)    { gHits.store(0); }

const char *ANBypassStatusText(void) {
    static char buf[160];
    static std::mutex m;
    std::lock_guard<std::mutex> lk(m);
    if (!ANBypassEnabled) {
        snprintf(buf, sizeof(buf), "OFF");
    } else if (!ANBypassIsAnogsLoaded()) {
        snprintf(buf, sizeof(buf), "WAIT (anogs not loaded)");
    } else {
        snprintf(buf, sizeof(buf), "ACTIVE p%d | hits %u",
                 gPatched.load(), (unsigned)gHits.load());
    }
    return buf;
}

void ANBypassSetKillReport(bool on)     { gKillReport.store(on); }
void ANBypassSetHideSelf(bool on)       { gHideSelf.store(on); }
void ANBypassSetHookSysctl(bool on)     { gHookSysctl.store(on); }
void ANBypassSetKillRegionScan(bool on) { gKillScan.store(on); }

void ANBypassDumpLayout(void) {
    if (!gAnoBase) {
        AB_LOG("dump: anogs not loaded");
        return;
    }
    const struct mach_header_64 *mh = (const struct mach_header_64 *)gAnoBase;
    uintptr_t text = 0;
    size_t tsize = 0;
    ab_text_range(mh, gAnoSlide, &text, &tsize);

    AB_LOG("anogs: %s", gAnoPath);
    AB_LOG("base=0x%lx slide=0x%lx __TEXT=0x%lx size=0x%zx",
           (unsigned long)gAnoBase, (unsigned long)gAnoSlide,
           (unsigned long)(text - gAnoBase), tsize);

    const char *exports[] = {
        "AnoSDKInit", "AnoSDKInitEx", "AnoSDKGetReportData",
        "AnoSDKGetReportData2", "AnoSDKGetReportData3", "AnoSDKGetReportData4",
        "AnoSDKOnRecvData", "AnoSDKIoctl", "AnoSDKDelReportData", NULL
    };
    for (int i = 0; exports[i]; i++) {
        uintptr_t a = ab_export_addr(mh, gAnoSlide, exports[i]);
        AB_LOG("  %-24s %s0x%lx", exports[i], a ? "@ " : "not found",
               a ? (unsigned long)(a - gAnoBase) : 0UL);
    }

    uintptr_t hit = ab_scan_sig(text, tsize, kSigRegionScan, sizeof(kSigRegionScan));
    AB_LOG("  region scanner: %s", hit ? "found" : "not found");
}

__attribute__((constructor))
static void ab_ctor(void) {
    _dyld_register_func_for_add_image(ab_image_added);
    AB_LOG("loaded (v1.0)");
}
