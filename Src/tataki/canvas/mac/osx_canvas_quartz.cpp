/*
  macOS canvas, CoreGraphics / CoreText edition.

  Replaces the Carbon (CGrafPtr / ATSU) implementation.  See canvas.h for
  the coordinate system contract.
*/

#include <bfc/platform/types.h>
#include <bfc/platform/platform.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>

#include <tataki/canvas/canvas.h>
#include <tataki/region/api_region.h>

#include <bfc/assert.h>

#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <string>


namespace {

/* ------------------------------------------------------------------ */
/* color helpers                                                       */
/* ------------------------------------------------------------------ */

inline double colorRed(ARGB32 color)   { return (color & 0xFF) / 255.0; }
inline double colorGreen(ARGB32 color) { return ((color >> 8) & 0xFF) / 255.0; }
inline double colorBlue(ARGB32 color)  { return ((color >> 16) & 0xFF) / 255.0; }
inline double colorAlpha(ARGB32 color) { return ((color >> 24) & 0xFF) / 255.0; }

inline void setFillColor(CGContextRef context, ARGB32 color)
{
  CGContextSetRGBFillColor(context, colorRed(color), colorGreen(color),
                            colorBlue(color), colorAlpha(color));
}

inline void setStrokeColor(CGContextRef context, ARGB32 color)
{
  CGContextSetRGBStrokeColor(context, colorRed(color), colorGreen(color),
                              colorBlue(color), colorAlpha(color));
}

/* ------------------------------------------------------------------ */
/* text helpers                                                        */
/* ------------------------------------------------------------------ */

/*
  Wasabi uses wchar_t strings.  On macOS wchar_t is a 32 bit unicode code
  point, so the string has to be transcoded to UTF-16 for CoreText.
*/
CFStringRef createCFString(const wchar_t *str)
{
  if (!str)
    return CFSTR("");
  size_t len = wcslen(str);
  CFMutableStringRef out = CFStringCreateMutable(NULL, (CFIndex)len);
  if (!out)
    return CFSTR("");
  for (size_t i = 0; i < len; i++)
  {
    uint32_t cp = (uint32_t)str[i];
    if (cp < 0x10000)
    {
      UniChar c = (UniChar)cp;
      CFStringAppendCharacters(out, &c, 1);
    }
    else
    {
      cp -= 0x10000;
      UniChar u[2];
      u[0] = (UniChar)(0xD800 + (cp >> 10));
      u[1] = (UniChar)(0xDC00 + (cp & 0x3FF));
      CFStringAppendCharacters(out, u, 2);
    }
  }
  return out;
}

/* is a font with that name installed? */
bool fontIsAvailable(CFStringRef name)
{
  if (!name || CFStringGetLength(name) == 0)
    return false;

  CTFontDescriptorRef desc = CTFontDescriptorCreateWithNameAndSize(name, 12.0);
  if (!desc)
    return false;
  /*
    Matching a descriptor that only carries a font name returns the
    installed fonts with that name, and NULL when there is none.
  */
  CFArrayRef matches = CTFontDescriptorCreateMatchingFontDescriptors(desc, NULL);
  CFRelease(desc);
  bool available = (matches != nullptr) && (CFArrayGetCount(matches) > 0);
  if (matches)
    CFRelease(matches);
  return available;
}

/*
  Builds the CoreText font for a font info.  When the requested face is not
  installed the system font is used instead.
*/
CTFontRef createCTFont(const Wasabi::FontInfo *fontInfo)
{
  CGFloat size = 12.0f;
  if (fontInfo && fontInfo->pointSize)
    size = (CGFloat)fontInfo->pointSize;

  CFStringRef name = createCFString(fontInfo ? fontInfo->face : nullptr);
  CTFontRef font = nullptr;
  if (fontIsAvailable(name))
    font = CTFontCreateWithName(name, size, nullptr);
  CFRelease(name);
  if (!font)
    font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, size, nullptr);
  if (!font)
    return nullptr;

