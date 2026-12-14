# The default skin in the skin browser — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The skin browser lists the skin built into the app bundle as a “Default” row, and choosing it switches the player back to it and keeps it across restarts.

**Architecture:** The skin library (`Src/Winamp/skin/skin_files.*`) learns a third kind of skin — the built-in one — and builds the browser’s list: the default row first, then the skins of the directory. The preferences ask the skin window for the built-in path and use that list unchanged. The app keeps “no skin” in the settings when the built-in skin is in use, which is what the player already means by an empty setting.

**Tech Stack:** C++ and Objective-C++ (macOS), CMake + Ninja, ctest.

**Spec:** `docs/superpowers/specs/2026-12-14-default-skin-in-the-browser-design.md`

## Global Constraints

- The row is named exactly `Default` and is always the first row of the list, not sorted among the skins of the directory.
- The built-in skin in the settings is written as **nothing** (an empty value), never as a path inside the app bundle.
- The table code in `Src/macapp/preferences.mm` does not change: the data source keeps reading the `skins` vector.
- The names of the skins, of the directories and of the archives stay as they are.
- Comments are in the voice of the tree: plain sentences, two spaces after a full stop, the code in `backticks`.
- The build is `ninja -C build`; the tests are `ctest --test-dir build`.
- Commits are made with the harness’s selective commit tooling (`commit` namespace of the eval tool), never with `git add`/`git commit`, and with `only()` on the paths of the task, so that the other changes in the working tree stay out of the commit.

## Review Focus

1. The app is moved after the default skin was chosen → the settings must not name a path inside the bundle. Pinned by Task 1’s test *“the skin that is built into the player is kept in the settings”* and checked at run time in Task 2.
2. The skins directory is empty or does not exist → the list still shows the “Default” row. Pinned by Task 1’s test *“the list holds the skin that is built into the player even when there is no skin at all”*.
3. The default skin is already the skin in use → choosing “Default” again must not reload the skin. The guard in `chooseSkin` compares the skin in use with the row’s directory, so the two inputs are pinned by Task 1’s test *“the skin that is built into the player does not have the directory of it”* (the row carries the built-in path) and by *“the skin that is built into the player is kept in the settings”* (the built-in path is the skin in use).
4. The player starts with an empty `skin` setting → the built-in skin is used (the existing behaviour at `Src/macapp/main.mm:352-356`). Checked at run time in Task 2.
5. The skins of a directory and the archives of the skins are still listed exactly as before. Pinned by the existing assertions of `tests/skin_list_test.cpp`, which Task 1 keeps, and by Task 1’s test *“the skins of the directory come after it”*.

---

### Task 1: The skin library knows the skin built into the player

**Files:**
- Modify: `Src/Winamp/skin/skin_files.h`
- Modify: `Src/Winamp/skin/skin_files.cpp`
- Test: `tests/skin_list_test.cpp`

**Interfaces:**
- Consumes: `std::vector<SkinInfo> SkinList(const wchar_t *directory)` (existing), `struct SkinInfo` (existing).
- Produces:
  - `enum SkinType { SKIN_TYPE_DIRECTORY, SKIN_TYPE_ARCHIVE, SKIN_TYPE_DEFAULT };` — `SKIN_TYPE_DEFAULT` is added last, so the value of the two existing kinds does not change.
  - `SkinInfo SkinDefault(const wchar_t *builtinDirectory);`
  - `std::vector<SkinInfo> SkinListWithDefault(const wchar_t *directory, const wchar_t *builtinDirectory);`
  - `std::wstring SkinForSettings(const wchar_t *skinDirectory, const wchar_t *builtinDirectory);`

- [ ] **Step 1: Write the failing test**

In `tests/skin_list_test.cpp`, after the existing checks of the list (the block that ends with the check of `SkinArchive::IsArchive(text)`), add:

