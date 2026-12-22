// HMOOD App Store identity spoof.
//
// Makes the re-signed game believe it is the original App Store build:
//   - NSBundle -bundleIdentifier / -infoDictionary / -objectForInfoDictionaryKey:
//   - SecTaskCopyValueForEntitlement (application-identifier, team id, aps-environment, groups)
//   - SecCertificateCopySubjectSummary
//   - LC_ENCRYPTION_INFO_64 cryptid -> 1
//   - fake receipt file at appStoreReceiptURL
//
// The state is persisted in NSUserDefaults (key "HMOODStoreSpoof") and is applied
// from a dylib constructor as early as possible, so the saved choice works from launch.
// Toggled from the Memory page of the menu (HMOODAppStoreSpoof.h API).

#import "HMOODAppStoreSpoof.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <mach/mach.h>
#import <dlfcn.h>
#import <string.h>
#import <stdlib.h>

// ---------------------------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------------------------

static NSString *const kKeyEnabled     = @"HMOODStoreSpoof";
static NSString *const kKeyBundleID    = @"HMOODStoreSpoofBundleID";
static NSString *const kKeyTeamID      = @"HMOODStoreSpoofTeamID";
static NSString *const kKeyCertSummary = @"HMOODStoreSpoofCertSummary";

// Defaults for the original App Store identity. Override in NSUserDefaults (or with
// HMOODStoreSpoofSetIdentity) if your game region / team id is different.
#define HMOOD_SPOOF_DEFAULT_BUNDLE   @"com.tencent.ig"
#define HMOOD_SPOOF_DEFAULT_CERTSUM  @"Apple iPhone OS Application Signing"
#define HMOOD_SPOOF_TOTAL_HOOKS      5

bool AppStoreSpoofEnabled = false;

static NSString *gTargetIdentifier   = nil;
static NSString *gTargetTeamID       = nil;
static NSString *gTargetCertSummary  = nil;
static NSString *gDetectedTeamID     = nil;

static BOOL gEnabled         = NO;
static BOOL gHooksInstalled  = NO;
static BOOL gHookedBundleID  = NO;
static BOOL gHookedInfoKey   = NO;
static BOOL gHookedInfoDict  = NO;
static BOOL gCryptidPatched  = NO;
static BOOL gReceiptCreated  = NO;
static BOOL gReceiptDone     = NO;
static uint32_t gOriginalCryptid = 0;
static BOOL gCryptidTouched  = NO;

// ---------------------------------------------------------------------------------------------
// Runtime types / resolved symbols (no direct link dependency on Security.framework)
// ---------------------------------------------------------------------------------------------

typedef struct __SecTask *SecTaskRef;
typedef struct __SecCertificate *HMOODSecCertificateRef;

typedef CFTypeRef (*HMSecTaskCopyValueForEntitlementFn)(SecTaskRef, CFStringRef, CFErrorRef *);
typedef SecTaskRef (*HMSecTaskCreateFromSelfFn)(CFAllocatorRef);
typedef CFStringRef (*HMSecCertificateCopySubjectSummaryFn)(HMOODSecCertificateRef);

static HMSecTaskCopyValueForEntitlementFn real_SecTaskCopyValueForEntitlement = NULL;
static HMSecCertificateCopySubjectSummaryFn real_SecCertificateCopySubjectSummary = NULL;
static HMSecTaskCreateFromSelfFn p_SecTaskCreateFromSelf = NULL;

// Original IMPs.
static NSString *(*orig_bundleIdentifier)(NSBundle *, SEL) = NULL;
static id (*orig_objectForInfoDictionaryKey)(NSBundle *, SEL, id) = NULL;
static NSDictionary *(*orig_infoDictionary)(NSBundle *, SEL) = NULL;

// How many mach-o slots were rebound for each C symbol (0 = entitlement, 1 = cert).
static int gSymPatched[2] = {0, 0};

// ---------------------------------------------------------------------------------------------
// Identity helpers
// ---------------------------------------------------------------------------------------------