  if (fontInfo)
  {
    if (fontInfo->bold)
    {
      CTFontRef bold = CTFontCreateCopyWithSymbolicTraits(font, size, nullptr,
                                                          kCTFontTraitBold,
                                                          kCTFontTraitBold);
      if (bold)
      {
        CFRelease(font);
        font = bold;
      }
    }
    if (fontInfo->italic)
    {
      CTFontRef italic = CTFontCreateCopyWithSymbolicTraits(font, size, nullptr,
                                                            kCTFontTraitItalic,
                                                            kCTFontTraitItalic);
      if (italic)
      {
        CFRelease(font);
        font = italic;
      }
    }
  }
  return font;
}

CTLineRef createCTLine(const wchar_t *text, const Wasabi::FontInfo *fontInfo, CTFontRef *outFont)
{
  *outFont = nullptr;
  if (!text)
    return nullptr;
  CTFontRef font = createCTFont(fontInfo);
  if (!font)
    return nullptr;
  *outFont = font;

  CFStringRef str = createCFString(text);
  CFMutableAttributedStringRef as = CFAttributedStringCreateMutable(NULL, 0);
  CFRelease(str);
  if (!as)
    return nullptr;

  CFAttributedStringReplaceString(as, CFRangeMake(0, 0), createCFString(text));
  CFAttributedStringSetAttribute(as, CFRangeMake(0, CFAttributedStringGetLength(as)),
                                 kCTFontAttributeName, font);
  CTLineRef line = CTLineCreateWithAttributedString(as);
  CFRelease(as);
  return line;
}

inline bool hasAlignFlag(const Wasabi::FontInfo *fontInfo, int flag)
{
  return fontInfo && (fontInfo->alignFlags & flag) != 0;
}

/* ------------------------------------------------------------------ */
/* image helpers                                                       */
/* ------------------------------------------------------------------ */

/*
  Draws a CGImage into a top left origin context so that the image shows up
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

/*
  Creates an image out of a context.  Only bitmap backed contexts can be
  turned into an image, which is what all the blitting in winamp uses.
*/
CGImageRef createImageFromContext(CGContextRef context)
{
  if (!context)
    return nullptr;
  if (!CGBitmapContextGetData(context))
    return nullptr;
  return CGBitmapContextCreateImage(context);
}

} // namespace


Canvas::Canvas() : context(0), wnd(0), userFontInfo(0)
{
}

Canvas::Canvas(CGContextRef _context) : context(_context), wnd(0), userFontInfo(0)
{
}

Canvas::~Canvas()
{
}

HDC Canvas::getHDC()
{
  return (HDC)context;
}

ifc_window *Canvas::getRootWnd()
{
  return nullptr;
}

void *Canvas::getBits()
{
  if (!context)
    return nullptr;
  return CGBitmapContextGetData(context);
}

void Canvas::getOffsets(int *x, int *y)
{
  if (x) *x = 0;
  if (y) *y = 0;
}

bool Canvas::isFixedCoords()
{
  return false;
}

bool Canvas::getDim(int *w, int *h, int *p)
{
  if (!context)
  {
    if (w) *w = 0;
    if (h) *h = 0;
    if (p) *p = 0;
    return false;
  }
  if (w) *w = (int)CGBitmapContextGetWidth(context);
  if (h) *h = (int)CGBitmapContextGetHeight(context);
  if (p) *p = (int)CGBitmapContextGetBytesPerRow(context);
  return true;
}

int Canvas::getClipBox(RECT *r)
{
  if (!r)
    return 0;
  if (!context)
  {
    r->left = r->top = r->right = r->bottom = 0;
    return 0;
  }
  CGRect box = CGContextGetClipBoundingBox(context);
  RECT rect = RECTFromCGRect(&box);
  *r = rect;
  return 1;
}

