# The default skin in the skin browser — design

**Date:** 2026-12-14

## Intent and why

The skin browser (Preferences → Skins, also opened from the player window with
*Skins → Skin Browser…*) lists the skins that are in the skins directory. The
skin that is built into the app bundle (`Contents/Resources/skins`, or
`Src/Winamp/resource` in a source build) is not in that directory, so once a
user has chosen any skin there is no way back to the built-in one. Users who
try a skin and dislike it are stuck with it.

The built-in skin is what the client of windows calls its default skin, and it
is the fallback the player already uses at startup when the settings name no
skin (`Src/macapp/main.mm:352-356`).

## Goals

- The browser shows the built-in skin as the first row, named “Default”.
- Choosing that row switches the player back to the built-in skin.
- The built-in skin is recorded in the settings as *no skin*, so the player
  comes up with it on the next start even when the app has been moved to
  another folder (a path inside the bundle would go stale).
- The row of the skin in use is highlighted, the built-in skin included.

## Non-goals

- No change to the player’s `Skins` menus (the *Skin Browser…* and
  *Get More Skins* items stay as they are).
- The random-skin feature keeps drawing from the skins directory only; the
  built-in skin is not part of that pool.
- No change to how skins of a directory or as an archive are listed or loaded.

## Constraints

- The list is drawn by an `NSTableView` whose data source reads the
  `skins` vector (`Src/macapp/preferences.mm`); the table code is not to
  change.
- The built-in path is known to the app (`g_builtinSkin`,
  `Src/macapp/main.mm:78`) and to the skin window (`builtinDirectory`).
- The settings file stores the skin in use under the key `skin` of the
  section `player`; an empty value already means the built-in skin.
- Objective-C++ on macOS; the skin library is plain C++.

## Approaches considered

1. **A “Default” row at the top of the list** (chosen). The built-in skin is
   listed like any other skin; the existing selection and double-click flow
   applies it. The list then shows every skin the player can use, and the
   “skin in use” highlight covers the default too. Cost: the skin model needs
   a third kind of skin.
2. **A “Use the default skin” button next to “Set skins directory…”**. The
   smallest change, but the default skin stays out of the list, so the list
   can never show that the default is in use.
3. **A “Default Skin” item in the player’s `Skins` menu**. Quick access from
   the player window, but that menu is built in three places
   (`Src/Winamp/skin/skin_menu.mm:119`, `:585`, `:1057`) and the browser is
   left unchanged, so the list still cannot show the default skin.

The user chose 1.

## The parts of the how

- `SkinType` gains `SKIN_TYPE_DEFAULT`.
- `SkinDefault(builtinDirectory)` builds the row: name `Default`, kind
  `SKIN_TYPE_DEFAULT`, directory = the built-in skin’s directory.
- `SkinListWithDefault(directory, builtinDirectory)` = the default row first,
  then the skins of the directory, in the order `SkinList` gives them.
- `SkinForSettings(skinDirectory, builtinDirectory)` gives the path to keep in
  the settings: the directory of the skin in use, or nothing when the built-in
  skin is in use.
- The preferences build the list with `SkinListWithDefault`; the table code,
  the selection guard and the highlight are unchanged, because the row’s
  directory *is* the built-in path.
- The app writes the settings with `SkinForSettings`, both when a skin is
  chosen and when the settings are written at quit.

## Left to the builder

- The exact names of the new functions and their signatures (above).
- Where the new functions live in `skin_files.h`/`skin_files.cpp`.
- The tests that pin them.
