/*
  The windows of the system that choose a file or a folder.

  The old ways of asking the system for them have been taken away, so
  the windows of the system that are there now are used:

  - the window of the folder is the one of the system that chooses a
    folder (IFileDialog with FOS_PICKFOLDERS);
  - the window of the files that are opened is the one of the system
    that opens files (IFileOpenDialog);
  - the window of the file that is written to is the one of the system
    that saves files (IFileSaveDialog);
  - the files that are taken away are taken away by the way of the
    system that does it now (IFileOperation).
*/

#include <precomp.h>

#include <string>
#include <vector>

#include <shlobj.h>
#include <shobjidl.h>
#include <strsafe.h>

#include <api/util/filedialog.h>

/*
  The list of the kinds of the files is in the way the system has it:
  the name of a kind, a null, the pattern of it, a null, and so on, with
  a null at the end of it.  The windows of the system want the kinds
  one by one, so the list is counted and then given to them.
*/
static int CountFileTypes(const wchar_t *filter)
{
  int count = 0;

  if (!filter)
    return 0;

  for (const wchar_t *name = filter; *name; )
  {
    const wchar_t *pattern = name + lstrlenW(name) + 1;
    if (!*pattern)
      break;
    count++;
    name = pattern + lstrlenW(pattern) + 1;
  }

  return count;
}

static void SetFileTypes(IFileDialog *dialog, const wchar_t *filter)
{
  int count = CountFileTypes(filter);
  if (!count)
    return;

  std::vector<COMDLG_FILTERSPEC> types(count);
  int at = 0;

  for (const wchar_t *name = filter; *name; )
  {
    const wchar_t *pattern = name + lstrlenW(name) + 1;
    if (!*pattern)
      break;
    types[at].pszName = name;
    types[at].pszSpec = pattern;
    at++;
    name = pattern + lstrlenW(pattern) + 1;
  }

  dialog->SetFileTypes(count, &types[0]);
}

/* the folder that the window of the system opens in */
static void SetFolder(IFileDialog *dialog, const wchar_t *folder)
{
  if (!folder || !*folder)
    return;

  IShellItem *item = nullptr;
  if (SUCCEEDED(SHCreateItemFromParsingName(folder, nullptr, IID_IShellItem, (void **)&item)) && item)
  {
    dialog->SetFolder(item);
    item->Release();
  }
}

/*
  The folder that the window of the system opens in is kept aside, for
  the place that is chosen may be the same one.
*/
static void KeepStartFolder(const wchar_t *folder, wchar_t *start)
{
  start[0] = 0;

  if (folder && *folder)
    StringCchCopyW(start, MAX_PATH, folder);
}

/* the place of the thing that was chosen */
static bool ChosenPath(IFileDialog *dialog, wchar_t *path, size_t pathSize)
{
  IShellItem *item = nullptr;
  if (FAILED(dialog->GetResult(&item)) || !item)
    return false;

  bool got = false;
  LPWSTR name = nullptr;

  if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &name)) && name)
  {
    StringCchCopyW(path, pathSize, name);
    got = path[0] != 0;
    CoTaskMemFree(name);
  }

  item->Release();
  return got;
}

/* ------------------------------------------------------------------ */
/* The box of the "recurse into the subdirectories"                    */
/* ------------------------------------------------------------------ */

/* the state of the box, while the window of the system is open */
static int g_recurse = 1;

/* the number of the box of the "recurse into the subdirectories" */
#define RECURSE_BOX_CHECK 1001

/* the way of the window of the system that was there before it was made over */
static WNDPROC g_pickerProc = nullptr;

/*
  The state of the box comes back when it is clicked, and the window of
  the system is the one that is told of it.
*/
static LRESULT CALLBACK PickerProc(HWND hwnd, UINT uMsg, WPARAM wParam, LPARAM lParam)
{
  if (uMsg == WM_COMMAND && LOWORD(wParam) == RECURSE_BOX_CHECK)
  {
    HWND check = GetDlgItem(hwnd, RECURSE_BOX_CHECK);
    g_recurse = (check && SendMessageW(check, BM_GETCHECK, 0, 0) == BST_CHECKED) ? 1 : 0;
    return 0;
  }

  if (uMsg == WM_NCDESTROY && g_pickerProc)
  {
    SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)g_pickerProc);
    g_pickerProc = nullptr;
  }

  return CallWindowProcW(g_pickerProc, hwnd, uMsg, wParam, lParam);
}

