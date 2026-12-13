#ifndef NULLSOFT_BFC_PATHSTRING_H
#define NULLSOFT_BFC_PATHSTRING_H

#include <bfc/platform/types.h>

/*
  Joins a directory and a file name into a single path.

  This used to be a thin wrapper around the Win32 PathCombineW(); the
  portable implementation below follows the same rules:
    - an empty directory yields the file name on its own
    - an absolute file name replaces the directory entirely
    - otherwise the two are joined with a single separator
*/
class PathString
{
public:
	PathString(const wchar_t *directory, const wchar_t *filename);

	const wchar_t *getPath() const { return path; }
private:
	wchar_t path[MAX_PATH];
};

#endif
