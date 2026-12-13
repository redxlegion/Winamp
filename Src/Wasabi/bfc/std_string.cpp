#include "std_string.h"
#include <bfc/assert.h>
#include <wctype.h>

/*
  Portable implementations of the Wasabi string API.

  These used to be Windows-only (lstrcmpiW / CompareStringW / CharUpperW and
  friends); the macOS port used to carry a separate, incomplete copy in
  bfc/platform/std_string_osx.cpp.  Everything here is expressed in terms of
  the C/C++ standard library so that a single implementation serves every
  platform.

  The Windows behaviour is preserved exactly where it is observable:
    - WCSICMP/WCSNICMP compare case-insensitively without regard to locale.
    - WCSICMP returns -1/0/1.
*/

static int wasabi_wcsicmp(const wchar_t *str1, const wchar_t *str2)
{
	while (*str1 && *str2)
	{
		wint_t c1 = towlower(*str1);
		wint_t c2 = towlower(*str2);
		if (c1 < c2) return -1;
		if (c1 > c2) return 1;
		str1++;
		str2++;
	}
	if (!*str1 && !*str2) return 0;
	return *str1 ? 1 : -1;
}

static int wasabi_wcsnicmp(const wchar_t *str1, const wchar_t *str2, size_t len)
{
	while (*str1 && *str2 && len)
	{
		wint_t c1 = towlower(*str1);
		wint_t c2 = towlower(*str2);
		if (c1 < c2) return -1;
		if (c1 > c2) return 1;
		str1++;
		str2++;
		len--;
	}
	if (!len) return 0;
	if (!*str1 && !*str2) return 0;
	return *str1 ? 1 : -1;
}

int WCSICOLL(const wchar_t *str1, const wchar_t *str2)
{
#ifdef __APPLE__
	// macOS has a real locale-aware collator; use it so that sorting matches
	// the platform's expectations rather than a plain codepoint compare.
	CFStringRef cfstr1 = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str1,
	                                             wcslen(str1) * sizeof(wchar_t), kCFStringEncodingUTF32, false);
	CFStringRef cfstr2 = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str2,
	                                             wcslen(str2) * sizeof(wchar_t), kCFStringEncodingUTF32, false);
	if (cfstr1 && cfstr2)
	{
		CFComparisonResult result = CFStringCompare(cfstr1, cfstr2,
		                                            kCFCompareCaseInsensitive | kCFCompareNonliteral);
		CFRelease(cfstr1);
		CFRelease(cfstr2);
		switch (result)
		{
			case kCFCompareLessThan: return -1;
			case kCFCompareEqualTo: return 0;
			default: return 1;
		}
	}
	if (cfstr1) CFRelease(cfstr1);
	if (cfstr2) CFRelease(cfstr2);
#endif
	return wasabi_wcsicmp(str1, str2);
}

bool WCSIPREFIX(const wchar_t *str1, const wchar_t *prefix)
{
	size_t len = wcslen(prefix);
	return wasabi_wcsnicmp(str1, prefix, len) == 0;
}

int WCSICMP(const wchar_t *str1, const wchar_t *str2)
{
	// WCSICMP is supposed to be used for string-lookup kinds of code, so we need to make sure it's done in a non-locale-aware way
	return wasabi_wcsicmp(str1, str2);
}

int WCSNICMP(const wchar_t *str1, const wchar_t *str2, size_t len)
{
	return wasabi_wcsnicmp(str1, str2, len);
}

wchar_t *WCSTOK(wchar_t *str, const wchar_t *sep, wchar_t **last)
{
	return wcstok(str, sep, last);
}

bool ISALPHA(wchar_t alpha)
{
	return iswalpha(alpha) != 0;
}

bool ISDIGIT(wchar_t digit)
{
	return iswdigit(digit) != 0;
}

bool ISSPACE(wchar_t space)
{
	return iswspace(space) != 0;
}

bool ISPUNCT(wchar_t punct)
{
	return iswpunct(punct) != 0;
}

char *STRSTR(const char *str1, const char *str2) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
  ASSERT(str1 != str2);
  return const_cast<char *>(strstr(str1, str2));
}

wchar_t *WCSCASESTR(const wchar_t *str1, const wchar_t *str2)
{
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
  wchar_t *p;
  size_t len = wcslen(str2);
  for (p = (wchar_t *)str1; *p; p++)
	{
    if (!wasabi_wcsnicmp(p, str2, len))
			return p;
  }
  return NULL;
}

void STRCPY(char *dest, const char *src) {
  ASSERT(dest != NULL);
  ASSERT(src != NULL);
  ASSERT(dest != src);
  strcpy(dest, src); // NOLINT(clang-analyzer-security.insecureAPI.strcpy) the buffer is the size the caller needs
//INLINE
}

void STRNCPY(char *dest, const char *src, int maxchar) {
  ASSERT(dest != NULL);
  ASSERT(src != NULL);
  strncpy(dest, src, maxchar);
//INLINE
}

