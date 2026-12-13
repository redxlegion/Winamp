/*
  macOS (Cocoa) implementation of the Wasabi::Std::Wnd window abstraction.

  This is the Cocoa peer of bfc/std_wnd.cpp.  The Win32 implementation is
  built on HWNDs; on macOS the closest equivalent is NSWindow.  The mapping
  used here is:

    - A top level window is a borderless NSWindow (Winamp draws its own
      chrome, so the window must not have a title bar).  "nochild" forces
      that behaviour even when a parent is supplied.
    - A child window is a borderless NSWindow that is added as a child
      window of the parent's content view (NSWindow has no HWND-like child
      window concept, so addChildWindow:ordered: is used).
    - Screen coordinates are the Win32 ones: the origin is the top left of
      the display and y grows downwards.  Cocoa uses a bottom left origin,
      so every conversion goes through the display (Quartz) coordinate
      space, which shares Win32's orientation.

  The content view of every window is a WASABIView, which keeps track of the
  invalidated rectangles (AppKit has no region invalidation) and holds the
  optional layered-window image.

  NOTE: the platform header (bfc/platform/macos.h) deliberately keeps the
  Cocoa types behind opaque handles, so AppKit is only visible inside this
  translation unit.
*/

#include <bfc/wasabi_std_wnd.h>
#include <bfc/string/utf8.h>
#include <api/wnd/api_window.h>

#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define function
  templates with the same names.  The bfc headers have been parsed already,
  so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include <math.h>
#include <map>
#include <vector>
#include <string.h>
#include <stdlib.h>

/* ------------------------------------------------------------------ */
/* Forward declarations                                                */
/* ------------------------------------------------------------------ */

class ifc_window;

namespace Wasabi
{
	namespace Std
	{
		namespace Wnd
		{
			/*
			  Retrieves the ifc_window that was handed to createWnd().  The
			  Win32 build keeps it in the window's user data; here it is
			  attached to the NSWindow with objc_setAssociatedObject().
			*/
			ifc_window *getWndUserData(OSWINDOWHANDLE wnd);
		}
	}
}

/* ------------------------------------------------------------------ */
/* Registry of the windows we own                                      */
/* ------------------------------------------------------------------ */

/*
  The window handles are opaque (void *) on macOS, so they have to be
  bridged when they are turned into an NSWindow and back.
*/
static inline NSWindow *WASABI_WINDOW(OSWINDOWHANDLE wnd)
{
	return (__bridge NSWindow *)wnd;
}

static inline OSWINDOWHANDLE WASABI_HANDLE(__unsafe_unretained id wnd)
{
	return (OSWINDOWHANDLE)(__bridge void *)wnd;
}

/*
  NSWindow instances are only kept alive by their owner.  The Wasabi code
  hands out raw handles, so the windows have to be retained somewhere until
  destroyWnd() is called; otherwise they would be deallocated as soon as
  createWnd() returns.
*/
static NSMutableArray *WasabiWindowRegistry(void)
{
	static NSMutableArray *registry = nil;
	if (registry == nil)
		registry = [[NSMutableArray alloc] init];
	return registry;
}

static BOOL WasabiIsOurWindow(NSWindow *wnd)
{
	if (!wnd) return NO;
	return [WasabiWindowRegistry() containsObject:wnd];
}

/* The window that currently has the mouse capture, like Win32's. */
static NSWindow *g_captureWindow = nil;

/*
  The focus and the active window are tracked as well: an application that
  is not the front most one does not get a key window from AppKit, but the
  Wasabi code still expects to be able to ask for them.
*/
static NSWindow *g_focusWindow = nil;
static NSWindow *g_activeWindow = nil;

/* ------------------------------------------------------------------ */
/* Associated objects                                                  */
/* ------------------------------------------------------------------ */

static int kWasabiUserDataKeyInt;
static int kWasabiLayeredKeyInt;
static int kWasabiIconKeyInt;
static const void *kWasabiUserDataKey = &kWasabiUserDataKeyInt;
static const void *kWasabiLayeredKey = &kWasabiLayeredKeyInt;
static const void *kWasabiIconKey = &kWasabiIconKeyInt;

/* ------------------------------------------------------------------ */
/* Screen coordinate conversion                                        */
/* ------------------------------------------------------------------ */

/*
  Win32 screen coordinates (top left origin, y down) are the same thing as
  Quartz display coordinates, while Cocoa uses a bottom left origin.  The
  conversion is done per display, so that multi monitor setups with the
  primary display in the middle of the arrangement work as well.
*/

static CGDirectDisplayID WasabiDisplayID(NSScreen *screen)
{
	if (!screen) return 0;
	NSNumber *num = [[screen deviceDescription] objectForKey:@"NSScreenNumber"];
	if (!num) return 0;
	return (CGDirectDisplayID)[num unsignedIntValue];
}

/* Quartz (top left origin) -> Cocoa (bottom left origin). */
static void WasabiQuartzToCocoa(CGPoint q, CGPoint *out)
{
	NSArray *screens = [NSScreen screens];
	for (NSScreen *screen in screens)
	{
		CGDirectDisplayID did = WasabiDisplayID(screen);
		if (!did) continue;
		CGRect qb = CGDisplayBounds(did);
		if (q.x < qb.origin.x || q.x >= qb.origin.x + qb.size.width) continue;
		if (q.y < qb.origin.y || q.y >= qb.origin.y + qb.size.height) continue;
		NSRect cf = screen.frame;
		out->x = q.x;
		out->y = NSMaxY(cf) - (q.y - qb.origin.y);
		return;
	}

	/* Fall back to the main screen. */
	NSScreen *main = [NSScreen mainScreen];
	out->x = q.x;
	out->y = main ? (NSMaxY(main.frame) - q.y) : -q.y;
}

/* Cocoa (bottom left origin) -> Quartz (top left origin). */
static void WasabiCocoaToQuartz(CGPoint c, CGPoint *out)
{
	NSArray *screens = [NSScreen screens];
	for (NSScreen *screen in screens)
	{
		NSRect cf = screen.frame;
		if (c.x < NSMinX(cf) || c.x >= NSMaxX(cf)) continue;
		if (c.y < NSMinY(cf) || c.y >= NSMaxY(cf)) continue;
		CGDirectDisplayID did = WasabiDisplayID(screen);
		CGRect qb = did ? CGDisplayBounds(did)
		                : CGRectMake(NSMinX(cf), 0, cf.size.width, cf.size.height);
		out->x = qb.origin.x + (c.x - NSMinX(cf));
		out->y = qb.origin.y + (NSMaxY(cf) - c.y);
		return;
	}

	/* Fall back to the main screen. */
	NSScreen *main = [NSScreen mainScreen];
	out->x = c.x;
	out->y = main ? (NSMaxY(main.frame) - c.y) : -c.y;
}

/* ------------------------------------------------------------------ */
/* Client (top left origin) <-> view (bottom left origin) conversion    */
/* ------------------------------------------------------------------ */

static NSRect WasabiClientRectToViewRect(NSRect r, CGFloat height)
{
	return NSMakeRect(r.origin.x, height - r.origin.y - r.size.height, r.size.width, r.size.height);
}

static NSRect WasabiViewRectToClientRect(NSRect r, CGFloat height)
{
	return NSMakeRect(r.origin.x, height - r.origin.y - r.size.height, r.size.width, r.size.height);
}

/* ------------------------------------------------------------------ */
/* The content view                                                    */
/* ------------------------------------------------------------------ */

/*
  A borderless window is not allowed to become the key window by default,
  but the Wasabi code needs the focus to work, so the window is a small
  subclass that allows it.
*/

@interface WASABIWindow : NSWindow
- (void)wasabiWatchActivation;
- (void)wasabiStopWatchingActivation;
@end

@implementation WASABIWindow

- (BOOL)canBecomeKeyWindow
{
	return YES;
}

- (BOOL)canBecomeMainWindow
{
	return YES;
}

/*
  AppKit moves windows that would end up under the menu bar; the Wasabi
  windows are placed by the code itself, so the frame is left alone.
*/
- (NSRect)constrainFrameRect:(NSRect)newFrame toScreen:(NSScreen *)screen
{
	return newFrame;
}

/*
  The window is told when it comes to the front and when it goes back, with the
  message of the activation.
*/
- (void)wasabiActivationChanged:(NSNotification *)notification
{
	if ([notification object] != self)
		return;

	ifc_window *w = Wasabi::Std::Wnd::getWndUserData((__bridge OSWINDOWHANDLE)self);
	if (!w)
		return;

	w->wndProc((__bridge HWND)self, WM_ACTIVATE, [self isKeyWindow] ? 1 : 0, 0);
}

