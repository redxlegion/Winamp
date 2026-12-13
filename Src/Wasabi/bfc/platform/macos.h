#pragma once
/*
  macOS platform layer for the Wasabi bfc framework.

  This is the Cocoa/Quartz/POSIX peer of bfc/platform/win32.h, and the only
  place macOS system headers are pulled in for the core.

  Design notes:
    - The core (bfc) is usable without any windowing system; AppKit types are
      exposed as opaque handles outside of the windowing build, mirroring the
      split bfc/platform/linux.h uses for X11.
    - OS strings and file names are UTF-8 on macOS, so the OSFN* family is
      narrow char rather than wchar_t.  wchar_t itself is UTF-32 on macOS.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>
#include <wchar.h>
#include <time.h>
#include <sys/types.h>   /* ssize_t, pid_t */
#include <pthread.h>

#include <CoreGraphics/CoreGraphics.h>
#include <CoreFoundation/CoreFoundation.h>

/*
  AppKit is deliberately NOT included here.

  AppKit pulls in Foundation, whose headers use Objective-C syntax, so they
  can only be included from an Objective-C++ translation unit.  The Wasabi
  framework is mostly plain C++, so the Cocoa specific types are kept
  behind opaque handles here and the Objective-C++ backends (see
  bfc/platform/apple/) do the casting.
*/

/* ------------------------------------------------------------------ */
/* OS string / filename types                                          */
/* ------------------------------------------------------------------ */

/*
  OS string / filename types.

  These mirror the Win32 shapes exactly (see bfc/platform/win32.h) so that
  call sites written against the Windows API keep working unchanged: the
  OSFN* family is wide, while OSFNCCHAR stays a narrow char.

  macOS file names are UTF-8 on disk, so the wide strings have to be
  converted before they reach the file system; see
  bfc/string/utf8.h.
*/
typedef wchar_t OSFNCHAR;
typedef wchar_t *OSFNSTR;
typedef const wchar_t *OSFNCSTR;
typedef const char OSFNCCHAR;

#define FNT(x) x

/* ------------------------------------------------------------------ */
/* OS handles                                                          */
/* ------------------------------------------------------------------ */

/*
  OS handles.

  The window, menu and cursor handles stay opaque: the objects behind them
  are AppKit types, which plain C++ translation units cannot name.  The
  Objective-C++ backends cast them back to NSWindow and friends.

  The drawing handles are CoreGraphics types, which are plain C and can be
  used everywhere.
*/
typedef void *OSWINDOWHANDLE;
typedef void *OSMENUHANDLE;
/* the cursor handle is the image the cursor is drawn from, see api/skin/api_skin.h */
typedef CGImageRef OSCURSORHANDLE;
typedef CGContextRef HDC;
typedef CGImageRef OSICONHANDLE;
typedef CGPathRef OSREGIONHANDLE;

typedef void *OSMODULEHANDLE;

/*
  The Win32 spellings that the api layer uses.  They are opaque here; the
  Objective-C++ backends cast them to the AppKit types.
*/
typedef void *HWND;
typedef void *HINSTANCE;
typedef long LONG;
typedef struct { long cx, cy; } SIZE;

/* the drop handle of a WM_DROPFILES message */
typedef void * HDROP;

/* POSIX thread handles; the Win32 build uses the kernel HANDLE type. */
typedef pthread_t HANDLE;

#define INVALIDOSMODULEHANDLE ((OSMODULEHANDLE)0)
#define INVALIDOSWINDOWHANDLE ((OSWINDOWHANDLE)0)
#define INVALIDOSICONHANDLE ((OSICONHANDLE)0)
#define INVALIDOSCURSORHANDLE ((OSCURSORHANDLE)0)
#define INVALIDOSREGIONHANDLE ((OSREGIONHANDLE)0)

#define OSPIPE int
#define OSPROCESSID pid_t

/*
  Sleep() is a Win32 name that the codebase uses all over the place; the
  POSIX equivalent is nanosleep().
*/
inline void Sleep(int ms)
{
	if (ms <= 0) return;
	struct timespec ts;
	ts.tv_sec = ms / 1000;
	ts.tv_nsec = (long)(ms % 1000) * 1000000L;
	nanosleep(&ts, NULL);
}

