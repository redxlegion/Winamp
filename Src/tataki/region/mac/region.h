#ifndef __REGION_H
#define __REGION_H

#include <tataki/export.h>
#include <bfc/platform/platform.h>
#include <CoreGraphics/CoreGraphics.h>
#include <tataki/region/api_region.h>

#include <vector>

class SkinBitmap;

/*
  macOS region implementation.

  The Carbon version of this class was built on HIMutableShapeRef.  Carbon is
  gone, so the region is now expressed with CoreGraphics paths:

    - the region geometry is kept as a list of non-overlapping rectangles,
      which is exactly the shape of the data a Win32 HRGN holds and what
      getNumRects()/enumRect() expose;
    - a CGMutablePathRef is derived from that list and handed out (as an
      immutable CGPathRef) through getOSHandle(), which is what the canvas
      backend clips/fills with.

  CGPath itself has no boolean operations, so the region algebra (union,
  intersection, difference) is done on the rectangle list and the path is
  rebuilt afterwards.  This keeps the observable behaviour identical to the
  Win32 backend.
*/
class TATAKIAPI RegionI : public api_region
{
public:
  RegionI();
  RegionI(const RECT *r);
  RegionI(int l, int t, int r, int b);
  RegionI(OSREGIONHANDLE rgn);
  RegionI(const RegionI *copy);
  RegionI(SkinBitmap *bitmap);
  virtual ~RegionI();

  // api_region
  OSREGIONHANDLE getOSHandle();
  api_region *clone();
  void disposeClone(api_region *r);
  bool ptInRegion(const POINT *pt);
  void offset(int x, int y);
  void getBox(RECT *r);
  void subtractRegion(const api_region *r);
  void subtractRect(const RECT *r);
  void addRect(const RECT *r);
  void addRegion(const api_region *r);
  void andRegion(const api_region *r);
  void setRect(const RECT *r);
  void empty();
  int isEmpty();
  int equals(const api_region *r);
  int enclosed(const api_region *r, api_region *outside = nullptr);
  int intersectRgn(const api_region *r, api_region *intersection);
  int doesIntersectRect(const RECT *r);
  int doesIntersectRgn(const api_region *r);
  int intersectRect(const RECT *r, api_region *intersection);
  int isRect();
  void scale(double sx, double sy, bool round = 0);
  void debug(int async = 0);
  OSREGIONHANDLE makeWindowRegion();

  // this is how you can enumerate the subrects that compose to make up the
  // entire region
  int getNumRects();
  int enumRect(int n, RECT *r);

private:
  void setRects(const std::vector<RECT> &rects);
  void rebuildPath();
  CGPathRef pathSnapshot();

  std::vector<RECT> rects;   // authoritative geometry, non-overlapping
  CGMutablePathRef path;     // derived from rects
  CGPathRef snapshot;        // immutable copy handed out by getOSHandle()

protected:
  RECVS_DISPATCH;
};


// reference counting for shared (skin) regions
class RegionServer : public Dispatchable {

protected:
  RegionServer() {}
  virtual ~RegionServer() {}

public:

  void addRef(void *client);
  void delRef(void *client);
  api_region *getRegion();

  enum {
    REGIONSERVER_ADDREF = 500,
    REGIONSERVER_DELREF = 550,
    REGIONSERVER_GETREGION = 600,
  };
};

inline void RegionServer::addRef(void *client) {
  _voidcall(REGIONSERVER_ADDREF, (api_region *)nullptr, client);
}

inline void RegionServer::delRef(void *client) {
  _voidcall(REGIONSERVER_DELREF, client);
}

inline api_region * RegionServer::getRegion() {
  return _call(REGIONSERVER_GETREGION, (api_region *)nullptr);
}

class TATAKIAPI RegionServerI : public RegionServer {
public :

  RegionServerI() { numrefs = 0; }
  virtual ~RegionServerI() {}

  virtual void addRef(void *client) { numrefs++; }
  virtual void delRef(void *client) { numrefs--; }
  virtual api_region *getRegion()=0;

  virtual int getNumRefs() { return numrefs; }

protected:

  RECVS_DISPATCH;

private:

  int numrefs;
};
#endif

