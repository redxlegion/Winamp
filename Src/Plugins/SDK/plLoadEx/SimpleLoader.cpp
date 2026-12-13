#include "SimpleLoader.h"
#include <stdio.h>
#include <wchar.h>
#include <stdlib.h>
#include <bfc/string/utf8.h>
int SimpleLoader::Load(const wchar_t *filename, ifc_playlistloadercallback *playlist)
{
	/* macOS has no wide character version of fopen(), the path is
	   transcoded instead */
	char *utf8filename = WCHAR_to_UTF8(filename);
	FILE *simpleFile = utf8filename ? fopen(utf8filename, "rt") : NULL;
	if (utf8filename)
		free(utf8filename);
	if (simpleFile)
	{
		wchar_t nextFile[1024];
		while (!feof(simpleFile))
		{
			if (fgetws(nextFile, 1024, simpleFile))
				playlist->OnFile(nextFile, 0, -1, 0);
		}
		return IFC_PLAYLISTLOADER_SUCCESS;
	}

	return IFC_PLAYLISTLOADER_FAILED;
	
}

// Define the dispatch table
#define CBCLASS SimpleLoader
START_DISPATCH;
CB(IFC_PLAYLISTLOADER_LOAD, Load)
END_DISPATCH;
#undef CBCLASS