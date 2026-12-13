/*
  macOS off screen canvas.

  The Carbon version of this file used a CGLayer that was created out of a
  window port.  There is no such thing on modern macOS, so the off screen
  canvas is a CoreGraphics bitmap context instead.  That also makes the
  contents readable (getBits), which a CGLayer could never do.
*/

#include <tataki/canvas/bltcanvas.h>

BltCanvas::BltCanvas() : Canvas(), bitmapContext(0), bitmapWidth(0), bitmapHeight(0)
{
}

BltCanvas::BltCanvas(int width, int height, OSWINDOWHANDLE /*unused*/)
  : Canvas(), bitmapContext(0), bitmapWidth(0), bitmapHeight(0)
{
  allocBitmap(width, height);
}

BltCanvas::~BltCanvas()
{
  if (bitmapContext)
    CGContextRelease(bitmapContext);
  bitmapContext = 0;
  context = 0;
}

void BltCanvas::allocBitmap(int w, int h)
{
  if (w <= 0 || h <= 0)
    return;
  if (bitmapContext)
  {
    CGContextRelease(bitmapContext);
    bitmapContext = 0;
  }
  CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  /*
    Big endian + premultiplied last gives us the ARGB32 memory layout that
    the rest of winamp (and the bitmap backend) uses.
  */
  bitmapContext = CGBitmapContextCreate(nullptr, w, h, 8, 0, colorSpace,
                                         kCGBitmapByteOrder32Big |
                                         kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(colorSpace);
  if (!bitmapContext)
    return;

  bitmapWidth = w;
  bitmapHeight = h;
  context = bitmapContext;

  /* winamp works in a top left origin coordinate system */
  Canvas::setupTopLeftOrigin(bitmapContext, h);
}

void *BltCanvas::getBits()
{
  if (!bitmapContext)
    return nullptr;
  return CGBitmapContextGetData(bitmapContext);
}

bool BltCanvas::getDim(int *w, int *h, int *p)
{
  if (!bitmapContext)
  {
    if (w) *w = 0;
    if (h) *h = 0;
    if (p) *p = 0;
    return false;
  }
  if (w) *w = bitmapWidth;
  if (h) *h = bitmapHeight;
  if (p) *p = (int)CGBitmapContextGetBytesPerRow(bitmapContext);
  return true;
}

void BltCanvas::blit(int srcx, int srcy, Canvas *dest, int dstx, int dsty, int dstw, int dsth)
{
  if (!bitmapContext)
    return;
  Canvas::blit(srcx, srcy, dest, dstx, dsty, dstw, dsth);
}

void BltCanvas::blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!bitmapContext)
    return;
  Canvas::blitToRect(canvas, src, dst, alpha);
}

void BltCanvas::stretchblit(int srcx, int srcy, int srcw, int srch, Canvas *dest, int dstx, int dsty, int dstw, int dsth)
{
  if (!bitmapContext)
    return;
  Canvas::stretchblit(srcx, srcy, srcw, srch, dest, dstx, dsty, dstw, dsth);
}

void BltCanvas::stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!bitmapContext)
    return;
  Canvas::stretchToRectAlpha(canvas, src, dst, alpha);
}

void BltCanvas::DestructiveResize(int w, int h, int nb_bpp)
{
  (void)nb_bpp;
  allocBitmap(w, h);
}

void BltCanvas::fillBits(ARGB32 color)
{
  if (!bitmapContext)
    return;
  CGContextSaveGState(bitmapContext);
  CGContextSetRGBFillColor(bitmapContext,
                           (color & 0xFF) / 255.0,
                           ((color >> 8) & 0xFF) / 255.0,
                           ((color >> 16) & 0xFF) / 255.0,
                           ((color >> 24) & 0xFF) / 255.0);
  CGContextFillRect(bitmapContext, CGRectMake(0, 0, bitmapWidth, bitmapHeight));
  CGContextRestoreGState(bitmapContext);
}