static void hm_load_identity(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *b = [d stringForKey:kKeyBundleID];
    NSString *t = [d stringForKey:kKeyTeamID];
    NSString *c = [d stringForKey:kKeyCertSummary];

    gTargetIdentifier  = (b && b.length) ? [b copy] : [HMOOD_SPOOF_DEFAULT_BUNDLE copy];
    gTargetTeamID      = (t && t.length) ? [t copy] : @"";
    gTargetCertSummary = (c && c.length) ? [c copy] : [HMOOD_SPOOF_DEFAULT_CERTSUM copy];
    if (!gDetectedTeamID) gDetectedTeamID = @"";
}

static NSString *hm_team_id(void) {
    if (gTargetTeamID.length) return gTargetTeamID;
    return gDetectedTeamID ?: @"";
}

static NSString *hm_application_identifier(void) {
    NSString *team = hm_team_id();
    if (!team.length || !gTargetIdentifier.length) return nil;
    return [NSString stringWithFormat:@"%@.%@", team, gTargetIdentifier];
}

static void hm_resolve_symbols(void) {
    if (!real_SecTaskCopyValueForEntitlement)
        real_SecTaskCopyValueForEntitlement =
            (HMSecTaskCopyValueForEntitlementFn)dlsym(RTLD_DEFAULT, "SecTaskCopyValueForEntitlement");
    if (!real_SecCertificateCopySubjectSummary)
        real_SecCertificateCopySubjectSummary =
            (HMSecCertificateCopySubjectSummaryFn)dlsym(RTLD_DEFAULT, "SecCertificateCopySubjectSummary");
    if (!p_SecTaskCreateFromSelf)
        p_SecTaskCreateFromSelf =
            (HMSecTaskCreateFromSelfFn)dlsym(RTLD_DEFAULT, "SecTaskCreateFromSelf");
}

// Reads the team identifier the process currently has (before our hooks are installed).
static NSString *hm_read_real_team_id(void) {
    if (!p_SecTaskCreateFromSelf || !real_SecTaskCopyValueForEntitlement) return @"";
    SecTaskRef task = p_SecTaskCreateFromSelf(kCFAllocatorDefault);
    if (!task) return @"";
    NSString *out = @"";
    CFTypeRef v = real_SecTaskCopyValueForEntitlement(
        task, CFSTR("com.apple.developer.team-identifier"), NULL);
    if (v && CFGetTypeID(v) == CFStringGetTypeID())
        out = [(__bridge NSString *)v copy];
    if (v) CFRelease(v);
    CFRelease((CFTypeRef)task);
    return out ?: @"";
}

// ---------------------------------------------------------------------------------------------
// Hooked functions
// ---------------------------------------------------------------------------------------------

static NSString *hm_hook_bundleIdentifier(NSBundle *self, SEL _cmd) {
    if (self == [NSBundle mainBundle])
        return gTargetIdentifier;
    return orig_bundleIdentifier ? orig_bundleIdentifier(self, _cmd) : nil;
}

static id hm_hook_objectForInfoDictionaryKey(NSBundle *self, SEL _cmd, id key) {
    if (self == [NSBundle mainBundle] && key) {
        if ([key isEqualToString:@"CFBundleIdentifier"])
            return gTargetIdentifier;
        NSString *appId = hm_application_identifier();
        if (appId) {
            NSString *team = hm_team_id();
            if ([key isEqualToString:@"AppIdentifierPrefix"])
                return [team stringByAppendingString:@"."];
            if ([key isEqualToString:@"application-identifier"])
                return appId;
            if ([key isEqualToString:@"com.apple.developer.team-identifier"])
                return team;
        }
    }
    return orig_objectForInfoDictionaryKey ? orig_objectForInfoDictionaryKey(self, _cmd, key) : nil;
}

static NSDictionary *hm_hook_infoDictionary(NSBundle *self, SEL _cmd) {
    NSDictionary *orig = orig_infoDictionary ? orig_infoDictionary(self, _cmd) : nil;
    if (self != [NSBundle mainBundle] || !orig)
        return orig;

    NSMutableDictionary *dict = [orig mutableCopy];
    dict[@"CFBundleIdentifier"] = gTargetIdentifier;
    NSString *team = hm_team_id();
    if (team.length) {
        dict[@"AppIdentifierPrefix"] = [team stringByAppendingString:@"."];
        dict[@"application-identifier"] = hm_application_identifier();
        dict[@"com.apple.developer.team-identifier"] = team;
    }
    return [dict copy];
}

