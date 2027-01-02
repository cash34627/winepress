#pragma once
#include <stdlib.h>
#ifdef __cplusplus
#include <optional>
#include <algorithm>
#endif
/* a call of Windows that the engine makes without its own wrapper */
#include <time.h>
static inline unsigned long long GetTickCount64(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000; }