const wchar_t *Canvas::getTextFont()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->face;
}

int Canvas::getTextSize()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return (int)fi->pointSize;
}

int Canvas::getTextBold()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->bold;
}

int Canvas::getTextAntialias()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->antialias;
}

int Canvas::getTextOpaque()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->opaque ? 1 : 0;
}

int Canvas::getTextUnderline()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->underline ? 1 : 0;
}

int Canvas::getTextItalic()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->italic ? 1 : 0;
}

int Canvas::getTextAlign()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->alignFlags;
}

ARGB32 Canvas::getTextColor()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->color;
}

ARGB32 Canvas::getTextBkColor()
{
  const Wasabi::FontInfo *fi = userFontInfo ? userFontInfo : &canvasFontInfo;
  return fi->bgColor;
}

void Canvas::setupTopLeftOrigin(CGContextRef context, int height)
{
  if (!context)
    return;
  CGContextTranslateCTM(context, 0, height);
  CGContextScaleCTM(context, 1.0, -1.0);
}

/*
  Pen and path commands.

  CoreGraphics has no pen stack and no path object that survives across
  calls, so the pen state is kept here and the lines are stroked as they
  are drawn.
*/
void Canvas::drawRect(const RECT *r, int solid, COLORREF color, int alpha)
{
  if (!context || !r)
    return;

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.0);
  CGRect rect = CGRectFromRECT(r);
  if (solid)
  {
    setFillColor(context, color);
    CGContextFillRect(context, rect);
  }
  else
  {
    /* the outline is drawn with the colour that was asked for */
    setStrokeColor(context, color);
    CGContextSetLineWidth(context, 1.0);
    CGContextStrokeRect(context, rect);
  }
  CGContextRestoreGState(context);
}

void Canvas::pushPen(COLORREF color)
{
  pushPen(PS_SOLID, 1, color);
}

void Canvas::pushPen(int style, int width, COLORREF color)
{
  penStack.push_back(curPen);
  curPen.style = style;
  curPen.width = width;
  curPen.color = color;
  havePen = true;
}

void Canvas::popPen()
{
  if (penStack.empty())
  {
    curPen.style = PS_SOLID;
    curPen.width = 1;
    curPen.color = 0;
    havePen = false;
    return;
  }
  curPen = penStack.back();
  penStack.pop_back();
}

void Canvas::moveTo(int x, int y)
{
  curX = x;
  curY = y;
  haveCurPos = true;
}

void Canvas::lineTo(int x, int y)
{
  if (!context)
    return;

  if (!haveCurPos)
  {
    moveTo(x, y);
    return;
  }

  CGContextSaveGState(context);
  setStrokeColor(context, havePen ? curPen.color : 0);
  CGContextSetLineWidth(context, havePen && curPen.width > 0 ? curPen.width : 1);
  CGContextBeginPath(context);
  CGContextMoveToPoint(context, curX, curY);
  CGContextAddLineToPoint(context, x, y);
  CGContextStrokePath(context);
  CGContextRestoreGState(context);

  moveTo(x, y);
}

/*
  The clipping region is kept so that it can be handed back to the api
  layer, which uses it to clip its own drawing.
*/
int Canvas::getClipRgn(api_region *r)
{
  if (!r)
    return 0;
  if (!clipRegion)
    return 0;

  r->empty();
  r->addRegion(clipRegion);
  return 1;
}

void Canvas::fillRect(const RECT *r, ARGB32 color)
{
  if (!context)
    return;
  setFillColor(context, color);
  /*
    A null rectangle fills the whole clipping region, like FillRect() does
    on Win32.
  */
  CGRect rect = r ? CGRectFromRECT(r) : CGContextGetClipBoundingBox(context);
  CGContextFillRect(context, rect);
}