void WCSCPYN(wchar_t *dest, const wchar_t *src, size_t maxchar)
{
	ASSERT(dest != NULL);
  ASSERT(src != NULL);
  if (maxchar == 0) return;
  wcsncpy(dest, src, maxchar - 1);
  dest[maxchar - 1] = 0;
}

char *STRCHR(const char *str, int c) {
  ASSERT(str != NULL);
  return const_cast<char *>(strchr(str, c));
//INLINE
}

void STRCAT(char *dest, const char *append) {
  ASSERT(dest != NULL);
  ASSERT(append != NULL);
  ASSERT(dest != append);
  strcat(dest, append); // NOLINT(clang-analyzer-security.insecureAPI.strcpy) the buffer is the size the caller needs
}

unsigned long STRTOUL(const char *s, char **p, int rx) {
  ASSERT(s != NULL);
  ASSERT(p != NULL);
  return strtoul(s,p,rx);
}

wchar_t *WCSDUP(const wchar_t *ptr)
{
  if (ptr == NULL) return NULL;
  size_t size = wcslen(ptr);
  wchar_t *ret = (wchar_t *)MALLOC((size + 1) * sizeof(wchar_t));
  if (ret != NULL)
	{
		WCSCPYN(ret, ptr, size+1);
  }
  return ret;
}

int STRLEN(const char *str) {
  ASSERT(str != NULL);
  return (int)strlen(str);
}

int STRCMP(const char *str1, const char *str2) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
  return strcmp(str1, str2);
}

int STRCMPSAFE(const char *str1, const char *str2, const char *defval1, const char *defval2) {
  if (str1 == NULL) str1 = defval1;
  if (str2 == NULL) str2 = defval2;
  return STRCMP(str1, str2);
}

int WCSCMPSAFE(const wchar_t *str1, const wchar_t *str2, const wchar_t *defval1, const wchar_t *defval2) {
  if (str1 == NULL) str1 = defval1;
  if (str2 == NULL) str2 = defval2;
  return wcscmp(str1, str2);
}
int STRICMP(const char *str1, const char *str2) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
#ifdef WIN32
  return _stricmp(str1, str2);
#else
  return strcasecmp(str1, str2);
#endif
}

int STRICMPSAFE(const char *str1, const char *str2, const char *defval1, const char *defval2) {
  if (str1 == NULL) str1 = defval1;
  if (str2 == NULL) str2 = defval2;
  return STRICMP(str1, str2);
}

int WCSICMPSAFE(const wchar_t *str1, const wchar_t *str2, const wchar_t *defval1, const wchar_t *defval2)
{
  if (str1 == NULL) str1 = defval1;
  if (str2 == NULL) str2 = defval2;
  return WCSICMP(str1, str2);
}


int WCSEQLSAFE(const wchar_t *str1, const wchar_t *str2, const wchar_t *defval1, const wchar_t *defval2) {
  return !WCSCMPSAFE(str1, str2, defval1, defval2);
}

int STRCASEEQLSAFE(const char *str1, const char *str2, const char *defval1, const char *defval2) {
  return !STRICMPSAFE(str1, str2, defval1, defval2);
}

int WCSCASEEQLSAFE(const wchar_t *str1, const wchar_t *str2, const wchar_t *defval1, const wchar_t *defval2)
{
  return !WCSICMPSAFE(str1, str2, defval1, defval2);
}



//FG> sorry brennan, this need to not be a const :)
void STRTOUPPER(char *p)
{
	if (!p) return;
	while (*p)
	{
		*p = (char)toupper((unsigned char)*p);
		p++;
	}
}

void STRTOLOWER(char *p)
{
	if (!p) return;
	while (*p)
	{
		*p = (char)tolower((unsigned char)*p);
		p++;
	}
}

void WCSTOUPPER(wchar_t *p)
{
	if (!p) return;
	while (*p)
	{
		*p = (wchar_t)towupper(*p);
		p++;
	}
}

void KEYWORDUPPER(wchar_t *p)
{
	if (!p) return;
	while (*p)
	{
		*p = (wchar_t)towupper(*p);
		p++;
	}
}

void WCSTOLOWER(wchar_t *p)
{
	if (!p) return;
	while (*p)
	{
		*p = (wchar_t)towlower(*p);
		p++;
	}
}

int STRNICMP(const char *str1, const char *str2, int l) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);

  ASSERT(l>=0);
  while (TOUPPER(*str1) == TOUPPER(*str2) && *str1 != 0 && *str2 != 0 && l--)
    str1++, str2++;
  if (l == 0) return 0;
  return (*str2 - *str1);
}

int STRNCASEEQL(const char *str1, const char *str2, int l) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
  return STRNICMP(str1, str2, l) == 0;
}

int STREQL(const char *str1, const char *str2) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
  return (strcmp(str1, str2) == 0);
}

int STRCASEEQL(const char *str1, const char *str2) {
  ASSERT(str1!=NULL);
  ASSERT(str2!=NULL);
#ifdef WIN32
  return (_stricmp(str1, str2)==0);
#else
  return (strcasecmp(str1, str2)==0);
#endif
}