- (void)wasabiWatchActivation
{
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                         selector:@selector(wasabiActivationChanged:)
	                                             name:NSWindowDidBecomeKeyNotification
	                                           object:self];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                         selector:@selector(wasabiActivationChanged:)
	                                             name:NSWindowDidResignKeyNotification
	                                           object:self];
}

- (void)wasabiStopWatchingActivation
{
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)dealloc
{
	[self wasabiStopWatchingActivation];
}

@end

/*
  AppKit can only invalidate rectangles, so the invalid region is tracked
  here.  The rectangles are kept in client coordinates (top left origin),
  exactly like the Win32 ones.
*/

@interface WASABIView : NSView <NSDraggingDestination>
{
	NSMutableArray *_wasabiInvalidRects;
	CALayer *_wasabiLayeredLayer;
	BOOL _wasabiEnabled;
	int _wasabiCursor;
	NSTrackingArea *_wasabiCursorArea;
	NSCursor *_wasabiPointer;
	BOOL _wasabiCursorUpdate;
}

- (void)wasabiSetEnabled:(BOOL)enabled;

/* the pointer of the mouse over the window */
- (void)wasabiSetCursor:(int)kind;
- (void)wasabiSetCursorImage:(CGImageRef)image hotX:(int)hotX hotY:(int)hotY;
- (void)wasabiSetSystemCursor:(int)cursorId;
- (void)wasabiSetPointer:(NSCursor *)cursor;
- (void)wasabiApplyPointer;
- (void)cursorUpdate:(NSEvent *)event;
- (BOOL)wasabiIsEnabled;

- (void)wasabiDeliver:(UINT)message withParam:(WPARAM)wParam andParam:(LPARAM)lParam;
- (void)wasabiSendMouseEvent:(NSEvent *)event message:(UINT)message;
- (void)wasabiSendKeyEvent:(NSEvent *)event message:(UINT)message;
- (BOOL)wasabiHasKeyboard;

/*
  A window that is not enabled still gets the keyboard focus, and the typed
  characters have to reach the window procedure.
*/
- (BOOL)acceptsFirstResponder;
- (void)wasabiSendWheelEvent:(NSEvent *)event;

- (void)wasabiInvalidateClientRect:(NSRect)r;
- (void)wasabiValidateClientRect:(NSRect)r;
- (void)wasabiValidateAll;
- (NSArray *)wasabiInvalidClientRects;
- (NSRect)wasabiInvalidClientBounds;

- (void)wasabiSetLayeredImage:(CGImageRef)image inClientRect:(NSRect)r alpha:(int)alpha;
- (void)wasabiMoveLayeredImageToClientPoint:(NSPoint)p;

/* the window takes the files that are dropped on it */
- (void)wasabiAcceptFileDrops;

@end

@implementation WASABIView

/*
  A window is enabled when it is created, like it is on Win32.  The ivar
  would be zero initialized otherwise, and the view would swallow every
  mouse event.
*/
- (instancetype)initWithFrame:(NSRect)frame
{
	self = [super initWithFrame:frame];
	if (self)
	{
		_wasabiEnabled = YES;

		/*
		  The shape of the pointer of the mouse over the window is asked
		  for by the system, with the message of the cursor.  The place of the mouse that
		  the system has is the one that is used, so that the shape of
		  the pointer is the one of the thing that is under it and not
		  the one of the place where the mouse was the last time.
		*/
		_wasabiCursorArea = [[NSTrackingArea alloc] initWithRect:self.bounds
		                                                options:NSTrackingActiveAlways | NSTrackingMouseMoved | NSTrackingInVisibleRect | NSTrackingCursorUpdate
		                                                  owner:self
		                                               userInfo:nil];
		[self addTrackingArea:_wasabiCursorArea];
	}
	return self;
}

- (BOOL)acceptsFirstResponder
{
	return YES;
}

- (void)wasabiSetEnabled:(BOOL)enabled
{
	_wasabiEnabled = enabled;
}

- (BOOL)wasabiIsEnabled
{
	return _wasabiEnabled;
}

/*
  The view wants to be told when the shape of the pointer of the mouse
  over it is to be changed.  Without this, the system does not ask for
  the shape of the pointer again when the mouse moves, and the shape of
  it would be the one of the place where the mouse was the last time.
*/
- (BOOL)wantsUpdateForCursor
{
	return YES;
}

- (void)wasabiInvalidateClientRect:(NSRect)r
{
	if (_wasabiInvalidRects == nil)
		_wasabiInvalidRects = [[NSMutableArray alloc] init];
	[_wasabiInvalidRects addObject:[NSValue valueWithRect:r]];
	[self setNeedsDisplayInRect:WasabiClientRectToViewRect(r, self.bounds.size.height)];
}

- (void)wasabiValidateClientRect:(NSRect)r
{
	if (_wasabiInvalidRects == nil) return;
	NSMutableArray *remaining = [NSMutableArray array];
	for (NSValue *v in _wasabiInvalidRects)
	{
		NSRect old = [v rectValue];
		if (!NSIntersectsRect(old, r))
			[remaining addObject:v];
	}
	_wasabiInvalidRects = remaining;
}

- (void)wasabiValidateAll
{
	_wasabiInvalidRects = nil;
	[self setNeedsDisplay:NO];
}

- (NSArray *)wasabiInvalidClientRects
{
	return _wasabiInvalidRects ? _wasabiInvalidRects : [NSArray array];
}

- (NSRect)wasabiInvalidClientBounds
{
	NSRect bounds = NSMakeRect(0, 0, 0, 0);
	BOOL first = YES;
	for (NSValue *v in [self wasabiInvalidClientRects])
	{
		NSRect r = [v rectValue];
		if (first)
		{
			bounds = r;
			first = NO;
		}
		else
			bounds = NSUnionRect(bounds, r);
	}
	return bounds;
}

- (void)wasabiSetLayeredImage:(CGImageRef)image inClientRect:(NSRect)r alpha:(int)alpha
{
	if (self.layer == nil) return;
	if (_wasabiLayeredLayer == nil)
	{
		_wasabiLayeredLayer = [CALayer layer];
		[self.layer addSublayer:_wasabiLayeredLayer];
	}
	/*
	  The layer of a non flipped view has its origin in the bottom left
	  corner, so the client rectangle has to be flipped as well.
	*/
	_wasabiLayeredLayer.frame = WasabiClientRectToViewRect(r, self.bounds.size.height);
	_wasabiLayeredLayer.contents = (__bridge id)image;
	_wasabiLayeredLayer.contentsGravity = kCAGravityResize;
	int clamped = alpha < 0 ? 0 : alpha;
	if (clamped > 255) clamped = 255;
	_wasabiLayeredLayer.opacity = (float)clamped / 255.0f;
	[self setNeedsDisplay:YES];
}

- (void)wasabiMoveLayeredImageToClientPoint:(NSPoint)p
{
	if (_wasabiLayeredLayer == nil) return;
	CGRect frame = _wasabiLayeredLayer.frame;
	frame.origin = WasabiClientRectToViewRect(NSMakeRect(p.x, p.y, frame.size.width, frame.size.height),
	                                          self.bounds.size.height).origin;
	_wasabiLayeredLayer.frame = frame;
}

- (NSView *)hitTest:(NSPoint)point
{
	if (!_wasabiEnabled) return nil;
	return [super hitTest:point];
}


- (void)drawRect:(NSRect)dirtyRect
{
  /*
    The Wasabi api layer paints the window, so the paint message goes to
    the window procedure of the window this view belongs to.
  */
  NSWindow *win = [self window];
  if (!win)
    return;

  ifc_window *w = Wasabi::Std::Wnd::getWndUserData((__bridge OSWINDOWHANDLE)win);
  if (!w)
    return;

  NSGraphicsContext *nsctx = [NSGraphicsContext currentContext];
  CGContextRef ctx = nsctx ? [nsctx CGContext] : nullptr;
  if (!ctx)
    return;

  /*
    On Win32 the window procedure gets a device context whose origin is the
    top left corner of the client area.  AppKit's context has its origin at
    the bottom left, so it is flipped for the time of the paint.
  */
  CGContextSaveGState(ctx);
  CGAffineTransform ctm = CGContextGetCTM(ctx);
  if (ctm.d > 0)
  {
    CGFloat height = [self bounds].size.height;
    CGContextTranslateCTM(ctx, 0, height);
    CGContextScaleCTM(ctx, 1.0, -1.0);
  }

  w->wndProc((__bridge HWND)win, WM_PAINT, (WPARAM)ctx, 0);

  CGContextRestoreGState(ctx);
}