void Canvas::fillRectAlpha(const RECT *r, ARGB32 color, int alpha)
{
  if (!context)
    return;
  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.0);
  setFillColor(context, color);
  CGRect rect = r ? CGRectFromRECT(r) : CGContextGetClipBoundingBox(context);
  CGContextFillRect(context, rect);
  CGContextRestoreGState(context);
}

void Canvas::fillRgn(api_region *r, ARGB32 color)
{
  if (!context || !r)
    return;
  setFillColor(context, color);
  CGPathRef path = (CGPathRef)r->getOSHandle();
  if (!path)
    return;
  CGContextBeginPath(context);
  CGContextAddPath(context, path);
  CGContextFillPath(context);
}

void Canvas::selectClipRgn(api_region *r)
{
  clipRegion = r;
  if (!context)
    return;
  if (!r)
  {
    CGContextResetClip(context);
    return;
  }
  CGPathRef path = (CGPathRef)r->getOSHandle();
  CGContextResetClip(context);
  if (!path)
    return;
  CGContextBeginPath(context);
  CGContextAddPath(context, path);
  CGContextClip(context);
}

void Canvas::blit(int srcx, int srcy, Canvas *dest, int dstx, int dsty, int dstw, int dsth)
{
  if (!dest || !context || dstw <= 0 || dsth <= 0)
    return;
  CGContextRef dst = dest->getHDC();
  if (!dst)
    return;

  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;

  CGImageRef sub = CGImageCreateWithImageInRect(image,
                                                CGRectMake(srcx, srcy, dstw, dsth));
  CGImageRelease(image);
  if (!sub)
    return;

  drawImageTopLeft(dst, CGRectMake(dstx, dsty, dstw, dsth), sub);
  CGImageRelease(sub);
}

void Canvas::stretchblit(int srcx, int srcy, int srcw, int srch, Canvas *dest, int dstx, int dsty, int dstw, int dsth)
{
  if (!dest || !context || dstw <= 0 || dsth <= 0)
    return;
  CGContextRef dst = dest->getHDC();
  if (!dst)
    return;

  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;

  CGImageRef sub = CGImageCreateWithImageInRect(image,
                                                CGRectMake(srcx, srcy, srcw, srch));
  CGImageRelease(image);
  if (!sub)
    return;

  drawImageTopLeft(dst, CGRectMake(dstx, dsty, dstw, dsth), sub);
  CGImageRelease(sub);
}

void Canvas::blitAlpha(ifc_canvas *canvas, int x, int y, int alpha)
{
  if (!canvas || !context)
    return;
  CGContextRef dst = (CGContextRef)canvas->getHDC();
  if (!dst)
    return;
  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;
  CGContextSaveGState(dst);
  CGContextSetAlpha(dst, alpha / 255.0);
  CGRect r = CGRectMake(x, y, CGImageGetWidth(image), CGImageGetHeight(image));
  drawImageTopLeft(dst, r, image);
  CGContextRestoreGState(dst);
  CGImageRelease(image);
}

void Canvas::blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!canvas || !context || !src || !dst)
    return;
  CGContextRef target = (CGContextRef)canvas->getHDC();
  if (!target)
    return;
  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;
  CGImageRef sub = CGImageCreateWithImageInRect(image,
                                                CGRectMake(src->left, src->top,
                                                           src->right - src->left,
                                                           src->bottom - src->top));
  CGImageRelease(image);
  if (!sub)
    return;
  CGContextSaveGState(target);
  CGContextSetAlpha(target, alpha / 255.0);
  drawImageTopLeft(target, CGRectMake(dst->left, dst->top,
                                      dst->right - dst->left,
                                      dst->bottom - dst->top), sub);
  CGContextRestoreGState(target);
  CGImageRelease(sub);
}

void Canvas::stretchToRect(ifc_canvas *canvas, RECT *r)
{
  stretchToRectAlpha(canvas, r, 255);
}

