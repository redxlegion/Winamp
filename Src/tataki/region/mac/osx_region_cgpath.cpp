/*
  macOS region implementation, CoreGraphics edition.

  Replaces the Carbon HIShapeRef/HIShapeCreateMutable based implementation
  (formerly osx_region_hishape.cpp).  See region.h for the design notes.
*/

#include <tataki/region/region.h>
#include <tataki/bitmap/bitmap.h>

#include <algorithm>
#include <vector>

namespace {

typedef std::vector<RECT> RectList;

/* a half open interval [lo, hi) */
struct Interval
{
  int lo, hi;
};

inline bool rectIsEmpty(const RECT &r)
{
  return (r.right <= r.left) || (r.bottom <= r.top);
}

inline void mergeIntervals(std::vector<Interval> &v)
{
  std::vector<Interval> tmp;
  tmp.reserve(v.size());
  for (size_t i = 0; i < v.size(); i++)
    if (v[i].hi > v[i].lo)
      tmp.push_back(v[i]);
  if (tmp.empty())
  {
    v.clear();
    return;
  }
  std::sort(tmp.begin(), tmp.end(), [](const Interval &a, const Interval &b) {
    return (a.lo != b.lo) ? (a.lo < b.lo) : (a.hi < b.hi);
  });
  std::vector<Interval> out;
  out.push_back(tmp[0]);
  for (size_t i = 1; i < tmp.size(); i++)
  {
    Interval &last = out.back();
    if (tmp[i].lo <= last.hi)
    {
      if (tmp[i].hi > last.hi)
        last.hi = tmp[i].hi;
    }
    else
      out.push_back(tmp[i]);
  }
  v.swap(out);
}

inline void intersectIntervals(const std::vector<Interval> &a, const std::vector<Interval> &b, std::vector<Interval> &out)
{
  out.clear();
  size_t i = 0, j = 0;
  while (i < a.size() && j < b.size())
  {
    int lo = std::max(a[i].lo, b[j].lo);
    int hi = std::min(a[i].hi, b[j].hi);
    if (hi > lo)
    {
      Interval iv;
      iv.lo = lo;
      iv.hi = hi;
      out.push_back(iv);
    }
    if (a[i].hi < b[j].hi)
      i++;
    else
      j++;
  }
}

inline void subtractIntervals(const std::vector<Interval> &a, const std::vector<Interval> &b, std::vector<Interval> &out)
{
  out.clear();
  for (size_t i = 0; i < a.size(); i++)
  {
    int cur = a[i].lo;
    for (size_t k = 0; k < b.size(); k++)
    {
      if (b[k].hi <= cur)
        continue;
      if (b[k].lo >= a[i].hi)
        break;
      if (b[k].lo > cur)
      {
        Interval iv;
        iv.lo = cur;
        iv.hi = std::min(b[k].lo, a[i].hi);
        out.push_back(iv);
      }
      if (b[k].hi > cur)
        cur = b[k].hi;
      if (cur >= a[i].hi)
        break;
    }
    if (cur < a[i].hi)
    {
      Interval iv;
      iv.lo = cur;
      iv.hi = a[i].hi;
      out.push_back(iv);
    }
  }
}

/*
  Coalesce the rectangle list: merge rectangles that touch horizontally
  (same top/bottom) or vertically (same left/right).  This mirrors what the
  Win32 region code does when it stores its rectangles.
*/
void normalizeRects(RectList &v)
{
  for (int pass = 0; pass < 2; pass++)
  {
    // horizontal merge
    std::sort(v.begin(), v.end(), [](const RECT &a, const RECT &b) {
      if (a.top != b.top) return a.top < b.top;
      if (a.bottom != b.bottom) return a.bottom < b.bottom;
      return a.left < b.left;
    });
    RectList tmp;
    tmp.reserve(v.size());
    for (size_t i = 0; i < v.size(); i++)
    {
      const RECT &r = v[i];
      if (!tmp.empty())
      {
        RECT &last = tmp.back();
        if (last.top == r.top && last.bottom == r.bottom && last.right == r.left)
        {
          last.right = r.right;
          continue;
        }
      }
      tmp.push_back(r);
    }
    v.swap(tmp);

    // vertical merge
    std::sort(v.begin(), v.end(), [](const RECT &a, const RECT &b) {
      if (a.left != b.left) return a.left < b.left;
      if (a.right != b.right) return a.right < b.right;
      return a.top < b.top;
    });
    tmp.clear();
    tmp.reserve(v.size());
    for (size_t i = 0; i < v.size(); i++)
    {
      const RECT &r = v[i];
      if (!tmp.empty())
      {
        RECT &last = tmp.back();
        if (last.left == r.left && last.right == r.right && last.bottom == r.top)
        {
          last.bottom = r.bottom;
          continue;
        }
      }
      tmp.push_back(r);
    }
    v.swap(tmp);
  }
}

enum RegionOp
{
  OP_UNION,
  OP_INTERSECT,
  OP_DIFFERENCE
};

/*
  Boolean operation between two rectangle lists.  The lists are decomposed
  along all of their horizontal edges, which makes the operation exact.
*/
RectList booleanOp(const RectList &a, const RectList &b, RegionOp op)
{
  RectList out;
  if (a.empty() && b.empty())
    return out;

  std::vector<int> xs;
  xs.reserve((a.size() + b.size()) * 2);
  for (size_t i = 0; i < a.size(); i++)
  {
    xs.push_back(a[i].left);
    xs.push_back(a[i].right);
  }
  for (size_t i = 0; i < b.size(); i++)
  {
    xs.push_back(b[i].left);
    xs.push_back(b[i].right);
  }
  std::sort(xs.begin(), xs.end());
  xs.erase(std::unique(xs.begin(), xs.end()), xs.end());

  std::vector<Interval> ya, yb, y;
  for (size_t i = 0; i + 1 < xs.size(); i++)
  {
    int x0 = xs[i], x1 = xs[i + 1];
    if (x1 <= x0)
      continue;

    ya.clear();
    yb.clear();
    for (size_t j = 0; j < a.size(); j++)
      if (a[j].left <= x0 && a[j].right >= x1)
      {
        Interval iv;
        iv.lo = a[j].top;
        iv.hi = a[j].bottom;
        ya.push_back(iv);
      }
    for (size_t j = 0; j < b.size(); j++)
      if (b[j].left <= x0 && b[j].right >= x1)
      {
        Interval iv;
        iv.lo = b[j].top;
        iv.hi = b[j].bottom;
        yb.push_back(iv);
      }
    mergeIntervals(ya);
    mergeIntervals(yb);

    switch (op)
    {
      case OP_UNION:
        y = ya;
        y.insert(y.end(), yb.begin(), yb.end());
        mergeIntervals(y);
        break;
      case OP_INTERSECT:
        intersectIntervals(ya, yb, y);
        break;
      case OP_DIFFERENCE:
        subtractIntervals(ya, yb, y);
        break;
    }

    for (size_t j = 0; j < y.size(); j++)
    {
      RECT r;
      r.left = x0;
      r.top = y[j].lo;
      r.right = x1;
      r.bottom = y[j].hi;
      if (!rectIsEmpty(r))
        out.push_back(r);
    }
  }

  normalizeRects(out);
  return out;
}

/*
  Extract the rectangles of a path.  Only axis aligned rectangle subpaths
  can be represented, anything else is ignored.
*/
struct PathCollector
{
  std::vector<CGPoint> points;
  RectList rects;
};

void flushSubpath(PathCollector *c)
{
  if (c->points.size() == 4)
  {
    double minx = c->points[0].x, maxx = c->points[0].x;
    double miny = c->points[0].y, maxy = c->points[0].y;
    for (size_t i = 1; i < c->points.size(); i++)
    {
      minx = std::min(minx, c->points[i].x);
      maxx = std::max(maxx, c->points[i].x);
      miny = std::min(miny, c->points[i].y);
      maxy = std::max(maxy, c->points[i].y);
    }
    // the four points have to be the four corners of the bounding box
    int corners = 0;
    for (size_t i = 0; i < c->points.size(); i++)
    {
      double x = c->points[i].x, y = c->points[i].y;
      bool cx = (x == minx || x == maxx);
      bool cy = (y == miny || y == maxy);
      if (cx && cy)
        corners++;
    }
    if (corners == 4 && maxx > minx && maxy > miny)
    {
      RECT r;
      r.left = (int)lround(minx);
      r.top = (int)lround(miny);
      r.right = (int)lround(maxx);
      r.bottom = (int)lround(maxy);
      if (!rectIsEmpty(r))
        c->rects.push_back(r);
    }
  }
  c->points.clear();
}

void pathElementApplier(void *info, const CGPathElement *element)
{
  PathCollector *c = (PathCollector *)info;
  switch (element->type)
  {
    case kCGPathElementMoveToPoint:
      flushSubpath(c);
      c->points.push_back(element->points[0]);
      break;
    case kCGPathElementAddLineToPoint:
      c->points.push_back(element->points[0]);
      break;
    case kCGPathElementCloseSubpath:
      flushSubpath(c);
      break;
    default:
      // curves and arcs cannot be expressed as rectangles
      flushSubpath(c);
      break;
  }
}

RectList rectsFromPath(CGPathRef path)
{
  RectList out;
  if (!path)
    return out;
  PathCollector c;
  CGPathApply(path, &c, pathElementApplier);
  flushSubpath(&c);
  out.swap(c.rects);
  normalizeRects(out);
  return out;
}

} // namespace