/*
  Event handling.

  The Wasabi api layer expects the Win32 message model, so the AppKit
  events are translated into the same messages and handed to the window
  procedure of the Wasabi window that owns this view.
*/
- (void)wasabiDeliver:(UINT)message withParam:(WPARAM)wParam andParam:(LPARAM)lParam
{
  NSWindow *win = [self window];
  if (!win)
    return;

  ifc_window *w = Wasabi::Std::Wnd::getWndUserData((__bridge OSWINDOWHANDLE)win);
  if (!w)
    return;

  /*
    The keys of the keyboard belong to the window that has them, and to
    the application that is in front.  A player that takes the keys of
    the user while he is writing in another application is of no use to
    him, so the keys are only given to the window when the window has
    the keyboard and the application is in front.

    The keys are stopped here, where every message of the window goes
    through, so that no way of them gets past this.
  */
  switch (message)
  {
    case WM_KEYDOWN:
    case WM_KEYUP:
    case WM_CHAR:
    case WM_SYSKEYDOWN:
    case WM_SYSKEYUP:
      if (![self wasabiHasKeyboard])
        return;
      break;
    default:
      break;
  }

  w->wndProc((__bridge HWND)win, message, wParam, lParam);
}

- (void)wasabiSendMouseEvent:(NSEvent *)event message:(UINT)message
{
  if (!event)
    return;

  NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
  CGFloat height = self.bounds.size.height;

  /* the api layer expects the client coordinates, with the origin in the
     top left corner */
  int x = (int)lround(p.x);
  int y = (int)lround(height - p.y);

  LPARAM lParam = (LPARAM)((((DWORD)y & 0xFFFF) << 16) | ((DWORD)x & 0xFFFF));

  /*
    The keys that were held down when the mouse was pressed come with the
    message.
  */
  NSUInteger modifiers = [event modifierFlags];
  WPARAM wParam = 0;

  if (modifiers & NSEventModifierFlagShift)
    wParam |= MK_SHIFT;
  if (modifiers & NSEventModifierFlagControl)
    wParam |= MK_CONTROL;
  if (modifiers & NSEventModifierFlagOption)
    wParam |= MK_ALT;

  switch (message)
  {
    case WM_LBUTTONDOWN:
    case WM_LBUTTONUP:
      wParam |= MK_LBUTTON;
      break;
    case WM_RBUTTONDOWN:
    case WM_RBUTTONUP:
      wParam |= MK_RBUTTON;
      break;
    case WM_MBUTTONDOWN:
    case WM_MBUTTONUP:
      wParam |= MK_MBUTTON;
      break;
    default:
      break;
  }

  /*
    A mouse that is dragged comes with the button that is held down, the
    same way it comes in the client of windows.
  */
  switch ([event type])
  {
    case NSEventTypeLeftMouseDragged:
      wParam |= MK_LBUTTON;
      break;
    default:
      break;
    case NSEventTypeRightMouseDragged:
      wParam |= MK_RBUTTON;
      break;
    case NSEventTypeOtherMouseDragged:
      wParam |= MK_MBUTTON;
      break;
  }

  [self wasabiDeliver:message withParam:wParam andParam:lParam];
}

- (BOOL)wasabiHasKeyboard
{
  /*
    The keys of the keyboard belong to the window that has them.  A
    player that takes the keys of the user while he is writing in
    another application is of no use to him, so the keys are only given
    to the window when the window has the keyboard.
  */
  NSWindow *owner = [self window];
  if (!owner || ![owner isKeyWindow])
    return NO;

  return [NSApp isActive];
}

- (void)wasabiSendKeyEvent:(NSEvent *)event message:(UINT)message
{
  if (!event)
    return;

  if (![self wasabiHasKeyboard])
    return;

  WPARAM wParam = (WPARAM)[event keyCode];
  LPARAM lParam = 0;

  if (message == WM_CHAR)
  {
    NSString *chars = [event charactersIgnoringModifiers];
    if ([chars length])
      wParam = (WPARAM)[chars characterAtIndex:0];
  }

  /*
    The keys that were held down when the key was pressed come with the
    message, so that the code that handles the key knows them.
  */
  NSUInteger modifiers = [event modifierFlags];
  LPARAM flags = 0;

  if (modifiers & NSEventModifierFlagShift)
    flags |= KEY_MOD_SHIFT;
  if (modifiers & NSEventModifierFlagControl)
    flags |= KEY_MOD_CONTROL;
  if (modifiers & NSEventModifierFlagOption)
    flags |= KEY_MOD_ALT;
  if (modifiers & NSEventModifierFlagCommand)
    flags |= KEY_MOD_COMMAND;

  lParam = flags << 16;

  [self wasabiDeliver:message withParam:wParam andParam:lParam];
}

- (void)wasabiSendWheelEvent:(NSEvent *)event
{
  if (!event)
    return;

  double delta = [event scrollingDeltaY];
  int lines = (int)lround(delta);
  if (!lines)
    return;

  NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
  CGFloat height = self.bounds.size.height;
  int x = (int)lround(p.x);
  int y = (int)lround(height - p.y);

  LPARAM lParam = (LPARAM)((((DWORD)y & 0xFFFF) << 16) | ((DWORD)x & 0xFFFF));
  WPARAM wParam = lines * 120;
  [self wasabiDeliver:WM_MOUSEWHEEL withParam:wParam andParam:lParam];
}

- (void)mouseDown:(NSEvent *)event
{
  /*
    A double click is a click that comes twice in a short time, and the
    second one of them is told apart from the first one.
  */
  [self wasabiSendMouseEvent:event message:([event clickCount] >= 2 ? WM_LBUTTONDBLCLK : WM_LBUTTONDOWN)];
  /*
    The default implementation keeps the mouse tracking of the window, so
    that the dragged and the released events still arrive here.
  */
  [super mouseDown:event];
}

- (void)mouseUp:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_LBUTTONUP];
}

- (void)rightMouseDown:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_RBUTTONDOWN];
  [super rightMouseDown:event];
}

- (void)rightMouseUp:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_RBUTTONUP];
}

- (void)otherMouseDown:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MBUTTONDOWN];
  [super otherMouseDown:event];
}

- (void)otherMouseUp:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MBUTTONUP];
}

- (void)mouseMoved:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MOUSEMOVE];
}

/*
  The pointer of the mouse over the window.  The kinds of them are the
  ones that the client of windows has.

  The shape of the pointer is kept and put on the window when the system
  asks for it, so that it is only over the window that is asked for it
  and does not stay over the other windows when the mouse leaves it.
*/
- (void)wasabiSetCursor:(int)kind
{
  NSCursor *cursor = nil;

  switch (kind)
  {
    case 1: cursor = [NSCursor resizeLeftRightCursor]; break;
    case 2: cursor = [NSCursor resizeUpDownCursor]; break;
    case 3: cursor = [NSCursor operationNotAllowedCursor]; break;
    default: cursor = [NSCursor arrowCursor]; break;
  }

  [self wasabiSetPointer:cursor];
}

/*
  The pointer of the mouse with a picture of its own, the way the client
  of windows has it with the cursors of the skin.  The place of the point
  of the picture is at the left of the top of it, the way the cursors of
  the client of windows have it.
*/
- (void)wasabiSetCursorImage:(CGImageRef)image hotX:(int)hotX hotY:(int)hotY
{
  if (!image)
  {
    [self wasabiSetPointer:[NSCursor arrowCursor]];
    return;
  }

  size_t w = CGImageGetWidth(image);
  size_t h = CGImageGetHeight(image);
  if (!w || !h)
    return;

  NSImage *picture = [[NSImage alloc] initWithCGImage:image
                                                size:NSMakeSize((CGFloat)w, (CGFloat)h)];
  if (!picture)
    return;

  NSCursor *cursor = [[NSCursor alloc] initWithImage:picture
                                              hotSpot:NSMakePoint((CGFloat)hotX, (CGFloat)hotY)];
  [self wasabiSetPointer:cursor];
}

/*
  One of the pointers of the system, the way the client of windows has
  them with the ids of them.
*/
- (void)wasabiSetSystemCursor:(int)cursorId
{
  NSCursor *cursor = nil;

  switch (cursorId)
  {
    case IDC_ARROW:       cursor = [NSCursor arrowCursor]; break;
    case IDC_IBEAM:       cursor = [NSCursor IBeamCursor]; break;
    case IDC_CROSS:       cursor = [NSCursor crosshairCursor]; break;
    case IDC_SIZEWE:      cursor = [NSCursor resizeLeftRightCursor]; break;
    case IDC_SIZENS:      cursor = [NSCursor resizeUpDownCursor]; break;
    case IDC_SIZEALL:     cursor = [NSCursor closedHandCursor]; break;
    case IDC_NO:          cursor = [NSCursor operationNotAllowedCursor]; break;
    case IDC_HAND:        cursor = [NSCursor pointingHandCursor]; break;
    case IDC_SIZENWSE: case IDC_SIZENESW:    cursor = [NSCursor resizeLeftRightCursor]; break;
    case IDC_UPARROW:     cursor = [NSCursor resizeUpDownCursor]; break;
    default:
      /* IDC_WAIT and IDC_APPSTARTING have no AppKit equivalent */
      cursor = [NSCursor arrowCursor];
      break;
  }

  [self wasabiSetPointer:cursor];
}