/*
  The window of the system that chooses a folder tells the things that
  happen in it through the events of it.  The box of the "recurse into
  the subdirectories" is put in the window when it opens, the same way
  the client of windows had it in the old window of it.
*/
class FolderEvents : public IFileDialogEvents
{
public:
  FolderEvents(int *recurse) : ref(1), recurse(recurse), boxMade(false) {}

  /* IUnknown */
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **object)
  {
    if (!object)
      return E_POINTER;

    if (iid == IID_IUnknown || iid == IID_IFileDialogEvents)
    {
      *object = this;
      AddRef();
      return S_OK;
    }

    *object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef()
  {
    return (ULONG)InterlockedIncrement(&ref);
  }

  ULONG STDMETHODCALLTYPE Release()
  {
    ULONG count = (ULONG)InterlockedDecrement(&ref);
    if (!count)
      delete this;
    return count;
  }

  /* IFileDialogEvents */
  HRESULT STDMETHODCALLTYPE OnFileOk(IFileDialog *dialog) { return S_OK; }

  HRESULT STDMETHODCALLTYPE OnFolderChanging(IFileDialog *dialog, IShellItem *folder) { return S_OK; }

  HRESULT STDMETHODCALLTYPE OnFolderChange(IFileDialog *dialog)
  {
    MakeRecurseBox();
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE OnSelectionChange(IFileDialog *dialog) { return S_OK; }

  HRESULT STDMETHODCALLTYPE OnShareViolation(IFileDialog *dialog, IShellItem *item,
                                             FDE_SHAREVIOLATION_RESPONSE *response) { return S_OK; }

  HRESULT STDMETHODCALLTYPE OnTypeChange(IFileDialog *dialog) { return S_OK; }

  HRESULT STDMETHODCALLTYPE OnOverwrite(IFileDialog *dialog, IShellItem *item,
                                        FDE_OVERWRITE_RESPONSE *response) { return S_OK; }

private:
  /*
    The box is made in the corner of the window of the system, the same
    way the client of windows made it in the old window of it.
  */
  void MakeRecurseBox()
  {
    if (!recurse || boxMade)
      return;

    HWND picker = GetActiveWindow();
    if (!picker || !IsWindow(picker))
      return;

    RECT client;
    GetClientRect(picker, &client);

    HWND check = CreateWindowExW(0, L"BUTTON", L"Recurse subdirectories",
                                 WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_AUTOCHECKBOX,
                                 4, client.bottom - 26, 120, 12, picker,
                                 (HMENU)RECURSE_BOX_CHECK, nullptr, nullptr);
    if (!check)
      return;

    boxMade = true;

    g_recurse = *recurse ? 1 : 0;
    SendMessageW(check, BM_SETCHECK, g_recurse ? BST_CHECKED : BST_UNCHECKED, 0);

    /* the state of the box comes back when it is clicked */
    g_pickerProc = (WNDPROC)SetWindowLongPtrW(picker, GWLP_WNDPROC, (LONG_PTR)PickerProc);
  }

  LONG ref;
  int *recurse;
  bool boxMade;
};

/* ------------------------------------------------------------------ */
/* The window of the system that chooses a folder                      */
/* ------------------------------------------------------------------ */

bool BrowseForFolder(HWND owner, const wchar_t *title, const wchar_t *folder,
                     wchar_t *path, size_t pathSize, int *recurse)
{
  if (!path || !pathSize)
    return false;

  wchar_t start[MAX_PATH] = {0};
  KeepStartFolder(folder, start);

  path[0] = 0;

  IFileDialog *dialog = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(FileOpenDialog), nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog)
    return false;

  DWORD options = 0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR);

  if (title && *title)
    dialog->SetTitle(title);

  SetFolder(dialog, start);

  FolderEvents *events = nullptr;
  DWORD cookie = 0;
  if (recurse)
  {
    events = new FolderEvents(recurse);
    dialog->Advise((IFileDialogEvents *)events, &cookie);
  }

  hr = dialog->Show(owner);

  bool got = false;
  if (SUCCEEDED(hr))
    got = ChosenPath(dialog, path, pathSize);

  if (events)
  {
    dialog->Unadvise(cookie);
    events->Release();
  }

  dialog->Release();

  /* the state of the box of the "recurse into the subdirectories" */
  if (got && recurse)
    *recurse = g_recurse;

  return got;
}

/* ------------------------------------------------------------------ */
/* The window of the system that opens the files                       */
/* ------------------------------------------------------------------ */

