#ifndef NULLSOFT_WASABI_OSX_PAINTCANVAS_H
#define NULLSOFT_WASABI_OSX_PAINTCANVAS_H

#include <tataki/export.h>
#include <tataki/canvas/canvas.h>

class BaseWnd;

/*
  Paints into an NSWindow.

  The Carbon implementation used HIWindowRef and the QuickDraw window port.
  On modern macOS the paint context comes from the NSWindow's content view,
  so beginPaint() takes the window handle (OSWINDOWHANDLE, an NSWindow *).

  Note: the BaseWnd flavoured beginPaint() of the Win32 backend is not
  available here, because the Wasabi api layer (api/wnd/basewnd.h) does not
  compile on macOS yet.
*/
class TATAKIAPI PaintCanvas : public Canvas
{
public:
  PaintCanvas();
  virtual ~PaintCanvas();
  bool beginPaint(OSWINDOWHANDLE wnd);
  /*
    The Wasabi api layer flavoured entry point.  It is implemented by the
    api layer (see api/wnd/platform/osx/PaintCanvasBaseWnd.cpp) because it
    needs the BaseWnd class, which lives one level up.
  */
  bool beginPaint(BaseWnd *wnd);
protected:
  OSWINDOWHANDLE macWindow; // NSWindow *
  void *nsContext;          // NSGraphicsContext *
};

class TATAKIAPI PaintBltCanvas : public PaintCanvas
{
public:
  bool beginPaintNC(OSWINDOWHANDLE wnd)
  {
    return beginPaint(wnd);
  }
};

class TATAKIAPI TextInfoCanvas : public Canvas
{
public:
  TextInfoCanvas(BaseWnd *baseWnd);
  virtual ~TextInfoCanvas();
};
#endif
