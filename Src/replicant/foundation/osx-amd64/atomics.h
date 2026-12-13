/*

 macOS (x86_64 / arm64) implementation

 the semantics match the win64 implementation exactly:
   - nx_atomic_inc/nx_atomic_dec/nx_atomic_dec_release return the NEW value
   - nx_atomic_add/nx_atomic_sub return the value that was in *addr BEFORE
     the operation (like InterlockedExchangeAdd)
   - nx_atomic_cmpxchg_pointer returns 1 if the swap happened, 0 otherwise

 the __atomic builtins are used (instead of <stdatomic.h>) so that the header
 also works when the translation unit is compiled as c++17.

*/

#pragma once
#include "../../foundation/types.h"

#ifdef __cplusplus
#define NX_ATOMIC_INLINE inline
#else
#define NX_ATOMIC_INLINE
#endif

NX_ATOMIC_INLINE static size_t nx_atomic_inc(volatile size_t *addr)
{
	return __atomic_add_fetch(addr, 1, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static size_t nx_atomic_dec(volatile size_t *addr)
{
	return __atomic_sub_fetch(addr, 1, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static size_t nx_atomic_dec_release(volatile size_t *addr)
{
	return __atomic_sub_fetch(addr, 1, __ATOMIC_RELEASE);
}

NX_ATOMIC_INLINE static void nx_atomic_write(size_t value, volatile size_t *addr)
{
	__atomic_store_n(addr, value, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static void nx_atomic_write_pointer(void *value, void *volatile *addr)
{
	__atomic_store_n(addr, value, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static size_t nx_atomic_add(size_t value, volatile size_t *addr)
{
	return __atomic_fetch_add(addr, value, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static size_t nx_atomic_sub(size_t value, volatile size_t *addr)
{
	return __atomic_fetch_sub(addr, value, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static void *nx_atomic_swap_pointer(void *value, void *volatile *addr)
{
	return __atomic_exchange_n(addr, value, __ATOMIC_SEQ_CST);
}

NX_ATOMIC_INLINE static int nx_atomic_cmpxchg_pointer(void *oldvalue, void *newvalue, void *volatile *addr)
{
	void *expected = oldvalue;
	return __atomic_compare_exchange_n(addr, &expected, newvalue, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST) ? 1 : 0;
}

/* 64 bit compare and exchange - the win64 header has this commented out (which
   is why nu/LockFreeFIFO.cpp is excluded from the win64 build), but the
   portable implementation in nu/LockFreeFIFO.cpp needs it, so provide it. */
NX_ATOMIC_INLINE static int nx_atomic_cmpxchg2(int64_t oldvalue, int64_t newvalue, volatile int64_t *addr)
{
	return __atomic_compare_exchange_n(addr, &oldvalue, newvalue, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST) ? 1 : 0;
}
