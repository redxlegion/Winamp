#ifndef NULLSOFT_WASABI_OSX_BITMAP_CGIMAGE_H
#define NULLSOFT_WASABI_OSX_BITMAP_CGIMAGE_H

#include <tataki/export.h>
#include <bfc/platform/platform.h>
#include <tataki/canvas/ifc_canvas.h>
#include <tataki/bitmap/ifc_bitmap.h>

/*
  A skin bitmap backed by a CoreGraphics image.

  The bitmap data is kept in an ARGB32 buffer (the layout winamp uses
  everywhere) and a CGBitmapContext is put on top of it, so the pixels can
  be read back directly and the image can be drawn with CoreGraphics.
*/
class TATAKIAPI SkinBitmap : public ifc_bitmap
{
public:
  /*
    The picture is made out of the bits of the caller.  When the bits are
    his, they are let go of with the picture; when they are not, a copy of
    them is made, the same way the client of windows does it.
  */
  SkinBitmap(ARGB32 *bits, int w, int h, bool own = false); // added by benski, use if you have raw image bits
  SkinBitmap(const wchar_t *elementname, int cached = 1);
  virtual ~SkinBitmap();
  int getWidth();
  int getHeight();
  int getFullWidth(); // aka pitch
  int getFullHeight();
  int getX();
  int getY();
  int getBpp();
  int getAlpha();
  const wchar_t *getBitmapName();
  bool isInvalid();

  // blits
  void blit(ifc_canvas *canvas, int x, int y);
  void blitAlpha(ifc_canvas *canvas, int x, int y, int alpha = 255);
  void blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);
  // tiled blits
  void blitTile(ifc_canvas *canvas, RECT *dest, int xoffs = 0, int yoffs = 0, int alpha = 255);
  // stretch blits
  void stretchToRect(ifc_canvas *canvas, RECT *r);
  void stretchToRectAlpha(ifc_canvas *canvas, RECT *r, int alpha = 255);
  void stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);

  ARGB32 getPixel(int x, int y);
public: // ifc_bitmap implementations
  OSBITMAPHANDLE GetBitmap() { return image; }
  uint8_t *getBits();
  void UpdateBits(uint8_t *bits);

private:
  void initFromBits(void *bits, int w, int h, int pitch);
  void updateImage();

  CGImageRef image;
  CGContextRef imageContext;
  void *bits;
  bool ownbits;

  int has_alpha;
  int x_offset, y_offset, subimage_w, subimage_h, fullimage_w, fullimage_h;
  int last_failed;
  wchar_t *bitmapname;

protected:
    RECVS_DISPATCH;
};

/*
  The high quality resampling flavour of the skin bitmap.  The Windows
  backend uses it to switch the resampler; the CoreGraphics backend always
  uses CoreGraphics' own (high quality) filtering, so the class only carries
  the flag along.
*/
class TATAKIAPI HQSkinBitmap : public SkinBitmap
{
public:
  HQSkinBitmap(ARGB32 *bits, int w, int h, bool own = false) : SkinBitmap(bits, w, h, own) {}
  HQSkinBitmap(const wchar_t *elementname, int cached = 1) : SkinBitmap(elementname, cached) {}
};

#endif
