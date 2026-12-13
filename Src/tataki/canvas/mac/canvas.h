#ifndef NULLSOFT_WASABI_CANVAS_H
#define NULLSOFT_WASABI_CANVAS_H

#include <tataki/export.h>
#include <tataki/canvas/ifc_canvas.h>
#include <vector>
#include <bfc/platform/platform.h>
#include <CoreGraphics/CoreGraphics.h>

class BaseWnd;
class api_region;

/*
  macOS canvas, CoreGraphics edition.

  Coordinate system
  -----------------
  Winamp (and therefore the whole rest of the tree) works in a top left
  origin coordinate system where y grows downwards.  CoreGraphics user
  space has its origin in the bottom left corner with y growing upwards.
  To keep the observable behaviour of this canvas identical to the Win32
  backend, a canvas expects its CGContext to be set up in top left origin
  coordinates - use setupTopLeftOrigin() to do that, or create the context
  with an already flipped CTM.
*/
class TATAKIAPI Canvas : public ifc_canvas
{
public:
  Canvas();
  Canvas(CGContextRef _context);
  virtual ~Canvas();

  // ifc_canvas
  HDC getHDC();
  ifc_window *getRootWnd();
  void *getBits();
  void getOffsets(int *x, int *y);
  bool isFixedCoords();
  bool getDim(int *w, int *h, int *p);
  int getClipBox(RECT *r);
  const wchar_t *getTextFont();
  int getTextSize();
  int getTextBold();
  int getTextAntialias();
  int getTextOpaque();
  int getTextUnderline();
  int getTextItalic();
  int getTextAlign();
  ARGB32 getTextColor();
  ARGB32 getTextBkColor();

  // graphics commands
  void fillRect(const RECT *r, ARGB32 color);
  void fillRectAlpha(const RECT *r, ARGB32 color, int alpha);
  void fillRgn(api_region *r, ARGB32 color);
  void setBaseWnd(BaseWnd *_wnd) { wnd = _wnd; }
  virtual BaseWnd *getBaseWnd() { return wnd; }
  void selectClipRgn(api_region *r);

  virtual void blit(int srcx, int srcy, Canvas *dest, int dstx, int dsty, int dstw, int dsth);
  virtual void stretchblit(int srcx, int srcy, int srcw, int srch, Canvas *dest, int dstx, int dsty, int dstw, int dsth);
  void blitAlpha(ifc_canvas *canvas, int x, int y, int alpha = 255);
  void blitToRect(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);
  void stretchToRect(ifc_canvas *canvas, RECT *r);
  void stretchToRectAlpha(ifc_canvas *canvas, RECT *r, int alpha = 255);
  void stretchToRectAlpha(ifc_canvas *canvas, RECT *src, RECT *dst, int alpha = 255);

  // pen and path commands
  void drawRect(const RECT *r, int solid, COLORREF color, int alpha = 255);
  void pushPen(COLORREF color);
  void pushPen(int style, int width, COLORREF color);
  void popPen();
  void moveTo(int x, int y);
  void lineTo(int x, int y);

  // returns 0 if there is no clipping region
  int getClipRgn(api_region *r);

  // text commands
  void textOut(int x, int y, const wchar_t *txt, const Wasabi::FontInfo *fontInfo);
  void textOut(int x, int y, int w, int h, const wchar_t *txt, const Wasabi::FontInfo *fontInfo);
  void textOutEllipsed(int x, int y, int w, int h, const wchar_t *txt, const Wasabi::FontInfo *fontInfo);
  void textOutCentered(RECT *r, const wchar_t *txt, const Wasabi::FontInfo *fontInfo);

  int getTextWidth(const wchar_t *text, const Wasabi::FontInfo *fontInfo);
  int getTextHeight(const wchar_t *text, const Wasabi::FontInfo *fontInfo);
  int getTextHeight(const Wasabi::FontInfo *fontInfo)
  {
    return getTextHeight(L"M", fontInfo);
  }
  void getTextExtent(const wchar_t *text, int *w, int *h, const Wasabi::FontInfo *fontInfo);

  void drawSysObject(const RECT *r, int sysobj, int alpha = 255);

  // the scale between the system font size and the pixels we draw
  double getSystemFontScale() { return 1.0; }

  // helpers
  /*
    Puts a context into the top left origin coordinate system this canvas
    expects (see the class comment).
  */
  static void setupTopLeftOrigin(CGContextRef context, int height);

protected:
  RECVS_DISPATCH;

  /*
    The pen state.  CoreGraphics has no pen stack, so the state is kept
    here and the strokes are drawn with it.
  */
  struct PenState
  {
    int style;
    int width;
    COLORREF color;
  };
  std::vector<PenState> penStack;
  PenState curPen;
  bool havePen;
  int curX, curY;
  bool haveCurPos;

  api_region *clipRegion; // the region set by selectClipRgn(), if any

  CGContextRef context;
  BaseWnd *wnd; // the window this canvas paints into, if any
  Wasabi::FontInfo canvasFontInfo; // our defaults
  const Wasabi::FontInfo *userFontInfo; // set by the caller, usually nullptr
};

/*
  A canvas that addresses the client area of a window.

  The Win32 backend gets a device context for the window with GetDC(); on
  macOS the equivalent is to lock focus on the window's content view, which
  hands out a graphics context that is connected to the window's backing
  store.
*/
class TATAKIAPI WndCanvas : public Canvas
{
public:
  WndCanvas();
  WndCanvas(BaseWnd *basewnd);
  virtual ~WndCanvas();

  // address client area
  int attachToClient(BaseWnd *basewnd);

private:
  OSWINDOWHANDLE hWnd;
};

/*
  A canvas that draws into a device context that was handed to us.  On
  macOS the device context is a CoreGraphics context.
*/
class TATAKIAPI DCCanvas : public Canvas
{
public:
  DCCanvas(CGContextRef context, BaseWnd *wnd) : Canvas(context)
  {
    setBaseWnd(wnd);
  }
};

class TATAKIAPI BaseCloneCanvas : public Canvas
{
public:
  BaseCloneCanvas(ifc_canvas *cloner = nullptr);
  virtual ~BaseCloneCanvas();

  int clone(ifc_canvas *cloner);
};

namespace DrawSysObj {
  enum {
    BUTTON, BUTTON_PUSHED, BUTTON_DISABLED,
    OSBUTTON, OSBUTTON_PUSHED, OSBUTTON_DISABLED,
    OSBUTTON_CLOSE, OSBUTTON_CLOSE_PUSHED, OSBUTTON_CLOSE_DISABLED,
    OSBUTTON_MINIMIZE, OSBUTTON_MINIMIZE_PUSHED, OSBUTTON_MINIMIZE_DISABLED,
    OSBUTTON_MAXIMIZE, OSBUTTON_MAXIMIZE_PUSHED, OSBUTTON_MAXIMIZE_DISABLED,
  };
};

#endif
