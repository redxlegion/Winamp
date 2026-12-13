/*
  The GDI of the client on macOS.

  The skin renderer of winamp draws with the GDI of windows: it keeps a
  memory device context with the skin bitmap in it, blits the pieces of
  the skin into a back buffer and blits the back buffer onto the window.

  On macOS there is no GDI, so the part of it that the renderer uses is
  implemented here.  The bitmaps are plain buffers of ARGB32 pixels in the
  layout the GDI of windows uses: red in the lowest byte, then green,
  then blue, then the alpha.

  The blits copy the pixels by hand instead of going through CoreGraphics,
  because the GDI of windows copies the pixels as they are, and the skins
  rely on that.
*/

#include "win_gdi.h"
#include "win_gdi_internal.h"
#include "../../apple_text.h"

#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdio.h>
#include <wchar.h>

/* ------------------------------------------------------------------ */
/* The bitmaps                                                         */
/* ------------------------------------------------------------------ */

static SkinBitmapHandle BitmapCreate(int width, int height)
{
  if (width <= 0 || height <= 0)
    return NULL;

  SkinBitmap *bitmap = (SkinBitmap *)calloc(1, sizeof(SkinBitmap));
  if (!bitmap)
    return NULL;

  bitmap->pitch = width * 4;
  bitmap->bits = (uint8_t *)calloc(1, (size_t)bitmap->pitch * height);
  if (!bitmap->bits)
  {
    free(bitmap);
    return NULL;
  }

  bitmap->width = width;
  bitmap->height = height;
  return bitmap;
}

SkinBitmapHandle SkinCreateCompatibleBitmap(SkinDCHandle hdc, int width, int height)
{
  (void)hdc;
  return BitmapCreate(width, height);
}

int SkinDeleteObject(SkinBitmapHandle bitmap)
{
  if (!bitmap)
    return 0;
  free(bitmap->bits);
  free(bitmap);
  return 1;
}

int SkinGetObjectWidth(SkinBitmapHandle bitmap)
{
  return bitmap ? bitmap->width : 0;
}

int SkinGetObjectHeight(SkinBitmapHandle bitmap)
{
  return bitmap ? bitmap->height : 0;
}

/* ------------------------------------------------------------------ */
/* The device contexts                                                 */
/* ------------------------------------------------------------------ */

SkinDCHandle SkinCreateCompatibleDC(SkinDCHandle hdc)
{
  (void)hdc;
  SkinDC *dc = (SkinDC *)calloc(1, sizeof(SkinDC));
  return dc;
}

int SkinDeleteDC(SkinDCHandle hdc)
{
  if (!hdc)
    return 0;
  free(hdc);
  return 1;
}

/*
  A device context for a window.  The window is painted into a buffer of
  its own, and the buffer is put on the display afterwards.
*/
SkinDCHandle SkinCreateDCForContext(CGContextRef context, int width, int height)
{
  if (width <= 0 || height <= 0)
    return NULL;

  SkinDC *dc = (SkinDC *)calloc(1, sizeof(SkinDC));
  if (!dc)
    return NULL;

  SkinBitmap *bitmap = BitmapCreate(width, height);
  if (!bitmap)
  {
    free(dc);
    return NULL;
  }

  dc->bitmap = bitmap;
  dc->bits = bitmap->bits;
  dc->pitch = bitmap->pitch;
  dc->width = bitmap->width;
  dc->height = bitmap->height;
  dc->context = context;
  return dc;
}

SkinDCHandle SkinGetWindowDC(void *hwnd)
{
  (void)hwnd;
  return NULL;
}

int SkinReleaseDC(void *hwnd, SkinDCHandle hdc)
{
  (void)hwnd;
  (void)hdc;
  return 1;
}

SkinBitmapHandle SkinSelectObject(SkinDCHandle dc, SkinBitmapHandle bitmap)
{
  if (!dc)
    return NULL;

  SkinBitmap *old = dc->bitmap;
  dc->bitmap = bitmap;

  if (bitmap)
  {
    dc->bits = bitmap->bits;
    dc->pitch = bitmap->pitch;
    dc->width = bitmap->width;
    dc->height = bitmap->height;
  }
  else
  {
    dc->bits = NULL;
    dc->pitch = 0;
  }

  return old;
}