/* the OS handle of a region is only read, so casting away const is safe */
#define GETOSHANDLE(x) (const_cast<api_region *>(x)->getOSHandle())

RegionI::RegionI() : path(0), snapshot(0)
{
}

RegionI::RegionI(const RECT *r) : path(0), snapshot(0)
{
  setRect(r);
}

RegionI::RegionI(int l, int t, int r, int b) : path(0), snapshot(0)
{
  RECT rect;
  rect.left = l;
  rect.top = t;
  rect.right = r;
  rect.bottom = b;
  setRect(&rect);
}

RegionI::RegionI(OSREGIONHANDLE rgn) : path(0), snapshot(0)
{
  setRects(rectsFromPath((CGPathRef)rgn));
}

RegionI::RegionI(const RegionI *copy) : path(0), snapshot(0)
{
  if (copy)
    setRects(copy->rects);
}

RegionI::RegionI(SkinBitmap *bitmap) : path(0), snapshot(0)
{
  RECT r;
  r.left = 0;
  r.top = 0;
  r.right = bitmap ? bitmap->getWidth() : 0;
  r.bottom = bitmap ? bitmap->getHeight() : 0;
  setRect(&r);
}

RegionI::~RegionI()
{
  if (path)
    CGPathRelease(path);
  if (snapshot)
    CGPathRelease(snapshot);
}