```cpp
  /* the skin that is built into the player is the first of the list */
  {
    std::wstring builtin = WideFromUtf8(place);

    std::vector<SkinInfo> withDefault = SkinListWithDefault(wide.c_str(), builtin.c_str());

    if (withDefault.empty() || withDefault[0].type != SKIN_TYPE_DEFAULT)
    {
      printf("FAIL: the skin that is built into the player is not the first of the list\n");
      return 1;
    }

    if (withDefault[0].name != "Default")
    {
      printf("FAIL: the skin that is built into the player has not the name of it\n");
      return 1;
    }

    if (withDefault[0].directory != builtin)
    {
      printf("FAIL: the skin that is built into the player does not have the directory of it\n");
      return 1;
    }

    /* the skins of the directory come after it */
    if (withDefault.size() != skins.size() + 1)
    {
      printf("FAIL: the list of the skins does not hold the skins of the directory\n");
      return 1;
    }

    for (size_t i = 0; i < skins.size(); i++)
    {
      if (withDefault[i + 1].name != skins[i].name)
      {
        printf("FAIL: the skins of the directory are not in the list after the skin that is built into the player\n");
        return 1;
      }
    }
  }

  /* the list holds the skin that is built into the player even when there is no skin at all */
  {
    std::vector<SkinInfo> empty = SkinListWithDefault(L"/there/is/no/such/place", L"/the/skin/of/the/player");

    if (empty.size() != 1 || empty[0].type != SKIN_TYPE_DEFAULT)
    {
      printf("FAIL: the list does not hold the skin that is built into the player\n");
      return 1;
    }
  }

  /* the skin that is built into the player is kept in the settings as nothing */
  if (!SkinForSettings(L"/skins/Base", L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: the skin of the user is not kept in the settings\n");
    return 1;
  }

  if (!SkinForSettings(L"/the/skin/of/the/player", L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: the skin that is built into the player is kept in the settings\n");
    return 1;
  }

  if (!SkinForSettings(nullptr, L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: there is no skin to keep in the settings\n");
    return 1;
  }
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `ninja -C build && ctest --test-dir build -R skin_list --output-on-failure`

Expected: the build fails — `SkinListWithDefault`, `SkinDefault`, `SkinForSettings` and `SKIN_TYPE_DEFAULT` are not declared.

- [ ] **Step 3: Implement the library**

In `Src/Winamp/skin/skin_files.h`, add `SKIN_TYPE_DEFAULT` to the end of `enum SkinType` (so the two existing values keep their numbers), and declare the three functions with the exact signatures of the Interfaces block above, each with a comment in the voice of the tree:

- `SkinDefault` — the row of the skin that is built into the player: `name` = `Default`, `type` = `SKIN_TYPE_DEFAULT`, `directory` = `builtinDirectory` (or empty when it is null), `file` left empty.
- `SkinListWithDefault` — `SkinDefault(builtinDirectory)` first, then the entries of `SkinList(directory)` in the order that function gives them.
- `SkinForSettings` — the path of the skin that is kept in the settings: empty when `skinDirectory` is null or empty, and empty when it is the same path as `builtinDirectory` (the skin built into the player is kept as nothing, for the player comes up with it when the settings name no skin, and so it comes up with it even when the app is moved); otherwise the path of `skinDirectory`.

In `Src/Winamp/skin/skin_files.cpp`, implement the three. `SkinForSettings` compares the two paths with `wcscmp` — add `#include <wchar.h>` to the file if it is not there.

- [ ] **Step 4: Run the test to verify it passes**

Run: `ninja -C build && ctest --test-dir build -R skin_list --output-on-failure`

Expected: `skin_list` passes and prints `ok: the browser of the skins shows the skins of the directory`.

- [ ] **Step 5: Commit**

Commit the paths `Src/Winamp/skin/skin_files.h`, `Src/Winamp/skin/skin_files.cpp`, `tests/skin_list_test.cpp` with the message `the skin that is built into the player is in the list of the skins`.

---