/*
  The Win32 string helpers.  The wide character versions come from the
  C library, the narrow ones from the string utilities.
*/
#ifndef WCSICMP
#define WCSICMP(s1, s2)   wcscasecmp(s1, s2)
#endif
#ifndef STRCASECMP
#define STRCASECMP(s1, s2) strcasecmp(s1, s2)
#endif

/* ------------------------------------------------------------------ */
/* Geometry                                                            */
/* ------------------------------------------------------------------ */

typedef struct tagRECT
{
	int left;
	int top;
	int right;
	int bottom;
}
RECT;
typedef RECT * LPRECT;

typedef struct tagPOINT
{
	int x;
	int y;
}
POINT;
typedef POINT * LPPOINT;

#ifndef PATH_MAX
#define PATH_MAX 1024
#endif

#ifndef MAX_PATH
#define MAX_PATH 1024
#endif

/* ARGB32 is laid out the same way on both endiannesses of our targets. */
#define RGBA(r,g,b,a)          ((ARGB32)((uint8_t)(r) | ((uint8_t)(g) << 8) | ((uint8_t)(b) << 16) | ((uint8_t)(a) << 24)))
#define RGB(r,g,b)             RGBA(r,g,b,0xFF)

/* ------------------------------------------------------------------ */
/* Quartz <-> RECT/POINT helpers                                       */
/* ------------------------------------------------------------------ */

/*
  The original Carbon port used HIRect/HIPoint for this.  Quartz uses
  CGRect/CGPoint, which have floating point origins, so the conversion has
  to round rather than truncate.
*/

inline RECT RECTFromCGRect(const CGRect *r)
{
	RECT rect;
	rect.left = (int)lround(r->origin.x);
	rect.top = (int)lround(r->origin.y);
	rect.right = (int)lround(r->origin.x + r->size.width);
	rect.bottom = (int)lround(r->origin.y + r->size.height);
	return rect;
}

inline CGRect CGRectFromRECT(const RECT *r)
{
	CGRect rect;
	rect.origin.x = r->left;
	rect.origin.y = r->top;
	rect.size.width = r->right - r->left;
	rect.size.height = r->bottom - r->top;
	return rect;
}

inline CGPoint CGPointFromPOINT(const POINT *pt)
{
	CGPoint p;
	p.x = pt->x;
	p.y = pt->y;
	return p;
}

inline POINT POINTFromCGPoint(const CGPoint *pt)
{
	POINT p;
	p.x = (int)lround(pt->x);
	p.y = (int)lround(pt->y);
	return p;
}

/* ------------------------------------------------------------------ */
/* Keyboard                                                            */
/* ------------------------------------------------------------------ */

/*
  macOS hardware key codes.  These are the values the window server reports
  for the physical keys and are stable across OS versions; the Carbon
  kVK_* spellings that used to live in the (now removed) Carbon headers are
  just aliases for these.
*/
enum {
	WASABI_VK_RETURN = 0x24,
	WASABI_VK_TAB = 0x30,
	WASABI_VK_SPACE = 0x31,
	WASABI_VK_DELETE = 0x33,
	WASABI_VK_ESCAPE = 0x35,
	WASABI_VK_HOME = 0x73,
	WASABI_VK_PAGE_UP = 0x74,
	WASABI_VK_FORWARD_DELETE = 0x75,
	WASABI_VK_END = 0x77,
	WASABI_VK_PAGE_DOWN = 0x79,
	WASABI_VK_LEFT = 0x7B,
	WASABI_VK_RIGHT = 0x7C,
	WASABI_VK_DOWN = 0x7D,
	WASABI_VK_UP = 0x7E,
};

/*
  The Win32 virtual key codes.  On macOS the window server reports hardware
  key codes, so the navigation keys use those; the modifiers are reported
  through the session state flags, so they use the modifier masks.
*/
#define VK_BACK            0x33
#define VK_TAB             0x30
#define VK_RETURN          0x24
#define VK_ESCAPE          0x35
#define VK_SPACE           0x31
#define VK_PRIOR           0x74
#define VK_NEXT            0x79
#define VK_END             0x77
#define VK_HOME            0x73
#define VK_LEFT            0x7B
#define VK_UP              0x7E
#define VK_RIGHT           0x7C
#define VK_DOWN            0x7D
#define VK_INSERT          0x72
#define VK_DELETE          0x33
#define VK_OEM_3           0x32