static CFTypeRef hm_retain_string(NSString *s) {
    if (!s) return NULL;
    return CFRetain((__bridge CFStringRef)s);
}

static CFTypeRef hm_hook_SecTaskCopyValueForEntitlement(SecTaskRef task, CFStringRef key,
                                                        CFErrorRef *error) {
    if (key) {
        if (CFEqual(key, CFSTR("application-identifier"))) {
            NSString *appId = hm_application_identifier();
            if (appId) return hm_retain_string(appId);
        } else if (CFEqual(key, CFSTR("com.apple.developer.team-identifier"))) {
            NSString *team = hm_team_id();
            if (team.length) return hm_retain_string(team);
        } else if (CFEqual(key, CFSTR("aps-environment"))) {
            return CFRetain(CFSTR("production"));
        } else if (CFEqual(key, CFSTR("com.apple.security.application-groups"))) {
            NSArray *groups = @[ [NSString stringWithFormat:@"group.%@", gTargetIdentifier] ];
            return CFRetain((__bridge CFArrayRef)groups);
        }
    }
    return real_SecTaskCopyValueForEntitlement
               ? real_SecTaskCopyValueForEntitlement(task, key, error)
               : NULL;
}

static CFStringRef hm_hook_SecCertificateCopySubjectSummary(HMOODSecCertificateRef cert) {
    (void)cert;
    return CFStringCreateCopy(NULL, (__bridge CFStringRef)gTargetCertSummary);
}

// ---------------------------------------------------------------------------------------------
// Minimal symbol rebinding (same idea as fishhook) for the two C entry points.
// Original implementations are resolved through dlsym(), so lazy slots are not a problem.
// ---------------------------------------------------------------------------------------------

struct hm_rebinding {
    const char *name;
    void *replacement;
};

static size_t hm_page_size(void) {
    static size_t ps = 0;
    if (!ps) ps = (size_t)sysconf(_SC_PAGESIZE);
    if (!ps) ps = 0x4000;
    return ps;
}

static void hm_protect_range(void *addr, size_t size, vm_prot_t prot) {
    const size_t ps = hm_page_size();
    vm_address_t start = (vm_address_t)(uintptr_t)addr & ~(vm_address_t)(ps - 1);
    vm_address_t end = ((vm_address_t)(uintptr_t)addr + size + ps - 1) & ~(vm_address_t)(ps - 1);
    vm_protect(mach_task_self(), start, (vm_size_t)(end - start), FALSE, prot);
}

static void hm_rebind_section(const struct section_64 *sect, intptr_t slide,
                              const struct nlist_64 *symtab, const char *strtab,
                              const uint32_t *indirect_symtab,
                              const struct hm_rebinding *rb, size_t rb_count) {
    const uint32_t *indices = indirect_symtab + sect->reserved1;
    void **slots = (void **)(uintptr_t)(slide + (intptr_t)sect->addr);
    const size_t count = sect->size / sizeof(void *);
    const BOOL data_const = (strcmp(sect->segname, "__DATA_CONST") == 0);

    if (data_const)
        hm_protect_range(slots, sect->size, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);

    for (size_t i = 0; i < count; i++) {
        uint32_t sym_index = indices[i];
        if (sym_index == INDIRECT_SYMBOL_ABS || sym_index == INDIRECT_SYMBOL_LOCAL ||
            sym_index == (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS))
            continue;
        const char *name = strtab + symtab[sym_index].n_un.n_strx;
        if (!name || name[0] != '_' || !name[1]) continue;
        for (size_t j = 0; j < rb_count; j++) {
            if (strcmp(name + 1, rb[j].name) != 0) continue;
            if (slots[i] != rb[j].replacement)
                slots[i] = rb[j].replacement;
            gSymPatched[j]++;
            break;
        }
    }

    if (data_const)
        hm_protect_range(slots, sect->size, VM_PROT_READ);
}