bool OpenFiles(HWND owner, const wchar_t *title, const wchar_t *folder,
               const wchar_t *fileName, const wchar_t *filter, bool allowMultiple,
               wchar_t *path, size_t pathSize, std::vector<std::wstring> *files)
{
  if (!path || !pathSize)
    return false;

  wchar_t start[MAX_PATH] = {0};
  KeepStartFolder(folder, start);

  path[0] = 0;
  if (files)
    files->clear();

  IFileOpenDialog *dialog = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(FileOpenDialog), nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog)
    return false;

  DWORD options = 0;
  dialog->GetOptions(&options);
  options |= FOS_FILEMUSTEXIST | FOS_PATHMUSTEXIST | FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR;
  if (allowMultiple)
    options |= FOS_ALLOWMULTISELECT;
  dialog->SetOptions(options);

  if (title && *title)
    dialog->SetTitle(title);
  if (fileName && *fileName)
    dialog->SetFileName(fileName);

  SetFolder(dialog, start);
  SetFileTypes(dialog, filter);

  hr = dialog->Show(owner);

  bool got = false;
  if (SUCCEEDED(hr))
  {
    IShellItemArray *items = nullptr;
    if (SUCCEEDED(dialog->GetResults(&items)) && items)
    {
      DWORD count = 0;
      items->GetCount(&count);

      IEnumShellItems *each = nullptr;
      if (SUCCEEDED(items->EnumItems(&each)) && each)
      {
        IShellItem *item = nullptr;
        while (each->Next(1, &item, nullptr) == S_OK)
        {
          LPWSTR name = nullptr;
          if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &name)) && name)
          {
            if (files)
              files->push_back(std::wstring(name));
            if (!got)
              StringCchCopyW(path, pathSize, name);
            got = true;
            CoTaskMemFree(name);
          }
          item->Release();
        }
        each->Release();
      }
      items->Release();
    }
  }

  dialog->Release();
  return got;
}

/* ------------------------------------------------------------------ */
/* The window of the system that saves a file                          */
/* ------------------------------------------------------------------ */

bool SaveFile(HWND owner, const wchar_t *title, const wchar_t *folder,
              const wchar_t *fileName, const wchar_t *extension, const wchar_t *filter,
              wchar_t *path, size_t pathSize, int typeIndex)
{
  if (!path || !pathSize)
    return false;

  wchar_t start[MAX_PATH] = {0};
  KeepStartFolder(folder, start);

  path[0] = 0;

  IFileSaveDialog *dialog = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(FileSaveDialog), nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog)
    return false;

  DWORD options = 0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options | FOS_PATHMUSTEXIST | FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR | FOS_OVERWRITEPROMPT);

  if (title && *title)
    dialog->SetTitle(title);
  if (fileName && *fileName)
    dialog->SetFileName(fileName);
  if (extension && *extension)
    dialog->SetDefaultExtension(extension);
  if (typeIndex > 0)
    dialog->SetFileTypeIndex((DWORD)typeIndex);

  SetFolder(dialog, start);
  SetFileTypes(dialog, filter);

  hr = dialog->Show(owner);

  bool got = false;
  if (SUCCEEDED(hr))
    got = ChosenPath(dialog, path, pathSize);

  dialog->Release();
  return got;
}

/* ------------------------------------------------------------------ */
/* The files that are taken away                                       */
/* ------------------------------------------------------------------ */

bool DeleteFiles(HWND owner, const std::vector<std::wstring> &files, bool toRecycleBin)
{
  if (files.empty())
    return false;

  IFileOperation *operation = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(FileOperation), nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&operation));
  if (FAILED(hr) || !operation)
    return false;

  operation->SetOwnerWindow(owner);

  if (toRecycleBin)
    operation->SetOperationFlags(FOFX_RECYCLEONDELETE);

  bool done = true;
  for (size_t at = 0; at < files.size(); at++)
  {
    if (files[at].empty())
      continue;

    IShellItem *item = nullptr;
    if (FAILED(SHCreateItemFromParsingName(files[at].c_str(), nullptr, IID_IShellItem, (void **)&item)) || !item)
    {
      done = false;
      continue;
    }

    if (FAILED(operation->DeleteItem(item, nullptr)))
      done = false;

    item->Release();
  }

  if (done)
  {
    operation->PerformOperations();

    /* the user may have said that the files are not to be taken away */
    BOOL aborted = FALSE;
    if (SUCCEEDED(operation->GetAnyOperationsAborted(&aborted)) && aborted)
      done = false;
  }

  operation->Release();
  return done;
}
