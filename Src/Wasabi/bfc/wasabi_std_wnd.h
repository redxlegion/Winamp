#ifndef _STD_WIN_H
#define _STD_WIN_H

#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>

#define ROOTSTRING L"RootWnd"
#define BASEWNDCLASSNAME L"BaseWindow_" ROOTSTRING

#ifdef __cplusplus

class ifc_window;
namespace Wasabi
{
	namespace Std
	{
		namespace Wnd {
			OSWINDOWHANDLE createWnd(RECT* r, int nochild, int acceptdrops, OSWINDOWHANDLE parent, OSMODULEHANDLE module, ifc_window* rw);
			void destroyWnd(OSWINDOWHANDLE wnd);

			int isValidWnd(OSWINDOWHANDLE wnd);

			void setWndPos(OSWINDOWHANDLE wnd, OSWINDOWHANDLE zorder, int x, int y, int w, int h,
				int nozorder, int noactive, int nocopybits, int nomove, int noresize);
			void bringToFront(OSWINDOWHANDLE wnd);
			void sendToBack(OSWINDOWHANDLE wnd);
			int isWndVisible(OSWINDOWHANDLE wnd);
			void showWnd(OSWINDOWHANDLE wnd, int noactivate = FALSE);
			void hideWnd(OSWINDOWHANDLE wnd);
			int isPopup(OSWINDOWHANDLE wnd);
			void setEnabled(OSWINDOWHANDLE wnd, int enabled);
			void setFocus(OSWINDOWHANDLE wnd);
			OSWINDOWHANDLE getFocus();

			/*
			  The player is brought to the front, so that the windows of
			  it get the keyboard of the system.  The way of doing it
			  that macOS had before its version 14 does not have any
			  effect any more.
			*/
			void activateApp();
			void setTopmost(OSWINDOWHANDLE, int topmost);

			/*
			  The pointer of the mouse over the window.  The kinds of it
			  are the ones that the client of windows has: the arrow, the
			  one that goes to the left and to the right, the one that
			  goes up and down and the one that says that the thing
			  cannot be done.
			*/
			enum {
				WND_CURSOR_ARROW = 0,
				WND_CURSOR_LEFTRIGHT,
				WND_CURSOR_UPDOWN,
				WND_CURSOR_FORBIDDEN
			};
			void setCursor(OSWINDOWHANDLE wnd, int kind);

			void invalidateRect(OSWINDOWHANDLE wnd, RECT* r = NULL);
			void invalidateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region);
			void validateRect(OSWINDOWHANDLE wnd, RECT* r = NULL);
			void validateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region);
			void update(OSWINDOWHANDLE wnd);
			int getUpdateRect(OSWINDOWHANDLE wnd, RECT* r);
			void getUpdateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region);
			int haveGetRandomRegion();
			void getRandomRegion(HDC hdc, OSREGIONHANDLE region);	// sorry, HDC

			void setWndRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region, int redraw = FALSE);

			int isDesktopAlphaAvailable();
			int isTransparencyAvailable();
			void setLayeredWnd(OSWINDOWHANDLE wnd, int layered);
			int isLayeredWnd(OSWINDOWHANDLE wnd);
			void setLayeredAlpha(OSWINDOWHANDLE wnd, int amount);
			void updateLayeredWnd(OSWINDOWHANDLE wnd, int x, int y, int w, int h, HDC surfdc, int alpha);
			void moveLayeredWnd(OSWINDOWHANDLE wnd, int x, int y);

			void getClientRect(OSWINDOWHANDLE wnd, RECT* r);
			void getWindowRect(OSWINDOWHANDLE wnd, RECT* r);
			void clientToScreen(OSWINDOWHANDLE wnd, int* x, int* y);
			void screenToClient(OSWINDOWHANDLE wnd, int* x, int* y);

			void setParent(OSWINDOWHANDLE child, OSWINDOWHANDLE newparent);
			OSWINDOWHANDLE getParent(OSWINDOWHANDLE wnd);
			//  void reparent(OSWINDOWHANDLE child, OSWINDOWHANDLE newparent);
			OSWINDOWHANDLE getTopmostChild(OSWINDOWHANDLE wnd);

			void setCapture(OSWINDOWHANDLE wnd);
			void releaseCapture();
			OSWINDOWHANDLE getCapture();

			void revokeDragNDrop(OSWINDOWHANDLE wnd);

			/*
			  The files that were dropped on the window.  The handle comes
			  with the WM_DROPFILES message.  The name of a file is put
			  into the buffer that is given, and the number of the
			  characters that are needed is returned, the same as the
			  windows do it.
			*/
			int getDroppedFileCount(HDROP drop);
			int getDroppedFile(HDROP drop, int index, wchar_t *buffer, int maxCharacters);
			void freeDroppedFiles(HDROP drop);

			/*
			  The place of the drop in the client of the window, the same
			  way the DragQueryPoint() of the windows reports it.
			*/
			bool getDropPoint(HDROP drop, POINT *point);

			/*
			  The keys of the modifiers that were held down when the files
			  were dropped on the window.  They are the same flags that
			  come with the messages of the mouse.
			*/
			int getDroppedFileModifiers(HDROP drop);

			void setWndName(OSWINDOWHANDLE wnd, const wchar_t* name);
			void getWndName(OSWINDOWHANDLE wnd, wchar_t* name, int maxlen);
			void setIcon(OSWINDOWHANDLE wnd, OSICONHANDLE icon, int large = FALSE);

			OSWINDOWHANDLE getActiveWindow();
			void setActiveWindow(OSWINDOWHANDLE wnd);
			void clipOSChildren(OSWINDOWHANDLE wnd, OSREGIONHANDLE reg);
			int alphaStretchBlit(HDC destHDC, int dstx, int dsty, int dstw, int dsth, HDC sourceHDC, int srcx, int srcy, int srcw, int srch);
			OSWINDOWHANDLE getWindowFromPoint(POINT pt);

			/*
			  Cursors.  setCursor() takes an image (OSCURSORHANDLE),
			  setSystemCursor() one of the Win32 IDC_ ids.
			*/
			void setCursor(OSWINDOWHANDLE wnd, OSCURSORHANDLE cursor);
			void setSystemCursor(OSWINDOWHANDLE wnd, int cursor_id);

#if defined(__APPLE__)
			/*
			  The pointer of the mouse with a picture of its own and
			  with the place of the point of the picture in it, the
			  way the cursors of the client of windows have it.
			*/
			void setCursorImage(OSWINDOWHANDLE wnd, OSCURSORHANDLE image, int hotX, int hotY);
#endif

			/*
			  Window relations and messages.  The Win32 build uses the
			  window hierarchy (owner, children, siblings) and sends
			  messages to other windows synchronously; the macOS build
			  maps them onto the AppKit window relations.
			*/
			OSWINDOWHANDLE getChild(OSWINDOWHANDLE wnd);
			OSWINDOWHANDLE getNextSibling(OSWINDOWHANDLE wnd);
			OSWINDOWHANDLE getOwner(OSWINDOWHANDLE wnd);
			int isEnabled(OSWINDOWHANDLE wnd);
			LRESULT sendMessage(OSWINDOWHANDLE wnd, UINT msg, WPARAM wParam, LPARAM lParam);

		};
	}
}
#endif
#endif
