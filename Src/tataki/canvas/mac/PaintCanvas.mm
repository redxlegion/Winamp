/*
  macOS paint canvas.

  Replaces the Carbon implementation that used HIWindowRef and the QuickDraw
  window port (GetWindowPort / QDBeginCGContext).  The paint context is now
  taken from the NSWindow's content view.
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

#include "PaintCanvas.h"

PaintCanvas::PaintCanvas() : Canvas(), macWindow(0), nsContext(0)
{
}

PaintCanvas::~PaintCanvas()
{
  if (nsContext)
  {
#if __has_feature(objc_arc)
    CFBridgingRelease(nsContext);
#else
    [(NSGraphicsContext *)nsContext release];
#endif
    nsContext = 0;
  }
  context = 0;
}

bool PaintCanvas::beginPaint(OSWINDOWHANDLE wnd)
{
  /* OSWINDOWHANDLE is an opaque handle, the window is an NSWindow */
  NSWindow *win = (__bridge NSWindow *)wnd;
  if (!win)
    return false;

  NSView *view = [win contentView];
  if (!view)
    return false;

  /*
    The context of a window is the one of the draw of its view, so the
    context of the paint that is going on is the one of the window.
    macOS has taken the old way of making a context for a window away, so
    when there is no paint going on the view is asked to draw itself and
    the painting happens in that draw.
  */
  NSGraphicsContext *nsctx = [NSGraphicsContext currentContext];
  if (!nsctx)
  {
    [view setNeedsDisplay:YES];
    return false;
  }
  [NSGraphicsContext setCurrentContext:nsctx];

  CGContextRef ctx = [nsctx CGContext];
  if (!ctx)
    return false;

  if (nsContext)
  {
#if __has_feature(objc_arc)
    CFBridgingRelease(nsContext);
#else
    [(NSGraphicsContext *)nsContext release];
#endif
  }
#if __has_feature(objc_arc)
  nsContext = (void *)CFBridgingRetain(nsctx);
#else
  nsContext = (void *)[nsctx retain];
#endif

  macWindow = wnd;
  context = ctx;

  /*
    Winamp works in a top left origin coordinate system.  AppKit gives us a
    context that is flipped when the view is flipped, so only flip it when
    it is not already the case.
  */
  CGAffineTransform ctm = CGContextGetCTM(ctx);
  if (ctm.d > 0)
  {
    CGFloat height = (CGFloat)[view bounds].size.height;
    Canvas::setupTopLeftOrigin(ctx, (int)height);
  }

  return true;
}

TextInfoCanvas::TextInfoCanvas(BaseWnd * /*unused*/)
{
}

TextInfoCanvas::~TextInfoCanvas()
{
}
