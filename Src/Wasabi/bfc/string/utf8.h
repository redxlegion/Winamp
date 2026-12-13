#ifndef _UTF8_H
#define _UTF8_H

#include <bfc/common.h>

void COMEXP UTF8_to_ASCII(const char *in, char *out);

/*
  Converts a UTF-8 string into a freshly allocated wide string.

  On Windows the wide string is UTF-16, on the POSIX platforms it is UTF-32,
  matching the platform's wchar_t.  The result has to be released with
  free(); NULL is returned when the input cannot be converted.
*/
wchar_t *COMEXP UTF8_to_WCHAR(const char *in);

/*
  Converts a wide string into a freshly allocated UTF-8 string.
  The result has to be released with free(); NULL is returned when the input
  cannot be converted.
*/
char *COMEXP WCHAR_to_UTF8(const wchar_t *in);

#endif