/* ------------------------------------------------------------------ */
/* The blits                                                           */
/* ------------------------------------------------------------------ */

/*
  Copies a rectangle out of one device context into another one.  The
  parts that are outside of the source or of the destination are left
  alone, like the GDI of windows does.
*/
static void Blit(SkinDCHandle dst, int dx, int dy, int width, int height,
                 SkinDCHandle src, int sx, int sy)
{
  if (!dst || !src || !dst->bits || !src->bits || width <= 0 || height <= 0)
    return;

  /* the part of the source that is inside of the source */
  int src_clip_x = 0, src_clip_y = 0, src_clip_w = width, src_clip_h = height;
  if (sx < 0)
  {
    src_clip_x = -sx;
    src_clip_w -= src_clip_x;
    sx = 0;
  }
  if (sy < 0)
  {
    src_clip_y = -sy;
    src_clip_h -= src_clip_y;
    sy = 0;
  }
  if (sx + src_clip_w > src->width)
    src_clip_w = src->width - sx;
  if (sy + src_clip_h > src->height)
    src_clip_h = src->height - sy;
  if (src_clip_w <= 0 || src_clip_h <= 0)
    return;

  /* the part of the destination that is inside of the destination */
  int dst_clip_x = 0, dst_clip_y = 0, dst_clip_w = src_clip_w, dst_clip_h = src_clip_h;
  if (dx < 0)
  {
    dst_clip_x = -dx;
    dst_clip_w -= dst_clip_x;
    dx = 0;
  }
  if (dy < 0)
  {
    dst_clip_y = -dy;
    dst_clip_h -= dst_clip_y;
    dy = 0;
  }
  if (dx + dst_clip_w > dst->width)
    dst_clip_w = dst->width - dx;
  if (dy + dst_clip_h > dst->height)
    dst_clip_h = dst->height - dy;
  if (dst_clip_w <= 0 || dst_clip_h <= 0)
    return;

  for (int row = 0; row < dst_clip_h; row++)
  {
    uint8_t *from = src->bits + (size_t)(sy + src_clip_y + row) * src->pitch + (sx + src_clip_x) * 4;
    uint8_t *to = dst->bits + (size_t)(dy + dst_clip_y + row) * dst->pitch + (dx + dst_clip_x) * 4;
    memmove(to, from, (size_t)dst_clip_w * 4);
  }
}

int SkinBitBlt(SkinDCHandle dst, int x, int y, int width, int height,
               SkinDCHandle src, int srcx, int srcy, int rop)
{
  (void)rop;
  Blit(dst, x, y, width, height, src, srcx, srcy);
  return 1;
}

/*
  Scales a rectangle of the source into the destination.  The GDI of
  windows scales with the nearest neighbour when no other mode is asked
  for, and that is what the skins are made for.
*/
int SkinStretchBlt(SkinDCHandle dst, int x, int y, int width, int height,
                   SkinDCHandle src, int srcx, int srcy, int srcwidth, int srcheight, int rop)
{
  (void)rop;
  if (!dst || !src || !dst->bits || !src->bits)
    return 0;
  if (width <= 0 || height <= 0 || srcwidth <= 0 || srcheight <= 0)
    return 0;

  for (int row = 0; row < height; row++)
  {
    int source_row = srcy + (int)((int64_t)row * srcheight / height);
    if (source_row >= src->height)
      source_row = src->height - 1;
    if (source_row < 0)
      source_row = 0;

    int target_row = y + row;
    if (target_row < 0 || target_row >= dst->height)
      continue;

    for (int column = 0; column < width; column++)
    {
      int source_column = srcx + (int)((int64_t)column * srcwidth / width);
      if (source_column >= src->width)
        source_column = src->width - 1;
      if (source_column < 0)
        source_column = 0;

      int target_column = x + column;
      if (target_column < 0 || target_column >= dst->width)
        continue;

      const uint8_t *from = src->bits + (size_t)source_row * src->pitch + (size_t)source_column * 4;
      uint8_t *to = dst->bits + (size_t)target_row * dst->pitch + (size_t)target_column * 4;
      memcpy(to, from, 4);
    }
  }

  return 1;
}

