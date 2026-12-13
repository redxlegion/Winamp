#include "api.h"
#include "CoverDirectory.h"
#include <api/service/svcs/svc_imgload.h>
#include <api/service/waservicefactory.h>
#include <bfc/file/readdir.h>
#include <bfc/string/PathString.h>
#include <bfc/string/utf8.h>
#include <stdlib.h>
#include <stdio.h>
#include <wctype.h>

/*
  The Win32 path and file helpers of this plugin are replaced by the
  portable ones of the base library: PathString joins the paths, ReadDir
  enumerates the directory and the file contents are read through fopen()
  with a transcoded path.
*/

static void CleanNameForPath(wchar_t *name)
{
	while (name && *name)
	{
		switch(*name)
		{
		case L'?':
		case L'*':
		case  L'|':
			*name = L'_';
			break;
		case '/':
		case L'\\':
		case L':':
			*name  = L'-';
			break;
		case L'\"': 
			*name  = L'\'';
			break;
		case L'<':
			*name  = L'(';
			break;
		case L'>': *name = L')';
			break;
		}
		name++;			
	}	
}

/* the extension of a file name, without the dot */
static const wchar_t *GetExtension(const wchar_t *filename)
{
	const wchar_t *dot = NULL;
	for (const wchar_t *p = filename; *p; p++)
	{
		if (*p == L'.')
			dot = p;
	}
	return dot;
}

/* This is just hardcoded for now - Search the albumart in a cover library dir */
static bool BuildCoverFilename(const wchar_t *filename, const wchar_t *type, wchar_t path[MAX_PATH], wchar_t mask[MAX_PATH])
{
	// TODO: use tagz for this.
	wchar_t artistname[MAX_PATH]=L"", albumname[MAX_PATH]=L"";
	// benski> we're abusing short-circuit evaluation in a big way here :)
  if (((AGAVE_API_METADATA->GetExtendedFileInfo(filename, L"albumartist", artistname, MAX_PATH) && artistname[0]) 
		 || (AGAVE_API_METADATA->GetExtendedFileInfo(filename, L"artist", artistname, MAX_PATH) && artistname[0]))
		 && AGAVE_API_METADATA->GetExtendedFileInfo(filename, L"album", albumname, MAX_PATH) && albumname[0])
	{
		CleanNameForPath(artistname);
		CleanNameForPath(albumname);
		swprintf(mask, MAX_PATH, L"%s - %s.*", artistname, albumname);
		PathString combined(WASABI_API_APP->path_getUserSettingsPath(), L"Cover Library");
		wcsncpy(path, combined.getPath(), MAX_PATH);
		path[MAX_PATH-1] = 0;
		return true;
	}
	return false;
}

static svc_imageLoader *FindImageLoader(const wchar_t *filespec, waServiceFactory **factory)
{
	FOURCC imgload = svc_imageLoader::getServiceType();
	int n = WASABI_API_SVC->service_getNumServices(imgload);
	for (int i=0; i<n; i++)
	{
		waServiceFactory *sf = WASABI_API_SVC->service_enumService(imgload,i);
		if (sf)
		{	
			svc_imageLoader * l = (svc_imageLoader*)sf->getInterface();
			if (l)
			{
				if (l->isMine(filespec))
				{
					*factory = sf;
					return l;
				}
				sf->releaseInterface(l);
			}
		}
	}
	return NULL;
}

static bool ImageExists(const wchar_t *path, const wchar_t *mask)
{
	ReadDir dir(path, mask);
	while (dir.next())
	{
		wchar_t fn[MAX_PATH];
		PathString combined(path, dir.getFilename());
		wcsncpy(fn, combined.getPath(), MAX_PATH);
		fn[MAX_PATH-1] = 0;

		waServiceFactory *factory=0;
		svc_imageLoader *loader = FindImageLoader(fn, &factory);
		if (loader)
		{
			factory->releaseInterface(loader);
			return true;
		}
	}
	return false;
}

static bool LoadFile(const wchar_t *filename, void **bits, size_t *len)
{
	*len=0;
	char *utf8filename = WCHAR_to_UTF8(filename);
	FILE * f = utf8filename ? fopen(utf8filename, "rb") : NULL;
	if (utf8filename)
		free(utf8filename);
	if (!f)
		return false;
	fseek(f,0,2);
	*len = ftell(f);
	if (!*len)
	{
		fclose(f);
		return false;
	}
	fseek(f,0,0);
	void * data = WASABI_API_MEMMGR->sysMalloc(*len);
	fread(data,*len,1,f);
	fclose(f);
	*bits = data;
	return true;
}

static bool LoadImageData(const wchar_t *path, const wchar_t *mask, void **bits, size_t *len, wchar_t **mimeType)
{
	ReadDir dir(path, mask);
	while (dir.next())
	{
		wchar_t fn[MAX_PATH];
		PathString combined(path, dir.getFilename());
		wcsncpy(fn, combined.getPath(), MAX_PATH);
		fn[MAX_PATH-1] = 0;

		waServiceFactory *factory=0;
		svc_imageLoader *loader = FindImageLoader(fn, &factory);
		if (loader)
		{
			factory->releaseInterface(loader);
			if (LoadFile(fn, bits, len))
			{
				const wchar_t *ext = GetExtension(fn);
				if (*ext)
				{
					ext++;
					size_t extlen = wcslen(ext);
					*mimeType = (wchar_t *)WASABI_API_MEMMGR->sysMalloc((extlen + 1) * sizeof(wchar_t));
					wcsncpy(*mimeType, ext, extlen);
					(*mimeType)[extlen] = 0;
					for (wchar_t *p = *mimeType; *p; p++)
						*p = (wchar_t)towlower(*p);
				}
				else
				{
					*mimeType=0;
				}

				return true;
			}
		}
	}
	return false;
}

