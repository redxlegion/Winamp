#ifndef NULLSOFT_WASABI_API_WND_OSX_MENU_H
#define NULLSOFT_WASABI_API_WND_OSX_MENU_H

#include <bfc/platform/platform.h>
#include <CoreFoundation/CoreFoundation.h>

/*
  The popup menu of the api layer (api/wnd/popup.cpp) is built and run
  through these functions.  They keep the names the Carbon port of Winamp
  used, so that the api layer stays platform neutral.
*/

/* creates an empty popup menu */
void CreateNewMenu(int menubar, int id, OSMENUHANDLE *out);

/* appends an item, a separator when kMenuItemAttrSeparator is set */
void AppendMenuItemTextWithCFString(OSMENUHANDLE hmenu, CFStringRef text,
                                    MenuItemAttributes attributes, int command,
                                    MenuItemIndex *outIndex);

/* makes the item a submenu item */
void SetMenuItemHierarchicalMenu(OSMENUHANDLE hmenu, MenuItemIndex index,
                                  OSMENUHANDLE submenu);

/* checks or unchecks the item */
void CheckMenuItem(OSMENUHANDLE hmenu, MenuItemIndex index, bool checked);

/* releases the menu */
void DisposeMenu(OSMENUHANDLE hmenu);

/* stops a menu that is being tracked */
void CancelMenuTracking(OSMENUHANDLE hmenu, bool abort, int flags);

/*
  Runs the menu at the given position.  The position is in the Quartz
  screen space (origin at the top left of the main display), the same
  convention Win32 uses.  Returns the command of the picked item or -1.
*/
int PopUpMenuSelect(OSMENUHANDLE hmenu, int x, int y, int flags, HWND parentWnd);

#endif
