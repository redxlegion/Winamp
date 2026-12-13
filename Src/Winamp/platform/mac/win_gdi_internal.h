/*
  The parts of the GDI of the client that the other files of the GDI need
  to see.  This is not a part of the interface of the GDI.
*/

#ifndef NULLSOFT_WINAMP_MAC_GDI_INTERNAL_H
#define NULLSOFT_WINAMP_MAC_GDI_INTERNAL_H

#include "win_gdi.h"

#ifdef __cplusplus
extern "C" {
#endif

/* the pixels of a bitmap */
struct SkinBitmap
{
  uint8_t *bits;
  int width;
  int height;
  int pitch;
};

/* a device context: either a window, or a memory one with a bitmap in it */
struct SkinDC
{
  /* the bitmap that is selected into the device context */
  struct SkinBitmap *bitmap;

  /* where the drawing goes */
  uint8_t *bits;
  int width;
  int height;
  int pitch;

  /* the window this context draws on, if any */
  CGContextRef context;

  /* the rectangle the drawing is limited to */
  int clipLeft, clipTop, clipRight, clipBottom;
  int hasClip;

  /* the colours of the text */
  SkinColor textColor;
  SkinColor bkColor;

  SkinFontHandle font;
  SkinPaletteHandle palette;
  SkinBrushHandle brush;
};

struct SkinFont
{
  CTFontRef font;
  int height;
  int weight;
  int italic;
};

struct SkinPalette
{
  int unused;
};

struct SkinBrush
{
  SkinColor color;
};

struct SkinRegion
{
  CGPathRef path;
};

#ifdef __cplusplus
}
#endif

#endif
