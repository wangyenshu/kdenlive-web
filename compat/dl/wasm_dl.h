/* Static replacement for dlopen()/dlsym(): modules are linked into the binary and
 * looked up by the basename of the (empty) marker file found in the virtual filesystem. */
#pragma once
#include <dlfcn.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { const char *name; void *ptr; } wasm_dl_symbol;
typedef struct { const char *name; const wasm_dl_symbol *symbols; } wasm_dl_module;
extern const wasm_dl_module wasm_dl_modules[]; /* generated; NULL terminated */
void *wasm_dlopen(const char *path, int flags);
void *wasm_dlsym(void *handle, const char *symbol);
int wasm_dlclose(void *handle);
char *wasm_dlerror(void);
#ifdef __cplusplus
}
#endif
#ifndef WASM_DL_IMPL
#define dlopen wasm_dlopen
#define dlsym wasm_dlsym
#define dlclose wasm_dlclose
#define dlerror wasm_dlerror
#endif