void RegionI::setRects(const std::vector<RECT> &newRects)
{
  rects = newRects;
  rebuildPath();
}

void RegionI::rebuildPath()
{
  if (path)
    CGPathRelease(path);
  path = CGPathCreateMutable();
  for (size_t i = 0; i < rects.size(); i++)
  {
    CGRect r = CGRectMake(rects[i].left, rects[i].top,
                           rects[i].right - rects[i].left,
                           rects[i].bottom - rects[i].top);
    CGPathAddRect(path, nullptr, r);
  }
  if (snapshot)
  {
    CGPathRelease(snapshot);
    snapshot = 0;
  }
}

CGPathRef RegionI::pathSnapshot()
{
  if (!path)
    rebuildPath();
  if (!snapshot)
    snapshot = CGPathCreateCopy(path);
  return snapshot;
}

OSREGIONHANDLE RegionI::getOSHandle()
{
  return (OSREGIONHANDLE)pathSnapshot();
}

api_region *RegionI::clone()
{
  return new RegionI(this);
}

void RegionI::disposeClone(api_region *r)
{
  if (r)
    delete static_cast<RegionI *>(r);
}

bool RegionI::ptInRegion(const POINT *pt)
{
  if (!pt)
    return false;
  for (size_t i = 0; i < rects.size(); i++)
  {
    const RECT &r = rects[i];
    if (pt->x >= r.left && pt->x < r.right && pt->y >= r.top && pt->y < r.bottom)
      return true;
  }
  return false;
}

void RegionI::offset(int x, int y)
{
  if (!x && !y)
    return;
  for (size_t i = 0; i < rects.size(); i++)
  {
    rects[i].left += x;
    rects[i].right += x;
    rects[i].top += y;
    rects[i].bottom += y;
  }
  rebuildPath();
}

