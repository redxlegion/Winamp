#include "osx_bitmap_cgimage.h"

#include <bfc/assert.h>

#include <string.h>
#include <stdlib.h>

namespace {

/*
  Draws a CGImage into a top left origin context, so that the image shows up
  the right way up (CGContextDrawImage draws images bottom up).
*/
void drawImageTopLeft(CGContextRef context, CGRect dst, CGImageRef image)
{
  if (!context || !image)
    return;
  CGContextSaveGState(context);
  CGContextTranslateCTM(context, dst.origin.x, dst.origin.y + dst.size.height);
  CGContextScaleCTM(context, 1.0, -1.0);
  CGContextDrawImage(context, CGRectMake(0, 0, dst.size.width, dst.size.height), image);
  CGContextRestoreGState(context);
}

} // namespace

SkinBitmap::SkinBitmap(ARGB32 *_bits, int w, int h, bool own)
  : image(0), imageContext(0), bits(0), ownbits(false),
    has_alpha(1), x_offset(-1), y_offset(-1), subimage_w(-1), subimage_h(-1),
    fullimage_w(0), fullimage_h(0), last_failed(0), bitmapname(0)
{
  if (!_bits || w <= 0 || h <= 0)
  {
    last_failed = 1;
    return;
  }

  if (own)
  {
    /* the bits are the ones of the caller, and they are let go of with
       the picture */
    bits = _bits;
    ownbits = true;
  }
  else
  {
    /* a copy of the bits is made, so that the caller is free to let go
       of his own ones right away */
    void *copy = malloc((size_t)w * h * 4);
    if (!copy)
    {
      last_failed = 1;
      return;
    }
    memcpy(copy, _bits, (size_t)w * h * 4);
    bits = copy;
    ownbits = true;
  }

  initFromBits(bits, w, h, w * 4);
}

#ifdef WASABI_COMPILE_IMGLDR
SkinBitmap::SkinBitmap(const wchar_t *elementname, int _cached)
  : image(0), imageContext(0), bits(0), ownbits(false),
    has_alpha(1), x_offset(-1), y_offset(-1), subimage_w(-1), subimage_h(-1),
    fullimage_w(0), fullimage_h(0), last_failed(0), bitmapname(0)
{
  ASSERT(elementname != nullptr);

  size_t len = wcslen(elementname);
  bitmapname = (wchar_t *)malloc((len + 1) * sizeof(wchar_t));
  if (bitmapname)
  {
    memcpy(bitmapname, elementname, len * sizeof(wchar_t));
    bitmapname[len] = 0;
  }

#ifdef WASABI_COMPILE_SKIN
  bits = WASABI_API_IMGLDR->imgldr_requestSkinBitmap(elementname, &has_alpha, &x_offset, &y_offset, &subimage_w, &subimage_h, &fullimage_w, &fullimage_h, _cached);
#endif
  if (bits == nullptr)
    bits = WASABI_API_IMGLDR->imgldr_makeBmp(elementname, &has_alpha, &fullimage_w, &fullimage_h);
#ifdef WASABI_COMPILE_SKIN
  if (bits == nullptr)
  {
    bits = WASABI_API_IMGLDR->imgldr_requestSkinBitmap(ERRORBMP, &has_alpha, &x_offset, &y_offset, &subimage_w, &subimage_h, &fullimage_w, &fullimage_h, _cached);
    last_failed = 1;
  }
#endif
  if (bits == nullptr)
  {
    bits = WASABI_API_IMGLDR->imgldr_makeBmp(HARDERRORBMP, &has_alpha, &fullimage_w, &fullimage_h);
    last_failed = 1;
  }

  // check that coordinates are correct
  if (x_offset != -1 && x_offset > fullimage_w) x_offset = fullimage_w - 1;
  if (y_offset != -1 && y_offset > fullimage_h) y_offset = fullimage_h - 1;
  if (subimage_w != -1 && (x_offset + subimage_w) > fullimage_w) subimage_w = fullimage_w - x_offset;
  if (subimage_h != -1 && (y_offset + subimage_h) > fullimage_h) subimage_h = fullimage_h - y_offset;

  if (bits == nullptr)
    return;

  initFromBits(bits, fullimage_w, fullimage_h, fullimage_w * 4);
}
#else
SkinBitmap::SkinBitmap(const wchar_t *elementname, int /*cached*/)
  : image(0), imageContext(0), bits(0), ownbits(false),
    has_alpha(1), x_offset(-1), y_offset(-1), subimage_w(-1), subimage_h(-1),
    fullimage_w(0), fullimage_h(0), last_failed(1), bitmapname(0)
{
  (void)elementname;
}
#endif

SkinBitmap::~SkinBitmap()
{
  if (image)
    CGImageRelease(image);
  if (imageContext)
    CGContextRelease(imageContext);
  if (bits && ownbits)
    free(bits);
  if (bitmapname)
    free(bitmapname);
}