/*
  The pointer that is wanted is kept, and it is put on the screen at
  once when the system is asking for the shape of the pointer over the
  window.
*/
- (void)wasabiSetPointer:(NSCursor *)cursor
{
  if (!cursor)
    cursor = [NSCursor arrowCursor];

  if (_wasabiPointer == cursor)
    return;

  _wasabiPointer = cursor;

  if (_wasabiCursorUpdate)
    [_wasabiPointer set];
}

- (void)wasabiApplyPointer
{
  if (_wasabiPointer)
    [_wasabiPointer set];
}

/*
  The system asks for the shape of the pointer of the mouse over the
  window.  The client of the window is asked for it, with the message of the cursor, and the
  shape that it wants is put on the window.  The place of the mouse is
  the one that the system has, so that the shape of the pointer is the
  one of the thing that is under it.
*/
- (void)cursorUpdate:(NSEvent *)event
{
  [super cursorUpdate:event];

  NSWindow *win = [self window];
  if (!win)
    return;

  /* the place of the mouse, the way the client of windows has it: the
     origin is in the top left corner of the window */
  NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
  CGFloat height = self.bounds.size.height;
  int x = (int)lround(p.x);
  int y = (int)lround(height - p.y);

  _wasabiCursorUpdate = YES;
  [self wasabiDeliver:WM_SETCURSOR withParam:reinterpret_cast<WPARAM>(win)
             andParam:(LPARAM)((((unsigned long)(y & 0xFFFF)) << 16) | ((unsigned long)(x & 0xFFFF)))];
  _wasabiCursorUpdate = NO;

  [self wasabiApplyPointer];
}

- (void)mouseExited:(NSEvent *)event
{
  /*
    The mouse has left the window, when the mouse leaves one of its windows.
  */
  [self wasabiDeliver:WM_MOUSELEAVE withParam:0 andParam:0];
}

- (void)mouseDragged:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MOUSEMOVE];
}

- (void)rightMouseDragged:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MOUSEMOVE];
}

- (void)otherMouseDragged:(NSEvent *)event
{
  [self wasabiSendMouseEvent:event message:WM_MOUSEMOVE];
}

- (void)scrollWheel:(NSEvent *)event
{
  [self wasabiSendWheelEvent:event];
}

- (void)keyDown:(NSEvent *)event
{
  [self wasabiSendKeyEvent:event message:WM_KEYDOWN];

  /*
    Win32 sends the typed character as a separate message, so the code that
    handles text input gets it.  The arrow and function keys have no
    character, so they are left out.

    The character belongs to the window that has the keyboard, the same
    way the key of it does.
  */
  if (![self wasabiHasKeyboard])
    return;

  NSString *chars = [event charactersIgnoringModifiers];
  if ([chars length] == 1)
  {
    unichar c = [chars characterAtIndex:0];
    if (c < 128)
    {
      NSUInteger modifiers = [event modifierFlags];
      LPARAM flags = 0;

      if (modifiers & NSEventModifierFlagShift)
        flags |= KEY_MOD_SHIFT;
      if (modifiers & NSEventModifierFlagControl)
        flags |= KEY_MOD_CONTROL;
      if (modifiers & NSEventModifierFlagOption)
        flags |= KEY_MOD_ALT;
      if (modifiers & NSEventModifierFlagCommand)
        flags |= KEY_MOD_COMMAND;

      [self wasabiDeliver:WM_CHAR withParam:(WPARAM)c andParam:(flags << 16)];
    }
  }
}

- (void)keyUp:(NSEvent *)event
{
  [self wasabiSendKeyEvent:event message:WM_KEYUP];
}

- (void)flagsChanged:(NSEvent *)event
{
  [self wasabiSendKeyEvent:event message:WM_SYSKEYDOWN];
}


/* ------------------------------------------------------------------ */
/* Drag and drop                                                       */
/* ------------------------------------------------------------------ */

/*
  The files of a drop.  The names are kept in a list of their own, so that
  the window procedure can read them the same way as on the windows.
*/
class DroppedFiles
{
public:
  ~DroppedFiles()
  {
    for (size_t i = 0; i < names.size(); i++)
      free(names[i]);
  }

  std::vector<wchar_t *> names;

  /* the place of the drop in the client of the window */
  int x;
  int y;

  /* the keys of the modifiers that were held down at the drop */
  int flags;
};

/*
  The window takes the files that are dropped on it, the same way the
  windows do it.  The drop is given to the window procedure as the
  WM_DROPFILES message, with the handle of the files in it.
*/
- (void)wasabiAcceptFileDrops
{
  [self registerForDraggedTypes:@[ NSPasteboardTypeFileURL ]];
}