/* the keys of the number pad, with the codes the window server gives */
#define VK_NUMPAD0         0x52
#define VK_DECIMAL         0x41
#define VK_F4              0x76
#define VK_NUMPAD1         0x53
#define VK_NUMPAD2         0x54
#define VK_NUMPAD3         0x55
#define VK_NUMPAD4         0x56
#define VK_NUMPAD5         0x57
#define VK_NUMPAD6         0x58
#define VK_NUMPAD7         0x59
#define VK_NUMPAD8         0x5B
#define VK_NUMPAD9         0x5C
#define VK_NUMPADDECIMAL   0x41

/* the keys of the functions, with the codes the window server gives */
#define VK_F3              0x63
#define VK_F5              0x60

/* Modifier masks, matching the values the Carbon EventModifiers used. */
#define WASABI_MOD_SHIFT   kCGEventFlagMaskShift
#define WASABI_MOD_CONTROL kCGEventFlagMaskControl
#define WASABI_MOD_COMMAND kCGEventFlagMaskCommand
#define WASABI_MOD_ALT     kCGEventFlagMaskAlternate

/* the Win32 spelling of the modifiers */
#define VK_SHIFT           WASABI_MOD_SHIFT
#define VK_CONTROL         WASABI_MOD_CONTROL
#define VK_MENU            WASABI_MOD_ALT
#define VK_LWIN            WASABI_MOD_COMMAND
#define VK_RWIN            WASABI_MOD_COMMAND

/*
  The keys of the keyboard that were held down when a key was pressed.
  They come with the message of the key, in the upper bits of its
  parameter, so that the code that handles the key knows them.
*/
#define KEY_MOD_SHIFT      0x00000001
#define KEY_MOD_CONTROL    0x00000002
#define KEY_MOD_ALT        0x00000004
#define KEY_MOD_COMMAND    0x00000008

/* ------------------------------------------------------------------ */
/* Message box                                                         */
/* ------------------------------------------------------------------ */

/*
  The Win32 MB_* flags, so that code written against the Win32 API keeps
  working.  See bfc/platform/apple/messagebox.mm for the implementation.
*/
#define MB_OK                    0x00000000
#define MB_OKCANCEL              0x00000001
#define MB_ABORTRETRYIGNORE      0x00000002
#define MB_YESNOCANCEL           0x00000003
#define MB_YESNO                 0x00000004
#define MB_RETRYCANCEL           0x00000005
#define MB_ICONHAND              0x00000010
#define MB_ICONQUESTION          0x00000020
#define MB_ICONEXCLAMATION       0x00000030
#define MB_ICONERROR             0x00000040
#define MB_SETFOREGROUND         0x00010000
#define MB_TASKMODAL             0x00002000

#define IDOK                     1
#define IDCANCEL                 2

/* ------------------------------------------------------------------ */
/* Win32 scalar types                                                 */
/* ------------------------------------------------------------------ */

/*
  The api layer is written against the Win32 types.  They are plain
  aliases here, matching bfc/platform/linux.h, so that the same sources
  compile on both platforms.
*/
/*
  The Objective-C SDK claims the BOOL typedef for itself (as bool).  The api
  layer uses the Win32 int flavour, so claim it first: objc.h only defines
  BOOL when OBJC_BOOL_DEFINED is not already set.
*/
#ifndef OBJC_BOOL_DEFINED
#define OBJC_BOOL_DEFINED
typedef int BOOL;
#endif
typedef BOOL BOOLEAN;
typedef unsigned char BYTE;
typedef short int WORD;
typedef unsigned long DWORD;
typedef unsigned int UINT;
typedef intptr_t LRESULT;
typedef intptr_t LPARAM;
typedef intptr_t WPARAM;
typedef int RPARAM;
typedef char * LPSTR;
typedef const char * LPCSTR;
typedef unsigned int TCHAR;
typedef long long __int64;
typedef unsigned long long ULARGE_INTEGER;
typedef void * LPVOID;

/*
  The Win32 drawing types.  On macOS the drawing code works on ARGB32
  colours, so COLORREF is an alias for it.
*/
typedef ARGB32 COLORREF;

