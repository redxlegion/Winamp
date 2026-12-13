#ifndef __CONFIG_TYPES_H__
#define __CONFIG_TYPES_H__

/*
  The types of the ogg for macOS.  The file of the ogg has this in it as
  a template, and the build of it fills it in.  The types of macOS are
  known, so they are written here.
*/

#define INCLUDE_INTTYPES_H 0
#define INCLUDE_STDINT_H 1
#define INCLUDE_SYS_TYPES_H 0

#if INCLUDE_INTTYPES_H
#  include <inttypes.h>
#endif
#if INCLUDE_STDINT_H
#  include <stdint.h>
#endif
#if INCLUDE_SYS_TYPES_H
#  include <sys/types.h>
#endif

typedef short          ogg_int16_t;
typedef unsigned short ogg_uint16_t;
typedef int            ogg_int32_t;
typedef unsigned int   ogg_uint32_t;
typedef long long      ogg_int64_t;
typedef unsigned long long ogg_uint64_t;

#endif
