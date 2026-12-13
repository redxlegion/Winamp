#include "precomp_wasabi_bfc.h"

#include "std_file.h"
#include <bfc/file/readdir.h>
#include <bfc/platform/strcmp.h>
#include <bfc/string/utf8.h>

#ifdef WIN32
#include <shellapi.h>	// for ShellExecute
#endif

#ifndef _WIN32
#include <unistd.h>
#include <sys/stat.h>
#endif

#define TMPNAME_PREFIX L"WTF"

#ifndef _NOSTUDIO
#include <bfc/parse/pathparse.h>

#undef fopen
#undef fclose
#undef fseek
#undef ftell
#undef fread
#undef fwrite
#undef fgets
#undef fprintf
#undef unlink
#undef access

#ifdef WASABI_COMPILE_FILEREADER
static PtrList<void> fileReaders;

OSFILETYPE FileReaderOpen(const wchar_t *filename, OSFNCSTR mode)
{
	OSFILETYPE ret = NULL;

	const wchar_t *rFilename = filename;
	wchar_t str[WA_MAX_PATH] = L"";

	if (wcsstr(filename, L".."))
	{
		PathParserW pp(filename);
		for (int i = 0;i < pp.getNumStrings();i++)
		{
			if (!wcscmp(pp.enumString(i), L".."))
			{
				PathParserW pp2(str);
				if (pp2.getNumStrings() <= 0)
					return NULL;
				ASSERTPR(pp2.getNumStrings() > 0, "we don't handle this right, and I'm not sure how to fix it because I'm not sure what the code should do with a leading .. --BU");
				int l = (int)wcslen(pp2.enumString(pp2.getNumStrings() - 1));
				str[wcslen(str) - l - 1] = 0;
				continue;
			}
			if (!wcscmp(pp.enumString(i), L"."))
				continue;
			wcscat(str, pp.enumString(i));
			wcscat(str, L"/");
		}
		str[wcslen(str) - 1] = 0;
		rFilename = str;
	}

	if (WASABI_API_FILE && (ret = (OSFILETYPE )WASABI_API_FILE->fileOpen(rFilename, mode)))
	{
		fileReaders.addItem((void *)ret);
		return ret;
	}
	return 0;
}
#endif

#ifdef _WIN32

static DWORD mode_to_access(const wchar_t *mode)
{
	DWORD access_flags=0;
	if (mode)
	{
		if (mode[0]=='r')
			access_flags|=GENERIC_READ;

		if (mode[0]=='w' || mode[0] == 'a')
		{
			access_flags|=GENERIC_WRITE;
			if (mode[1] == '+')
				access_flags|=GENERIC_READ;
		}
	}
	return access_flags;
}

static DWORD mode_to_create(const wchar_t *mode)
{
	if (mode[0]=='r')
return OPEN_EXISTING;
	if (mode[0] == 'w')
		return CREATE_ALWAYS;
		if (mode[0] == 'a')
			return OPEN_ALWAYS;

		return OPEN_ALWAYS;
}

#endif

OSFILETYPE WFOPEN(const wchar_t *filename, OSFNCSTR mode, bool useFileReaders)
{
	if (!filename || !*filename)
		return OPEN_FAILED;

	if (!mode)
		mode = WF_WRITE_BINARY;

	OSFILETYPE ret = OPEN_FAILED;

	if (!WCSNICMP(filename, L"file:", 5))
		filename += 5;

#ifdef _WIN32
	ret = CreateFileW(filename, mode_to_access(mode), FILE_SHARE_READ, 0, mode_to_create(mode), FILE_FLAG_SEQUENTIAL_SCAN, 0);
	if (ret != OPEN_FAILED && mode[0]=='a')
	{
		/*
		  The file is put at its end.  The old way of moving the place
		  of a file has been taken away, for it cannot go past the two
		  gigabytes of it.
		*/
		LARGE_INTEGER end;
		end.QuadPart = 0;
		SetFilePointerEx(ret, end, NULL, FILE_END);
	}
#else
	// the file system expects UTF-8 paths and mode strings on macOS
	char *utf8name = WCHAR_to_UTF8(filename);
	char *utf8mode = WCHAR_to_UTF8(mode);
	if (utf8name && utf8mode)
	{
		ret = fopen(utf8name, utf8mode);
	}
	free(utf8name);
	free(utf8mode);
#endif

	if (ret != OPEN_FAILED)
		return ret;

	// File not found... try to open it with the file readers
	// but before that, resolve ".." in path so zip can find it
#ifdef WASABI_COMPILE_FILEREADER
	if (useFileReaders)
	{
		if (ret = FileReaderOpen(filename, mode))
			return ret;
		else
			return OPEN_FAILED;
	}
#endif
	// File still not found ...

	return OPEN_FAILED;
}

int FCLOSE(OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
	{
		fileReaders.removeItem((void *)stream);
		WASABI_API_FILE->fileClose((void *)stream);
		return 0;
	}
#endif
#ifdef _WIN32
	return !CloseHandle(stream);
#else
	return fclose(stream);
#endif
}

#ifdef _WIN32