#ifndef TRUE
#define TRUE  1
#endif
#ifndef FALSE
#define FALSE 0
#endif

#define LOWORD(a) ((a) & 0xffff)
#define HIWORD(a) (((a) >> 16) & 0xffff)

#define WINAPI
#define CALLBACK
#define APIENTRY
#define WINUSERAPI
#define COMEXP
#define EXTC extern "C"
#define __cdecl
#define __declspec(a)

/* ------------------------------------------------------------------ */
/* Window messages                                                    */
/* ------------------------------------------------------------------ */

/*
  The Win32 message ids.  The Cocoa backend (bfc/platform/apple/std_wnd.mm)
  translates the AppKit events into exactly these ids before handing them
  to ifc_window::wndProc(), so the message model of the api layer is the
  same on both platforms.
*/
#define WM_NULL                 0x0000
#define WM_CREATE               0x0001
#define WM_DESTROY              0x0002
#define WM_MOVE                 0x0003
#define WM_SIZE                 0x0005
#define WM_ACTIVATE             0x0006
#define WM_SETFOCUS            0x0007
#define WM_KILLFOCUS           0x0008
#define WM_ENABLE              0x000A
#define WM_SETREDRAW           0x000B
#define WM_SETTEXT             0x000C
#define WM_GETTEXT             0x000D
#define WM_PAINT               0x000F
#define WM_CLOSE               0x0010
#define WM_QUIT                0x0012
#define WM_ERASEBKGND          0x0014
#define WM_SHOWWINDOW          0x0018
#define WM_ACTIVATEAPP         0x001C
#define WM_SETCURSOR           0x0020
#define WM_GETMINMAXINFO       0x0024
#define WM_WINDOWPOSCHANGING   0x0046
#define WM_WINDOWPOSCHANGED    0x0047
#define WM_STYLECHANGED        0x007D
#define WM_NCHITTEST           0x0084
#define WM_NCPAINT             0x0085
#define WM_NCACTIVATE          0x0086
#define WM_NCMOUSEMOVE         0x00A0
#define WM_NCLBUTTONDOWN       0x00A1
#define WM_NCLBUTTONUP         0x00A2
#define WM_NCRBUTTONDOWN       0x00A4
#define WM_NCRBUTTONUP         0x00A5
#define WM_KEYDOWN             0x0100
#define WM_KEYUP               0x0101
#define WM_CHAR                0x0102
#define WM_SYSKEYDOWN          0x0104
#define WM_SYSKEYUP            0x0105
#define WM_TIMER               0x0113
#define WM_MOUSEMOVE           0x0200
#define WM_LBUTTONDOWN         0x0201
#define WM_LBUTTONUP           0x0202
#define WM_LBUTTONDBLCLK       0x0203
#define WM_RBUTTONDOWN         0x0204
#define WM_RBUTTONUP           0x0205
#define WM_RBUTTONDBLCLK       0x0206
#define WM_MBUTTONDOWN         0x0207
#define WM_MBUTTONUP           0x0208
#define WM_MOUSEWHEEL          0x020A
#define WHEEL_DELTA            120
#define WM_MOUSELEAVE          0x02A3
#define WM_CAPTURECHANGED      0x0215
#define WM_MOUSEENTER          0x02A1
#define WM_MOUSEHOVER          0x02A2
#define WM_MOUSEACTIVATE       0x0021
#define WM_COMMAND             0x0111
#define WM_SYSCOMMAND          0x0112
#define WM_NOTIFY              0x004E
#define WM_DISPLAYCHANGE       0x007E
#define WM_PRINT               0x0317
#define WM_PRINTCLIENT         0x0318
#define WM_DROPFILES           0x0233
#define WM_CONTEXTMENU       0x007B
#define WM_APP                 0x8000
#define WM_USER                0x0400

#define PRF_CLIENT             0x00000004
#define PRF_NONCLIENT          0x00000002
#define PRF_CHILDREN           0x00000010
#define PRF_ERASEBKGND         0x00000008

/* ------------------------------------------------------------------ */
/* Window styles and exstyles                                         */
/* ------------------------------------------------------------------ */

