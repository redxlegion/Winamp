#pragma once

#include <pthread.h>

/* NX_API normally comes from nx/nxapi.h, which dispatches to a per platform
   header (nx/osx/nxapi.h on macOS).  That platform header is not part of this
   tree yet, so fall back to a local definition - it stays compatible with the
   platform one (which is only allowed to define NX_API if not already set). */
#ifndef NX_API
#define NX_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

	typedef struct nx_once_s
	{
		volatile int status;
		pthread_mutex_t critical_section;
	} nx_once_value_t, *nx_once_t;

#define NX_ONCE_API

	NX_API void NXOnce(nx_once_t once, int (NX_ONCE_API *init_fn)(nx_once_t, void *, void **), void *param);
	NX_API void NXOnceInit(nx_once_t once);

#ifdef __cplusplus
}
#endif