/* the files of the pasteboard that are files */
- (NSArray<NSURL *> *)wasabiFileURLsOf:(id<NSDraggingInfo>)info
{
  NSPasteboard *pasteboard = [info draggingPasteboard];

  NSArray<NSURL *> *urls = [pasteboard readObjectsForClasses:@[ [NSURL class] ]
                                                       options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
  if (urls.count)
    return urls;

  /*
    The older way of telling the files: the pasteboard holds the names of
    them as text.  The name of the kind of that list is written out, for
    the constant of the system for it has been taken away.
  */
  NSArray *names = [pasteboard propertyListForType:@"NSFilenamesPboardType"];
  NSMutableArray<NSURL *> *out = [NSMutableArray array];
  for (NSString *name in names)
  {
    if (![name isKindOfClass:[NSString class]]) continue;
    [out addObject:[NSURL fileURLWithPath:name]];
  }

  return out;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info
{
  if (![[self wasabiFileURLsOf:info] count])
    return NSDragOperationNone;

  return NSDragOperationCopy;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info
{
  return [self draggingEntered:info];
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)info
{
  return [[self wasabiFileURLsOf:info] count] != 0;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)info
{
  NSArray<NSURL *> *urls = [self wasabiFileURLsOf:info];
  if (!urls.count)
    return NO;

  /* the names of the files are kept for the window procedure */
  DroppedFiles *dropped = new DroppedFiles();
  dropped->names.reserve(urls.count);

  /*
    The place of the drop is kept as well, so that the window can put
    the files in the place of it.
  */
  {
    NSPoint screen = [info draggingLocation];
    NSWindow *window = [self window];
    NSPoint inWindow = window ? [window convertPointFromScreen:screen] : screen;
    NSPoint inView = [self convertPoint:inWindow fromView:nil];

    dropped->x = (int)lround(inView.x);
    dropped->y = (int)lround(self.bounds.size.height - inView.y);
  }

  /*
    The keys of the modifiers that were held down at the drop are kept
    as well, so that the window can tell a drop that was made with the
    shift key from one that was not, with the state of the keys.
  */
  {
    CGEventFlags state = CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState);

    dropped->flags = 0;

    if (state & kCGEventFlagMaskShift)
      dropped->flags |= MK_SHIFT;
    if (state & kCGEventFlagMaskControl)
      dropped->flags |= MK_CONTROL;
    if (state & kCGEventFlagMaskAlternate)
      dropped->flags |= MK_ALT;
  }

  for (NSURL *url in urls)
  {
    const char *path = [[url path] UTF8String];
    if (!path) continue;

    /* the names of the files are in the bytes of UTF-8 */
    wchar_t *name = UTF8_to_WCHAR(path);
    if (!name) continue;

    dropped->names.push_back(name);
  }

  if (dropped->names.empty())
  {
    delete dropped;
    return NO;
  }

  /*
    The drop goes to the window procedure of the window that owns the
    view, the same way as on the windows.
  */
  NSWindow *win = [self window];
  if (!win)
  {
    delete dropped;
    return NO;
  }

  ifc_window *w = Wasabi::Std::Wnd::getWndUserData((__bridge OSWINDOWHANDLE)win);
  if (!w)
  {
    delete dropped;
    return NO;
  }

  w->wndProc((__bridge HWND)win, WM_DROPFILES, (WPARAM)dropped, 0);
  return YES;
}

- (void)concludeDragOperation:(id<NSDraggingInfo>)info
{
}

@end

/* ------------------------------------------------------------------ */
/* Region helpers                                                      */
/* ------------------------------------------------------------------ */

/*
  CoreGraphics paths cannot be reset, so a region that has to be modified
  in place (the Win32 API modifies the HRGN that is passed in) is kept in a
  side table: the clipped result is stored under the address of the path and
  picked up by invalidateRegion().
*/

static std::map<const void *, CGPathRef> &WasabiClippedRegions(void)
{
	static std::map<const void *, CGPathRef> regions;
	return regions;
}

/*
  Subtracts a rectangle from a path.  CoreGraphics only grew path boolean
  operations in macOS 13; the fallback approximates the result by cutting
  the bounding box of the path into up to four rectangles.
*/
static CGPathRef WasabiSubtractRect(CGPathRef path, NSRect rect)
{
	if (!path) return nullptr;
	if (@available(macOS 13.0, *))
	{
		CGPathRef r = CGPathCreateWithRect(rect, nullptr);
		CGPathRef result = CGPathCreateCopyBySubtractingPath(path, r, false);
		CGPathRelease(r);
		return result;
	}

	CGRect box = CGPathGetBoundingBox(path);
	CGRect cut = CGRectIntersection(box, rect);
	CGPathRef result = nullptr;
	if (!CGRectIsNull(cut) && !CGRectIsEmpty(cut))
	{
		CGMutablePathRef p = CGPathCreateMutable();
		if (cut.origin.x > box.origin.x)
			CGPathAddRect(p, nullptr, CGRectMake(box.origin.x, box.origin.y, cut.origin.x - box.origin.x, box.size.height));
		if (CGRectGetMaxX(cut) < CGRectGetMaxX(box))
			CGPathAddRect(p, nullptr, CGRectMake(CGRectGetMaxX(cut), box.origin.y, CGRectGetMaxX(box) - CGRectGetMaxX(cut), box.size.height));
		if (cut.origin.y > box.origin.y)
			CGPathAddRect(p, nullptr, CGRectMake(box.origin.x, box.origin.y, cut.size.width, cut.origin.y - box.origin.y));
		if (CGRectGetMaxY(cut) < CGRectGetMaxY(box))
			CGPathAddRect(p, nullptr, CGRectMake(box.origin.x, CGRectGetMaxY(cut), cut.size.width, CGRectGetMaxY(box) - CGRectGetMaxY(cut)));
		result = p;
	}
	else
		result = CGPathCreateCopy(path);
	return result;
}

/* ------------------------------------------------------------------ */
/* String helpers                                                      */
/* ------------------------------------------------------------------ */

static NSString *WasabiStringFromWide(const wchar_t *str)
{
	if (!str) return nil;
	/*
	  wchar_t is UTF-32 on macOS, which is little endian; the generic
	  kCFStringEncodingUTF32 does not work on a little endian machine.
	*/
	CFStringRef cfstr = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str,
	                                            wcslen(str) * sizeof(wchar_t), kCFStringEncodingUTF32LE, false);
	if (!cfstr) return nil;
	/* the string of the core foundation is taken over by the runtime of it */
	NSString *ret = (__bridge_transfer NSString *)cfstr;
	return ret;
}

static void WasabiCopyWideToBuffer(NSString *str, wchar_t *buf, int maxlen)
{
	if (!buf || maxlen <= 0) return;
	buf[0] = 0;
	if (!str) return;

	CFStringRef cfstr = (__bridge CFStringRef)str;
	CFIndex len = CFStringGetLength(cfstr);
	if (len <= 0) return;

	UniChar *utf16 = (UniChar *)malloc(sizeof(UniChar) * (size_t)(len + 1));
	if (!utf16) return;
	CFStringGetCharacters(cfstr, CFRangeMake(0, len), utf16);

	/*
	  wchar_t is UTF-32 on macOS, while CoreFoundation hands out UTF-16, so
	  the surrogate pairs have to be combined.
	*/
	int out = 0;
	for (CFIndex i = 0; i < len && out < maxlen - 1; i++)
	{
		UniChar c = utf16[i];
		if (c >= 0xD800 && c <= 0xDBFF && i + 1 < len)
		{
			UniChar c2 = utf16[i + 1];
			if (c2 >= 0xDC00 && c2 <= 0xDFFF)
			{
				buf[out++] = (wchar_t)(0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00));
				i++;
				continue;
			}
		}
		buf[out++] = (wchar_t)c;
	}
	buf[out] = 0;
	free(utf16);
}

/* ------------------------------------------------------------------ */
/* Wasabi::Std::Wnd                                                     */
/* ------------------------------------------------------------------ */

OSWINDOWHANDLE Wasabi::Std::Wnd::createWnd(RECT *r, int nochild, int acceptdrops, OSWINDOWHANDLE parent,
                                            OSMODULEHANDLE module, ifc_window *rw)
{
	if (!r) return INVALIDOSWINDOWHANDLE;

	/* Windows have to be created with an application around. */
	[NSApplication sharedApplication];

	int x = r->left;
	int y = r->top;
	int w = r->right - r->left;
	int h = r->bottom - r->top;
	if (w < 0) w = 0;
	if (h < 0) h = 0;

	NSWindow *wnd = [[WASABIWindow alloc] initWithContentRect:NSMakeRect(0, 0, w, h)
	                                                   styleMask:NSWindowStyleMaskBorderless
	                                                     backing:NSBackingStoreBuffered
	                                                       defer:NO];
	if (!wnd) return INVALIDOSWINDOWHANDLE;

	wnd.releasedWhenClosed = NO;
	wnd.opaque = NO;
	wnd.backgroundColor = [NSColor clearColor];
	wnd.hasShadow = NO;
	wnd.level = NSNormalWindowLevel;
	wnd.movable = NO;
	wnd.movableByWindowBackground = NO;
	/*
	  Without this the window only gets the mouse moved events while a
	  button is held down, and the hover effects of the api layer never
	  fire.
	*/
	[wnd setAcceptsMouseMovedEvents:YES];

	/* the window is told when it comes to the front */
	[(WASABIWindow *)wnd wasabiWatchActivation];

	WASABIView *view = [[WASABIView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
	wnd.contentView = view;

	/* Remember the Wasabi window this belongs to (like the Win32 user data). */
	objc_setAssociatedObject(wnd, kWasabiUserDataKey, (__bridge id)rw, OBJC_ASSOCIATION_ASSIGN);
	objc_setAssociatedObject(wnd, kWasabiLayeredKey, @NO, OBJC_ASSOCIATION_RETAIN);

	if (acceptdrops)
	{
		[view wasabiAcceptFileDrops];
	}

	if (parent != nullptr && !nochild)
	{
		/*
		  A child window: its coordinates are relative to the client area
		  of the parent, which has its origin in the top left corner.
		  AppKit keeps the frame of a child window in screen coordinates,
		  so the position has to be translated.
		*/
		NSWindow *par = WASABI_WINDOW(parent);
		NSView *pview = par ? par.contentView : nil;
		CGFloat ph = pview ? pview.bounds.size.height : 0;
		NSPoint parOrigin = par ? [par convertPointToScreen:NSZeroPoint] : NSZeroPoint;
		[par addChildWindow:wnd ordered:NSWindowAbove];
		[wnd setFrameOrigin:NSMakePoint(parOrigin.x + x, parOrigin.y + ph - y - h)];
	}
	else
	{
		/* A top level window: the position is given in screen coordinates. */
		CGPoint q = CGPointMake(x, y);
		CGPoint c;
		WasabiQuartzToCocoa(q, &c);
		[wnd setFrameOrigin:NSMakePoint(c.x, c.y - h)];
	}

	[WasabiWindowRegistry() addObject:wnd];
	return WASABI_HANDLE(wnd);
}

void Wasabi::Std::Wnd::destroyWnd(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;

	NSWindow *par = window.parentWindow;
	if (par)
		[par removeChildWindow:window];

	[window orderOut:nil];
	[window close];

	objc_setAssociatedObject(window, kWasabiUserDataKey, nil, OBJC_ASSOCIATION_ASSIGN);
	if (g_captureWindow == window) g_captureWindow = nil;
	if (g_focusWindow == window) g_focusWindow = nil;
	if (g_activeWindow == window) g_activeWindow = nil;

	/* Release our reference last, the window may die with it. */
	[WasabiWindowRegistry() removeObject:window];
}

int Wasabi::Std::Wnd::isValidWnd(OSWINDOWHANDLE wnd)
{
	return WasabiIsOurWindow(WASABI_WINDOW(wnd)) ? 1 : 0;
}

ifc_window *Wasabi::Std::Wnd::getWndUserData(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return nullptr;
	void *object = (__bridge void *)objc_getAssociatedObject(window, kWasabiUserDataKey);
	return reinterpret_cast<ifc_window *>(object);
}

/*
  The pointer of the mouse over the window.  The kinds of them are the
  ones that the client of windows has.
*/
void Wasabi::Std::Wnd::setCursor(OSWINDOWHANDLE wnd, int kind)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;

	if (![window.contentView isKindOfClass:[WASABIView class]]) return;

	[(WASABIView *)window.contentView wasabiSetCursor:kind];
}

void Wasabi::Std::Wnd::setWndPos(OSWINDOWHANDLE wnd, OSWINDOWHANDLE zorder, int x, int y, int w, int h,
                                 int nozorder, int noactive, int nocopybits, int nomove, int noresize)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;

	NSRect frame = window.frame;
	NSWindow *par = window.parentWindow;

	if (par)
	{
		/*
		  Child windows are positioned inside the client area of the parent,
		  while AppKit keeps their frame in screen coordinates.
		*/
		NSView *pview = par.contentView;
		CGFloat ph = pview ? pview.bounds.size.height : 0;
		NSPoint parOrigin = [par convertPointToScreen:NSZeroPoint];
		if (!nomove)
			frame.origin = NSMakePoint(parOrigin.x + x, parOrigin.y + ph - y - h);
	}
	else if (!nomove)
	{
		CGPoint q = CGPointMake(x, y);
		CGPoint c;
		WasabiQuartzToCocoa(q, &c);
		frame.origin = NSMakePoint(c.x, c.y - h);
	}

	if (!noresize)
		frame.size = NSMakeSize(w, h);

	[window setFrame:frame display:YES];

	if (!nozorder)
	{
		if (zorder == nullptr)
		{
			/* Bring it to the front of its level. */
			if (window.level < NSNormalWindowLevel)
				[window setLevel:NSNormalWindowLevel];
			[window orderFront:nil];
		}
		else
		{
			NSWindow *other = WASABI_WINDOW(zorder);
			if (other && other != window)
				[other orderWindow:NSWindowBelow relativeTo:[window windowNumber]];
		}
	}

	if (!noactive)
		[window makeKeyAndOrderFront:nil];

	/*
	  SWP_NOCOPYBITS has no Cocoa equivalent; the content is preserved by
	  the (undocumented) backing store of the window.
	*/
}