#define WS_OVERLAPPED          0x00000000
#define WS_POPUP               0x80000000
#define WS_CHILD               0x40000000
#define WS_MINIMIZE            0x20000000
#define WS_VISIBLE             0x10000000
#define WS_DISABLED            0x08000000
#define WS_CLIPSIBLINGS        0x04000000
#define WS_CLIPCHILDREN        0x02000000
#define WS_MAXIMIZE            0x01000000
#define WS_CAPTION             0x00C00000
#define WS_BORDER              0x00800000
#define WS_DLGFRAME            0x00400000
#define WS_VSCROLL             0x00200000
#define WS_HSCROLL             0x00100000
#define WS_SYSMENU             0x00080000
#define WS_THICKFRAME          0x00040000
#define WS_GROUP               0x00020000
#define WS_TABSTOP             0x00010000
#define WS_MINIMIZEBOX         0x00020000
#define WS_MAXIMIZEBOX         0x00010000

#define WS_EX_DLGMODALFRAME     0x00000001
#define WS_EX_NOPARENTNOTIFY    0x00000004
#define WS_EX_TOPMOST           0x00000008
#define WS_EX_ACCEPTFILES       0x00000010
#define WS_EX_TRANSPARENT       0x00000020
#define WS_EX_MDICHILD          0x00000040
#define WS_EX_TOOLWINDOW        0x00000080
#define WS_EX_WINDOWEDGE        0x00000100
#define WS_EX_CLIENTEDGE        0x00000200
#define WS_EX_CONTEXTHELP       0x00000400
#define WS_EX_RIGHT             0x00001000
#define WS_EX_LEFT              0x00000000
#define WS_EX_RTLREADING        0x00002000
#define WS_EX_LEFTSCROLLBAR     0x00004000
#define WS_EX_CONTROLPARENT     0x00010000
#define WS_EX_STATICEDGE        0x00020000
#define WS_EX_APPWINDOW         0x00040000
#define WS_EX_LAYERED           0x00080000
#define WS_EX_NOACTIVATE        0x08000000
#define WS_EX_LAYERED           0x00080000

#define GWL_STYLE              (-16)
#define GWL_EXSTYLE            (-20)
#define GWL_USERDATA           (-21)
#define GWLP_USERDATA          (-21)
#define GW_OWNER               4
#define GW_CHILD               5
#define GW_HWNDNEXT            2
#define GW_ENABLEDPOPUP        6

#define HWND_TOP               ((HWND)0)
#define HWND_BOTTOM            ((HWND)1)

#define SWP_NOSIZE             0x0001
#define SWP_NOMOVE             0x0002
#define SWP_NOZORDER           0x0004
#define SWP_NOREDRAW           0x0008
#define SWP_NOACTIVATE         0x0010
#define SWP_FRAMECHANGED       0x0020
#define SWP_SHOWWINDOW         0x0040
#define SWP_HIDEWINDOW         0x0080
#define SWP_NOCOPYBITS         0x0100
#define SWP_NOOWNERZORDER      0x0200
#define SWP_DEFERERASE         0x2000

#define SW_HIDE                0
#define SW_SHOWNORMAL          1
#define SW_SHOWMINIMIZED       2
#define SW_SHOWMAXIMIZED       3
#define SW_SHOWNA              8

/* ------------------------------------------------------------------ */
/* Menu item attributes                                               */
/* ------------------------------------------------------------------ */

/*
  The menu api (api/wnd/popup.cpp) describes its items with these flags.
  The Cocoa implementation in bfc/platform/apple/menu.mm maps them onto
  NSMenuItem.
*/
typedef unsigned int MenuItemIndex;
typedef unsigned int MenuItemAttributes;

#define kMenuItemAttrIgnoreMeta      0x00000001
#define kMenuItemAttrDisabled        0x00000002
#define kMenuItemAttrSeparator       0x00000004

#define MF_STRING            0x00000000
#define MF_SEPARATOR         0x00000800
#define MF_POPUP             0x00000010
#define MF_CHECKED           0x00000008
#define MF_UNCHECKED         0x00000000
#define MF_GRAYED            0x00000001
#define MF_DISABLED          0x00000002
#define MF_BYPOSITION        0x00000400

#define MFT_STRING           0x00000000
#define MFT_SEPARATOR        0x00000800
#define MFT_RIGHTJUSTIFY     0x00004000