static void hm_rebind_image(const struct mach_header_64 *header, intptr_t slide,
                            const struct hm_rebinding *rb, size_t rb_count) {
    if (!header || header->magic != MH_MAGIC_64) return;

    const struct segment_command_64 *linkedit = NULL;
    const struct symtab_command *symtab_cmd = NULL;
    const struct dysymtab_command *dysymtab_cmd = NULL;

    uintptr_t cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (!lc->cmdsize) break;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, "__LINKEDIT") == 0)
                linkedit = seg;
        } else if (lc->cmd == LC_SYMTAB) {
            symtab_cmd = (const struct symtab_command *)lc;
        } else if (lc->cmd == LC_DYSYMTAB) {
            dysymtab_cmd = (const struct dysymtab_command *)lc;
        }
        cur += lc->cmdsize;
    }
    if (!linkedit || !symtab_cmd || !dysymtab_cmd || !dysymtab_cmd->nindirectsyms)
        return;

    uintptr_t linkedit_base =
        (uintptr_t)slide + (uintptr_t)linkedit->vmaddr - (uintptr_t)linkedit->fileoff;
    const struct nlist_64 *symtab =
        (const struct nlist_64 *)(linkedit_base + symtab_cmd->symoff);
    const char *strtab = (const char *)(linkedit_base + symtab_cmd->stroff);
    const uint32_t *indirect =
        (const uint32_t *)(linkedit_base + dysymtab_cmd->indirectsymoff);

    cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (!lc->cmdsize) break;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, "__DATA") == 0 ||
                strcmp(seg->segname, "__DATA_CONST") == 0) {
                const struct section_64 *sects =
                    (const struct section_64 *)((uintptr_t)seg + sizeof(struct segment_command_64));
                for (uint32_t j = 0; j < seg->nsects; j++) {
                    const uint32_t type = sects[j].flags & SECTION_TYPE;
                    if (type == S_LAZY_SYMBOL_POINTERS || type == S_NON_LAZY_SYMBOL_POINTERS)
                        hm_rebind_section(&sects[j], slide, symtab, strtab, indirect, rb, rb_count);
                }
            }
        }
        cur += lc->cmdsize;
    }
}

static void hm_rebind_all(const struct hm_rebinding *rb, size_t rb_count) {
    const uint32_t image_count = _dyld_image_count();
    for (uint32_t i = 0; i < image_count; i++) {
        const struct mach_header *mh = _dyld_get_image_header(i);
        if (!mh || mh->magic != MH_MAGIC_64) continue;
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        hm_rebind_image((const struct mach_header_64 *)mh, slide, rb, rb_count);
    }
}

// ---------------------------------------------------------------------------------------------
// LC_ENCRYPTION_INFO_64 cryptid patch + fake receipt
// ---------------------------------------------------------------------------------------------

static BOOL hm_patch_cryptid(void) {
    const struct mach_header_64 *header =
        (const struct mach_header_64 *)_dyld_get_image_header(0);
    if (!header || header->magic != MH_MAGIC_64) return NO;

    uintptr_t cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (!lc->cmdsize) break;
        if (lc->cmd == LC_ENCRYPTION_INFO_64) {
            struct encryption_info_command_64 *ei =
                (struct encryption_info_command_64 *)(uintptr_t)lc;
            if (!gCryptidTouched) {
                gOriginalCryptid = ei->cryptid;
                gCryptidTouched = YES;
            }
            if (ei->cryptid == 1) {
                gCryptidPatched = YES;
                return YES;
            }
            hm_protect_range(&ei->cryptid, sizeof(ei->cryptid),
                             VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
            ei->cryptid = 1;
            hm_protect_range(&ei->cryptid, sizeof(ei->cryptid), VM_PROT_READ);
            gCryptidPatched = (ei->cryptid == 1);
            return gCryptidPatched;
        }
        cur += lc->cmdsize;
    }
    return NO;
}