void RegionI::getBox(RECT *r)
{
  if (!r)
    return;
  if (rects.empty())
  {
    r->left = r->top = r->right = r->bottom = 0;
    return;
  }
  int left = rects[0].left, top = rects[0].top;
  int right = rects[0].right, bottom = rects[0].bottom;
  for (size_t i = 1; i < rects.size(); i++)
  {
    left = std::min(left, rects[i].left);
    top = std::min(top, rects[i].top);
    right = std::max(right, rects[i].right);
    bottom = std::max(bottom, rects[i].bottom);
  }
  r->left = left;
  r->top = top;
  r->right = right;
  r->bottom = bottom;
}

void RegionI::subtractRegion(const api_region *r)
{
  if (!r || rects.empty())
    return;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (other.empty())
    return;
  setRects(booleanOp(rects, other, OP_DIFFERENCE));
}

void RegionI::subtractRect(const RECT *r)
{
  if (!r || rects.empty())
    return;
  RECT one = *r;
  if (rectIsEmpty(one))
    return;
  RectList other;
  other.push_back(one);
  setRects(booleanOp(rects, other, OP_DIFFERENCE));
}

void RegionI::addRect(const RECT *r)
{
  if (!r)
    return;
  RECT one = *r;
  if (rectIsEmpty(one))
    return;
  RectList other;
  other.push_back(one);
  setRects(booleanOp(rects, other, OP_UNION));
}

void RegionI::addRegion(const api_region *r)
{
  if (!r)
    return;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (other.empty())
    return;
  setRects(booleanOp(rects, other, OP_UNION));
}

void RegionI::andRegion(const api_region *r)
{
  if (!r || rects.empty())
  {
    empty();
    return;
  }
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (other.empty())
  {
    empty();
    return;
  }
  setRects(booleanOp(rects, other, OP_INTERSECT));
}

void RegionI::setRect(const RECT *r)
{
  rects.clear();
  if (r && !rectIsEmpty(*r))
  {
    RECT one = *r;
    rects.push_back(one);
  }
  rebuildPath();
}

void RegionI::empty()
{
  rects.clear();
  rebuildPath();
}

int RegionI::isEmpty()
{
  return rects.empty() ? 1 : 0;
}

int RegionI::equals(const api_region *r)
{
  if (!r)
    return 0;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (rects.size() != other.size())
    return 0;
  // compare as sets
  for (size_t i = 0; i < rects.size(); i++)
  {
    bool found = false;
    for (size_t j = 0; j < other.size(); j++)
    {
      if (other[j].left == rects[i].left && other[j].top == rects[i].top &&
          other[j].right == rects[i].right && other[j].bottom == rects[i].bottom)
      {
        found = true;
        break;
      }
    }
    if (!found)
      return 0;
  }
  return 1;
}

int RegionI::enclosed(const api_region *r, api_region *outside)
{
  if (!r)
    return 0;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  RectList rest = booleanOp(rects, other, OP_DIFFERENCE);
  if (outside)
  {
    outside->empty();
    for (size_t i = 0; i < rest.size(); i++)
      outside->addRect(&rest[i]);
  }
  return rest.empty() ? 1 : 0;
}

/*
  Does the region overlap the given rectangle?  The region is kept as a
  list of rectangles, so the test is done on that list.
*/
int RegionI::doesIntersectRect(const RECT *r)
{
  if (!r || rects.empty())
    return 0;
  for (size_t i = 0; i < rects.size(); i++)
  {
    const RECT &a = rects[i];
    if (a.left < r->right && r->left < a.right && a.top < r->bottom &&
        r->top < a.bottom)
      return 1;
  }
  return 0;
}

int RegionI::intersectRgn(const api_region *r, api_region *intersection)
{
  if (!intersection)
    return 0;
  intersection->empty();
  if (!r || rects.empty())
    return 0;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (other.empty())
    return 0;
  RectList isect = booleanOp(rects, other, OP_INTERSECT);
  for (size_t i = 0; i < isect.size(); i++)
    intersection->addRect(&isect[i]);
  return isect.empty() ? 0 : 1;
}

