/*
  The Wasabi api layer flavour of PaintCanvas::beginPaint().

  The canvas implementation itself lives in the tataki library; this file
  only adds the overload that takes a BaseWnd, because BaseWnd belongs to
  the api layer and the tataki library must not depend on it.
*/

#include <api/wnd/basewnd.h>
#include <api/wnd/PaintCanvas.h>

bool PaintCanvas::beginPaint(BaseWnd *wnd)
{
	if (!wnd) return false;
	return beginPaint(wnd->getOsWindowHandle());
}