void Wasabi::Std::Wnd::bringToFront(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	if (window.level < NSNormalWindowLevel)
		[window setLevel:NSNormalWindowLevel];
	[window orderFront:nil];
}

void Wasabi::Std::Wnd::sendToBack(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	/*
	  Cocoa orders windows by level first, so a window that has to go
	  behind the other windows of its application is moved one level down.
	*/
	if (window.level > NSNormalWindowLevel - 1)
		[window setLevel:NSNormalWindowLevel - 1];
	[window orderFront:nil];
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getWindowFromPoint(POINT pt)
{
	CGPoint q = CGPointMake(pt.x, pt.y);
	CGPoint c;
	WasabiQuartzToCocoa(q, &c);
	NSPoint p = NSMakePoint(c.x, c.y);

	/* NSApp.windows is ordered front to back. */
	NSArray *windows = [NSApplication sharedApplication].windows;
	for (NSWindow *window in windows)
	{
		if (!WasabiIsOurWindow(window)) continue;
		if (![window isVisible]) continue;
		if (NSPointInRect(p, window.frame))
			return WASABI_HANDLE(window);
	}
	return nullptr;
}

int Wasabi::Std::Wnd::isWndVisible(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return 0;
	return [window isVisible] ? 1 : 0;
}

void Wasabi::Std::Wnd::showWnd(OSWINDOWHANDLE wnd, int noactivate)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	if (noactivate)
		[window orderFront:nil];
	else
		[window makeKeyAndOrderFront:nil];
}

void Wasabi::Std::Wnd::hideWnd(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	[window orderOut:nil];
}

int Wasabi::Std::Wnd::isPopup(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return 0;
	/* Top level windows are the popup ones, children are not. */
	return window.parentWindow == nil ? 1 : 0;
}

void Wasabi::Std::Wnd::setEnabled(OSWINDOWHANDLE wnd, int enabled)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if ([view isKindOfClass:[WASABIView class]])
		[view wasabiSetEnabled:enabled ? YES : NO];
}

void Wasabi::Std::Wnd::setFocus(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	g_focusWindow = window;
	[window makeKeyAndOrderFront:nil];
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getFocus()
{
	NSWindow *window = [NSApplication sharedApplication].keyWindow;
	if (WasabiIsOurWindow(window)) return WASABI_HANDLE(window);
	return WASABI_HANDLE(g_focusWindow);
}

void Wasabi::Std::Wnd::setTopmost(OSWINDOWHANDLE wnd, int topmost)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	[window setLevel:topmost ? NSFloatingWindowLevel : NSNormalWindowLevel];
}

void Wasabi::Std::Wnd::invalidateRect(OSWINDOWHANDLE wnd, RECT *r)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (r == nullptr)
	{
		RECT cr;
		Wasabi::Std::Wnd::getClientRect(wnd, &cr);
		NSRect rect = NSMakeRect(cr.left, cr.top, cr.right - cr.left, cr.bottom - cr.top);
		[view wasabiInvalidateClientRect:rect];
	}
	else
	{
		NSRect rect = NSMakeRect(r->left, r->top, r->right - r->left, r->bottom - r->top);
		[view wasabiInvalidateClientRect:rect];
	}
}

void Wasabi::Std::Wnd::invalidateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (!region)
	{
		Wasabi::Std::Wnd::invalidateRect(wnd, nullptr);
		return;
	}

	/* Keep the child windows out of the invalidation, like Win32 does. */
	Wasabi::Std::Wnd::clipOSChildren(wnd, region);

	CGPathRef effective = region;
	std::map<const void *, CGPathRef>::iterator it = WasabiClippedRegions().find((const void *)region);
	if (it != WasabiClippedRegions().end())
		effective = it->second;

	CGRect box = CGPathGetBoundingBox(effective);
	if (CGRectIsNull(box) || CGRectIsEmpty(box)) return;
	NSRect rect = NSMakeRect(box.origin.x, box.origin.y, box.size.width, box.size.height);
	[view wasabiInvalidateClientRect:rect];
}

void Wasabi::Std::Wnd::validateRect(OSWINDOWHANDLE wnd, RECT *r)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (r == nullptr)
	{
		[view wasabiValidateAll];
	}
	else
	{
		NSRect rect = NSMakeRect(r->left, r->top, r->right - r->left, r->bottom - r->top);
		[view wasabiValidateClientRect:rect];
	}
}

void Wasabi::Std::Wnd::validateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (!region)
	{
		[view wasabiValidateAll];
		return;
	}

	CGRect box = CGPathGetBoundingBox(region);
	if (CGRectIsNull(box) || CGRectIsEmpty(box)) return;
	NSRect rect = NSMakeRect(box.origin.x, box.origin.y, box.size.width, box.size.height);
	[view wasabiValidateClientRect:rect];
}

void Wasabi::Std::Wnd::update(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;
	[view displayIfNeeded];
}

int Wasabi::Std::Wnd::getUpdateRect(OSWINDOWHANDLE wnd, RECT *r)
{
	if (r) r->left = r->top = r->right = r->bottom = 0;

	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return 0;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return 0;

	NSRect bounds = [view wasabiInvalidClientBounds];
	if (bounds.size.width <= 0 && bounds.size.height <= 0) return 0;
	if (r)
	{
		r->left = (int)lround(bounds.origin.x);
		r->top = (int)lround(bounds.origin.y);
		r->right = (int)lround(bounds.origin.x + bounds.size.width);
		r->bottom = (int)lround(bounds.origin.y + bounds.size.height);
	}
	return 1;
}

void Wasabi::Std::Wnd::getUpdateRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region)
{
	if (!region) return;

	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	for (NSValue *v in [view wasabiInvalidClientRects])
	{
		NSRect r = [v rectValue];
		CGPathAddRect((CGMutablePathRef)region, nullptr, CGRectMake(r.origin.x, r.origin.y, r.size.width, r.size.height));
	}
}

int Wasabi::Std::Wnd::haveGetRandomRegion()
{
	/* GetRandomRgn() is a DirectX era API, it has no macOS equivalent. */
	return 0;
}

void Wasabi::Std::Wnd::getRandomRegion(HDC hdc, OSREGIONHANDLE region)
{
	/* Not available on macOS; the region is left untouched. */
}

void Wasabi::Std::Wnd::setWndRegion(OSWINDOWHANDLE wnd, OSREGIONHANDLE region, int redraw)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (!region)
	{
		view.layer.mask = nil;
		if (redraw) [view setNeedsDisplay:YES];
		return;
	}

	/*
	  A shaped window is emulated with a layer mask.  The region is given in
	  client coordinates (top left origin) while the layer of the view uses
	  the bottom left origin, so the path is flipped.
	*/
	CGFloat height = view.bounds.size.height;
	CGAffineTransform flip = CGAffineTransformMake(1, 0, 0, -1, 0, height);
	CGPathRef flipped = CGPathCreateCopyByTransformingPath(region, &flip);
	if (!flipped) return;

	CAShapeLayer *mask = [CAShapeLayer layer];
	mask.frame = view.bounds;
	mask.path = flipped;
	/* the layer of the shape keeps the path, so it is let go here */
	CGPathRelease(flipped);
	view.wantsLayer = YES;
	view.layer.mask = mask;

	if (redraw) [view setNeedsDisplay:YES];
}