/* ------------------------------------------------------------------ */
/* The pixels                                                          */
/* ------------------------------------------------------------------ */

SkinColor SkinGetPixel(SkinDCHandle dc, int x, int y)
{
  if (!dc || !dc->bits)
    return 0;

  if (x < 0 || y < 0 || x >= dc->width || y >= dc->height)
    return 0;

  const uint8_t *pixel = dc->bits + (size_t)y * dc->pitch + (size_t)x * 4;
  return (SkinColor)(pixel[0] | (pixel[1] << 8) | (pixel[2] << 16) | (pixel[3] << 24));
}

int SkinSetPixel(SkinDCHandle dc, int x, int y, SkinColor color)
{
  if (!dc || !dc->bits)
    return 0;

  if (x < 0 || y < 0 || x >= dc->width || y >= dc->height)
    return 0;

  uint8_t *pixel = dc->bits + (size_t)y * dc->pitch + (size_t)x * 4;
  pixel[0] = (uint8_t)(color & 0xFF);
  pixel[1] = (uint8_t)((color >> 8) & 0xFF);
  pixel[2] = (uint8_t)((color >> 16) & 0xFF);
  pixel[3] = (uint8_t)((color >> 24) & 0xFF);
  return 1;
}

/* ------------------------------------------------------------------ */
/* The fonts and the text                                              */
/* ------------------------------------------------------------------ */

SkinFontHandle SkinCreateFont(int height, int width, int escapement, int orientation,
                              int weight, int italic, int underline, int strikeout,
                              int charset, int outprecision, int clipprecision,
                              int quality, int pitchandfamily, const wchar_t *face)
{
  (void)width; (void)escapement; (void)orientation; (void)charset;
  (void)outprecision; (void)clipprecision; (void)quality; (void)pitchandfamily;
  (void)underline; (void)strikeout;

  SkinFont *font = (SkinFont *)calloc(1, sizeof(SkinFont));
  if (!font)
    return NULL;

  /* a negative height means the height of the character, like in windows */
  float size = (float)(height < 0 ? -height : height);
  if (size <= 0)
    size = 12;

  /* the name of the font, when there is one */
  char name[128];
  name[0] = 0;
  if (face && face[0])
  {
    size_t i = 0;
    for (; face[i] && i < sizeof(name) - 1; i++)
      name[i] = (char)(face[i] < 128 ? face[i] : '?');
    name[i] = 0;
  }
  else
  {
    /* the font of the system, when the caller does not want a certain one */
    const wchar_t *fallback = SkinGetFontName();
    size_t i = 0;
    for (; fallback[i] && i < sizeof(name) - 1; i++)
      name[i] = (char)(fallback[i] < 128 ? fallback[i] : '?');
    name[i] = 0;
  }

  CTFontDescriptorRef descriptor = NULL;
  if (name[0])
  {
    CFStringRef family = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
    if (family)
    {
      const void *keys[] = { kCTFontFamilyNameAttribute };
      const void *values[] = { family };
      CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 1,
                                                      &kCFTypeDictionaryKeyCallBacks,
                                                      &kCFTypeDictionaryValueCallBacks);
      if (attributes)
      {
        descriptor = CTFontDescriptorCreateWithAttributes(attributes);
        CFRelease(attributes);
      }
      CFRelease(family);
    }
  }

  if (!descriptor)
  {
    free(font);
    return NULL;
  }

  CTFontRef ctfont = CTFontCreateWithFontDescriptor(descriptor, size, NULL);
  CFRelease(descriptor);

  if (!ctfont)
  {
    free(font);
    return NULL;
  }

  font->font = ctfont;
  font->height = (int)size;
  font->weight = weight;
  font->italic = italic;
  return font;
}

int SkinDeleteObjectFont(SkinFontHandle font)
{
  if (!font)
    return 0;
  if (font->font)
    CFRelease(font->font);
  free(font);
  return 1;
}

