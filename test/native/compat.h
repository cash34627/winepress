#pragma once
#include <stdlib.h>
#ifdef __cplusplus
#include <optional>
#include <algorithm>
#endif
/* calls of Windows that the engine makes without its own wrapper */
#include <stdio.h>
#include <time.h>
#include <wchar.h>
static inline FILE *_wfopen(const wchar_t *path, const wchar_t *how) { return NULL; } /* no overlay reads the note here */
static inline unsigned long long GetTickCount64(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000; }