static BOOL hm_write_fake_receipt(void) {
    NSURL *receiptURL = [[NSBundle mainBundle] appStoreReceiptURL];
    if (!receiptURL) return NO;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *path = [receiptURL path];
    if (!path.length) return NO;
    NSString *dir = [path stringByDeletingLastPathComponent];

    if (![fm fileExistsAtPath:dir])
        [fm createDirectoryAtPath:dir
       withIntermediateDirectories:YES
                        attributes:nil
                             error:nil];

    if (![fm fileExistsAtPath:path]) {
        NSString *fakeData = @"nil";
        if ([fakeData writeToFile:path
                       atomically:YES
                         encoding:NSUTF8StringEncoding
                            error:nil])
            gReceiptCreated = YES;
    }
    gReceiptDone = [fm fileExistsAtPath:path];
    return gReceiptDone;
}

static void hm_apply_patches(void) {
    if (!gCryptidPatched) hm_patch_cryptid();
    if (!gReceiptDone) hm_write_fake_receipt();
}

// ---------------------------------------------------------------------------------------------
// Install / uninstall
// ---------------------------------------------------------------------------------------------

static BOOL hm_hook_method(Class cls, SEL sel, IMP replacement, IMP *origOut) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP prev = method_setImplementation(m, replacement);
    if (origOut) *origOut = prev;
    return prev != NULL;
}

static void hm_install_hooks(void) {
    if (gHooksInstalled) return;

    hm_resolve_symbols();
    hm_load_identity();
    if (!gDetectedTeamID.length) {
        NSString *team = hm_read_real_team_id();
        gDetectedTeamID = team ?: @"";
    }

    Class bundleClass = [NSBundle class];
    gHookedBundleID = hm_hook_method(bundleClass, @selector(bundleIdentifier),
                                     (IMP)hm_hook_bundleIdentifier,
                                     (IMP *)&orig_bundleIdentifier);
    gHookedInfoKey = hm_hook_method(bundleClass, @selector(objectForInfoDictionaryKey:),
                                    (IMP)hm_hook_objectForInfoDictionaryKey,
                                    (IMP *)&orig_objectForInfoDictionaryKey);
    gHookedInfoDict = hm_hook_method(bundleClass, @selector(infoDictionary),
                                     (IMP)hm_hook_infoDictionary,
                                     (IMP *)&orig_infoDictionary);

    struct hm_rebinding rb[2] = {
        {"SecTaskCopyValueForEntitlement", (void *)hm_hook_SecTaskCopyValueForEntitlement},
        {"SecCertificateCopySubjectSummary", (void *)hm_hook_SecCertificateCopySubjectSummary},
    };
    gSymPatched[0] = 0;
    gSymPatched[1] = 0;
    hm_rebind_all(rb, 2);

    gHooksInstalled = YES;
}

