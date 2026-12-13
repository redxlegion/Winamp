/*
  macOS implementation of the popup menu.

  The Win32 build builds an HMENU and tracks it with TrackPopupMenuEx().  On
  macOS the equivalent is an NSMenu that is run with
  popUpMenuPositioningItem:atLocation:inView:.  The api layer (api/wnd/
  popup.cpp) calls into the functions below, which keep the names the Carbon
  port of Winamp used.
*/

/*
  Foundation defines MAX()/ABS() as macros, which clash with the templates
  of the same name in bfc/std_math.h.  Parse those templates before AppKit
  is pulled in and drop the macros again afterwards.
*/
#include <bfc/std_math.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is renamed
  while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef ABS

#include <precomp.h>
#include <api/wnd/basewnd.h>
#include <api/wnd/popup.h>
#include <api/wnd/platform/osx/menu.h>

/*
  The menu item actions are handled by a single object, which remembers the
  command of the item that was picked.
*/
@interface WasabiMenuTarget : NSObject
{
  int lastCommand;
}
- (int)lastCommand;
- (void)resetCommand;
- (void)menuItemSelected:(id)sender;
@end

@implementation WasabiMenuTarget

- (id)init
{
  self = [super init];
  if (self)
    lastCommand = -1;
  return self;
}

- (int)lastCommand
{
  return lastCommand;
}

- (void)resetCommand
{
  lastCommand = -1;
}

- (void)menuItemSelected:(id)sender
{
  NSMenuItem *item = (NSMenuItem *)sender;
  NSNumber *command = [item representedObject];
  if (command)
    lastCommand = [command intValue];
}

@end

static WasabiMenuTarget *menuTarget()
{
  static WasabiMenuTarget *target = nil;
  if (!target)
    target = [[WasabiMenuTarget alloc] init];
  return target;
}

/*
  Converts a Quartz screen point (origin at the top left of the main
  display, y grows downwards - the same convention Win32 uses) into the
  AppKit screen coordinates (origin at the bottom left).
*/
static NSPoint quartzToAppKit(CGPoint qp)
{
  for (NSScreen *screen in [NSScreen screens])
  {
    NSNumber *number = [screen deviceDescription][@"NSScreenNumber"];
    if (!number)
      continue;

    CGRect quartzFrame = CGDisplayBounds((CGDirectDisplayID)[number unsignedIntValue]);
    if (!CGRectContainsPoint(quartzFrame, qp))
      continue;

    CGFloat offsetX = qp.x - CGRectGetMinX(quartzFrame);
    CGFloat offsetY = qp.y - CGRectGetMinY(quartzFrame);
    NSRect appKitFrame = [screen frame];
    return NSMakePoint(NSMinX(appKitFrame) + offsetX,
                       NSMinY(appKitFrame) + (CGRectGetHeight(quartzFrame) - offsetY));
  }

  /* not on any screen - fall back to the main one */
  CGRect main = CGDisplayBounds(CGMainDisplayID());
  return NSMakePoint(qp.x, CGRectGetHeight(main) - qp.y);
}

/*
  Creates an empty popup menu.
*/
void CreateNewMenu(int menubar, int id, OSMENUHANDLE *out)
{
  if (!out)
    return;

  NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
  menu.autoenablesItems = NO;
  *out = (__bridge OSMENUHANDLE)menu;
}

/*
  Appends an item to the menu.  A separator is appended as a separator item,
  everything else becomes a normal item that carries its command.
*/
void AppendMenuItemTextWithCFString(OSMENUHANDLE hmenu, CFStringRef text,
                                    MenuItemAttributes attributes, int command,
                                    MenuItemIndex *outIndex)
{
  NSMenu *menu = (__bridge NSMenu *)hmenu;
  if (!menu)
    return;

  NSMenuItem *item = nil;

  if (attributes & kMenuItemAttrSeparator)
  {
    item = [NSMenuItem separatorItem];
  }
  else
  {
    NSString *title = (text ? (__bridge NSString *)text : @"");
    item = [[NSMenuItem alloc] initWithTitle:title
                                       action:@selector(menuItemSelected:)
                                keyEquivalent:@""];
    [item setTarget:menuTarget()];
    [item setRepresentedObject:[NSNumber numberWithInt:command]];
  }

  if (attributes & kMenuItemAttrDisabled)
    [item setEnabled:NO];

  [menu addItem:item];

  if (outIndex)
    *outIndex = (MenuItemIndex)([menu numberOfItems] - 1);
}

/*
  Makes the item a submenu item.  The submenu was created with a +1 retain,
  which is handed over to the menu item.
*/
void SetMenuItemHierarchicalMenu(OSMENUHANDLE hmenu, MenuItemIndex index, OSMENUHANDLE submenu)
{
  NSMenu *menu = (__bridge NSMenu *)hmenu;
  if (!menu || !submenu)
    return;
  if ((int)index < 0 || (int)index >= (int)[menu numberOfItems])
    return;

  NSMenu *sub = (__bridge NSMenu *)submenu;
  [[menu itemAtIndex:(NSInteger)index] setSubmenu:sub];
}

/*
  Checks or unchecks the item.
*/
void CheckMenuItem(OSMENUHANDLE hmenu, MenuItemIndex index, bool checked)
{
  NSMenu *menu = (__bridge NSMenu *)hmenu;
  if (!menu)
    return;
  if ((int)index < 0 || (int)index >= (int)[menu numberOfItems])
    return;

  NSMenuItem *item = [menu itemAtIndex:(NSInteger)index];
  [item setState:(checked ? NSControlStateValueOn : NSControlStateValueOff)];
}

/*
  Releases the menu.
*/
void DisposeMenu(OSMENUHANDLE hmenu)
{
  if (!hmenu)
    return;

  NSMenu *menu = (__bridge NSMenu *)hmenu;
  [menu removeAllItems];
}

/*
  Stops a menu that is being tracked.
*/
void CancelMenuTracking(OSMENUHANDLE hmenu, bool abort, int flags)
{
  /* the way of stopping the menu that is tracked came with macOS 10.14 */
  if ([NSMenu respondsToSelector:@selector(cancelTrackingWithoutAnimation)])
    [NSMenu performSelector:@selector(cancelTrackingWithoutAnimation)];
}

/*
  Runs the menu at the given (Quartz) screen position and returns the
  command of the picked item, or -1 when the menu was dismissed.
*/
int PopUpMenuSelect(OSMENUHANDLE hmenu, int x, int y, int flags, HWND parentWnd)
{
  NSMenu *menu = (__bridge NSMenu *)hmenu;
  if (!menu)
    return -1;

  WasabiMenuTarget *target = menuTarget();
  [target resetCommand];

  NSWindow *window = parentWnd ? (__bridge NSWindow *)parentWnd : nil;
  if (!window)
  {
    NSArray *windows = [NSApp windows];
    if ([windows count])
      window = [windows objectAtIndex:0];
  }

  NSView *view = window ? [window contentView] : nil;
  if (!view)
    return -1;

  NSPoint global = quartzToAppKit(CGPointMake((CGFloat)x, (CGFloat)y));
  NSPoint inWindow = [window convertPointFromScreen:global];
  NSPoint inView = [view convertPoint:inWindow fromView:nil];

  [menu popUpMenuPositioningItem:nil atLocation:inView inView:view];

  return [target lastCommand];
}