int Wasabi::Std::Wnd::isDesktopAlphaAvailable()
{
	/* NSWindow has a whole window alpha value. */
	return 1;
}

int Wasabi::Std::Wnd::isTransparencyAvailable()
{
	/* Layer backed views give per pixel transparency. */
	return 1;
}

void Wasabi::Std::Wnd::setLayeredWnd(OSWINDOWHANDLE wnd, int layered)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;

	if (layered)
	{
		/*
		  Cocoa has no per pixel window alpha for a plain window, but a
		  layer backed view with a transparent background gives the same
		  result: everything that is not painted stays transparent.
		*/
		view.wantsLayer = YES;
		view.layer.backgroundColor = [NSColor clearColor].CGColor;
		window.opaque = NO;
		window.backgroundColor = [NSColor clearColor];
		window.hasShadow = NO;
	}
	else
	{
		view.layer.backgroundColor = nil;
		window.opaque = YES;
		window.backgroundColor = [NSColor windowBackgroundColor];
	}

	objc_setAssociatedObject(window, kWasabiLayeredKey, @(layered ? YES : NO), OBJC_ASSOCIATION_RETAIN);
	[view setNeedsDisplay:YES];
}

int Wasabi::Std::Wnd::isLayeredWnd(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return 0;
	NSNumber *flag = objc_getAssociatedObject(window, kWasabiLayeredKey);
	return flag ? [flag boolValue] : 0;
}

void Wasabi::Std::Wnd::setLayeredAlpha(OSWINDOWHANDLE wnd, int amount)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	if (amount < 0) amount = 0;
	if (amount > 255) amount = 255;
	[window setAlphaValue:(float)amount / 255.0f];
}

void Wasabi::Std::Wnd::updateLayeredWnd(OSWINDOWHANDLE wnd, int x, int y, int w, int h, HDC surfdc, int alpha)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;
	if (!surfdc) return;

	/*
	  The surface is a bitmap context; it is turned into an image and used
	  as the content of a layer that is placed over the window.
	*/
	CGImageRef image = CGBitmapContextCreateImage(surfdc);
	if (!image) return; /* the surface is not a bitmap context */

	[view wasabiSetLayeredImage:image inClientRect:NSMakeRect(x, y, w, h) alpha:alpha];
	CGImageRelease(image);
}

void Wasabi::Std::Wnd::moveLayeredWnd(OSWINDOWHANDLE wnd, int x, int y)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WASABIView *view = (WASABIView *)window.contentView;
	if (![view isKindOfClass:[WASABIView class]]) return;
	[view wasabiMoveLayeredImageToClientPoint:NSMakePoint(x, y)];
}

void Wasabi::Std::Wnd::getClientRect(OSWINDOWHANDLE wnd, RECT *r)
{
	if (!r) return;
	r->left = 0;
	r->top = 0;
	r->right = 0;
	r->bottom = 0;

	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	NSView *view = window.contentView;
	if (!view) return;
	r->right = (int)lround(view.bounds.size.width);
	r->bottom = (int)lround(view.bounds.size.height);
}

void Wasabi::Std::Wnd::getWindowRect(OSWINDOWHANDLE wnd, RECT *r)
{
	if (!r) return;
	r->left = r->top = r->right = r->bottom = 0;

	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;

	NSRect frame = window.frame;
	CGPoint q;
	WasabiCocoaToQuartz(frame.origin, &q);
	/*
	  The Cocoa frame origin is the bottom left corner, which is the bottom
	  of the window in screen coordinates.
	*/
	r->left = (int)lround(q.x);
	r->bottom = (int)lround(q.y);
	r->right = r->left + (int)lround(frame.size.width);
	r->top = r->bottom - (int)lround(frame.size.height);
}

void Wasabi::Std::Wnd::clientToScreen(OSWINDOWHANDLE wnd, int *x, int *y)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	NSView *view = window.contentView;
	if (!view) return;

	int cx = x ? *x : 0;
	int cy = y ? *y : 0;

	NSPoint vp = NSMakePoint(cx, view.bounds.size.height - cy);
	NSPoint wp = [view convertPoint:vp toView:nil];
	NSPoint sp = [window convertPointToScreen:wp];
	CGPoint q;
	WasabiCocoaToQuartz(sp, &q);

	if (x) *x = (int)lround(q.x);
	if (y) *y = (int)lround(q.y);
}

void Wasabi::Std::Wnd::screenToClient(OSWINDOWHANDLE wnd, int *x, int *y)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	NSView *view = window.contentView;
	if (!view) return;

	int sx = x ? *x : 0;
	int sy = y ? *y : 0;

	CGPoint q = CGPointMake(sx, sy);
	CGPoint c;
	WasabiQuartzToCocoa(q, &c);
	NSPoint wp = [window convertPointFromScreen:NSMakePoint(c.x, c.y)];
	NSPoint vp = [view convertPoint:wp fromView:nil];

	if (x) *x = (int)lround(vp.x);
	if (y) *y = (int)lround(view.bounds.size.height - vp.y);
}

void Wasabi::Std::Wnd::setParent(OSWINDOWHANDLE child, OSWINDOWHANDLE newparent)
{
	NSWindow *window = WASABI_WINDOW(child);
	if (!window) return;

	NSWindow *old = window.parentWindow;
	if (old)
		[old removeChildWindow:window];

	NSWindow *par = WASABI_WINDOW(newparent);
	if (par)
		[par addChildWindow:window ordered:NSWindowAbove];
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getParent(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return nullptr;
	return WASABI_HANDLE(window.parentWindow);
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getTopmostChild(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return nullptr;
	NSArray *children = window.childWindows;
	if ([children count] == 0) return nullptr;
	/* childWindows is ordered front to back. */
	return WASABI_HANDLE([children objectAtIndex:0]);
}

void Wasabi::Std::Wnd::setCapture(OSWINDOWHANDLE wnd)
{
	g_captureWindow = WASABI_WINDOW(wnd);
}

void Wasabi::Std::Wnd::releaseCapture()
{
	g_captureWindow = nil;
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getCapture()
{
	return WASABI_HANDLE(g_captureWindow);
}

void Wasabi::Std::Wnd::revokeDragNDrop(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	NSView *view = window.contentView;
	if (!view) return;
	/* Drag and drop is registered per view on macOS. */
	[view unregisterDraggedTypes];
}

/*
  The files of a drop.  The names are in the handle that comes with the
  message, so that the window procedure can read them one by one.
*/
int Wasabi::Std::Wnd::getDroppedFileCount(HDROP drop)
{
	if (!drop) return 0;
	return (int)((DroppedFiles *)drop)->names.size();
}

int Wasabi::Std::Wnd::getDroppedFile(HDROP drop, int index, wchar_t *buffer, int maxCharacters)
{
	if (!drop || !buffer || maxCharacters <= 0) return 0;

	DroppedFiles *files = (DroppedFiles *)drop;
	if (index < 0 || index >= (int)files->names.size())
		return 0;

	const wchar_t *name = files->names[index];
	int length = (int)wcslen(name);
	if (length > maxCharacters - 1)
		length = maxCharacters - 1;

	memcpy(buffer, name, length * sizeof(wchar_t));
	buffer[length] = 0;

	return length;
}

void Wasabi::Std::Wnd::freeDroppedFiles(HDROP drop)
{
	if (!drop) return;
	delete (DroppedFiles *)drop;
}

/*
  The place of the drop in the client of the window, the same way the
  DragQueryPoint() of the windows reports it.
*/
bool Wasabi::Std::Wnd::getDropPoint(HDROP drop, POINT *point)
{
	if (!drop || !point) return false;

	DroppedFiles *files = (DroppedFiles *)drop;
	point->x = files->x;
	point->y = files->y;

	return true;
}

/*
  The keys of the modifiers that were held down when the files were
  dropped on the window.  They are the same flags that come with the
  messages of the mouse.
*/
int Wasabi::Std::Wnd::getDroppedFileModifiers(HDROP drop)
{
	if (!drop) return 0;

	DroppedFiles *files = (DroppedFiles *)drop;
	return files->flags;
}

void Wasabi::Std::Wnd::setWndName(OSWINDOWHANDLE wnd, const wchar_t *name)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	NSString *str = WasabiStringFromWide(name);
	[window setTitle:str ? str : @""];
}

void Wasabi::Std::Wnd::getWndName(OSWINDOWHANDLE wnd, wchar_t *name, int maxlen)
{
	if (!name || maxlen <= 0) return;
	name[0] = 0;

	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	WasabiCopyWideToBuffer([window title], name, maxlen);
}

void Wasabi::Std::Wnd::setIcon(OSWINDOWHANDLE wnd, OSICONHANDLE icon, int large)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	/*
	  macOS has no per window icon; the image is kept so that it can be
	  used by the (future) window chrome code.
	*/
	if (icon)
		objc_setAssociatedObject(window, kWasabiIconKey, (__bridge id)icon, OBJC_ASSOCIATION_RETAIN);
	else
		objc_setAssociatedObject(window, kWasabiIconKey, nil, OBJC_ASSOCIATION_RETAIN);
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getActiveWindow()
{
	NSWindow *window = [NSApplication sharedApplication].keyWindow;
	if (WasabiIsOurWindow(window)) return WASABI_HANDLE(window);
	return WASABI_HANDLE(g_activeWindow);
}

void Wasabi::Std::Wnd::setActiveWindow(OSWINDOWHANDLE wnd)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window) return;
	g_activeWindow = window;
	[window makeKeyAndOrderFront:nil];
}

