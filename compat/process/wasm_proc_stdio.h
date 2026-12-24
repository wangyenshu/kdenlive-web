/* Force-included when compiling melt and the FFmpeg tools. Redirects stdio to the owning process and disables signals. */
#pragma once
#include <pthread.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#ifdef __cplusplus
extern "C" {
#endif
int wasm_proc_fprintf(FILE *f, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
int wasm_proc_fputs(const char *s, FILE *f);
int wasm_proc_thread_create(pthread_t *t, const pthread_attr_t *a, void *(*fn)(void *), void *arg);
#ifdef __cplusplus
}
#endif
#define fprintf wasm_proc_fprintf
#define printf(...) wasm_proc_fprintf(stdout, __VA_ARGS__)
#define fputs wasm_proc_fputs
#define pthread_create wasm_proc_thread_create
#define signal(a, b) ((void) 0)
#define raise(a) ((void) 0)