void Canvas::stretchToRectAlpha(ifc_canvas *canvas, RECT *r, int alpha)
{
  if (!canvas || !context || !r)
    return;
  CGContextRef target = (CGContextRef)canvas->getHDC();
  if (!target)
    return;
  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;
  CGContextSaveGState(target);
  CGContextSetAlpha(target, alpha / 255.0);
  drawImageTopLeft(target, CGRectMake(r->left, r->top,
                                      r->right - r->left,
                                      r->bottom - r->top), image);
  CGContextRestoreGState(target);
  CGImageRelease(image);
}

void Canvas::stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha)
{
  if (!canvas || !context || !src || !dst)
    return;
  CGContextRef target = (CGContextRef)canvas->getHDC();
  if (!target)
    return;
  CGImageRef image = createImageFromContext(context);
  if (!image)
    return;
  CGImageRef sub = CGImageCreateWithImageInRect(image,
                                                CGRectMake(src->left, src->top,
                                                           src->right - src->left,
                                                           src->bottom - src->top));
  CGImageRelease(image);
  if (!sub)
    return;
  CGContextSaveGState(target);
  CGContextSetAlpha(target, alpha / 255.0);
  drawImageTopLeft(target, CGRectMake(dst->left, dst->top,
                                      dst->right - dst->left,
                                      dst->bottom - dst->top), sub);
  CGContextRestoreGState(target);
  CGImageRelease(sub);
}

void Canvas::textOut(int x, int y, const wchar_t *txt, const Wasabi::FontInfo *fontInfo)
{
  if (!context || !txt)
    return;
  const Wasabi::FontInfo *fi = fontInfo ? fontInfo : &canvasFontInfo;

  CTFontRef font = nullptr;
  CTLineRef line = createCTLine(txt, fi, &font);
  if (!line)
  {
    if (font)
      CFRelease(font);
    return;
  }

  double ascent = 0, descent = 0, leading = 0, width = 0;
  width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

  CGContextSaveGState(context);
  setFillColor(context, fi->color);
  /* the text is drawn in a local, y up, space so that the glyphs are upright */
  CGContextTranslateCTM(context, x, y + ascent);
  CGContextScaleCTM(context, 1.0, -1.0);
  CGContextSetTextPosition(context, 0, 0);
  CTLineDraw(line, context);
  CGContextRestoreGState(context);

  CFRelease(line);
  CFRelease(font);
}

void Canvas::textOut(int x, int y, int w, int h, const wchar_t *txt, const Wasabi::FontInfo *fontInfo)
{
  if (!context || !txt)
    return;
  const Wasabi::FontInfo *fi = fontInfo ? fontInfo : &canvasFontInfo;

  CTFontRef font = nullptr;
  CTLineRef line = createCTLine(txt, fi, &font);
  if (!line)
  {
    if (font)
      CFRelease(font);
    return;
  }

  double ascent = 0, descent = 0, leading = 0, width = 0;
  width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

  int tx = x;
  if (hasAlignFlag(fi, STDFONT_CENTER))
    tx = x + (int)((w - width) / 2.0);
  else if (hasAlignFlag(fi, STDFONT_RIGHT))
    tx = x + (int)(w - width);

  int ty = y;
  if (h > 0)
    ty = y + (int)((h - (ascent + descent + leading)) / 2.0);

  CGContextSaveGState(context);
  setFillColor(context, fi->color);
  CGContextTranslateCTM(context, tx, ty + ascent);
  CGContextScaleCTM(context, 1.0, -1.0);
  CGContextSetTextPosition(context, 0, 0);
  CTLineDraw(line, context);
  CGContextRestoreGState(context);

  CFRelease(line);
  CFRelease(font);
}