int RegionI::doesIntersectRgn(const api_region *r)
{
  if (!r || rects.empty())
    return 0;
  RectList other = rectsFromPath((CGPathRef)GETOSHANDLE(r));
  if (other.empty())
    return 0;
  return booleanOp(rects, other, OP_INTERSECT).empty() ? 0 : 1;
}

int RegionI::intersectRect(const RECT *r, api_region *intersection)
{
  if (!intersection)
    return 0;
  intersection->empty();
  if (!r || rects.empty() || rectIsEmpty(*r))
    return 0;
  RectList other;
  other.push_back(*r);
  RectList isect = booleanOp(rects, other, OP_INTERSECT);
  for (size_t i = 0; i < isect.size(); i++)
    intersection->addRect(&isect[i]);
  return isect.empty() ? 0 : 1;
}

int RegionI::isRect()
{
  if (rects.empty())
    return 1;
  RECT box;
  getBox(&box);
  if (rects.size() == 1 && rects[0].left == box.left && rects[0].top == box.top &&
      rects[0].right == box.right && rects[0].bottom == box.bottom)
    return 1;
  // the region is a rectangle if it fills its bounding box exactly
  RectList boxList;
  boxList.push_back(box);
  RectList rest = booleanOp(boxList, rects, OP_DIFFERENCE);
  return rest.empty() ? 1 : 0;
}

void RegionI::scale(double sx, double sy, bool round)
{
  double adj = round ? 0.99999 : 0.0;
  int iadj = round ? 1 : 0;
  for (size_t i = 0; i < rects.size(); i++)
  {
    RECT &r = rects[i];
    r.left = (int)((double)r.left * sx - iadj);
    r.top = (int)((double)r.top * sy - iadj);
    r.right = (int)((double)r.right * sx + adj);
    r.bottom = (int)((double)r.bottom * sy + adj);
  }
  RectList keep;
  for (size_t i = 0; i < rects.size(); i++)
    if (!rectIsEmpty(rects[i]))
      keep.push_back(rects[i]);
  setRects(keep);
}

void RegionI::debug(int /*async*/)
{
  // there is no system canvas on macOS, nothing to flash on screen
}

OSREGIONHANDLE RegionI::makeWindowRegion()
{
  // NSWindow has no region property like SetWindowRgn, the caller gets the
  // path of the region instead.  The handle stays owned by the region.
  return getOSHandle();
}

int RegionI::getNumRects()
{
  return (int)rects.size();
}

int RegionI::enumRect(int n, RECT *r)
{
  if (n < 0 || n >= (int)rects.size())
    return 0;
  if (r)
    *r = rects[n];
  return 1;
}


#define CBCLASS RegionI
START_DISPATCH;
CB(REGION_GETOSHANDLE, getOSHandle);
CB(REGION_CLONE, clone);
VCB(REGION_DISPOSECLONE, disposeClone);
CB(REGION_PTINREGION, ptInRegion);
VCB(REGION_OFFSET, offset);
VCB(REGION_GETBOX, getBox);
VCB(REGION_SUBTRACTRGN, subtractRegion);
VCB(REGION_SUBTRACTRECT, subtractRect);
VCB(REGION_ADDRECT, addRect);
VCB(REGION_ADD, addRegion);
VCB(REGION_AND, andRegion);
VCB(REGION_SETRECT, setRect);
VCB(REGION_EMPTY, empty);
CB(REGION_ISEMPTY, isEmpty);
CB(REGION_EQUALS, equals);
CB(REGION_ENCLOSED, enclosed);
CB(REGION_INTERSECTRGN, intersectRgn);
CB(REGION_DOESINTERSECTRGN, doesIntersectRgn);
CB(REGION_INTERSECTRECT, intersectRect);
CB(REGION_ISRECT, isRect);
VCB(REGION_SCALE, scale);
VCB(REGION_DEBUG, debug);
CB(REGION_MAKEWNDREGION, makeWindowRegion);
CB(REGION_GETNUMRECTS, getNumRects);
CB(REGION_ENUMRECT, enumRect);
END_DISPATCH;
#undef CBCLASS

#define CBCLASS RegionServerI
START_DISPATCH;
VCB(REGIONSERVER_ADDREF, addRef);
VCB(REGIONSERVER_DELREF, delRef);
CB(REGIONSERVER_GETREGION, getRegion);
END_DISPATCH;
#undef CBCLASS