void Wasabi::Std::Wnd::clipOSChildren(OSWINDOWHANDLE wnd, OSREGIONHANDLE reg)
{
	NSWindow *window = WASABI_WINDOW(wnd);
	if (!window || !reg) return;

	NSArray *children = window.childWindows;
	if ([children count] == 0) return;

	NSView *pview = window.contentView;
	CGFloat ph = pview ? pview.bounds.size.height : 0;

	CGPathRef current = reg;
	CGPathRef owned = nullptr;
	for (NSWindow *child in children)
	{
		if (![child isVisible]) continue;

		NSRect cf = child.frame;
		NSRect clientRect = WasabiViewRectToClientRect(cf, ph);

		CGPathRef clipped = WasabiSubtractRect(current, clientRect);
		// the path of the subtraction is ours, for it is made by it
		if (owned) CGPathRelease(owned); // NOLINT(clang-analyzer-osx.cocoa.RetainCount)
		owned = clipped;
		current = owned;
		if (!current) break;
	}

	if (owned)
	{
		/*
		  CoreGraphics paths cannot be reset, so the clipped region is kept
		  in a side table; invalidateRegion() picks it up from there.
		*/
		std::map<const void *, CGPathRef> &table = WasabiClippedRegions();
		std::map<const void *, CGPathRef>::iterator it = table.find((const void *)reg);
		if (it != table.end())
		{
			CGPathRelease(it->second);
			it->second = owned;
		}
		else
			table[(const void *)reg] = owned;
	}
}

int Wasabi::Std::Wnd::alphaStretchBlit(HDC destHDC, int dstx, int dsty, int dstw, int dsth,
                                       HDC sourceHDC, int srcx, int srcy, int srcw, int srch)
{
	if (!destHDC || !sourceHDC) return 0;
	if (dstw <= 0 || dsth <= 0 || srcw <= 0 || srch <= 0) return 0;
	/*
	  The surface has to be a bitmap context; for anything else
	  CGBitmapContextCreateImage() returns NULL.
	*/
	CGImageRef image = CGBitmapContextCreateImage(sourceHDC);
	if (!image) return 0;

	/*
	  The source rectangle is given in the coordinate system of the source
	  context (bottom left origin), while the image uses the top left
	  origin.
	*/
	size_t imgHeight = CGImageGetHeight(image);
	CGImageRef cropped = CGImageCreateWithImageInRect(image,
	                                                   CGRectMake(srcx, (CGFloat)imgHeight - srcy - srch, srcw, srch));
	CGImageRelease(image);
	if (!cropped) return 0;

	CGContextSaveGState(destHDC);
	CGContextSetInterpolationQuality(destHDC, kCGInterpolationHigh);
	/*
	  CoreGraphics draws images bottom up, so the vertical axis is flipped
	  to keep the top of the source at the top of the destination.
	*/
	CGContextTranslateCTM(destHDC, dstx, dsty + dsth);
	CGContextScaleCTM(destHDC, 1, -1);
	CGContextDrawImage(destHDC, CGRectMake(0, 0, dstw, dsth), cropped);
	CGContextRestoreGState(destHDC);

	CGImageRelease(cropped);
	return 1;
}

/*
  Cursors.

  macOS has no system cursor ids like the Win32 IDC_ ones, so the ids are
  mapped onto the AppKit cursors.  An image cursor (OSCURSORHANDLE, a
  CGImageRef) is turned into an NSCursor.

  The shape of the pointer is kept by the window and put on the screen
  when the system asks for it, so that it is only over the window that
  asked for it.
*/
void Wasabi::Std::Wnd::setCursor(OSWINDOWHANDLE wnd, OSCURSORHANDLE cursor)
{
  if (!wnd || !cursor)
    return;

  NSWindow *window = WASABI_WINDOW(wnd);
  if (!window)
    return;

  if (![window.contentView isKindOfClass:[WASABIView class]])
    return;

  [(WASABIView *)window.contentView wasabiSetCursorImage:cursor hotX:0 hotY:0];
}

/*
  The pointer of the mouse with a picture of its own and with the place
  of the point of the picture in it.
*/
void Wasabi::Std::Wnd::setCursorImage(OSWINDOWHANDLE wnd, OSCURSORHANDLE cursor, int hotX, int hotY)
{
  if (!wnd || !cursor)
    return;

  NSWindow *window = WASABI_WINDOW(wnd);
  if (!window)
    return;

  if (![window.contentView isKindOfClass:[WASABIView class]])
    return;

  [(WASABIView *)window.contentView wasabiSetCursorImage:cursor hotX:hotX hotY:hotY];
}

void Wasabi::Std::Wnd::setSystemCursor(OSWINDOWHANDLE wnd, int cursor_id)
{
  if (!wnd)
    return;

  NSWindow *window = WASABI_WINDOW(wnd);
  if (!window)
    return;

  if (![window.contentView isKindOfClass:[WASABIView class]])
    return;

  [(WASABIView *)window.contentView wasabiSetSystemCursor:cursor_id];
}

/*
  Window relations and messages.

  AppKit knows child windows and a parent window, but no owner; the parent
  window is used for both, which is the relation the api layer needs (a
  popup that owns another popup is a child of it on macOS).
*/
OSWINDOWHANDLE Wasabi::Std::Wnd::getChild(OSWINDOWHANDLE wnd)
{
  if (!wnd)
    return 0;

  NSWindow *window = (__bridge NSWindow *)wnd;
  NSArray *children = [window childWindows];
  if (![children count])
    return 0;

  return (__bridge OSWINDOWHANDLE)[children objectAtIndex:0];
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getNextSibling(OSWINDOWHANDLE wnd)
{
  if (!wnd)
    return 0;

  NSWindow *window = (__bridge NSWindow *)wnd;
  NSWindow *parent = [window parentWindow];
  if (!parent)
    return 0;

  NSArray *children = [parent childWindows];
  NSUInteger index = [children indexOfObject:window];
  if (index == NSNotFound || index + 1 >= [children count])
    return 0;

  return (__bridge OSWINDOWHANDLE)[children objectAtIndex:index + 1];
}

OSWINDOWHANDLE Wasabi::Std::Wnd::getOwner(OSWINDOWHANDLE wnd)
{
  if (!wnd)
    return 0;

  NSWindow *window = (__bridge NSWindow *)wnd;
  return (__bridge OSWINDOWHANDLE)[window parentWindow];
}

int Wasabi::Std::Wnd::isEnabled(OSWINDOWHANDLE wnd)
{
  if (!wnd)
    return 0;

  NSWindow *window = (__bridge NSWindow *)wnd;
  NSView *view = [window contentView];
  if (![view isKindOfClass:[WASABIView class]])
    return 1;

  return [(WASABIView *)view wasabiIsEnabled] ? 1 : 0;
}

/*
  The player is brought to the front, so that the windows of it get the
  keyboard of the system.

  The way of doing it that macOS had before its version 14 does not have
  any effect any more, so the new way of it is used when the system has
  it.
*/
void Wasabi::Std::Wnd::activateApp()
{
  NSApplication *app = [NSApplication sharedApplication];
  if (!app)
    return;

  if (@available(macOS 14.0, *))
    [app activate];
  else
    [app activateIgnoringOtherApps:YES];
}

/*
  Sends a message to a window.  The Cocoa backend has no window procedure
  of its own, so the message goes to the Wasabi window that owns the
  window.
*/
LRESULT Wasabi::Std::Wnd::sendMessage(OSWINDOWHANDLE wnd, UINT msg, WPARAM wParam, LPARAM lParam)
{
  if (!wnd)
    return 0;

  ifc_window *w = getWndUserData(wnd);
  if (!w)
    return 0;

  return w->wndProc(wnd, msg, wParam, lParam);
}