SkinFontHandle SkinSelectObjectFont(SkinDCHandle dc, SkinFontHandle font)
{
  if (!dc)
    return NULL;
  SkinFontHandle old = dc->font;
  dc->font = font;
  return old;
}

/*
  Makes a string of the player into a string of the system.

  The wide characters of macOS are UTF-32, and the strings of CoreFoundation
  are made of UTF-16, so the text is turned into UTF-8 on the way.
*/
static CFStringRef CreateStringFromWide(const wchar_t *text, int count)
{
  if (!text || count <= 0)
    return NULL;

  /* the worst case is four bytes for every character */
  size_t size = (size_t)count * 4 + 1;
  char *buffer = (char *)malloc(size);
  if (!buffer)
    return NULL;

  size_t at = 0;
  for (int i = 0; i < count; i++)
  {
    uint32_t c = (uint32_t)text[i];

    /* the characters that are not of the unicode are the sign of a question */
    if (c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF))
      c = 0xFFFD;

    if (c < 0x80)
    {
      buffer[at++] = (char)c;
    }
    else if (c < 0x800)
    {
      buffer[at++] = (char)(0xC0 | (c >> 6));
      buffer[at++] = (char)(0x80 | (c & 0x3F));
    }
    else if (c < 0x10000)
    {
      buffer[at++] = (char)(0xE0 | (c >> 12));
      buffer[at++] = (char)(0x80 | ((c >> 6) & 0x3F));
      buffer[at++] = (char)(0x80 | (c & 0x3F));
    }
    else
    {
      buffer[at++] = (char)(0xF0 | (c >> 18));
      buffer[at++] = (char)(0x80 | ((c >> 12) & 0x3F));
      buffer[at++] = (char)(0x80 | ((c >> 6) & 0x3F));
      buffer[at++] = (char)(0x80 | (c & 0x3F));
    }
  }

  buffer[at] = 0;

  CFStringRef string = CFStringCreateWithCString(NULL, buffer, kCFStringEncodingUTF8);
  free(buffer);

  return string;
}

int SkinDrawText(SkinDCHandle dc, const wchar_t *text, int count, SkinRect *rect,
                 int format)
{
  if (!dc || !dc->bits || !text || !rect)
    return 0;

  if (count < 0)
    count = (int)wcslen(text);
  if (count == 0)
    return 0;

  SkinFont *font = dc->font;
  if (!font || !font->font)
    return 0;

  CFStringRef string = CreateStringFromWide(text, count);
  if (!string)
    return 0;

  /* the colour of the text is the one that was set on the context */
  SkinColor textColor = dc->textColor;
  CGColorRef color = CGColorCreateGenericRGB((textColor & 0xFF) / 255.0,
                                             ((textColor >> 8) & 0xFF) / 255.0,
                                             ((textColor >> 16) & 0xFF) / 255.0,
                                             1.0);
  const void *keys[] = { kCTForegroundColorAttributeName };
  const void *values[] = { color };
  CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 1,
                                                  &kCFTypeDictionaryKeyCallBacks,
                                                  &kCFTypeDictionaryValueCallBacks);
  /*
    The text is written with the font that is chosen in the device
    context.
  */
  const void *attributeKeys[] = { kCTFontAttributeName, kCTForegroundColorAttributeName };
  const void *attributeValues[] = { font->font, color };
  CFDictionaryRef textAttributes = CFDictionaryCreate(NULL, attributeKeys, attributeValues, 2,
                                                       &kCFTypeDictionaryKeyCallBacks,
                                                       &kCFTypeDictionaryValueCallBacks);

  CFAttributedStringRef attributed = CFAttributedStringCreate(NULL, string, textAttributes);
  if (textAttributes)
    CFRelease(textAttributes);
  if (attributes)
    CFRelease(attributes);
  CGColorRelease(color);
  CFRelease(string);

  if (!attributed)
    return 0;

  CTLineRef line = CTLineCreateWithAttributedString(attributed);
  CFRelease(attributed);
  if (!line)
    return 0;

  CGFloat ascent = CTFontGetAscent(font->font);
  CGFloat descent = CTFontGetDescent(font->font);
  CGFloat leading = CTFontGetLeading(font->font);
  (void)descent;
  (void)leading;

  double width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);

  /* the alignment of the text inside of the rectangle */
  int alignment = format & (TA_LEFT | TA_RIGHT | TA_CENTER);
  CGFloat x = rect->left;
  if (alignment == TA_CENTER)
    x = rect->left + ((CGFloat)(rect->right - rect->left) - (CGFloat)width) / 2;
  else if (alignment == TA_RIGHT)
    x = rect->right - (CGFloat)width;

  /* the baseline sits on the lower edge of the line */
  CGFloat baseline = rect->top + ascent;

  /* the pixels of the device context go into a context of CoreGraphics */
  /*
    The colours of the skins are the colours of the screen, so the space
    of the colours is the same as the one of the windows.
  */
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef context = CGBitmapContextCreate(dc->bits, dc->width, dc->height, 8, dc->pitch,
                                                space,
                                                (CGBitmapInfo)kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);

  if (context)
  {
    /*
      The device context has its origin in the top left corner, and the
      context of CoreGraphics has its origin in the bottom left corner, so
      the line of the text is turned over.  The letters themselves are not
      turned over, so the context is not flipped.
    */
    CGContextSetTextDrawingMode(context, kCGTextFill);

    /* the text is only written inside the place of the context */
    if (dc->hasClip)
    {
      CGRect clip = CGRectMake(dc->clipLeft, dc->height - dc->clipBottom,
                               dc->clipRight - dc->clipLeft,
                               dc->clipBottom - dc->clipTop);
      CGContextClipToRect(context, clip);
    }

    CGContextSetTextPosition(context, x, dc->height - baseline);
    CTLineDraw(line, context);

    CGContextRelease(context);
  }

  CFRelease(line);
  return count;
}

