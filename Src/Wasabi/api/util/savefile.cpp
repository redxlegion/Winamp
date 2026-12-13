#include "precomp.h"
//NONPORTABLE

#include <windows.h>
#include <commdlg.h>
#include "savefile.h"
#include "filedialog.h"

#include "../bfc/basewnd.h"

#include "../studio/api.h"
#include "../studio/assert.h"

#include "../bfc/encodedstr.h"
#include "../studio/services/svc_stringconverter.h"

SaveFileWnd::SaveFileWnd(const char *ident) : identifier(ident),
  force_initial_dir(0) {}

void SaveFileWnd::setInitialDir(const char *dir, int force) {
  initial_dir = dir;
  force_initial_dir = force;
}

int SaveFileWnd::getSaveFile(api_window *parent, const char *ext, const char *suggext) {
  /* the windows of the system take wide strings, so the wide way of it is the one that is used */
  return getSaveFileW(parent, ext, suggext);
}

int SaveFileWnd::getSaveFileW(api_window *parent, const char *ext, const char *suggext) {  

  // The ultimate top level retrohack. (sigh).
  // Test to see if the service is available.  If not, return -1.
  // The OSNATIVE codepath will include the proper failure handling.
  StringConverterEnum myServiceEnum(SvcStrCnv::UTF16);  // _ASSUME_ that there is a converter for U16 (we should, but still...)
  svc_stringConverter *myConv = myServiceEnum.getFirst();
  if (myConv != nullptr) {
    myServiceEnum.release(myConv);
  } else {
    return -1;
  }

  char savedir[WA_MAX_PATH];
  Std::getCurDir(savedir, WA_MAX_PATH);

  WCHAR filenamebufW[MAX_PATH] = L"";
  filename = nullptr;

  // convert multi const char* ext to U16 (Ascii7 assumptive)
  int thisz = 0, lastz = 0;
  const char *px;
  WCHAR *pr, *ext16 = static_cast<WCHAR *>(MALLOC(WA_MAX_PATH));
  for (px = ext, pr = ext16; *px | (lastz); px++, pr++) {
    lastz = (thisz)?1:0;
    *pr = (*px) & 0xFF;
    thisz = (*pr)?1:0;
  }
  *pr = *px; // the last 0
  
  EncodedStr suggext16;
  suggext16.convertFromUTF8(SvcStrCnv::UTF16, String(suggext));

  char dir[WA_MAX_PATH]="";
  String tname;
  
  // Figure out the initial directory in UTF8
  const char *initDir8 = nullptr;
  if (identifier != nullptr) {
    tname.printf("Recent directories/SaveFile/%s", identifier.getValue());
    if (force_initial_dir)
      initial_dir.strncpyTo(dir, sizeof(dir));
    else
      WASABI_API_CONFIG->getStringPublic(tname, dir, WA_MAX_PATH, "");
    if (*dir) initDir8 = dir;
  }

  // And then convert it when you're done to UTF16.
  WCHAR *initDir16 = nullptr;
  EncodedStr initDir16enc;
  if (initDir8 != nullptr) {
    int written = initDir16enc.convertFromUTF8(SvcStrCnv::UTF16, String(initDir8));
    if (written > 0) {
       initDir16 = static_cast<WCHAR *>(initDir16enc.getEncodedBuffer());
    } else {
      return -1;
    }
  }

  // the window of the system that chooses the file that is written to
  api->pushModalWnd();
  int ret = SaveFile(parent->gethWnd(), nullptr, initDir16, nullptr,
                     static_cast<WCHAR *>(suggext16.getEncodedBuffer()),
                     ext16, filenamebufW, MAX_PATH) ? 1 : 0;
  api->popModalWnd();

  // Okay, at this point we have the string in UTF16 widechar format.
  // Now we downconvert everything to UTF8 and pass our information to the engine API's
  if (ret) {
    EncodedStr buf16str(SvcStrCnv::UTF16, filenamebufW, (WSTRLEN(filenamebufW)+1)*2, 0/*no delete*/);
    buf16str.convertToUTF8(filename);
  }

  // get the folder of the file & save it off
  if ((identifier != nullptr) && ret) {
    WCHAR *slash = wcsrchr(filenamebufW, L'\\');
    if (slash) {
      char newdir[WA_MAX_PATH] = {0};
      EncodedStr dir16(SvcStrCnv::UTF16, filenamebufW, (int)((slash - filenamebufW) + 1) * 2, 0/*no delete*/);
      dir16.convertToUTF8(newdir);

      WASABI_API_CONFIG->setStringPublic(tname, newdir);
    }
  }

  FREE(ext16);

  // put back old one
  Std::setCurDir(savedir);

  return ret;
}
