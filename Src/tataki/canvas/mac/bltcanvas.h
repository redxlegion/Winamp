#ifndef _BLTCANVAS_H
#define _BLTCANVAS_H

#include <tataki/export.h>
#include "canvas.h"

/*
  A canvas backed by an off screen bitmap.  The bitmap is a CoreGraphics
  bitmap context, so the contents can be read back (getBits) as well as
  blitted to other canvases.
*/
class TATAKIAPI BltCanvas : public Canvas
{
public:
  BltCanvas();
  BltCanvas(int width, int height, OSWINDOWHANDLE wnd = 0);
  virtual ~BltCanvas();

  // override blit and stretchblit so we can use the bitmap we own
  virtual void blit(int srcx, int srcy, Canvas *dest, int dstx, int dsty, int dstw, int dsth);
  void blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);

  virtual void stretchblit(int srcx, int srcy, int srcw, int srch, Canvas *dest, int dstx, int dsty, int dstw, int dsth);
  void stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);

  void DestructiveResize(int w, int h, int nb_bpp = 32); // resizes the bitmap, destroying the contents
  void fillBits(ARGB32 color);

  void *getBits();
  bool getDim(int *w, int *h, int *p);

protected:
  void allocBitmap(int w, int h);

  CGContextRef bitmapContext;  // our own bitmap, may be nullptr
  int bitmapWidth, bitmapHeight;
};

#endif