static void hm_uninstall_hooks(void) {
    if (!gHooksInstalled) return;

    // Put the original C functions back into the mach-o slots.
    if (real_SecTaskCopyValueForEntitlement && real_SecCertificateCopySubjectSummary) {
        struct hm_rebinding rb[2] = {
            {"SecTaskCopyValueForEntitlement", (void *)real_SecTaskCopyValueForEntitlement},
            {"SecCertificateCopySubjectSummary", (void *)real_SecCertificateCopySubjectSummary},
        };
        gSymPatched[0] = 0;
        gSymPatched[1] = 0;
        hm_rebind_all(rb, 2);
        gSymPatched[0] = 0;
        gSymPatched[1] = 0;
    }

    Class bundleClass = [NSBundle class];
    Method m;
    if (gHookedBundleID && orig_bundleIdentifier &&
        (m = class_getInstanceMethod(bundleClass, @selector(bundleIdentifier))))
        method_setImplementation(m, (IMP)orig_bundleIdentifier);
    if (gHookedInfoKey && orig_objectForInfoDictionaryKey &&
        (m = class_getInstanceMethod(bundleClass, @selector(objectForInfoDictionaryKey:))))
        method_setImplementation(m, (IMP)orig_objectForInfoDictionaryKey);
    if (gHookedInfoDict && orig_infoDictionary &&
        (m = class_getInstanceMethod(bundleClass, @selector(infoDictionary))))
        method_setImplementation(m, (IMP)orig_infoDictionary);
    gHookedBundleID = gHookedInfoKey = gHookedInfoDict = NO;

    // Restore cryptid and remove the receipt we created.
    if (gCryptidTouched && gCryptidPatched) {
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(0);
        if (header && header->magic == MH_MAGIC_64) {
            uintptr_t cur = (uintptr_t)header + sizeof(struct mach_header_64);
            for (uint32_t i = 0; i < header->ncmds; i++) {
                const struct load_command *lc = (const struct load_command *)cur;
                if (!lc->cmdsize) break;
                if (lc->cmd == LC_ENCRYPTION_INFO_64) {
                    struct encryption_info_command_64 *ei =
                        (struct encryption_info_command_64 *)(uintptr_t)lc;
                    hm_protect_range(&ei->cryptid, sizeof(ei->cryptid),
                                     VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                    ei->cryptid = gOriginalCryptid;
                    hm_protect_range(&ei->cryptid, sizeof(ei->cryptid), VM_PROT_READ);
                    break;
                }
                cur += lc->cmdsize;
            }
        }
        gCryptidPatched = NO;
    }
    if (gReceiptCreated) {
        NSURL *u = [[NSBundle mainBundle] appStoreReceiptURL];
        if (u.path.length) [[NSFileManager defaultManager] removeItemAtPath:u.path error:nil];
        gReceiptCreated = NO;
    }
    gReceiptDone = NO;

    gHooksInstalled = NO;
}

// ---------------------------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------------------------

void HMOODStoreSpoofSetEnabled(BOOL enabled) {
    gEnabled = enabled ? YES : NO;
    if (gEnabled) {
        hm_install_hooks();
        hm_apply_patches();
    } else {
        hm_uninstall_hooks();
    }
}

BOOL HMOODStoreSpoofIsEnabled(void) {
    return gEnabled;
}

void HMOODStoreSpoofTick(void) {
    if (!gEnabled) return;
    if (!gHooksInstalled) hm_install_hooks();
    if (!gCryptidPatched || !gReceiptDone) hm_apply_patches();
    // Images loaded after our constructor: retry the rebinding for missing symbols,
    // at most once every 2 seconds.
    if (gHooksInstalled && (gSymPatched[0] <= 0 || gSymPatched[1] <= 0)) {
        static CFAbsoluteTime lastRetry = 0;
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - lastRetry > 2.0) {
            lastRetry = now;
            struct hm_rebinding rb[2] = {
                {"SecTaskCopyValueForEntitlement", (void *)hm_hook_SecTaskCopyValueForEntitlement},
                {"SecCertificateCopySubjectSummary", (void *)hm_hook_SecCertificateCopySubjectSummary},
            };
            gSymPatched[0] = 0;
            gSymPatched[1] = 0;
            hm_rebind_all(rb, 2);
        }
    }
}

BOOL HMOODStoreSpoofBundleOK(void) {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier];
    return bid && [bid isEqualToString:gTargetIdentifier];
}

BOOL HMOODStoreSpoofInfoOK(void) {
    id v1 = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleIdentifier"];
    id v2 = [[NSBundle mainBundle] infoDictionary][@"CFBundleIdentifier"];
    return [v1 isEqualToString:gTargetIdentifier] && [v2 isEqualToString:gTargetIdentifier];
}

BOOL HMOODStoreSpoofEntitlementOK(void) {
    if (!gHooksInstalled || gSymPatched[0] <= 0) return NO;
    NSString *want = hm_application_identifier();
    if (!want.length) return NO;
    CFTypeRef v = hm_hook_SecTaskCopyValueForEntitlement(NULL, CFSTR("application-identifier"), NULL);
    BOOL ok = v && CFGetTypeID(v) == CFStringGetTypeID() &&
              [(__bridge NSString *)v isEqualToString:want];
    if (v) CFRelease(v);
    return ok;
}

BOOL HMOODStoreSpoofCertOK(void) {
    if (!gHooksInstalled || gSymPatched[1] <= 0) return NO;
    CFStringRef s = hm_hook_SecCertificateCopySubjectSummary(NULL);
    BOOL ok = s && [(__bridge NSString *)s isEqualToString:gTargetCertSummary];
    if (s) CFRelease(s);
    return ok;
}