static __int64 Seek64(HANDLE hf, __int64 distance, DWORD MoveMethod)
{
	LARGE_INTEGER li;
	LARGE_INTEGER place;

	li.QuadPart = distance;

	/*
	  The place of a file is moved with the new way of it, for the old
	  one has been taken away and cannot go past the two gigabytes.
	*/
	if (!SetFilePointerEx(hf, li, &place, MoveMethod))
		return -1;

	return place.QuadPart;
}

#endif

int FSEEK(OSFILETYPE stream, long offset, int origin)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
		return WASABI_API_FILE->fileSeek(offset, origin, (void *)stream);
#endif
#ifdef _WIN32
	return (int)Seek64(stream, offset, origin);
#else
	return fseek(stream, offset, origin);
#endif
}

uint64_t FTELL(OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
		return WASABI_API_FILE->fileTell((void *)stream);
#endif
#ifdef _WIN32
	return Seek64(stream, 0, FILE_CURRENT);
#else
	return (uint64_t)ftello(stream);
#endif
}

size_t FREAD(void *buffer, size_t size, size_t count, OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
		return WASABI_API_FILE->fileRead(buffer, size*count, (void *)stream);
#endif
#ifdef _WIN32
	DWORD bytesRead=0;
	ReadFile(stream, buffer, (DWORD)(size*count), &bytesRead, NULL);
	return bytesRead;
#else
	return fread(buffer, size, count, stream);
#endif
}

size_t FWRITE(const void *buffer, size_t size, size_t count, OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
		return WASABI_API_FILE->fileWrite(buffer, (int)(size*count), (void *)stream);
#endif
#ifdef _WIN32
	DWORD bytesWritten=0;
	WriteFile(stream, buffer, (DWORD)(size*count), &bytesWritten, NULL);
	return bytesWritten;
#else
	return fwrite(buffer, size, count, stream);
#endif
}

uint64_t FGETSIZE(OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
		return WASABI_API_FILE->fileGetFileSize((void *)stream);
#endif
#ifdef _WIN32
	LARGE_INTEGER position;
	position.QuadPart=0;

	/*
	  The size of a file is asked with the new way of it, for the old
	  one has been taken away and cannot tell of more than the four
	  gigabytes of it.
	*/
	if (!GetFileSizeEx(stream, &position))
		return INVALID_FILE_SIZE;

	return position.QuadPart;
#else
	struct stat st;
	if (fstat(fileno(stream), &st) != 0) return 0;
	return (uint64_t)st.st_size;
#endif
}
/*
char *FGETS(char *string, int n, OSFILETYPE stream)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
	{
		char c;
		char *p = string;
		for (int i = 0;i < (n - 1);i++)
		{
			if (!WASABI_API_FILE->fileRead(&c, 1, stream))
			{
				if (!i) return NULL;
				break;
			}
			if (c == 0x0d) continue;
			if (c == 0x0a) break;
			*p++ = c;
		}
		*p = 0;
		return string;
	}
#endif
	return fgets(string, n, stream);
}
*/
/*
int FPRINTF(OSFILETYPE stream, const char *format , ...)
{
	int ret;
	va_list args;
	va_start (args, format);
#ifdef WASABI_COMPILE_FILEREADER
	if (fileReaders.searchItem((void *)stream) != -1)
	{
		String p;
		ret = p.vsprintf(format, args);
		FWRITE(p.v(), p.len(), 1, stream);
	}
	else
#endif
		ret = vfprintf(stream, format, args); //real stdio
	va_end (args);
	return ret;
}*/

OSFNCSTR TMPNAM2(OSFNSTR str, int val)
{
#ifdef WIN32
	wchar_t tempPath[MAX_PATH-14] = {0};
	static wchar_t tempName[MAX_PATH];
	GetTempPathW(MAX_PATH-14, tempPath);
	GetTempFileNameW(tempPath, TMPNAME_PREFIX, val, tempName);

	if (str)
	{
		wcsncpy(str, tempName, MAX_PATH);
		return str;
	}
	else
	{
		return tempName;
	}
#else
	// the caller supplies a buffer holding a path; mkstemp() wants a narrow
	// template that ends in "XXXXXX"
	static wchar_t fallback[WA_MAX_PATH] = L"/tmp/wtf";
	if (!str) str = fallback;

	/* the name of the file of the system is made out of the name of it and of the letters of it */
	wchar_t wtemplate[WA_MAX_PATH];
	wcsncpy(wtemplate, str, WA_MAX_PATH - 7);
	wtemplate[WA_MAX_PATH - 7] = 0;
	wcscat(wtemplate, L"XXXXXX");

	char *template_utf8 = WCHAR_to_UTF8(wtemplate);
	if (!template_utf8) return str;

	int fd = mkstemp(template_utf8);
	if (fd >= 0) close(fd);

	// copy the generated name back into the caller's buffer
	wchar_t *generated = UTF8_to_WCHAR(template_utf8);
	free(template_utf8);
	if (generated)
	{
		wcsncpy(str, generated, WA_MAX_PATH - 1);
		str[WA_MAX_PATH - 1] = 0;
		free(generated);
	}
	return str;
#endif
}

