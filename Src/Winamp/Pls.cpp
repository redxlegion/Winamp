/** (c) Nullsoft, Inc.         C O N F I D E N T I A L
 ** Filename:
 ** Project:
 ** Description:
 ** Author:
 ** Created:
 **/
#include "Main.h"
#include <io.h>
#include <sys/stat.h>
#include "api.h"
#include "WinampPlaylist.h"
#include "../nu/AutoChar.h"
#include <strsafe.h>
#include "api/util/filedialog.h"

void saveplsfn(const wchar_t *_fn)
{
	int pos = PlayList_getPosition();
	PlayList_setposition(0);
	FILE *plsFile = _wfopen(_fn, L"wt");
	if(plsFile)
	{
		int x = 0;
		fprintf(plsFile, "[playlist]\r\n");
		for (;;)
		{
			int plspos = PlayList_getPosition();
			if (!PlayList_gethidden(plspos) && !PlayList_hasanycurtain(plspos))
			{
				wchar_t fnbuf[FILENAME_SIZE] = {0}, ftbuf[FILETITLE_SIZE] = {0};
				PlayList_getitem2W(plspos, fnbuf, ftbuf);
				PlayList_makerelative(_fn, fnbuf, 0);
				fprintf(plsFile, "File%d=%s\r\n", ++x, (char *)AutoChar(fnbuf));
				/*
				const char *sBrowser = PlayList_getbrowser(plspos);
				if (sBrowser)
					fprintf(plsFile, "Browser%d=%s\r\n", x, sBrowser);
					*/

				if (PlayList_getcached(plspos))
				{
					fprintf(plsFile, "Title%d=%s\r\n", x, (char *)AutoChar(ftbuf));
					fprintf(plsFile, "Length%d=%d\r\n", x, PlayList_getcurrentlength());
				}
				int repeat =  PlayList_getrepeatcount(plspos);
				if (repeat > 0)
					fprintf(plsFile, "Repeat%d=%d\r\n", x, repeat);
			}
			if (PlayList_advance(1) < 0) break;
		}
		fprintf(plsFile, "NumberOfEntries=%d\r\n", x);
		fprintf(plsFile, "Version=2\r\n");

		PlayList_setposition(pos);
		fclose(plsFile);
	}
	return ;
}

int loadpls(HWND hwnd, int whattodo)
{
	if (!playlistManager)
	{
		LPMessageBox(hwnd, IDS_PLAYLIST_SUPPORT_NOT_INSTALLED,IDS_PLAYLIST_LOAD_ERROR, MB_OK);
		return 0;
	}
	wchar_t filter[1024] = {0};
	playlistManager->GetFilterList(filter, 1024);
	wchar_t chosen[FILENAME_SIZE] = {0}, titleStr[128] = {0};

	static int q;
	int retv = 0;
	if (q) return 0;
	q = 1;

	UninitDragDrops();
	if (OpenFiles(DIALOG_PARENT(hMainWindow),
	              getStringW(whattodo == 1 ? IDS_ADD_PLAYLIST : IDS_OPEN_PLAYLIST, titleStr, 128),
	              WASABI_API_APP->path_getWorkingPath(), NULL, filter, false,
	              chosen, FILENAME_SIZE, NULL))
	{
		/* the folder that the list of the songs is in is the one that is worked in */
		wchar_t folder[MAX_PATH] = {0};
		StringCchCopyW(folder, MAX_PATH, chosen);
		wchar_t *slash = wcsrchr(folder, L'\\');
		if (slash)
		{
			*slash = 0;
			WASABI_API_APP->path_setWorkingPath(folder);
		}

		if (LoadPlaylist(chosen, whattodo, 0) != 0)
			retv = 0;
		else
			retv = 1;
	}
	q = 0;
	InitDragDrops();
	return retv;
}

static void checkplswritable(wchar_t *filename)
{
	if (!_waccess(filename, 0))
	{
		if (_waccess(filename, 2))
		{
			_wchmod(filename, _S_IREAD | _S_IWRITE);
		}
	}
}

int savepls(HWND hwnd)
{
	static wchar_t chosen[MAX_PATH] = {0};
	static int q;
	if (q) return 0;
	int ret = 0;
	q = 1;

	const wchar_t *filter = (LPCWSTR)SendMessageW(hMainWindow, WM_WA_IPC, 3, IPC_GET_PLAYLIST_EXTLISTW);

	if (SaveFile(hwnd, getStringW(IDS_SAVE_PLAYLIST, NULL, 0),
	             WASABI_API_APP->path_getWorkingPath(), NULL, L"m3u", filter,
	             chosen, MAX_PATH, _r_i("plsflt", 3)))
	{
		/* the folder that the list of the songs is in is the one that is worked in */
		wchar_t folder[MAX_PATH] = {0};
		StringCchCopyW(folder, MAX_PATH, chosen);
		wchar_t *slash = wcsrchr(folder, L'\\');
		if (slash)
		{
			*slash = 0;
			WASABI_API_APP->path_setWorkingPath(folder);
		}

		checkplswritable(chosen);
		q = 0;
		ret = 1;
		if (!_wcsicmp(extensionW(chosen), L"pls"))
		{
			DeleteFileW(chosen);
			saveplsfn(chosen);
		}
		else // if it's not PLS, then it's m3u or m3u8, both of which are handled by the same function
		{
			savem3ufn(chosen, 0, 0);
		}
	}

	q = 0;
	return ret;
}