int SkinGetTextExtentPoint(SkinDCHandle dc, const wchar_t *text, int count,
                           SkinPoint *size)
{
  if (!dc || !text || !size)
    return 0;

  if (count < 0)
    count = (int)wcslen(text);

  SkinFont *font = dc->font;
  if (!font || !font->font)
  {
    size->x = 0;
    size->y = 0;
    return 0;
  }

  CFStringRef string = CreateStringFromWide(text, count);
  if (!string)
    return 0;

  const void *keys[] = { kCTFontAttributeName };
  const void *values[] = { font->font };
  CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 1,
                                                  &kCFTypeDictionaryKeyCallBacks,
                                                  &kCFTypeDictionaryValueCallBacks);
  CFAttributedStringRef attributed = CFAttributedStringCreate(NULL, string, attributes);
  if (attributes)
    CFRelease(attributes);
  CFRelease(string);
  if (!attributed)
    return 0;

  CTLineRef line = CTLineCreateWithAttributedString(attributed);
  CFRelease(attributed);
  if (!line)
    return 0;

  CGFloat ascent = CTFontGetAscent(font->font);
  CGFloat descent = CTFontGetDescent(font->font);
  CGFloat leading = CTFontGetLeading(font->font);
  double width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);

  size->x = lround(width);
  size->y = lround(ascent + descent + leading);

  CFRelease(line);
  return 1;
}

/* ------------------------------------------------------------------ */
/* The clipping and the colours                                        */
/* ------------------------------------------------------------------ */

int SkinSetClipRect(SkinDCHandle dc, int left, int top, int right, int bottom)
{
  if (!dc)
    return 0;

  if (left < 0) left = 0;
  if (top < 0) top = 0;
  if (right > dc->width) right = dc->width;
  if (bottom > dc->height) bottom = dc->height;

  dc->clipLeft = left;
  dc->clipTop = top;
  dc->clipRight = right;
  dc->clipBottom = bottom;
  dc->hasClip = 1;
  return 1;
}

int SkinResetClip(SkinDCHandle dc)
{
  if (!dc)
    return 0;
  dc->hasClip = 0;
  return 1;
}

void SkinSetTextColor(SkinDCHandle dc, SkinColor color)
{
  if (dc)
    dc->textColor = color;
}

