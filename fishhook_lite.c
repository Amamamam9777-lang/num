// fishhook_lite.c — минимальный rebind GOT/lazy-ptr в одном образе.
#include "fishhook_lite.h"

#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <mach/mach.h>
#include <mach/mach_host.h>
#include <sys/mman.h>
#include <stdint.h>
#include <string.h>

#ifndef S_LAZY_SYMBOL_POINTERS
#define S_LAZY_SYMBOL_POINTERS 0x7
#endif
#ifndef S_NON_LAZY_SYMBOL_POINTERS
#define S_NON_LAZY_SYMBOL_POINTERS 0x6
#endif

static void ab_set_prot(void *addr, size_t len, vm_prot_t prot) {
    vm_size_t ps = 0;
    host_page_size(mach_host_self(), &ps);
    if (!ps) ps = 0x4000;
    uintptr_t a = (uintptr_t)addr & ~(uintptr_t)(ps - 1);
    uintptr_t e = ((uintptr_t)addr + len + ps - 1) & ~(uintptr_t)(ps - 1);
    vm_protect(mach_task_self(), (vm_address_t)a, (vm_size_t)(e - a), false, prot);
}

static int rebind_one(const struct mach_header_64 *mh, intptr_t slide,
                      struct ab_rebinding *binds, int count) {
    const struct symtab_command *symtab = NULL;
    const struct dysymtab_command *dysym = NULL;
    const struct segment_command_64 *linkedit = NULL;

    const uint8_t *cur = (const uint8_t *)mh + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize < sizeof(struct load_command)) break;
        switch (lc->cmd) {
            case LC_SYMTAB:
                symtab = (const struct symtab_command *)lc;
                break;
            case LC_DYSYMTAB:
                dysym = (const struct dysymtab_command *)lc;
                break;
            case LC_SEGMENT_64: {
                const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
                if (strcmp(seg->segname, "__LINKEDIT") == 0) linkedit = seg;
                break;
            }
            default:
                break;
        }
        cur += lc->cmdsize;
    }
    if (!symtab || !dysym || !linkedit) return 0;

    intptr_t le_base = slide + (intptr_t)linkedit->vmaddr;
    const struct nlist_64 *syms =
        (const struct nlist_64 *)(le_base + (intptr_t)(symtab->symoff - linkedit->fileoff));
    const char *strtab = (const char *)(le_base + (intptr_t)(symtab->stroff - linkedit->fileoff));
    const uint32_t *indirect =
        (const uint32_t *)(le_base + (intptr_t)(dysym->indirectsymoff - linkedit->fileoff));

    int patched = 0;

    cur = (const uint8_t *)mh + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize < sizeof(struct load_command)) break;

        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            const struct section_64 *sect = (const struct section_64 *)(seg + 1);

            for (uint32_t s = 0; s < seg->nsects; s++, sect++) {
                uint32_t type = sect->flags & 0xff;
                if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS)
                    continue;
                if (sect->size == 0) continue;

                void **slots = (void **)(slide + (intptr_t)sect->addr);
                uint32_t nslots = (uint32_t)(sect->size / sizeof(void *));

                ab_set_prot(slots, (size_t)sect->size, VM_PROT_READ | VM_PROT_WRITE);

                for (uint32_t j = 0; j < nslots; j++) {
                    uint32_t si = indirect[sect->reserved1 + j];
                    if (si == INDIRECT_SYMBOL_LOCAL || si == INDIRECT_SYMBOL_ABS) continue;
                    const char *name = strtab + syms[si].n_un.n_strx;

                    for (int b = 0; b < count; b++) {
                        if (strcmp(name, binds[b].name) != 0) continue;
                        if (binds[b].replaced && *binds[b].replaced == NULL)
                            *binds[b].replaced = slots[j];
                        slots[j] = binds[b].replacement;
                        patched++;
                        break;
                    }
                }
            }
        }
        cur += lc->cmdsize;
    }
    return patched;
}

int ab_rebind_image(const char *image_substr, struct ab_rebinding *binds, int count) {
    int total = 0;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, image_substr)) continue;
        const struct mach_header *hdr = _dyld_get_image_header(i);
        if (!hdr || hdr->magic != MH_MAGIC_64) continue;
        total += rebind_one((const struct mach_header_64 *)hdr,
                            _dyld_get_image_vmaddr_slide(i), binds, count);
    }
    return total;
}
