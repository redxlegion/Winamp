/*
  The GDI of the client on macOS.

  The classic skin renderer of winamp draws with the GDI of windows: it
  keeps a memory device context with the skin bitmap in it, blits the
  pieces of the skin into a back buffer and blits the back buffer onto
  the window.  On macOS there is no GDI, so the part of it that the skin
  renderer uses is implemented here on top of CoreGraphics.

  The names are different from the ones of windows on purpose: the
  Wasabi layer of the port already uses HDC for a CoreGraphics context,
  and the two cannot live in the same translation unit.
*/

#ifndef NULLSOFT_WINAMP_MAC_GDI_H
#define NULLSOFT_WINAMP_MAC_GDI_H

#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* the colour of a pixel, in the layout the GDI of windows uses */
typedef uint32_t SkinColor;

/* a rectangle, in the layout the GDI of windows uses */
typedef struct tagSkinRect
{
  int left, top, right, bottom;
} SkinRect;

typedef struct tagSkinPoint
{
  int x, y;
} SkinPoint;

/* the raster operations the skin renderer uses */
#define SRCCOPY 0x00CC0020
#define PATCOPY 0x00F00021
#define NOTSRCERASE 0x00001100

/* the load flags of LoadImage */
#define IMAGE_BITMAP 0
#define LR_LOADFROMFILE 0x00000010
#define LR_CREATEDIBSECTION 0x00000004
#define LR_DEFAULTSIZE 0x00000040

/* the device caps the skin renderer asks for */
#define RASTERCAPS 0
#define RC_PALETTE 0x00000020

/* the blend modes of the alphablend function */
#define AC_SRC_OVER 0
#define AC_SRC_ALPHA 1

/* the text alignment of DrawText */
#define TA_LEFT 0
#define TA_RIGHT 2
#define TA_CENTER 6

struct SkinBitmap;
struct SkinDC;

/* a device context: either a window, or a memory one with a bitmap in it */
typedef struct SkinDC *SkinDCHandle;

/* a bitmap that can be selected into a device context */
typedef struct SkinBitmap *SkinBitmapHandle;

/* a palette: the skin renderer only uses it on 256 colour displays */
typedef struct SkinPalette *SkinPaletteHandle;

/* a font, for the optional text of the playlist */
typedef struct SkinFont *SkinFontHandle;

/* a brush, for the optional text of the playlist */
typedef struct SkinBrush *SkinBrushHandle;

/* a region, for the shape of the window */
typedef struct SkinRegion *SkinRegionHandle;

/* the measurements of a font, in the layout the GDI of windows uses */
typedef struct tagSkinTextMetric
{
  int tmHeight;
  int tmAscent;
  int tmDescent;
  int tmInternalLeading;
  int tmExternalLeading;
  int tmAveCharWidth;
  int tmMaxCharWidth;
} SkinTextMetric;

/* the device contexts */
SkinDCHandle SkinCreateCompatibleDC(SkinDCHandle hdc);
int SkinDeleteDC(SkinDCHandle hdc);
SkinDCHandle SkinGetWindowDC(void *hwnd);
int SkinReleaseDC(void *hwnd, SkinDCHandle hdc);
SkinDCHandle SkinCreateDCForContext(CGContextRef context, int width, int height);

/* the bitmaps */
SkinBitmapHandle SkinCreateCompatibleBitmap(SkinDCHandle hdc, int width, int height);
SkinBitmapHandle SkinLoadBitmapFile(const wchar_t *path);
int SkinDeleteObject(SkinBitmapHandle bitmap);
int SkinGetObjectWidth(SkinBitmapHandle bitmap);
int SkinGetObjectHeight(SkinBitmapHandle bitmap);

/* selects a bitmap into a device context, and returns the old one */
SkinBitmapHandle SkinSelectObject(SkinDCHandle dc, SkinBitmapHandle bitmap);

/* the blits */
int SkinBitBlt(SkinDCHandle dst, int x, int y, int width, int height,
               SkinDCHandle src, int srcx, int srcy, int rop);
int SkinStretchBlt(SkinDCHandle dst, int x, int y, int width, int height,
                   SkinDCHandle src, int srcx, int srcy, int srcwidth, int srcheight, int rop);

/* the pixels */
SkinColor SkinGetPixel(SkinDCHandle dc, int x, int y);
int SkinSetPixel(SkinDCHandle dc, int x, int y, SkinColor color);

/* the fonts and the text */
SkinFontHandle SkinCreateFont(int height, int width, int escapement, int orientation,
                              int weight, int italic, int underline, int strikeout,
                              int charset, int outprecision, int clipprecision,
                              int quality, int pitchandfamily, const wchar_t *face);
int SkinDeleteObjectFont(SkinFontHandle font);
SkinFontHandle SkinSelectObjectFont(SkinDCHandle dc, SkinFontHandle font);
int SkinDrawText(SkinDCHandle dc, const wchar_t *text, int count, SkinRect *rect,
                 int format);
int SkinGetTextExtentPoint(SkinDCHandle dc, const wchar_t *text, int count,
                           SkinPoint *size);
int SkinGetTextMetrics(SkinDCHandle dc, SkinTextMetric *metric);
const wchar_t *SkinGetFontName(void);

/* the palettes: the colours of the skins are always true colour here */
SkinPaletteHandle SkinCreatePalette(void);
int SkinDeleteObjectPalette(SkinPaletteHandle palette);
SkinPaletteHandle SkinSelectObjectPalette(SkinDCHandle dc, SkinPaletteHandle palette);
int SkinRealizePalette(SkinDCHandle dc);
int SkinUpdateColors(SkinDCHandle dc);
int SkinGetDeviceCaps(SkinDCHandle dc, int index);

/* the brushes */
SkinBrushHandle SkinCreateSolidBrush(SkinColor color);
int SkinDeleteObjectBrush(SkinBrushHandle brush);
SkinBrushHandle SkinSelectObjectBrush(SkinDCHandle dc, SkinBrushHandle brush);

/* the alpha blending, used by the modern skin */
int SkinAlphaBlend(SkinDCHandle dst, int x, int y, int width, int height,
                   SkinDCHandle src, int srcx, int srcy, int srcwidth, int srcheight,
                   int blend);

/* the filling of a rectangle with the brush that is selected */
int SkinRectangle(SkinDCHandle dc, int left, int top, int right, int bottom);

/* the clipping of the drawing */
int SkinSetClipRect(SkinDCHandle dc, int left, int top, int right, int bottom);
int SkinResetClip(SkinDCHandle dc);

/* the colours of the text */
void SkinSetTextColor(SkinDCHandle dc, SkinColor color);
void SkinSetBkColor(SkinDCHandle dc, SkinColor color);

/* puts the pixels of a device context onto the display */
int SkinPresent(SkinDCHandle dc, CGContextRef context);

/* clears the pixels of a device context */
void SkinClear(SkinDCHandle dc);

/* the pixels of a device context */
uint8_t *SkinGetBits(SkinDCHandle dc);
int SkinGetPitch(SkinDCHandle dc);
int SkinGetWidth(SkinDCHandle dc);
int SkinGetHeight(SkinDCHandle dc);

#ifdef __cplusplus
}
#endif

#endif
