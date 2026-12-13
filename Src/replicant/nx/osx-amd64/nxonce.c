#include "nxonce.h"
#include "foundation/error.h"

/* the windows implementation relies on the strict(ish) memory ordering of the
   amd64/x86 processors - on weakly ordered architectures (arm64) the
   "status" flag has to be published with a release store and read with an
   acquire load, otherwise a thread can observe status == 1 before the stores
   performed by init_fn are visible to it.
   see http://www.aristeia.com/Papers/DDJ_Jul_Aug_2004_revised.pdf */

void NXOnce(nx_once_t once, int (NX_ONCE_API *init_fn)(nx_once_t, void *, void **), void *param)
{
	if (__atomic_load_n(&once->status, __ATOMIC_ACQUIRE))
		return;

	pthread_mutex_lock(&once->critical_section);
	if (__atomic_load_n(&once->status, __ATOMIC_ACQUIRE))
	{
		pthread_mutex_unlock(&once->critical_section);
		return;
	}

	init_fn(once, param, 0);
	/* release: everything init_fn wrote is visible to any thread that sees
	   status == 1 from now on */
	__atomic_store_n(&once->status, 1, __ATOMIC_RELEASE);
	pthread_mutex_unlock(&once->critical_section);
}

void NXOnceInit(nx_once_t once)
{
	__atomic_store_n(&once->status, 0, __ATOMIC_RELAXED);
	pthread_mutex_init(&once->critical_section, NULL);
}
