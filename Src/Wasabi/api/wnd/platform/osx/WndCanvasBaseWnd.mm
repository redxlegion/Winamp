/*
  The Wasabi api layer flavour of the macOS WndCanvas.

  The canvas class itself lives in the tataki library; this file only adds
  the parts that need the BaseWnd class, because BaseWnd belongs to the api
  layer and the tataki library must not depend on it.
*/

/*
  Foundation defines MAX()/ABS() as macros, which clash with the templates
  of the same name in bfc/std_math.h.  Parse those templates before AppKit
  is pulled in and drop the macros again afterwards.
*/
#include <bfc/std_math.h>

#import <AppKit/AppKit.h>

#undef MAX
#undef ABS

#include <api/wnd/basewnd.h>
#include <api/wnd/PaintCanvas.h>
#include <tataki/canvas/canvas.h>

WndCanvas::WndCanvas() : hWnd(0)
{
}

WndCanvas::WndCanvas(BaseWnd *basewnd) : hWnd(0)
{
	attachToClient(basewnd);
}

WndCanvas::~WndCanvas()
{
	hWnd = 0;
}

int WndCanvas::attachToClient(BaseWnd *basewnd)
{
	if (basewnd == nullptr)
		return 0;

	OSWINDOWHANDLE wnd = basewnd->getOsWindowHandle();
	if (wnd == 0)
		return 0;

	NSWindow *win = (__bridge NSWindow *)wnd;
	NSView *view = [win contentView];
	if (view == nil)
		return 0;

	/*
	  The context of a window is the one of the draw of its view, so the
	  context of the paint that is going on is the one of the window - the
	  macOS equivalent of GetDC().  macOS has taken lockFocus away, so
	  when there is no paint going on the view is asked to draw itself
	  and the painting happens in that draw.
	*/
	NSGraphicsContext *nsctx = [NSGraphicsContext currentContext];
	if (nsctx == nil)
	{
		[view setNeedsDisplay:YES];
		return 0;
	}

	CGContextRef ctx = [nsctx CGContext];
	if (ctx == 0)
		return 0;

	context = ctx;
	hWnd = wnd;
	setBaseWnd(basewnd);

	/*
	  The canvas works in top left origin coordinates; AppKit's context is
	  bottom left based, so flip it when it is not already the case.
	*/
	CGAffineTransform ctm = CGContextGetCTM(ctx);
	if (ctm.d > 0)
	{
		CGFloat height = [view bounds].size.height;
		Canvas::setupTopLeftOrigin(ctx, (int)height);
	}

	return 1;
}
