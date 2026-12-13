#pragma once

#include <stdio.h>

#ifndef WIN32
#error this file is only for win32
#endif


// this should be the *only* place windows.h gets included!
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#ifndef _WIN32_WCE
#include <io.h>
#endif

/*
  The standard cursor ids.  They are the Win32 resource ids, so that the
  same values work on both platforms.
*/
#define WASABI_CURSOR_ARROW       32512
#define WASABI_CURSOR_IBEAM       32513
#define WASABI_CURSOR_WAIT        32514
#define WASABI_CURSOR_CROSS       32515
#define WASABI_CURSOR_UPARROW     32516
#define WASABI_CURSOR_SIZENWSE    32517
#define WASABI_CURSOR_SIZENESW    32518
#define WASABI_CURSOR_SIZEWE      32519
#define WASABI_CURSOR_SIZENS      32520
#define WASABI_CURSOR_SIZEALL     32521
#define WASABI_CURSOR_NO          32522
#define WASABI_CURSOR_HAND        32649
#define WASABI_CURSOR_APPSTARTING 32650

#if defined(_MSC_VER)	// msvc
# define WASABIDLLEXPORT __declspec(dllexport)
# if _MSC_VER >= 1100
#  define NOVTABLE __declspec(novtable)
# endif
#endif



#define OSPIPE HANDLE


typedef WCHAR OSFNCHAR;
typedef LPWSTR OSFNSTR;
typedef LPCWSTR OSFNCSTR;