void SkinSetBkColor(SkinDCHandle dc, SkinColor color)
{
  if (dc)
    dc->bkColor = color;
}

/*
  Fills a rectangle with the brush that is selected, like the Rectangle
  of the GDI of windows does when the brush is not null.
*/
int SkinRectangle(SkinDCHandle dc, int left, int top, int right, int bottom)
{
  if (!dc || !dc->bits || !dc->brush)
    return 0;

  if (left < 0) left = 0;
  if (top < 0) top = 0;
  if (right > dc->width) right = dc->width;
  if (bottom > dc->height) bottom = dc->height;

  if (dc->hasClip)
  {
    if (left < dc->clipLeft) left = dc->clipLeft;
    if (top < dc->clipTop) top = dc->clipTop;
    if (right > dc->clipRight) right = dc->clipRight;
    if (bottom > dc->clipBottom) bottom = dc->clipBottom;
  }

  SkinColor color = dc->brush->color;
  uint8_t red = (uint8_t)(color & 0xFF);
  uint8_t green = (uint8_t)((color >> 8) & 0xFF);
  uint8_t blue = (uint8_t)((color >> 16) & 0xFF);
  uint8_t alpha = (uint8_t)((color >> 24) & 0xFF);

  for (int row = top; row < bottom; row++)
  {
    uint8_t *pixel = dc->bits + (size_t)row * dc->pitch + (size_t)left * 4;
    for (int column = left; column < right; column++, pixel += 4)
    {
      pixel[0] = red;
      pixel[1] = green;
      pixel[2] = blue;
      pixel[3] = alpha;
    }
  }

  return 1;
}

void SkinClear(SkinDCHandle dc)
{
  if (!dc || !dc->bits)
    return;

  for (int row = 0; row < dc->height; row++)
    memset(dc->bits + (size_t)row * dc->pitch, 0, (size_t)dc->pitch);
}

uint8_t *SkinGetBits(SkinDCHandle dc)
{
  return dc ? dc->bits : NULL;
}

int SkinGetPitch(SkinDCHandle dc)
{
  return dc ? dc->pitch : 0;
}

int SkinGetWidth(SkinDCHandle dc)
{
  return dc ? dc->width : 0;
}

int SkinGetHeight(SkinDCHandle dc)
{
  return dc ? dc->height : 0;
}

/*
  Puts the pixels of the device context onto the display.  The context of
  CoreGraphics that the window gave has its origin in the bottom left
  corner, so it is flipped for the time of the drawing.
*/
int SkinPresent(SkinDCHandle dc, CGContextRef context)
{
  if (!dc || !dc->bits || !context)
    return 0;

  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef source = CGBitmapContextCreate(dc->bits, dc->width, dc->height, 8, dc->pitch,
                                                space,
                                                (CGBitmapInfo)kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!source)
    return 0;

  CGImageRef image = CGBitmapContextCreateImage(source);
  CGContextRelease(source);
  if (!image)
    return 0;

  CGContextSaveGState(context);
  CGContextTranslateCTM(context, 0, dc->height);
  CGContextScaleCTM(context, 1.0, -1.0);
  CGContextDrawImage(context, CGRectMake(0, 0, dc->width, dc->height), image);
  CGContextRestoreGState(context);

  CGImageRelease(image);
  return 1;
}

/* ------------------------------------------------------------------ */
/* The palettes                                                        */
/* ------------------------------------------------------------------ */

int SkinGetTextMetrics(SkinDCHandle dc, SkinTextMetric *metric)
{
  if (!dc || !metric)
    return 0;

  SkinFont *font = dc->font;
  if (!font || !font->font)
  {
    memset(metric, 0, sizeof(*metric));
    return 0;
  }

  CGFloat ascent = CTFontGetAscent(font->font);
  CGFloat descent = CTFontGetDescent(font->font);
  CGFloat leading = CTFontGetLeading(font->font);

  UniChar space = ' ';
  CGGlyph glyph = 0;
  CGSize advance = CGSizeZero;
  if (CTFontGetGlyphsForCharacters(font->font, &space, &glyph, 1))
    CTFontGetAdvancesForGlyphs(font->font, kCTFontOrientationHorizontal, &glyph, &advance, 1);
  double average = advance.width;

  metric->tmAscent = lround(ascent);
  metric->tmDescent = lround(descent);
  metric->tmInternalLeading = 0;
  metric->tmExternalLeading = lround(leading);
  metric->tmHeight = metric->tmAscent + metric->tmDescent;
  metric->tmAveCharWidth = lround(average);
  metric->tmMaxCharWidth = metric->tmAveCharWidth;
  return 1;
}

