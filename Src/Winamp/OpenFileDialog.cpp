/** (c) Nullsoft, Inc.         C O N F I D E N T I A L
 ** Filename:
 ** Project:
 ** Description:
 ** Author:
 ** Created:
 **/

#include "main.h"
#include "resource.h"
#include "strutil.h"
#include "../nu/AutoChar.h"
#include "api.h"
#include <shlwapi.h>
#include <shobjidl.h>
#include "api/util/filedialog.h"

void getNewFile(int clearlist, HWND hwnd, const wchar_t *path) // if clearlist is 1, playlist is cleared
{
	wchar_t titleStr[128] = {0};

	static int q;
	if (q) return;
	q = 1;

	if (hwnd == hMainWindow)
		UninitDragDrops();

	/* the files that are chosen are given to the player one by one */
	wchar_t chosen[MAX_PATH] = {0};
	std::vector<std::wstring> files;
	wchar_t *filter = in_getfltstrW(FALSE);

	bool got = OpenFiles(hwnd, getStringW((clearlist ? IDS_OFD_OPEN_FILES : IDS_OFD_ADD_FILES_TO_PLAYLIST), titleStr, 128),
	                     path ? path : WASABI_API_APP->path_getWorkingPath(),
	                     NULL, filter, true, chosen, MAX_PATH, &files);

	GlobalFree(filter);

	if (got)
	{
		/* the folder that the files are in is the one that is worked in */
		wchar_t folder[MAX_PATH] = {0};
		StringCchCopyW(folder, MAX_PATH, files[0].c_str());
		wchar_t *slash = wcsrchr(folder, L'\\');
		if (slash)
		{
			*slash = 0;
			WASABI_API_APP->path_setWorkingPath(folder);
		}

		int sp;
		if (clearlist)
		{
			sp = 0; PlayList_delete();
		}
		else sp = PlayList_getlength();

		if (files.size() > 1)
		{
			/* the list of the files is given to the player the way it wants it */
			size_t size = 0;
			for (size_t at = 0; at < files.size(); at++)
				size += files[at].size() + 1;

			std::vector<wchar_t> list(size + 1, 0);
			size_t at = 0;
			for (size_t f = 0; f < files.size(); f++)
			{
				wcscpy(&list[at], files[f].c_str());
				at += files[f].size() + 1;
			}

			PlayList_addfromdlg(&list[0]);
			if (config_rofiob&1) PlayList_sort(2, sp);
		}
		else
		{
			if (LoadPlaylist(files[0].c_str(), 1, 0) == -1) // if not a playlist file
			{
				PlayList_append(files[0].c_str(), 0);
			}
		}

		if (clearlist)
			BeginPlayback();
	}

	if (hwnd == hMainWindow)
		InitDragDrops();
	for(;;)
	{
		MSG msg;
		if (!PeekMessage(&msg, hMainWindow, WM_MOUSEFIRST, WM_MOUSELAST, PM_REMOVE))
			break;
	}
	q = 0;
}

static wchar_t loc[FILENAME_SIZE];
int ResizeComboBoxDropDown(HWND hwndDlg, UINT id, const char* str, int width){
	SIZE size = {0};
	HWND control = GetDlgItem(hwndDlg, id);
	HDC hdc = GetDC(control);
	// get and select parent dialog's font so that it'll calculate things correctly
	HFONT font = (HFONT)SendMessageW(hwndDlg,WM_GETFONT,0,0), oldfont = (HFONT)SelectObject(hdc,font);
	GetTextExtentPoint32A(hdc, str, lstrlenA(str)+1, &size);

	int ret = width;
	if(size.cx > width)
	{
		SendDlgItemMessage(hwndDlg, id, CB_SETDROPPEDWIDTH, size.cx, 0);
		ret = size.cx;
	}

	SelectObject(hdc, oldfont);
	ReleaseDC(control, hdc);
	return ret;
}

int ResizeComboBoxDropDownW(HWND hwndDlg, UINT id, const wchar_t *str, int width){
	SIZE size = {0};
	HWND control = GetDlgItem(hwndDlg, id);
	HDC hdc = GetDC(control);
	// get and select parent dialog's font so that it'll calculate things correctly
	HFONT font = (HFONT)SendMessageW(hwndDlg,WM_GETFONT,0,0), oldfont = (HFONT)SelectObject(hdc,font);
	GetTextExtentPoint32W(hdc, str, (int) wcslen(str)+1, &size);

	int ret = width;
	if(size.cx > width)
	{
		SendDlgItemMessage(hwndDlg, id, CB_SETDROPPEDWIDTH, size.cx, 0);
		ret = size.cx;
	}

	SelectObject(hdc, oldfont);
	ReleaseDC(control, hdc);
	return ret;
}