void Canvas::textOutEllipsed(int x, int y, int w, int h, const wchar_t *txt, const Wasabi::FontInfo *fontInfo)
{
  if (!context || !txt)
    return;
  const Wasabi::FontInfo *fi = fontInfo ? fontInfo : &canvasFontInfo;

  CTFontRef font = nullptr;
  CTLineRef line = createCTLine(txt, fi, &font);
  if (!line)
  {
    if (font)
      CFRelease(font);
    return;
  }

  double ascent = 0, descent = 0, leading = 0, width = 0;
  width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

  if (w > 0 && width > w)
  {
    /* cut the string down and add an ellipsis */
    size_t len = wcslen(txt);
    std::wstring cut;
    double avail = w;
    for (size_t i = 0; i < len; i++)
    {
      wchar_t ch = txt[i];
      cut += ch;
      CTFontRef f2 = nullptr;
      CTLineRef l2 = createCTLine(cut.c_str(), fi, &f2);
      double w2 = 0;
      if (l2)
      {
        w2 = CTLineGetTypographicBounds(l2, NULL, NULL, NULL);
        CFRelease(l2);
      }
      if (f2)
        CFRelease(f2);
      if (w2 > avail)
      {
        cut.erase(cut.size() - 1);
        break;
      }
    }
    cut += L"\x2026";
    CFRelease(line);
    line = nullptr;
    CTFontRef dummy = nullptr;
    line = createCTLine(cut.c_str(), fi, &dummy);
    if (dummy)
      CFRelease(dummy);
    if (!line)
    {
      if (font)
        CFRelease(font);
      return;
    }
    width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
  }

  int tx = x;
  if (hasAlignFlag(fi, STDFONT_CENTER))
    tx = x + (int)((w - width) / 2.0);
  else if (hasAlignFlag(fi, STDFONT_RIGHT))
    tx = x + (int)(w - width);

  int ty = y;
  if (h > 0)
    ty = y + (int)((h - (ascent + descent + leading)) / 2.0);

  CGContextSaveGState(context);
  setFillColor(context, fi->color);
  CGContextTranslateCTM(context, tx, ty + ascent);
  CGContextScaleCTM(context, 1.0, -1.0);
  CGContextSetTextPosition(context, 0, 0);
  CTLineDraw(line, context);
  CGContextRestoreGState(context);

  CFRelease(line);
  CFRelease(font);
}

void Canvas::textOutCentered(RECT *r, const wchar_t *txt, const Wasabi::FontInfo *fontInfo)
{
  if (!r)
    return;
  const Wasabi::FontInfo *fi = fontInfo ? fontInfo : &canvasFontInfo;

  CTFontRef font = nullptr;
  CTLineRef line = createCTLine(txt, fi, &font);
  if (!line)
  {
    if (font)
      CFRelease(font);
    return;
  }
  double ascent = 0, descent = 0, leading = 0, width = 0;
  width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
  CFRelease(line);
  CFRelease(font);

  int tx = r->left + (int)(((r->right - r->left) - width) / 2.0);
  int ty = r->top + (int)(((r->bottom - r->top) - (ascent + descent + leading)) / 2.0);
  textOut(tx, ty, txt, fi);
}

int Canvas::getTextWidth(const wchar_t *text, const Wasabi::FontInfo *fontInfo)
{
  int w = 0, h = 0;
  getTextExtent(text, &w, &h, fontInfo);
  return w;
}

int Canvas::getTextHeight(const wchar_t *text, const Wasabi::FontInfo *fontInfo)
{
  int w = 0, h = 0;
  getTextExtent(text, &w, &h, fontInfo);
  return h;
}

void Canvas::getTextExtent(const wchar_t *text, int *w, int *h, const Wasabi::FontInfo *fontInfo)
{
  if (w) *w = 0;
  if (h) *h = 0;
  if (!text)
    return;
  const Wasabi::FontInfo *fi = fontInfo ? fontInfo : &canvasFontInfo;

  CTFontRef font = nullptr;
  CTLineRef line = createCTLine(text, fi, &font);
  if (!line)
  {
    if (font)
      CFRelease(font);
    return;
  }
  double ascent = 0, descent = 0, leading = 0, width = 0;
  width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
  if (w) *w = (int)ceil(width);
  if (h) *h = (int)ceil(ascent + descent + leading);
  CFRelease(line);
  CFRelease(font);
}