const wchar_t *SkinGetFontName(void)
{
  static wchar_t name[64] = L"Arial";
  return name;
}

SkinPaletteHandle SkinCreatePalette(void)
{
  return (SkinPaletteHandle)calloc(1, sizeof(SkinPalette));
}

int SkinDeleteObjectPalette(SkinPaletteHandle palette)
{
  if (!palette)
    return 0;
  free(palette);
  return 1;
}

SkinPaletteHandle SkinSelectObjectPalette(SkinDCHandle dc, SkinPaletteHandle palette)
{
  if (!dc)
    return NULL;
  SkinPaletteHandle old = dc->palette;
  dc->palette = palette;
  return old;
}

int SkinRealizePalette(SkinDCHandle dc)
{
  (void)dc;
  return 1;
}

int SkinUpdateColors(SkinDCHandle dc)
{
  (void)dc;
  return 1;
}

int SkinGetDeviceCaps(SkinDCHandle dc, int index)
{
  (void)dc;
  /* the colours of the skins are always true colour on macOS */
  if (index == RASTERCAPS)
    return 0;
  return 0;
}

/* ------------------------------------------------------------------ */
/* The brushes                                                         */
/* ------------------------------------------------------------------ */

SkinBrushHandle SkinCreateSolidBrush(SkinColor color)
{
  SkinBrush *brush = (SkinBrush *)calloc(1, sizeof(SkinBrush));
  if (brush)
    brush->color = color;
  return brush;
}

int SkinDeleteObjectBrush(SkinBrushHandle brush)
{
  if (!brush)
    return 0;
  free(brush);
  return 1;
}

SkinBrushHandle SkinSelectObjectBrush(SkinDCHandle dc, SkinBrushHandle brush)
{
  if (!dc)
    return NULL;
  SkinBrushHandle old = dc->brush;
  dc->brush = brush;
  return old;
}

/* ------------------------------------------------------------------ */
/* The alpha blending                                                  */
/* ------------------------------------------------------------------ */

int SkinAlphaBlend(SkinDCHandle dst, int x, int y, int width, int height,
                   SkinDCHandle src, int srcx, int srcy, int srcwidth, int srcheight,
                   int blend)
{
  (void)blend;
  if (!dst || !src || !dst->bits || !src->bits)
    return 0;

  for (int row = 0; row < height; row++)
  {
    for (int column = 0; column < width; column++)
    {
      int source_row = srcy + (srcheight > 0 ? (int)((int64_t)row * srcheight / height) : 0);
      int source_column = srcx + (srcwidth > 0 ? (int)((int64_t)column * srcwidth / width) : 0);
      int target_row = y + row;
      int target_column = x + column;

      if (source_row < 0 || source_row >= src->height || source_column < 0 || source_column >= src->width)
        continue;
      if (target_row < 0 || target_row >= dst->height || target_column < 0 || target_column >= dst->width)
        continue;

      const uint8_t *from = src->bits + (size_t)source_row * src->pitch + (size_t)source_column * 4;
      uint8_t *to = dst->bits + (size_t)target_row * dst->pitch + (size_t)target_column * 4;

      int alpha = from[3];
      if (alpha == 0)
        continue;
      if (alpha == 255)
      {
        memcpy(to, from, 4);
        continue;
      }

      /* the source is mixed over the destination */
      for (int c = 0; c < 3; c++)
      {
        int under = to[c];
        int over = from[c];
        to[c] = (uint8_t)((over * alpha + under * (255 - alpha)) / 255);
      }
      to[3] = 255;
    }
  }

  return 1;
}
