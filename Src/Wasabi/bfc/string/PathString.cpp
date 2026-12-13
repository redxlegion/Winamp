#include "PathString.h"

#ifdef _WIN32
#include <shlwapi.h>
#endif

#ifndef _WIN32
static const wchar_t PATH_SEP = L'/';

static bool path_is_separator(wchar_t c)
{
	return c == L'/' || c == L'\\';
}

/*
  Portable equivalent of PathCombineW().
*/
static void path_combine(wchar_t *out, size_t outsize, const wchar_t *directory, const wchar_t *filename)
{
	if (!filename)
		filename = L"";

	if (!directory || !*directory)
	{
		wcsncpy(out, filename, outsize - 1);
		out[outsize - 1] = 0;
		return;
	}

	// an absolute file name wins over the directory
	if (path_is_separator(*filename))
	{
		wcsncpy(out, filename, outsize - 1);
		out[outsize - 1] = 0;
		return;
	}

	// copy the directory, dropping any trailing separators
	size_t dirlen = wcslen(directory);
	while (dirlen > 0 && path_is_separator(directory[dirlen - 1]))
		dirlen--;

	size_t pos = 0;
	while (pos < dirlen && pos + 1 < outsize)
	{
		out[pos] = directory[pos];
		pos++;
	}

	if (pos + 1 < outsize)
		out[pos++] = PATH_SEP;

	for (const wchar_t *p = filename; *p && pos + 1 < outsize; p++)
		out[pos++] = *p;

	out[pos] = 0;
}
#endif

PathString::PathString(const wchar_t *directory, const wchar_t *filename)
{
#ifdef _WIN32
	PathCombineW(path, directory, filename);
#else
	path_combine(path, MAX_PATH, directory, filename);
#endif
}