static LRESULT WINAPI locProc(HWND hwndDlg, UINT uMsg, WPARAM wParam, LPARAM lParam)
{
	switch (uMsg)
	{
		case WM_INITDIALOG:
			if(lParam) SetWindowTextW(hwndDlg, getStringW(IDS_ADD_URL, NULL, 0));
			SendDlgItemMessageW(hwndDlg, IDC_URL_NEW, CB_LIMITTEXT, sizeof(loc)/sizeof(*loc) - 1, 0);
			{
				int width = 0, x = 0;
				HWND h = GetDlgItem(hwndDlg, IDC_URL_NEW);
				SendMessageW(h, CB_SETHORIZONTALEXTENT, 400, 0);
				while(1)
				{
					char s[123] = {0};
					wchar_t name[FILENAME_SIZE] = {0};
					StringCchPrintfA(s, 123, "RecentURL%d", x + 1);
					_r_sW(s, name, 123);
					if (!name[0]) break;
					SendMessageW(h, CB_ADDSTRING, 0, (LPARAM)name);
					width = ResizeComboBoxDropDownW(hwndDlg, IDC_URL_NEW, name, width);
					x++;
				}

				// show add / open loc window and restore last position as applicable
				POINT pt = {loc_rect.left, loc_rect.top};
				if (!windowOffScreen(hwndDlg, pt))
					SetWindowPos(hwndDlg, HWND_TOP, loc_rect.left, loc_rect.top, 0, 0, SWP_NOSIZE | SWP_NOSENDCHANGING);
			}

			SetDlgItemTextW(hwndDlg, IDC_URL_NEW, loc);
			return TRUE;
		case WM_COMMAND:
			switch (LOWORD(wParam))
			{
				case IDOK:
					GetDlgItemTextW(hwndDlg, IDC_URL_NEW, loc, sizeof(loc)/sizeof(*loc) - 1);
					{
						wchar_t *p = loc;
						while (IsCharSpaceW(*p)) p = CharNextW(p);
						if (!*p) EndDialog(hwndDlg, 1);
						else recent_add(loc);
					}
				case IDCANCEL:
					GetWindowRect(hwndDlg, &loc_rect);
					EndDialog(hwndDlg, (LOWORD(wParam) == IDCANCEL));
					return FALSE;
				case IDRESET:
					if (LPMessageBox(hwndDlg, IDS_RESET_URLS, IDS_RESET_URLS_TITLE, MB_ICONQUESTION | MB_YESNO) == IDYES)
					{
						int x = 1;
						while(1)
						{
							char s[123] = {0};
							wchar_t name[FILENAME_SIZE] = {0};
							StringCchPrintfA(s, 123, "RecentURL%d", x);
							_r_sW(s, name, 123);
							_w_sW(s, 0);
							if (!name[0]) break;
							x++;
						}

						// clear out but keep what's been currently entered so as not to annoy people...
						GetDlgItemTextW(hwndDlg, IDC_URL_NEW, loc, ARRAYSIZE(loc));
						SendDlgItemMessage(hwndDlg, IDC_URL_NEW, CB_RESETCONTENT, 0, 0);
						SetDlgItemTextW(hwndDlg, IDC_URL_NEW, loc);
					}
					return FALSE;
			}
			return FALSE;
		case WM_CLOSE:
			EndDialog(hwndDlg, 2);
			return FALSE;
	}
	return 0;
}

LRESULT getNewLocation(int clearlist, HWND hwnd) // if clearlist is 1, playlist is cleared
{
	static int q;
	if (q) return 0;
	q = 1;
	if (!LPDialogBoxParamW(IDD_OPENLOC, hwnd, (DLGPROC)locProc, !clearlist))
	{
		wchar_t *beg = loc;
		wchar_t *l = loc;
		wchar_t buf[FILENAME_SIZE] = {0};
		wchar_t *pEnd;

		while (IsCharSpaceW(*l)) l = CharNextW(l);

		if (!wcsstr(l, L":/") && !wcsstr(l, L":\\"))
		{
			StringCchPrintfW(buf, FILENAME_SIZE, L"http://%s", l);
			l = buf;
			beg = buf;
		}

		if (clearlist < 0)
		{
			int psize = WideCharToMultiByte(CP_ACP, 0, l, -1, 0, 0, NULL, NULL);
			char* p = (char*)GlobalAlloc(GPTR, psize);
			WideCharToMultiByte(CP_ACP, 0, l, -1, p, psize, NULL, NULL);

			//trim any trailing spaces
			//l = p + lstrlen(p) - 1;
			if (IsCharSpaceW(*l))
			{
				while (IsCharSpaceW(*l))
					l = CharPrevW(beg, l);
				*CharNextW(l) = 0;
			}

			q = 0;
			return (LRESULT)p;
		}

		pEnd = GetLastCharacterW(l);
		if (IsCharSpaceW(*pEnd))
		{
			while (IsCharSpaceW(*pEnd))
				pEnd = CharPrevW(l, pEnd);
			*CharNextW(pEnd) = 0;
		}

		/* benski> CUT because 'idir' doesn't seem to be used
		int idir=0;
		HANDLE h;
		WIN32_FIND_DATA d;
		h =	FindFirstFile(l,&d);
		if (h!=INVALID_HANDLE_VALUE)
		{
		FindClose(h);
		if (d.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
		{
		idir=1;
		}
		}
		*/
		if (clearlist)
			PlayList_delete();
		PlayList_appendthing(l, 0, 0);
		if (clearlist)
			BeginPlayback();
	}
	q = 0;
	return 0;
}