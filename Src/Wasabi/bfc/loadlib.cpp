#include "precomp_wasabi_bfc.h"

#include "loadlib.h"

#if !defined(WIN32) && !defined(LINUX) && !defined(__APPLE__)
#error port me
#endif

#ifdef WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#include <string.h>
#include <sys/stat.h>
#endif

Library::Library(const wchar_t *filename) : NamedW(filename)
{
	lib = NULL;
}

Library::~Library()
{
	unload();
}

#ifdef WIN32

int Library::load(const wchar_t *newname)
{
	if (lib != NULL && newname == NULL)
		return 1;
	unload();
	if (newname != NULL)
		setName(newname);

	const wchar_t *n = getName();
	ASSERT(n != NULL);
	__try {
	    lib = LoadLibraryW(n);
	} __except(EXCEPTION_EXECUTE_HANDLER)
	{
		// stupid DLL
		lib = NULL;
		OutputDebugString(L"exception while loading dll");
		OutputDebugStringW(newname);
		OutputDebugString(L"\n");
	}
	if (lib == NULL) return 0;
	return 1;
}

void Library::unload()
{
	if (lib != NULL)
		FreeLibrary(lib);
	lib = NULL;
}

void *Library::getProcAddress(const char *procname)
{
	ASSERT(procname != NULL);
	return GetProcAddress(lib, procname);
}

#else /* POSIX */

#ifdef __APPLE__
#define WASABI_PLATFORM_LIB_EXT ".dylib"
#else
#define WASABI_PLATFORM_LIB_EXT ".so"
#endif

/*
  Converts a wide library path into the UTF-8 path that dlopen() expects.

  macOS wchar_t is UTF-32 and Linux wchar_t is UTF-32 as well, so the
  conversion has to go through the filesystem representation rather than
  just reinterpreting the bytes.
*/
static char *wasabi_libpath_to_utf8(const wchar_t *name)
{
	size_t len = wcslen(name);
	// worst case: every UTF-32 unit expands to 4 UTF-8 bytes
	size_t bufsize = len * 4 + 1;
	char *out = (char *)malloc(bufsize);
	if (!out) return NULL;

#ifdef __APPLE__
	CFStringRef cfstr = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)name,
	                                            len * sizeof(wchar_t), kCFStringEncodingUTF32, false);
	if (cfstr)
	{
		CFIndex maxlen = CFStringGetMaximumSizeForEncoding(CFStringGetLength(cfstr), kCFStringEncodingUTF8) + 1;
		char *tmp = (char *)malloc(maxlen);
		if (tmp && CFStringGetCString(cfstr, tmp, maxlen, kCFStringEncodingUTF8))
		{
			strlcpy(out, tmp, bufsize);
			free(tmp);
			CFRelease(cfstr);
			return out;
		}
		free(tmp);
		CFRelease(cfstr);
	}
	// fall through to the plain conversion below
#endif

	// simple UTF-32 -> UTF-8 conversion, used when the CFString path is
	// unavailable (Linux) or fails
	size_t o = 0;
	for (size_t i = 0; i < len; i++)
	{
		uint32_t c = (uint32_t)name[i];
		if (c < 0x80)
			out[o++] = (char)c;
		else if (c < 0x800)
		{
			out[o++] = (char)(0xC0 | (c >> 6));
			out[o++] = (char)(0x80 | (c & 0x3F));
		}
		else if (c < 0x10000)
		{
			out[o++] = (char)(0xE0 | (c >> 12));
			out[o++] = (char)(0x80 | ((c >> 6) & 0x3F));
			out[o++] = (char)(0x80 | (c & 0x3F));
		}
		else
		{
			out[o++] = (char)(0xF0 | (c >> 18));
			out[o++] = (char)(0x80 | ((c >> 12) & 0x3F));
			out[o++] = (char)(0x80 | ((c >> 6) & 0x3F));
			out[o++] = (char)(0x80 | (c & 0x3F));
		}
	}
	out[o] = 0;
	return out;
}

int Library::load(const wchar_t *newname)
{
	if (lib != NULL && newname == NULL)
		return 1;
	unload();
	if (newname != NULL)
		setName(newname);

	const wchar_t *n = getName();
	ASSERT(n != NULL);

	// Not using string to try to not use common/wasabi in Studio.exe
	char *conv = wasabi_libpath_to_utf8(n);
	if (!conv) return 0;

	// Windows-style ".dll" names are translated to the platform extension.
	size_t len = strlen(conv);
	const char *dot = strrchr(conv, '.');
	const char *slash = strrchr(conv, '/');
	const size_t extLength = strlen(WASABI_PLATFORM_LIB_EXT);
	if (dot && (!slash || dot > slash) && strlen(dot) == 4 && !strcasecmp(dot, ".dll"))
	{
		// the extension of the platform can be longer than the one of windows
		size_t head = len - 4;
		char *name = (char *)malloc(head + extLength + 1);
		if (!name)
		{
			free(conv);
			return 0;
		}
		memcpy(name, conv, head);
		memcpy(name + head, WASABI_PLATFORM_LIB_EXT, extLength + 1);
		free(conv);
		conv = name;
	}
	else if (!dot || (slash && dot < slash))
	{
		// no extension at all: append the platform default
		char *name = (char *)malloc(len + extLength + 1);
		if (!name)
		{
			free(conv);
			return 0;
		}
		memcpy(name, conv, len); // NOLINT(bugprone-not-null-terminated-result) the extension is put after it
		memcpy(name + len, WASABI_PLATFORM_LIB_EXT, extLength + 1);
		free(conv);
		conv = name;
	}

	lib = dlopen(conv, RTLD_LAZY);

	free(conv);
	if (lib == NULL) return 0;
	return 1;
}

void Library::unload()
{
	if (lib != NULL)
		dlclose(lib);
	lib = NULL;
}

void *Library::getProcAddress(const char *procname)
{
	ASSERT(procname != NULL);
	return dlsym(lib, procname);
}

#endif /* POSIX */
