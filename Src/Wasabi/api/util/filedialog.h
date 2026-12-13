/*
  The windows of the system that choose a file or a folder.

  The old ways of asking the system for them have been taken away, so
  the windows of the system that are there now are used.
*/

#ifndef NULLSOFT_WINAMP_FILEDIALOG_H
#define NULLSOFT_WINAMP_FILEDIALOG_H

#include <windows.h>

#include <string>
#include <vector>

/*
  The window of the system that chooses a folder.

  The owner is the window that asks for it, the title is the text at
  the top of it and the folder is the one that is chosen when the window
  opens.  The place of the folder that is chosen goes into the path,
  which has the size of pathSize.

  The recurse is the box of the "recurse into the subdirectories": when
  it is given, the box is put in the window of the system and the state
  of it comes back in it.
*/
bool BrowseForFolder(HWND owner, const wchar_t *title, const wchar_t *folder,
                     wchar_t *path, size_t pathSize, int *recurse = nullptr);

/*
  The window of the system that chooses the files that are opened.

  The filter is the list of the kinds of the files in the way the system
  has it: the name of a kind, a null, the pattern of it, a null, and so
  on, with a null at the end of it.

  The files that are chosen go into the list of them, with the whole
  place of each one of them.  The place of the first one of them goes
  into the path as well.
*/
bool OpenFiles(HWND owner, const wchar_t *title, const wchar_t *folder,
               const wchar_t *fileName, const wchar_t *filter, bool allowMultiple,
               wchar_t *path, size_t pathSize, std::vector<std::wstring> *files);

/*
  The window of the system that chooses the file that is written to.

  The extension is the one that the file has when the name of it does not
  have one, and the filter is the list of the kinds of the files in the
  way the system has it.  The typeIndex is the kind of the files that is
  the one that is chosen when the window opens.
*/
bool SaveFile(HWND owner, const wchar_t *title, const wchar_t *folder,
              const wchar_t *fileName, const wchar_t *extension, const wchar_t *filter,
              wchar_t *path, size_t pathSize, int typeIndex = 0);

/*
  The files are taken away with the way of the system that has taken the
  old one away.  The system asks whether they are to be put in the bin
  of the trash or to be taken away for good.
*/
bool DeleteFiles(HWND owner, const std::vector<std::wstring> &files, bool toRecycleBin);

#endif