OSFNCSTR TMPNAM(OSFNSTR string)
{
	return TMPNAM2(string, 0);
}

int UNLINK(const wchar_t *filename)
{
#ifdef WASABI_COMPILE_FILEREADER
	return FDELETE(filename);
#elif defined(_WIN32)
	return _wunlink(filename);
#else
	char *utf8name = WCHAR_to_UTF8(filename);
	if (!utf8name) return 0;
	int ret = unlink(utf8name);
	free(utf8name);
	return ret == 0;
#endif
}

int ACCESS(const char *filename, int mode)
{
#ifdef WIN32
	return _access(filename, mode);
#else
	return access(filename, mode); // this has been undefed at the top of this file
#endif
}

int FEXISTS(const char *filename)
{
	if (!filename) return 0;
	return ACCESS(filename, 0) == 0 ? 1 : 0;
}

int WACCESS(OSFNCSTR filename, int mode)
{
#ifdef WIN32
	return _waccess(filename, mode);
#else
	char *utf8name = WCHAR_to_UTF8(filename);
	if (!utf8name) return 0;
	int ret = access(utf8name, mode); // this has been undefed at the top of this file
	free(utf8name);
	return ret;
#endif
}

int FDELETE(const wchar_t *filename, int permanently)
{
#ifdef WASABI_COMPILE_FILEREADER
	if (permanently)
		return WASABI_API_FILE->fileRemove(filename);
	else
		return WASABI_API_FILE->fileRemoveUndoable(filename);
#else
	return UNLINK(filename);
#endif
}

int MOVEFILE(const wchar_t * filename, const wchar_t *destfilename)
{
#ifdef WASABI_COMPILE_FILEREADER
	return WASABI_API_FILE->fileMove(filename, destfilename);
#elif defined(_WIN32)
	return MoveFileW(filename, destfilename);
#else
	char *utf8src = WCHAR_to_UTF8(filename);
	char *utf8dst = WCHAR_to_UTF8(destfilename);
	if (!utf8src || !utf8dst)
	{
		free(utf8src);
		free(utf8dst);
		return 0;
	}
	int ret = rename(utf8src, utf8dst);
	free(utf8src);
	free(utf8dst);
	return ret;
#endif
}

#ifdef WIN32
#include <shlobj.h>
#include <shellapi.h>

static HRESULT ResolveShortCut(LPCWSTR pszShortcutFile, LPWSTR pszPath, int maxbuf)
{
	HRESULT hres;
	IShellLinkW* psl;
	wchar_t szGotPath[MAX_PATH] = {0};
	WIN32_FIND_DATAW wfd;

	*pszPath = 0;   // assume failure

	hres = CoCreateInstance(CLSID_ShellLink, NULL, CLSCTX_INPROC_SERVER,
	                        IID_IShellLinkW, (void **) & psl);
	if (SUCCEEDED(hres))
	{
		IPersistFile* ppf;

		hres = psl->QueryInterface(IID_IPersistFile, (void **) & ppf); // OLE 2!  Yay! --YO
		if (SUCCEEDED(hres))
		{
			hres = ppf->Load(pszShortcutFile, STGM_READ);
			if (SUCCEEDED(hres))
			{
				hres = psl->Resolve(HWND_DESKTOP, SLR_ANY_MATCH);
				if (SUCCEEDED(hres))
				{
					wcsncpy(szGotPath, pszShortcutFile, MAX_PATH);
					hres = psl->GetPath(szGotPath, MAX_PATH, (WIN32_FIND_DATAW *) & wfd,
					                    SLGP_SHORTPATH );
					wcsncpy(pszPath, szGotPath, maxbuf);
					if (maxbuf) pszPath[maxbuf] = 0;
				}
			}
			ppf->Release();
		}
		psl->Release();
	}
	return SUCCEEDED(hres);
}
#endif

// ommitting a maxbuf param was just asking for trouble...
int StdFile::resolveShortcut(OSFNCSTR filename, OSFNSTR destfilename, int maxbuf)
{
#ifdef WIN32
	return ResolveShortCut(filename, destfilename, maxbuf);
#else
	char *utf8name = WCHAR_to_UTF8(filename);
	if (!utf8name) return 0;
	char target[WA_MAX_PATH];
	/* the target of the link is not longer than the buffer of it */
	size_t limit = maxbuf > 0 ? (size_t)maxbuf - 1 : 0;
	if (limit > WA_MAX_PATH - 1)
		limit = WA_MAX_PATH - 1;
	int ret = readlink(utf8name, target, limit);
	free(utf8name);
	if (ret < 0) return ret;
	size_t at = (size_t)ret;
	if (at > WA_MAX_PATH - 1) at = WA_MAX_PATH - 1;
	target[at] = 0;
	wchar_t *wide = UTF8_to_WCHAR(target);
	if (!wide) return 0;
	wcsncpy(destfilename, wide, maxbuf > 0 ? (size_t)maxbuf - 1 : 0);
	if (maxbuf > 0) destfilename[maxbuf - 1] = 0;
	free(wide);
	return ret;
#endif
}

#endif // ndef _NOSTUDIO