BOOL HMOODStoreSpoofReceiptOK(void) {
    NSURL *u = [[NSBundle mainBundle] appStoreReceiptURL];
    if (!u || !u.path.length) return NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:u.path];
}

BOOL HMOODStoreSpoofCryptidOK(void) {
    return gCryptidPatched;
}

int HMOODStoreSpoofHookedCount(void) {
    int n = 0;
    if (gHookedBundleID) n++;
    if (gHookedInfoKey) n++;
    if (gHookedInfoDict) n++;
    if (gSymPatched[0] > 0) n++;
    if (gSymPatched[1] > 0) n++;
    return n;
}

int HMOODStoreSpoofTotalHooks(void) {
    return HMOOD_SPOOF_TOTAL_HOOKS;
}

BOOL HMOODStoreSpoofIsActive(void) {
    if (!gEnabled || !gHooksInstalled) return NO;
    if (!HMOODStoreSpoofBundleOK() || !HMOODStoreSpoofInfoOK()) return NO;
    // Without any known team id the entitlement part is a pass-through; treat the
    // symbol hook itself as enough in that case.
    if (!hm_team_id().length) return gSymPatched[0] > 0;
    return HMOODStoreSpoofEntitlementOK();
}

const char *HMOODStoreSpoofStatusLine(void) {
    static char buf[160];
    if (!gEnabled) {
        snprintf(buf, sizeof(buf), "spoof off");
        return buf;
    }
    if (HMOODStoreSpoofIsActive()) {
        if (hm_team_id().length)
            snprintf(buf, sizeof(buf), "ACTIVE %d/%d | id ok | ent ok",
                     HMOODStoreSpoofHookedCount(), HMOODStoreSpoofTotalHooks());
        else
            snprintf(buf, sizeof(buf), "ACTIVE %d/%d | id ok | ent n/a",
                     HMOODStoreSpoofHookedCount(), HMOODStoreSpoofTotalHooks());
        return buf;
    }
    if (!gHooksInstalled)
        snprintf(buf, sizeof(buf), "WAIT: hooks not installed");
    else if (!HMOODStoreSpoofBundleOK())
        snprintf(buf, sizeof(buf), "FAIL: bundle id");
    else if (!HMOODStoreSpoofInfoOK())
        snprintf(buf, sizeof(buf), "FAIL: info keys");
    else
        snprintf(buf, sizeof(buf), "FAIL: entitlement (team id?)");
    return buf;
}

const char *HMOODStoreSpoofTargetBundle(void) {
    return gTargetIdentifier ? gTargetIdentifier.UTF8String : "";
}

const char *HMOODStoreSpoofTargetTeam(void) {
    static char teamBuf[128];
    NSString *team = hm_team_id();
    if (!team.length) {
        teamBuf[0] = 0;
    } else {
        snprintf(teamBuf, sizeof(teamBuf), "%s", team.UTF8String ?: "");
    }
    return teamBuf;
}

void HMOODStoreSpoofSetIdentity(const char *bundleId, const char *teamId, const char *certSummary) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if (bundleId && bundleId[0])
        [d setObject:[NSString stringWithUTF8String:bundleId] forKey:kKeyBundleID];
    if (teamId)
        [d setObject:[NSString stringWithUTF8String:teamId] forKey:kKeyTeamID];
    if (certSummary && certSummary[0])
        [d setObject:[NSString stringWithUTF8String:certSummary] forKey:kKeyCertSummary];
    [d synchronize];
    hm_load_identity();
}

// ---------------------------------------------------------------------------------------------
// Constructor: apply the saved choice as early as possible (before the game checks anything).
// ---------------------------------------------------------------------------------------------

__attribute__((constructor)) static void HMOODStoreSpoofInit(void) {
    @autoreleasepool {
        hm_load_identity();
        NSNumber *stored = [NSUserDefaults.standardUserDefaults objectForKey:kKeyEnabled];
        const BOOL wanted = stored ? stored.boolValue : NO;
        AppStoreSpoofEnabled = wanted;
        if (wanted) HMOODStoreSpoofSetEnabled(YES);
    }
}