#define MFS_ENABLED          0x00000000
#define MFS_GRAYED           0x00000003
#define MFS_DISABLED         0x00000003
#define MFS_CHECKED          0x00000008
#define MFS_UNCHECKED        0x00000000

#define MIIM_STATE           0x00000001
#define MIIM_ID              0x00000002
#define MIIM_SUBMENU         0x00000004
#define MIIM_CHECKMARKS      0x00000008
#define MIIM_TYPE            0x00000010
#define MIIM_DATA            0x00000020
#define MIIM_STRING          0x00000040
#define MIIM_BITMAP          0x00000080
#define MIIM_FTYPE           0x00000100

/*
  The Win32 mouse button masks and the standard cursor ids.  The ids are
  the Win32 resource ids, so that code written against the Win32 api keeps
  working.
*/
#define MK_LBUTTON          0x0001
#define MK_RBUTTON          0x0002
#define MK_SHIFT            0x0004
#define MK_CONTROL          0x0008
#define MK_MBUTTON          0x0010
#define MK_ALT              0x0020

#define IDC_ARROW           32512
#define IDC_IBEAM           32513
#define IDC_WAIT            32514
#define IDC_CROSS           32515
#define IDC_UPARROW         32516
#define IDC_SIZENWSE        32517
#define IDC_SIZENESW        32518
#define IDC_SIZEWE          32519
#define IDC_SIZENS          32520
#define IDC_SIZEALL         32521
#define IDC_NO              32522
#define IDC_HAND            32649
#define IDC_APPSTARTING     32650

/* the same ids, under a name that does not clash with the Win32 sdk */
#define WASABI_CURSOR_ARROW       IDC_ARROW
#define WASABI_CURSOR_IBEAM       IDC_IBEAM
#define WASABI_CURSOR_WAIT        IDC_WAIT
#define WASABI_CURSOR_CROSS       IDC_CROSS
#define WASABI_CURSOR_UPARROW     IDC_UPARROW
#define WASABI_CURSOR_SIZENWSE    IDC_SIZENWSE
#define WASABI_CURSOR_SIZENESW    IDC_SIZENESW
#define WASABI_CURSOR_SIZEWE      IDC_SIZEWE
#define WASABI_CURSOR_SIZENS      IDC_SIZENS
#define WASABI_CURSOR_SIZEALL     IDC_SIZEALL
#define WASABI_CURSOR_NO          IDC_NO
#define WASABI_CURSOR_HAND        IDC_HAND
#define WASABI_CURSOR_APPSTARTING IDC_APPSTARTING

/*
  The Win32 system command and menu constants that the api layer uses.
*/
#define SC_SCREENSAVE      0xF140
#define SC_MONITORPOWER    0xF170
#define SC_KEYMENU         0xF100
#define MA_NOACTIVATE      0x0001
#define MA_ACTIVATE        0x0002
#define CWP_SKIPINVISIBLE  0x0001
#define CWP_SKIPDISABLED   0x0002
#define CWP_SKIPTRANSPARENT 0x0004
#define HWND_DESKTOP       ((HWND)0)

/* window activation states */
#define WA_INACTIVE         0
#define WA_ACTIVE           1
#define WA_CLICKACTIVE      2
#define OBJID_CLIENT       ((LONG)-4)
#define OBJID_WINDOW       ((LONG)0)
#define SRCCOPY            0x00CC0020

/* the middle mouse button is the key below the right one on Apple keyboards */
#define VK_MBUTTON         0x0E

/* pen styles (the macOS backend only draws solid pens) */
#define PS_SOLID             0
#define PS_DASH              1
#define PS_DOT               2

/* ------------------------------------------------------------------ */
/* Misc                                                                */
/* ------------------------------------------------------------------ */

inline int MulDiv(int a, int b, int c)
{
	int s;
	int v;

	s = 0;
	if (a < 0)
	{
		s = !s;
		a = -a;
	}
	if (b < 0)
	{
		s = !s;
		b = -b;
	}
	if (c < 0)
	{
		s = !s;
		c = -c;
	}
	double d;
	d = ((double)a * (double)b) / (double)c;
	if (d >= 4294967296.)
		return -1;
	v = (int)d;
	if (s)
		v = -v;
	return v;
}
