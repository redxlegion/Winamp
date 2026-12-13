#ifndef _INTARRAY_H
#define _INTARRAY_H

#include <bfc/common.h>
#include <bfc/named.h>
#include <bfc/ptrlist.h>

class IntArray 
{
public:
  static int read(const wchar_t *name, int *x1, int *x2=nullptr, int *x3=nullptr, int *x4=nullptr, int *x5=nullptr, int *x6=nullptr, int *x7=nullptr, int *x8=nullptr);
  static void write(const wchar_t *name, int x1);
  static void write(const wchar_t *name, int x1, int x2);
  static void write(const wchar_t *name, int x1, int x2, int x3);
  static void write(const wchar_t *name, int x1, int x2, int x3, int x4);
};

#endif
