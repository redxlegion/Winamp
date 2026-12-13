#include "precomp.h"
#include <api.h>
#include "imgldrapi.h"
#include <api/imgldr/imgldr.h>

#include <api/skin/skinelem.h>
imgldr_api *imgLoaderApi = nullptr;

ARGB32 *ImgLdrApi::imgldr_makeBmp(const wchar_t *filename, int *has_alpha, int *w, int *h)
{
  if (filename == nullptr) 
	{
    DebugString("illegal param : filename == nullptr");
    return nullptr;
  }
  return imageLoader::makeBmp(filename, nullptr, has_alpha, w, h, nullptr, TRUE, nullptr);
}

#ifdef _WIN32
ARGB32 *ImgLdrApi::imgldr_makeBmp2(HINSTANCE hInst, int id, int *has_alpha, int *w, int *h, const wchar_t *colorgroup) 
{
  return imageLoader::makeBmp(hInst, id, has_alpha,w,h, colorgroup);
}
#endif

void ImgLdrApi::imgldr_releaseBmp(ARGB32 *bmpbits)
{
  if (bmpbits == nullptr) {
    DebugString("illegal param : bmpbits == nullptr");
    return;
  }
  imageLoader::release(bmpbits);
}

#ifdef WASABI_COMPILE_SKIN

ARGB32 *ImgLdrApi::imgldr_requestSkinBitmap(const wchar_t *file, int *has_alpha, int *x, int *y, int *subw, int *subh, int *w, int *h, int cached) 
{
  if (file == nullptr) 
	{
    DebugString("illegal param : file == nullptr");
    return nullptr;
  }
  return imageLoader::requestSkinBitmap(file, has_alpha, x, y, subw, subh, w, h, cached);
}

void ImgLdrApi::imgldr_releaseSkinBitmap(ARGB32 *bmpbits) 
{
  if (bmpbits == nullptr) 
	{
    DebugString("illegal param : bmpbits == nullptr");
    return;
  }
  imageLoader::releaseSkinBitmap(bmpbits);
}

RegionServer *ImgLdrApi::imgldr_requestSkinRegion(const wchar_t *id) 
{
  if (id == nullptr) 
	{
    DebugString("illegal param : id == nullptr");
    return nullptr;
  }
  return WASABI_API_PALETTE->requestSkinRegion(id);
}

void ImgLdrApi::imgldr_cacheSkinRegion(const wchar_t *id, api_region *r) 
{
  if (id == nullptr) 
	{
    DebugString("illegal param : id == nullptr");
  }
  if (r == nullptr) 
	{
    DebugString("illegal param : region == nullptr");
  }
  WASABI_API_PALETTE->cacheSkinRegion(id, r);
}

#endif

