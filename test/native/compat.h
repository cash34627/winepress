#pragma once
#include <stdlib.h>
#ifdef __cplusplus
#include <optional>
#include <algorithm>
#endif
/* two calls of Windows that the engine makes without its own wrapper */
#include <time.h>
#include <unistd.h>
static inline unsigned int GetCurrentProcessId(void) { return (unsigned int)getpid(); }
static inline unsigned long long GetTickCount64(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000; }