static bool DeleteImage(const wchar_t *path, const wchar_t *mask)
{
	ReadDir dir(path, mask);
	while (dir.next())
	{
		wchar_t fn[MAX_PATH];
		PathString combined(path, dir.getFilename());
		wcsncpy(fn, combined.getPath(), MAX_PATH);
		fn[MAX_PATH-1] = 0;

		waServiceFactory *factory=0;
		svc_imageLoader *loader = FindImageLoader(fn, &factory);
		if (loader)
		{
			char *utf8filename = WCHAR_to_UTF8(fn);
			if (utf8filename)
			{
				remove(utf8filename);
				free(utf8filename);
			}
			factory->releaseInterface(loader);
		}			
	}
	return false;
}

bool CoverDirectory::IsMine(const wchar_t *filename)
{
	//wchar_t path[MAX_PATH], mask[MAX_PATH];
	//if (BuildCoverFilename(filename, path, mask) && ImageExists(path, mask))
		return true;
	//else
//		return false;
}

int CoverDirectory::ProviderType()
{
	return ALBUMARTPROVIDER_TYPE_DATABASE;
}

// implementation note: use WASABI_API_MEMMGR to alloc bits and mimetype, so that the recipient can free through that
int CoverDirectory::GetAlbumArtData(const wchar_t *filename, const wchar_t *type, void **bits, size_t *len, wchar_t **mimeType)
{
	wchar_t path[MAX_PATH], mask[MAX_PATH];
	if (BuildCoverFilename(filename, type, path, mask))
	{
		if (LoadImageData(path, mask, bits, len, mimeType))
		{
			return ALBUMARTPROVIDER_SUCCESS;
		}
	}
	return ALBUMARTPROVIDER_FAILURE;
}

int CoverDirectory::SetAlbumArtData(const wchar_t *filename, const wchar_t *type, void *bits, size_t len, const wchar_t *mimeType)
{
  // TODO:
	return ALBUMARTPROVIDER_FAILURE;
}

int CoverDirectory::DeleteAlbumArt(const wchar_t *filename, const wchar_t *type)
{
	wchar_t path[MAX_PATH], mask[MAX_PATH];
	if (BuildCoverFilename(filename, type, path, mask))
	{
		DeleteImage(path, mask);
		return ALBUMARTPROVIDER_SUCCESS;	
	}
	return ALBUMARTPROVIDER_FAILURE;
}

#define CBCLASS CoverDirectory
START_DISPATCH;
CB(SVC_ALBUMARTPROVIDER_PROVIDERTYPE, ProviderType);
CB(SVC_ALBUMARTPROVIDER_GETALBUMARTDATA, GetAlbumArtData);
CB(SVC_ALBUMARTPROVIDER_ISMINE, IsMine);
CB(SVC_ALBUMARTPROVIDER_SETALBUMARTDATA, SetAlbumArtData);
CB(SVC_ALBUMARTPROVIDER_DELETEALBUMART, DeleteAlbumArt);
END_DISPATCH;
#undef CBCLASS

static CoverDirectory &albumArtProvider() { static CoverDirectory instance; return instance; }

// {725084AC-DBAD-4f7b-98FA-478AE20B9517}
static const GUID coverDirectoryGUID = 
{ 0x725084ac, 0xdbad, 0x4f7b, { 0x98, 0xfa, 0x47, 0x8a, 0xe2, 0xb, 0x95, 0x17 } };


#define CBCLASS AlbumArtFactory
START_DISPATCH;
CB(WASERVICEFACTORY_GETSERVICETYPE, GetServiceType)
CB(WASERVICEFACTORY_GETSERVICENAME, GetServiceName)
CB(WASERVICEFACTORY_GETGUID, GetGUID)
CB(WASERVICEFACTORY_GETINTERFACE, GetInterface)
CB(WASERVICEFACTORY_SUPPORTNONLOCKINGGETINTERFACE, SupportNonLockingInterface)
CB(WASERVICEFACTORY_RELEASEINTERFACE, ReleaseInterface)
CB(WASERVICEFACTORY_GETTESTSTRING, GetTestString)
CB(WASERVICEFACTORY_SERVICENOTIFY, ServiceNotify)
END_DISPATCH;
#undef CBCLASS

FOURCC AlbumArtFactory::GetServiceType()
{
	return svc_albumArtProvider::SERVICETYPE;
}

const char *AlbumArtFactory::GetServiceName()
{
	return "Cover Directory";
}

GUID AlbumArtFactory::GetGUID()
{
	return coverDirectoryGUID;
}

void *AlbumArtFactory::GetInterface(int global_lock)
{
	return &albumArtProvider();
}

int AlbumArtFactory::SupportNonLockingInterface()
{
	return 1;
}

int AlbumArtFactory::ReleaseInterface(void *ifc)
{
	//WASABI_API_SVC->service_unlock(ifc);
	return 1;
}

const char *AlbumArtFactory::GetTestString()
{
	return 0;
}

int AlbumArtFactory::ServiceNotify(int msg, int param1, int param2)
{
	return 1;
}
