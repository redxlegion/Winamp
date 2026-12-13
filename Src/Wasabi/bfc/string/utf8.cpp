#include "../precomp_wasabi_bfc.h"

#include "utf8.h"

// this STILL doesn't work perfectly but at least it decodes what we write out
// mostly just waiting on our wide character strategy

void COMEXP UTF8_to_ASCII(const char *in, char *out) {
  unsigned const char *src = (unsigned const char *)in;
  unsigned char *dst = (unsigned char *)out;
  *dst = 0;
  for (; *src; src++) {
    int c = *src;
    if ((c & 0x80) == 0) {
      *dst++ = c;
      continue;
    }
    if ((c & 224) != 192) continue;	// fuck you, we only check for single bytes
    int v = (c & 0x3) << 6;
    ++src;
    v |= *src & 0x3f;
    *dst++ = v;
  }
  *dst = 0;
}

/*
  The wide character width differs between platforms: Windows uses UTF-16,
  the POSIX platforms use UTF-32.  Rather than pull in a per-platform API we
  decode to code points and encode those into whichever representation the
  platform's wchar_t uses.
*/

#if WCHAR_MAX == 0xFFFF
#define WASABI_WCHAR_IS_UTF16 1
#else
#define WASABI_WCHAR_IS_UTF16 0
#endif

/*
  Decodes one code point from a UTF-8 sequence.

  Returns the number of bytes consumed, or 0 when the sequence is invalid.
  Surrogates and out of range code points are rejected.
*/
static int utf8_decode(const unsigned char *src, uint32_t *out)
{
	unsigned char c = src[0];

	if (c < 0x80)
	{
		*out = c;
		return 1;
	}

	int extra;
	uint32_t value;

	if ((c & 0xE0) == 0xC0)
	{
		extra = 1;
		value = c & 0x1F;
	}
	else if ((c & 0xF0) == 0xE0)
	{
		extra = 2;
		value = c & 0x0F;
	}
	else if ((c & 0xF8) == 0xF0)
	{
		extra = 3;
		value = c & 0x07;
	}
	else
	{
		return 0;
	}

	for (int i = 1; i <= extra; i++)
	{
		unsigned char cc = src[i];
		if ((cc & 0xC0) != 0x80) return 0;
		value = (value << 6) | (cc & 0x3F);
	}

	// reject overlong forms, surrogates and out of range code points
	if (extra == 1 && value < 0x80) return 0;
	if (extra == 2 && value < 0x800) return 0;
	if (extra == 3 && value < 0x10000) return 0;
	if (value > 0x10FFFF) return 0;
	if (value >= 0xD800 && value <= 0xDFFF) return 0;

	*out = value;
	return extra + 1;
}

/*
  Appends one code point to a wide string, honouring the platform's wchar_t
  width.  Returns the number of wide characters written.
*/
static int utf8_append_wchar(wchar_t *dest, size_t destsize, size_t pos, uint32_t cp)
{
#if WASABI_WCHAR_IS_UTF16
	if (cp >= 0x10000)
	{
		if (pos + 2 >= destsize) return 0;
		uint32_t v = cp - 0x10000;
		dest[pos++] = (wchar_t)(0xD800 + (v >> 10));
		dest[pos++] = (wchar_t)(0xDC00 + (v & 0x3FF));
		return 2;
	}
	if (pos + 1 >= destsize) return 0;
	dest[pos++] = (wchar_t)cp;
	return 1;
#else
	if (pos + 1 >= destsize) return 0;
	dest[pos++] = (wchar_t)cp;
	return 1;
#endif
}

wchar_t *COMEXP UTF8_to_WCHAR(const char *in)
{
	if (!in) return NULL;

	size_t inlen = strlen(in);
	// a UTF-8 sequence never expands to more wide characters than bytes
	size_t outsize = inlen + 1;
	wchar_t *out = (wchar_t *)malloc(outsize * sizeof(wchar_t));
	if (!out) return NULL;

	const unsigned char *src = (const unsigned char *)in;
	size_t pos = 0;
	while (*src)
	{
		uint32_t cp = 0;
		int used = utf8_decode(src, &cp);
		if (used == 0)
		{
			// invalid sequence: keep the byte as-is so that nothing is lost
			cp = *src;
			used = 1;
		}
		src += used;

		int written = utf8_append_wchar(out, outsize, pos, cp);
		if (written == 0)
		{
			// out of room; grow and retry
			size_t newsize = outsize * 2 + 2;
			wchar_t *bigger = (wchar_t *)realloc(out, newsize * sizeof(wchar_t));
			if (!bigger)
			{
				free(out);
				return NULL;
			}
			out = bigger;
			outsize = newsize;
			written = utf8_append_wchar(out, outsize, pos, cp);
			if (written == 0)
			{
				free(out);
				return NULL;
			}
		}
		pos += written;
	}
	out[pos] = 0;
	return out;
}

char *COMEXP WCHAR_to_UTF8(const wchar_t *in)
{
	if (!in) return NULL;

	size_t inlen = wcslen(in);
	// every UTF-16 unit needs at most 3 UTF-8 bytes, every UTF-32 unit at
	// most 4; 4 is the safe bound for both
	size_t outsize = inlen * 4 + 1;
	char *out = (char *)malloc(outsize);
	if (!out) return NULL;

	size_t pos = 0;
	for (size_t i = 0; i < inlen; i++)
	{
		uint32_t cp = (uint32_t)in[i];

#if WASABI_WCHAR_IS_UTF16
		if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < inlen)
		{
			uint32_t low = (uint32_t)in[i + 1];
			if (low >= 0xDC00 && low <= 0xDFFF)
			{
				cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
				i++;
			}
			else
			{
				cp = 0xFFFD;
			}
		}
		else if (cp >= 0xD800 && cp <= 0xDFFF)
		{
			cp = 0xFFFD;
		}
#endif

		if (cp > 0x10FFFF) cp = 0xFFFD;

		if (cp < 0x80)
		{
			out[pos++] = (char)cp;
		}
		else if (cp < 0x800)
		{
			out[pos++] = (char)(0xC0 | (cp >> 6));
			out[pos++] = (char)(0x80 | (cp & 0x3F));
		}
		else if (cp < 0x10000)
		{
			out[pos++] = (char)(0xE0 | (cp >> 12));
			out[pos++] = (char)(0x80 | ((cp >> 6) & 0x3F));
			out[pos++] = (char)(0x80 | (cp & 0x3F));
		}
		else
		{
			out[pos++] = (char)(0xF0 | (cp >> 18));
			out[pos++] = (char)(0x80 | ((cp >> 12) & 0x3F));
			out[pos++] = (char)(0x80 | ((cp >> 6) & 0x3F));
			out[pos++] = (char)(0x80 | (cp & 0x3F));
		}
	}
	out[pos] = 0;
	return out;
}