void SkinBitmap::initFromBits(void *data, int w, int h, int pitch)
{
  bits = data;
  if (!data || w <= 0 || h <= 0)
  {
    last_failed = 1;
    return;
  }
  fullimage_w = w;
  fullimage_h = h;
  if (subimage_w == -1) subimage_w = w;
  if (subimage_h == -1) subimage_h = h;

  CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  /*
    Big endian + premultiplied last gives the ARGB32 memory layout winamp
    uses (r, g, b, a in memory).
  */
  imageContext = CGBitmapContextCreate(data, w, h, 8, pitch, colorSpace,
                                       kCGBitmapByteOrder32Big |
                                       kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(colorSpace);
  if (!imageContext)
  {
    last_failed = 1;
    return;
  }
  updateImage();
}

void SkinBitmap::updateImage()
{
  if (image)
    CGImageRelease(image);
  image = imageContext ? CGBitmapContextCreateImage(imageContext) : 0;
}

int SkinBitmap::getWidth()
{
  if (!image)
    return 0;
  return CGImageGetWidth(image);
}

int SkinBitmap::getFullWidth()
{
  if (!image)
    return 0;
  return CGImageGetBytesPerRow(image) / 4; // assumes 32bit pixel data
}

int SkinBitmap::getHeight()
{
  if (!image)
    return 0;
  return CGImageGetHeight(image);
}

int SkinBitmap::getFullHeight()
{
  return fullimage_h;
}

int SkinBitmap::getX()
{
  return x_offset == -1 ? 0 : x_offset;
}

int SkinBitmap::getY()
{
  return y_offset == -1 ? 0 : y_offset;
}

int SkinBitmap::getBpp()
{
  return 32;
}

int SkinBitmap::getAlpha()
{
  return has_alpha;
}

const wchar_t *SkinBitmap::getBitmapName()
{
  return bitmapname;
}

bool SkinBitmap::isInvalid()
{
  return image == 0;
}

void SkinBitmap::blit(ifc_canvas *canvas, int x, int y)
{
  if (!image || !canvas)
    return;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
    return;
  CGRect rect = CGRectMake(x, y, getWidth(), getHeight());
  drawImageTopLeft(context, rect, image);
}

void SkinBitmap::blitAlpha(ifc_canvas *canvas, int x, int y, int alpha)
{
  if (!image || !canvas)
    return;

  float floatAlpha = alpha / 255.f;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
    return;
  CGContextSaveGState(context);
  CGContextSetAlpha(context, floatAlpha);
  CGRect rect = CGRectMake(x, y, getWidth(), getHeight());
  drawImageTopLeft(context, rect, image);
  CGContextRestoreGState(context);
}

void SkinBitmap::blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!image || !canvas || !src || !dst)
    return;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
    return;

  CGImageRef clippedImage = CGImageCreateWithImageInRect(image,
      CGRectMake(src->left, src->top, src->right - src->left, src->bottom - src->top));
  if (!clippedImage)
    return;

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.f);
  drawImageTopLeft(context,
                   CGRectMake(dst->left, dst->top, dst->right - dst->left, dst->bottom - dst->top),
                   clippedImage);
  CGContextRestoreGState(context);

  CGImageRelease(clippedImage);
}

void SkinBitmap::blitTile(ifc_canvas *canvas, RECT *dest, int xoffs, int yoffs, int alpha)
{
  if (!image || !canvas || !dest)
    return;

  int w = getWidth(), h = getHeight();
  if (w <= 0 || h <= 0)
    return;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
    return;

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.f);
  for (int y = dest->top; y < dest->bottom; y += h)
  {
    for (int x = dest->left; x < dest->right; x += w)
    {
      CGRect src = CGRectMake(xoffs, yoffs, w, h);
      CGImageRef clippedImage = CGImageCreateWithImageInRect(image, src);
      if (!clippedImage)
        continue;
      drawImageTopLeft(context, CGRectMake(x, y, w, h), clippedImage);
      CGImageRelease(clippedImage);
    }
  }
  CGContextRestoreGState(context);
}

void SkinBitmap::stretchToRect(ifc_canvas *canvas, RECT *r)
{
  stretchToRectAlpha(canvas, r, 255);
}

void SkinBitmap::stretchToRectAlpha(ifc_canvas *canvas, RECT *r, int alpha)
{
  if (!image || !canvas || !r)
    return;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
    return;

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.f);
  CGRect rect = CGRectMake(r->left, r->top, r->right - r->left, r->bottom - r->top);
  drawImageTopLeft(context, rect, image);
  CGContextRestoreGState(context);
}

void SkinBitmap::stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!image || !canvas || !src || !dst)
    return;

  // make a new image ref clipped to the source rect
  CGRect srcRect = CGRectMake(src->left, src->top, src->right - src->left, src->bottom - src->top);
  CGImageRef clippedImage = CGImageCreateWithImageInRect(image, srcRect);
  if (!clippedImage)
    return;

  CGContextRef context = (CGContextRef)canvas->getHDC();
  if (!context)
  {
    CGImageRelease(clippedImage);
    return;
  }

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.f);
  CGRect rect = CGRectMake(dst->left, dst->top, dst->right - dst->left, dst->bottom - dst->top);
  drawImageTopLeft(context, rect, clippedImage);
  CGContextRestoreGState(context);

  // release the reference to our clipped image
  CGImageRelease(clippedImage);
}

uint8_t *SkinBitmap::getBits()
{
  if (!imageContext)
    return nullptr;
  return static_cast<uint8_t *>(CGBitmapContextGetData(imageContext));
}

void SkinBitmap::UpdateBits(uint8_t *newbits)
{
  (void)newbits;
  updateImage();
}

ARGB32 SkinBitmap::getPixel(int x, int y)
{
  uint8_t *data = getBits();
  if (!data)
    return 0;
  int pitch = getFullWidth();
  if (x < 0 || y < 0 || x >= pitch)
    return 0;
  ARGB32 *array = (ARGB32 *)data;
  return array[x + y * pitch];
}

#define CBCLASS SkinBitmap
START_DISPATCH;
CB(IFC_BITMAP_GETBITMAP, GetBitmap);
CB(IFC_BITMAP_GETBITS, getBits);
VCB(IFC_BITMAP_UPDATEBITS, UpdateBits);
END_DISPATCH;
#undef CBCLASS