void Canvas::drawSysObject(const RECT *r, int sysobj, int alpha)
{
  /*
    The Carbon HITheme drawing API is gone, so the system buttons are
    approximated with plain CoreGraphics drawing.
  */
  if (!context || !r)
    return;

  using namespace DrawSysObj;
  bool pushed = (sysobj == BUTTON_PUSHED || sysobj == OSBUTTON_PUSHED);
  bool disabled = (sysobj == BUTTON_DISABLED || sysobj == OSBUTTON_DISABLED);
  bool isButton = (sysobj == BUTTON || sysobj == BUTTON_PUSHED || sysobj == BUTTON_DISABLED ||
                   sysobj == OSBUTTON || sysobj == OSBUTTON_PUSHED || sysobj == OSBUTTON_DISABLED);

  CGContextSaveGState(context);
  CGContextSetAlpha(context, alpha / 255.0);

  if (isButton)
  {
    CGRect rect = CGRectFromRECT(r);
    CGFloat radius = rect.size.height / 2.0;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRoundedRect(path, NULL, rect, radius, radius);
    CGContextBeginPath(context);
    CGContextAddPath(context, path);
    CGPathRelease(path);
    if (disabled)
      CGContextSetRGBFillColor(context, 0.75, 0.75, 0.75, 1.0);
    else if (pushed)
      CGContextSetRGBFillColor(context, 0.55, 0.55, 0.60, 1.0);
    else
      CGContextSetRGBFillColor(context, 0.80, 0.80, 0.85, 1.0);
    CGContextFillPath(context);

    CGMutablePathRef strokePath = CGPathCreateMutable();
    CGPathAddRoundedRect(strokePath, NULL, rect, radius, radius);
    CGContextBeginPath(context);
    CGContextAddPath(context, strokePath);
    CGPathRelease(strokePath);
    CGContextSetRGBStrokeColor(context, 0.35, 0.35, 0.40, 1.0);
    CGContextSetLineWidth(context, 1.0);
    CGContextStrokePath(context);
  }
  else
  {
    /* the window buttons (close/minimize/maximize) have no equivalent */
  }

  CGContextRestoreGState(context);
}


#define CBCLASS Canvas
START_DISPATCH;
CB(GETHDC, getHDC);
CB(GETROOTWND, getRootWnd);
CB(GETBITS, getBits);
VCB(GETOFFSETS, getOffsets);
CB(ISFIXEDCOORDS, isFixedCoords);
CB(GETDIM, getDim);
CB(GETCLIPBOX, getClipBox);
CB(GETTEXTFONT, getTextFont);
CB(GETTEXTSIZE, getTextSize);
CB(GETTEXTBOLD, getTextBold);
CB(GETTEXTOPAQUE, getTextOpaque);
CB(GETTEXTALIGN, getTextAlign);
CB(GETTEXTCOLOR, getTextColor);
CB(GETTEXTBKCOLOR, getTextBkColor);
CB(GETTEXTAA, getTextAntialias);
CB(GETTEXTUNDERLINE, getTextUnderline);
CB(GETTEXTITALIC, getTextItalic);
END_DISPATCH;
#undef CBCLASS

BaseCloneCanvas::BaseCloneCanvas(ifc_canvas *cloner)
{
  if (cloner != nullptr)
    clone(cloner);
}

int BaseCloneCanvas::clone(ifc_canvas *cloner)
{
  ASSERTPR(context == nullptr, "can't clone twice");
  context = (CGContextRef)cloner->getHDC();
  if (context)
    CGContextRetain(context);
  return (context != nullptr);
}

BaseCloneCanvas::~BaseCloneCanvas()
{
  if (context)
    CGContextRelease(context);
  context = nullptr;
}
