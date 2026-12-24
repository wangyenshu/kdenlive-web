#define WASM_DL_IMPL
#include "wasm_dl.h"
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
static _Thread_local char err[256];
static _Thread_local int has_err;
void *wasm_dlopen(const char *path, int flags)
{
    (void) flags;
    const char *base = strrchr(path, '/');
    base = base ? base + 1 : path;
    size_t len = strcspn(base, ".");
    for (const wasm_dl_module *m = wasm_dl_modules; m->name; m++)
        if (strlen(m->name) == len && !strncmp(m->name, base, len)) {
            struct stat st; /* keep the filesystem semantics callers rely on */
            if (base != path && stat(path, &st)) break;
            return (void *) m;
        }
    snprintf(err, sizeof(err), "%s: not linked into this binary", path);
    has_err = 1;
    return NULL;
}
void *wasm_dlsym(void *handle, const char *symbol)
{
    if (handle)
        for (const wasm_dl_symbol *s = ((const wasm_dl_module *) handle)->symbols; s->name; s++)
            if (!strcmp(s->name, symbol) && s->ptr) return s->ptr;
    snprintf(err, sizeof(err), "undefined symbol: %s", symbol);
    has_err = 1;
    return NULL;
}
int wasm_dlclose(void *handle) { (void) handle; return 0; }
char *wasm_dlerror(void) { if (!has_err) return NULL; has_err = 0; return err; }