### Task 2: The browser shows the row, and the settings keep it

**Files:**
- Modify: `Src/Winamp/skin/skin_window.h`
- Modify: `Src/macapp/preferences.mm`
- Modify: `Src/macapp/main.mm`
- Modify: `PORTING.md`

**Interfaces:**
- Consumes: `std::vector<SkinInfo> SkinListWithDefault(const wchar_t *directory, const wchar_t *builtinDirectory)` and `std::wstring SkinForSettings(const wchar_t *skinDirectory, const wchar_t *builtinDirectory)` from Task 1.
- Produces: `const wchar_t *SkinWindow::getBuiltinDirectory() const` — the directory of the skin that is built into the player (the `builtinDirectory` the window was made with).

- [ ] **Step 1: Give the skin window a way to tell the built-in skin**

In `Src/Winamp/skin/skin_window.h`, next to `getSkinDirectory()`, add:

```cpp
  /* the directory of the skin that is built into the player */
  const wchar_t *getBuiltinDirectory() const { return builtinDirectory; }
```

- [ ] **Step 2: Build the list of the browser with the default skin first**

In `Src/macapp/preferences.mm`, in `readSkins`, replace

```objc
  skins = SkinList(wide.c_str());
```

with the built-in skin asked of the player and the list built with it:

```objc
  /* the skin that is built into the player is the first of the list */
  std::wstring builtin;
  if (skinPlayer)
  {
    const wchar_t *directory = skinPlayer->getBuiltinDirectory();
    if (directory)
      builtin = directory;
  }

  skins = SkinListWithDefault(wide.c_str(), builtin.c_str());
```

Nothing else in the preferences changes: the table reads the same vector, the selection guard compares the skin in use with the row’s directory (the built-in path for the default row), and `chooseSkin` hands the row’s directory to the delegate, which loads it like any other skin.

- [ ] **Step 3: Keep the built-in skin in the settings as nothing**

In `Src/macapp/main.mm`, add a static function next to the other helpers of the file:

```objc
/*
  The path of the skin that is kept in the settings.  The skin that is
  built into the player is kept as nothing, for the player comes up with
  it when the settings name no skin, and so it comes up with it even when
  the app is moved.
*/
static std::wstring SkinToKeep(SkinWindow *window)
{
  if (!window)
    return std::wstring();

  std::wstring builtin = WideFromUtf8(g_builtinSkin);

  return SkinForSettings(window->getSkinDirectory(), builtin.c_str());
}
```

Use it in the two places that write the setting:

- in `preferencesDidChooseSkin:`, replace the body of the `if (_config)` block with
  `_config->setString(SETTINGS_SECTION_PLAYER, "skin", SkinToKeep(_window).c_str());`
- in `applicationWillTerminate:`, pass `SkinToKeep(_window).c_str()` to `SaveSettings` in place of `_window->getSkinDirectory()`.

- [ ] **Step 4: Build and run the tests**

Run: `ninja -C build && ctest --test-dir build --output-on-failure`

Expected: the build succeeds and all the tests pass (`wnd_interaction` is skipped when the session of the system is locked).

- [ ] **Step 5: Check the player at run time**

Run: `build/Src/macapp/Winamp.app/Contents/MacOS/Winamp` (it prints the skin it uses and exits when it is stopped).

Expected: `skin: …/Src/Winamp/resource` (the skin built into the player) when the settings name no skin, and the settings file holds `skin=` (nothing) after the default skin has been chosen.

- [ ] **Step 6: Write it down**

In `PORTING.md`, in the list of what the port does, next to the line about the skins that come as an archive, add a line: the skin that is built into the player is the first of the list of the browser of the skins, and choosing it brings the player back to it.

- [ ] **Step 7: Commit**

Commit the paths `Src/Winamp/skin/skin_window.h`, `Src/macapp/preferences.mm`, `Src/macapp/main.mm`, `PORTING.md` with the message `the skin that is built into the player can be taken again`.
