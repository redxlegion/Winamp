#pragma once

/*

 macOS (x86_64 / arm64) implementation

 note: the "osx-amd64" directory serves every 64 bit apple architecture
       (x86_64 and arm64) - they share the same 64 bit little endian layout
       and the same atomic semantics.

*/

#include <stddef.h>
#include <stdint.h>
#include <inttypes.h>
#include <string.h>      /* memcmp, used by the GUID comparison operators */

#include <sys/types.h>   /* ssize_t */
#include <sys/socket.h> /* socklen_t (already provided by the system, do not redefine) */

// first, some standard int types
typedef unsigned int UINT;
typedef signed int SINT;

typedef unsigned char UCHAR;
typedef signed char SCHAR;

typedef uint32_t ARGB32;
typedef uint32_t RGB32;

typedef uint32_t ARGB24;
typedef uint32_t RGB24;

typedef uint16_t ARGB16;
typedef uint16_t RGB16;

typedef uint32_t FOURCC;

/* the xml implementation on macOS is libxml2, which is utf-8 based, so the
   "wide" xml string type is a plain (utf-8) char here - unlike windows,
   where it is wchar_t (utf-16).  the native string types are utf-8 as well. */
typedef char nsxml_char_t;
typedef char ns_char_t;
typedef char nsfilename_char_t;

#ifndef GUID_DEFINED
#define GUID_DEFINED

typedef struct _GUID
{
	uint32_t Data1;
	uint16_t Data2;
	uint16_t Data3;
	uint8_t Data4[8];
} GUID;
/*
#ifndef _REFCLSID_DEFINED
#define REFGUID const GUID &
#define _REFCLSID_DEFINED
#endif
*/
#endif

/* this is for GUID == and !=
   the windows build gets the comparison operators from <objbase.h>, macOS has
   no equivalent - so provide them here.  foundation/guid.h would define them
   as well, so _SYS_GUID_OPERATOR_EQ_ is defined to tell it that they are
   already available (and to avoid duplicate definitions). */
#ifndef _SYS_GUID_OPERATOR_EQ_
#define _SYS_GUID_OPERATOR_EQ_
#ifdef __cplusplus
static __inline int operator ==(const GUID &a, const GUID &b)
{
	return !memcmp(&a, &b, sizeof(GUID));
}
static __inline int operator !=(const GUID &a, const GUID &b)
{
	return !!memcmp(&a, &b, sizeof(GUID));
}
#endif
#endif

#ifndef GUID_EQUALS_DEFINED
#define GUID_EQUALS_DEFINED
#endif
