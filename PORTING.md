# Winamp on macOS — the plan to feature parity

The desktop client of Winamp 5.x runs on Windows. This tree is the port of
that client to macOS: the same skins, the same windows, the same plugin
interface, drawn with CoreGraphics instead of GDI.

This document is the plan that gets the port to the same behaviour as the
client it is a port of. It says what the port does today, what is missing,
in what order the missing parts are built, and what is deliberately left
out.

## The rules of the port

1. **The skin is the original's.** The windows are drawn out of the bitmaps
   of a skin, at the places the client of windows puts them, with the same
   sizes. A skin that works on windows has to work here.
2. **The plugin interface is the original's.** The plugins are loaded with
   `dlopen()` and the entry points are looked up with `dlsym()`, exactly
   like the client of windows does it, so a plugin that is ported needs no
   change in the player.
3. **The window layer is the api layer of the player** (`Wasabi::Std::Wnd`,
   `api/wnd`), so the messages of the mouse and of the keyboard arrive the
   same way as they do on windows.
4. **What cannot exist on macOS is replaced, not emulated.** The COM and
   the ActiveX automation of the original (the `JSAPI*` and the `*COM.cpp`
   sources) is Windows only; on macOS the automation is the plugin
   interface and nothing else. The DirectX video output is replaced by the
   video of the system. The registry is replaced by the file of the
   settings. The GDI is replaced by CoreGraphics.
5. **Every milestone ends in a player that runs** and in a test that proves
   the new behaviour.

## Where the port stands today

Working:

- the build: CMake, the app bundle, the plugins as dylibs;
- the window layer of the api layer on AppKit (the windows, the mouse, the
  keyboard, the drag and drop, the regions, the menus);
- the skin renderer: the main window, the equalizer window and the playlist
  window, drawn out of the bitmaps of the skin;
- the transport: play, pause, stop, previous, next, the eject, the seek
  bar, the volume, the balance, the shuffle and the repeat;
- the song name in the window and in the bar of a rolled up window, with
  the scrolling of the client of windows; in the bar of a rolled up
  window the name of the song is in the little display at the left and
  the time of the song in the one at the right, the same way the client
  of windows has them;
- the spectrum analyser in the place of the visualiser, with the palette of
  the skin;
- the equalizer of the player: ten bands, the volume in front of them, and
  the sound of them in the samples of the song;
- the engine: the input plugin that reads the song (`in_mac`, the
  AudioToolbox, `in_vorbis`, the library of the vorbis, and `in_flac`,
  the library of the flac), the output plugin that plays it
  (`out_coreaudio`), the playlist of the player, the end of the song;
- the songs play in a random order when the switch of the shuffle is on,
  the same way the client of windows plays them
  (`Playback::songEnded`);
- the skins that come as an archive (`.wsz`, `.zip` or `.wal`) are
  unpacked and read; the archive is unpacked into a folder of its own
  beside it, so that the skins of the user are not touched by it;
- the skin that is built into the player is the first of the list of the
  browser of the skins, and choosing it brings the player back to it;
- the menu of the player and the menu of the application;
- the keys of the keyboard of the player, the same as the client of
  windows has them;
- the songs of the network are taken down into a file of the system;
- the window of the video, with the picture of the song that plays;
- the names of the songs are read out of the files of them and written
  back into them (the comments of the ogg are read and written with the
  library of the vorbis, and the comments of the flac with the library of
  the flac);
- the place of the song in the list of the songs is shown with the name
  of it, the same way the client of windows shows it when the option of
  it is on (`dotasknum`);
- the plugins of the player are chosen in the window of the settings, and
  the plugin of the sound that goes into a file writes a wave file;
- the plugins of the visualiser are taken up out of the directory of the
  plugins of the player, and they are given the sound of the song;
- the player opens the songs of the finder;
- the icon of the player is the icon of the client of windows, and it is
  in the dock of the system;
- the keys of the sound of the system are the hotkeys of the player;
- the error of a song that cannot be played is shown in the window of the
  player;
- the dialogs of the player: the about box (the pages of the client of
  windows), the information of the song (the pages of the client of
  windows), the bookmarks (the adding, the editing, the removing and
  the playing of them), the Open Location window (the places that were
  used before, kept between the runs), and the keys of the list of the
  songs (Ctrl+O, Ctrl+S, Ctrl+Shift+Delete);
- the file name of the wave output is kept between the runs.

Missing, and the milestone that builds it:

| # | What the client of windows has | Milestone |
|---|---|---|
| 1 | the settings of the player are kept between the runs (the volume, the skin, the window, the equalizer) | M1 — done |
| 2 | the options of the player: the window twice the size, the time that is left, the window always in front | M2 — done |
| 3 | the window of the settings (the options of the player) | M3 — done |
| 4 | the playlist: the menu of the list, the list options, the sorting, the moving of the songs, the time of all of them | M4 — done |
| 5 | the window of the information of the song (the tags) | M5 — done |
| 6 | the formats: the plugins of the input (flac, ogg, the video), the plugins of the output (the wave file, the disk) | M6 — the songs of the network, the window of the video, the plugin of the wave file and the error of a song that cannot be played are done. The plugin of the ogg is done, with the library of the ogg and of the vorbis. The plugin of the flac is done, with the library of the flac |
| 7 | the system: the menu of the application, the file types, the hotkeys, the icon in the dock | M7 — the menu of the application, the file types, the hotkeys and the icon in the dock are done |
| 8 | the plugins of the player: the general ones (the tray, the hotkeys), the visualisations | M8 — done |

The window of the files of the client of windows is not in the plan: the
drawing of it was a plugin of the client (`gen_ex`), and its source is not
in this tree, so the port uses the panel of the system until the pieces
of it can be worked out of the `GENEX.BMP` of the skin.

## The milestones

### M1 — the settings of the player — done

The client of windows keeps its settings in a file of text with sections
and keys, and it reads them when it starts and writes them when it ends.
Nothing of that was in the port: every run started with the volume at the
end, the equalizer in the middle and the window in the corner.

- `Src/Winamp/config/config.{h,mm}` — a file of settings in the format of
  the client of windows (sections, `key=value`), in the place where macOS
  keeps the settings of an application
  (`~/Library/Application Support/Winamp/Winamp.ini`);
- `Src/Winamp/config/settings.{h,mm}` — the settings of the player: the
  volume, the balance, the shuffle, the repeat, the skin, the place of the
  window, the window rolled up, the bands of the equalizer and the place
  of the window of the list of the songs;
- the file is read when the player starts and written when it ends; the
  skin of the command line wins over the skin of the file;
- the test `tests/settings_test.mm` writes the settings of a player and
  reads them back with another one.

### The macOS of the player — done

The code of the player that talks to macOS does not call anything that
the system has taken away:

- the drawing of the windows is done with the context of the draw of the
  view of the window (`WASABIView::drawRect:`), the same way macOS wants
  it to be done since 10.14; the old ways of it
  (`graphicsContextWithWindow:`, `lockFocus` and `unlockFocus`) are not
  used any more
  (`Src/tataki/canvas/mac/PaintCanvas.mm`,
  `Src/Wasabi/api/wnd/platform/osx/WndCanvasBaseWnd.mm`);
- the files that are dropped on a window are read with the modern way of
  the pasteboard (`NSPasteboardTypeFileURL`); the older list of names is
  still understood, with the name of its kind written out, for the
  constant of the system for it has been taken away
  (`Src/Wasabi/bfc/platform/apple/std_wnd.mm`);
- the player is brought to the front with `-[NSApplication activate]`, the
  way of macOS 14; the older way of it does not have any effect any more
  (`Wasabi::Std::Wnd::activateApp`);
- the writing of text is done with `snprintf`, for `sprintf` has been
  taken away by the system
  (`Src/Wasabi/bfc/nsguid.cpp`, `Src/Wasabi/bfc/util/profiler.h`);
- the build of the player has no warning about anything that is taken
  away: `cmake --build build --clean-first` is clean of them.

### The Windows code — the taken away calls are gone

The client of windows is made for Windows, and it hides the warnings of
the things that the system has taken away (`_CRT_SECURE_NO_WARNINGS` and
the warning 4996 are put out in the projects of it).  The calls that have
a new way of doing the same thing have been given that new way:

- the copies of text are bounded (`lstrcpyn` and `lstrcpynW` are gone:
  `strncpy_s` and `wcsncpy_s` with `_TRUNCATE` do the same thing, for
  they end the copy with a null and cut it at the size of the place it
  goes into);
- the place of a file is moved and its size is asked with `SetFilePointerEx`
  and `GetFileSizeEx`, for the old ways of them cannot go past the
  gigabytes of a file (`Src/Wasabi/bfc/std_file.cpp`, `Src/Winamp/Eq.cpp`,
  `Src/Winamp/WavEncoder.cpp`, `Src/Winamp/FileInfo.cpp`,
  `Src/Winamp/BookmarksCOM.cpp`, `Src/Winamp/SkinCOM.cpp`,
  `Src/Winamp/setup/loadimage.cpp`);
- the apartment of the objects of the system is made with
  `CoInitializeEx` and `CoUninitialize`, for the old way of it has been
  taken away (`Src/Wasabi/api/skin/widgets/mb/iebrowser.cpp`,
  `Src/nu/mtbrowser.cpp`, `Src/Winamp/ole.cpp`);
- the place of the fonts of the system is asked with
  `SHGetKnownFolderPath` (`Src/Wasabi/bfc/wasabi_std.cpp`).

The windows of the system that choose a file or a folder are the ones
that are left of the client of windows, and they have their new ways of
doing the same thing now: `SHBrowseForFolder`, `GetOpenFileName`,
`GetSaveFileName` and `SHFileOperation` are gone, and the windows of the
system that are there now are used instead (`IFileDialog`,
`IFileOpenDialog`, `IFileSaveDialog` and `IFileOperation`).  They are all
of them in one place, so the ways of them are the same in all of them
(`Src/Wasabi/api/util/filedialog.cpp`):

- the window that chooses a folder is the one of the system that chooses
  folders (`FOS_PICKFOLDERS`), and the box of the "recurse into the
  subdirectories" is put in it with the events of it
  (`IFileDialogEvents`), the same way the old window of it had it in it;
- the window that opens the files is the one of the system that opens
  files, and the list of the kinds of the files is counted before it is
  given to it (the old way of it had a place of its own for the names of
  the files, and the kinds of the files were given to the window of the
  system one by one);
- the window that saves a file is the one of the system that saves
  files, and the kind of the file that is chosen is the one of its
  extension (the old way of it told the kind of the file with the number
  of it, which the new window of the system does not say);
- the files that are taken away are taken away by `IFileOperation`, and
  the bin of the trash is asked for with `FOFX_RECYCLEONDELETE`.

The places that use them are the player (`Src/Winamp/main_command.cpp`,
`Src/Winamp/Pledit.cpp`, `Src/Winamp/ipc.cpp`,
`Src/Winamp/options_lang.cpp`, `Src/Winamp/options_plugins.cpp`,
`Src/Winamp/options_skin.cpp`, `Src/Winamp/JSAPI2_AsyncDownloader.cpp`,
`Src/Winamp/OpenFileDialog.cpp`, `Src/Winamp/Pls.cpp`,
`Src/Winamp/Eq.cpp`, `Src/Winamp/FileInfo.cpp`) and the layer of the
services of the system (`Src/Wasabi/api/script/objects/systemobj.cpp`,
`Src/Wasabi/api/util/savefile.cpp`).

The plugins of the player that the port does not make are the ones of the
client of windows, and they keep the calls of the system as they are.

### M2 — the options of the player — done

The client of windows has the window twice the size, the time that is
left instead of the time that is gone, the window always in front of the
others and the name of the song that scrolls or not.

- the window of the player is drawn twice the size, the bitmaps of the
  skin are made twice as big, the same way the client of windows does it
  (`SkinWindow::setDoubleSize`);
- the mouse of the player is put in the coordinates of the skin, so that
  the controls of the skin work the same way in the two sizes
  (`SkinWindow::mousePosition`);
- the window shows the time that is left, with the sign of it, the same
  way the client of windows shows it (`SkinWindow::setTimeLeftMode`);
- the window of the player can be always in front of the other windows
  (`SkinWindow::setAlwaysOnTop`), and the windows of the list of the
  songs and of the equalizer are in front with it, the same way the
  client of windows makes it
  (`SkinPanelWindow::setAlwaysOnTop`);
- the window of the equalizer is drawn twice the size as well, when the
  option of the client of windows (`eqdsize`) is on: the drawing is made
  in the size of the skin and put on the display twice the size, the
  mouse of the equalizer is put in the coordinates of the skin, the same
  way the mouse of the player is
  (`SkinPanelWindow::setDoubleSize`, `SkinWindow::setEqualizerDoubleSize`);
- the options are in the menu of the player and in the file of the
  settings.
- the window of the equalizer has the buttons of its title bar working
  again (the roll up of it and the close of it), the same way the client
  of windows has them (`SkinPanelWindow::isTitleBarButton`);
- the keys of the keyboard move the bands of the sound of the window of
  the equalizer, the same way the client of windows moves them with them
  (`SkinEqualizerWindow::keyPressed`, `SkinEqualizerWindow::keyDown`);
- the menu of the window of the equalizer opens with the right button of
  the mouse, and the switches of it have a menu of their own, the same
  way the client of windows has them
  (`SkinEqualizerWindow::rightMouseDown`);
- the wheel of the mouse makes the sound of the player louder or quieter
  in the window of the equalizer, the same way the client of windows
  does it (`SkinEqualizerWindow::wheelEvent`);
- the volume and the balance of the sound can be moved in the bar of the
  window of the equalizer when it is rolled up, the same way the client
  of windows moves them there
  (`SkinEqualizerWindow::mouseEvent`);
- the band of the sound follows the mouse when it comes out of the
  slider of it, the same way the client of windows lets it follow
  (`SkinEqualizerWindow::mouseEvent`);
- the place and the size of the window of the equalizer and the rolled up
  state of it are kept between the runs of the player, and the window is
  opened when it was open
  (`SkinWindow::setSavedEqualizerState`, `SaveSettings`);
- the settings of the song that plays are used by the equalizer, and the
  switch of it is kept between the runs of the player
  (`autoload_eq`, `Equalizer::setAuto`).

### M3 — the window of the settings — done

The client of windows has a window of options with the pages of the
general settings, the skins, the visualisation, the input and the output
plugins, the playlist and the DSP.

- a window of the player with the pages that make sense on macOS
  (`Src/macapp/preferences.{h,mm}`): the general settings, the skins and
  the plugins;
- the pages are chosen in the list that is on the left of the window, the
  same way the client of windows has them in the tree of its window of
  the options.  The list has the name of every page in it, so that none
  of them is ever cut off, which is what happens to them when they are
  in a row of tabs, because there are eleven of them;
- the window is as big as the pages need it to be, and it can be made
  bigger: the pages stay at the top of it and their wide options grow
  with it;
- the page of the visualiser has the options of the bands of the spectrum
  and of the shape of the sound in it, the same way the client of windows
  has them (`SkinState`, `SkinRenderer::drawSpectrum`);
- the page of the list of the songs has the switch of the list going on
  by itself in it, and the page of the player has the switch of the
  window of the equalizer being twice the size in it, the same way the
  client of windows has them (`pladv`, `eqdsize`);
- the settings of the pages are the ones of M1;
- the window is opened from the menu of the player;
- the skins of the player are shown in the window of the skins, and the
  skin that is chosen there is put on at once
  (`Src/macapp/preferences.mm`, `SkinWindow::loadSkin`).

### M4 — the playlist of the player — done

The playlist of the port draws the list out of the bitmap of the skin, and
it is now the playlist of the client of windows.

- **done** — the menu of the list opens with the right button of the
  mouse and with the button of the options of the list: the files are
  added, the songs that are chosen are taken out, all the songs are
  chosen or none of them, the list is emptied and the songs are put in
  order by the name of them, by the length of them or by the name of the
  file (`SkinCreatePlaylistMenu`, `Playlist::sort`);
- **done** — the time of a song is read out of the file when it is put
  in the list, without playing it, with the plugin of the input
  (`Playback::getFileInfo`), so the list knows how long every song is;
- **done** — the bar at the bottom of the window says the time of the
  songs that are chosen and the time of all of them, the time of the
  song that plays, and the number of the songs of the list;
- **done** — the buttons at the bottom of the window open a stack of the
  things that they can do, the same way the client of windows opens them:
  the button that adds the songs (the files, the folder and the place on
  the network), the one that takes them out (the songs, the files of the
  songs, the list and the things that are done with the files), the one
  that chooses them (all, none and the invert), the one that does the
  other things with the list (the other things, the information of the
  songs and the ways they can be put in order) and the one of the list
  (the read, the write and the empty of the list).  The right button of
  the mouse opens the menu of the button, the same way the client of
  windows opens it;
- **done** — the list of the songs is written in a file and read from one:
  the way the client of windows writes it (pls) and the long way of it
  (m3u) are both understood (`SkinPlaylistWindow::saveToFile`,
  `SkinPlaylistWindow::loadFromFile`);
- **done** — the songs are moved in the list with the mouse, the same
  way the client of windows moves them (`Playlist::move`);
- **done** — the songs that are chosen are moved up or down in the list
  with the menu of it, the same way the client of windows moves them
  (`Playlist::moveSelected`);
- **done** — the songs that are in the list more than once are taken out
  of it with the menu of it, the same way the client of windows takes
  them out (`Playlist::removeDuplicates`);
- **done** — the names of the songs of the list are made bigger or
  smaller, and put back to the size they had, with the menu of it, the
  same way the client of windows does it
  (`SkinPlaylistWindow::biggerFont`, `SkinPlaylistWindow::smallerFont`,
  `SkinPlaylistWindow::resetFont`);
- **done** — the song that plays is shown in the list of the songs with the
  menu of it, the same way the client of windows shows it
  (`SkinPlaylistWindow::showPlayingSong`);
- **done** — the list is looked through with the F3 key, and the song
  that has the text of it in it is shown (`SkinPlaylistWindow::findSong`,
  `Src/macapp/search.{h,mm}`);
- **done** — the songs can be dropped on the list.
- **done** — the songs that are chosen are let go with the control key,
  and the selection is made from the song that was chosen first with the
  shift key, the same way the client of windows lets them go
  (`SkinPlaylistWindow::mouseEvent`, `Playlist::toggle`);
- **done** — the songs that are chosen are moved in the list together
  when they are taken with the mouse, and the list goes up or down when
  the mouse is on its edge, the same way the client of windows moves
  them (`SkinPlaylistWindow::mouseEvent`, `Playlist::swap`);
- **done** — the buttons of the bottom of the window do their things
  when they are chosen twice, the same way the client of windows does
  them (`SkinPlaylistWindow::doubleClick`);
- **done** — the time of the song that plays is the time that is gone
  or the time that is left, and a click on it changes it, the same way
  the client of windows does it (`SkinPlaylistWindow::drawTimes`);
- **done** — the buttons of the transport of the window have the things
  of the client of windows in them: the shift key rewinds and moves
  forward, the control key goes to the start and to the end of the list,
  stops the song after the song that plays and opens the files, the
  folder and the place on the network
  (`SkinPlaylistWindow::mouseEvent`);
- **done** — the keys of the keyboard do the things of the client of
  windows in the window of the list: the songs are looked for, the list
  is emptied, the songs are put in order, the ones that are chosen are
  moved, the menu of the skins opens and the window of the list is
  closed (`SkinPlaylistWindow::keyPressed`, `SkinPlaylistWindow::keyDown`);
- **done** — the place and the size of the window of the list and the
  rolled up state of it are kept between the runs of the player, and the
  window of the list is opened when it was open
  (`SkinWindow::setSavedPlaylistState`, `SaveSettings`);
- **done** — the list of the songs itself is kept between the runs of the
  player: it is written in the file `playlist.m3u` in the place of the
  settings when the player ends, and read from it when it starts, the
  same way the client of windows keeps it
  (`PlaylistFilePath`, `SkinWindow::setPlayback`).

### M5 — the information of the song — done

- the window of the information of the song with the tags of the file,
  and the window that changes them
  (`Src/macapp/metadata.{h,mm}`);
- the tags are read out of the file itself, the same way the client of
  windows reads them out of it (`TagRead`), and they are written back
  into the file (`TagWrite`), so that the names of a song are the names
  of the file of it;
- the rate that is given to a song is written into the file of it
  (`TagWriteRating`).
- the gain of the song and of the album of it are read out of the file of
  the song, the same way the client of windows reads them out of it: the
  words of the user of the tags of the mp3 (`REPLAYGAIN_TRACK_GAIN` and
  `REPLAYGAIN_ALBUM_GAIN`), the comments of the flac and of the ogg
  (`TagRead`, `FlacTagRead`, `OggTagRead`), and they are shown in the
  window of the information of the song;
- the gain of the song is put into the sound when the switch of it is
  on, the same way the client of windows puts it into it: the gain of the
  song or the one of the album of it, the gain of the songs that have none
  of them and the gain of them all (`Playback::updateReplayGain`,
  `Playback::doSamples`), and the options of it are in the page of the
  playback of the preferences.

### M6 — the formats

- **done** — the songs that come from the network are taken down into a
  file of the system and play out of it (`Src/Winamp/playback/network.{h,mm}`),
  and the place of them is put in the list of the songs;
- **done** — the window of the video shows the picture of the song that
  plays (`Src/macapp/video.{h,mm}`);
- **done** — the plugin of the output that writes the sound into a wave
  file (`Src/Plugins/SDK/out_wave`);
- **done** — the plugin of the input that reads the songs of the ogg
  (`Src/Plugins/SDK/in_vorbis`), with the library of the ogg and of the
  vorbis in the tree (`Src/external_dependencies/libvorbis`).  The
  sounds of the files of the ogg are given to the player as 16 bit
  stereo PCM at 44100 Hz, and the sounds of the files that are in
  another rate or in one channel are changed into it, the same way the
  plugin of the client of windows changes them;
- **done** — the names of a song of the ogg are in the comments of the
  file of it, and not in the tags of the format of the tags, so they are
  read out of the comments with the library of the vorbis and written back
  into them with the editor of the comments
  (`Src/Winamp/playback/ogg_tag.{h,cpp}`), the same way the plugin of the
  client of windows reads them and writes them with the plugin of the
  vorbis;
- **done** — the plugin of the system (`in_mac`) does not read the ogg, so
  that the plugin of the ogg is the one that reads the songs of the ogg,
  the same way the client of windows reads them with the plugin of the
  vorbis;
- **done** — the plugin of the input that reads the songs of the flac
  (`Src/Plugins/SDK/in_flac`), with the library of the flac in the tree
  (`Src/external_dependencies/libflac`).  The sounds of the files of the
  flac are given to the player as 16 bit stereo PCM at 44100 Hz, and the
  sounds of the files that are in another rate or in one channel are
  changed into it, the same way the plugin of the client of windows
  changes them;
- **done** — the names of a song of the flac are in the comments of the
  file of it, and not in the tags of the format of the tags, so they are
  read out of the comments with the library of the flac and written back
  into them with it (`Src/Winamp/playback/flac_tag.{h,cpp}`), the same way
  the plugin of the client of windows reads them and writes them with the
  plugin of the flac;
- **done** — the plugin of the system (`in_mac`) does not read the flac, so
  that the plugin of the flac is the one that reads the songs of the flac,
  the same way the client of windows reads them with the plugin of the
  flac;
- the plugins of the video of the client of windows are programs of
  windows that read the video with DirectShow, so they do not run here.
  The window of the video shows the picture of the song that plays, and
  it is drawn in the window the same way the client of windows draws it
  (`Src/macapp/video.{h,mm}`);
- **done** — the plugin of the output that writes the sound on the disk
  (`Src/Plugins/SDK/out_disk`);
- **done** — the errors of the plugins are shown in the window of the
  player, the same way the client of windows shows the error of the
  plugin of the input there (`Playback::setError`, `SkinRenderer::drawSongName`).

### M7 — the system

- **done** — the menu of the application with the whole menu of the player;
- **done** — the file types of the player (the songs that macOS opens
  with it);
- **done** — the icon in the dock and the menu of the dock;
- **done** — the hotkeys of the player: the keys of the sound of the
  system are the hotkeys of the player (`Src/macapp/mediakeys.{h,mm}`).
  The keys of the sound of the system come to the player as the events
  of the system that carry the type of them, and the player listens for
  the events of that kind with a tap of the session of the system.  The
  player takes **no** key of the user: the numbers of the keys of the
  sound of the system (16 to 20) are the numbers of the keys of the
  system, and not the numbers of the keys of the keyboard — the letter Y
  of the keyboard is the number 16 of the keyboard, so a hot key of the
  system that is taken with that number takes the letter Y of the user
  away from every application of the system.  The test
  `tests/mediakeys_test.mm` looks at the keys of the user after the
  player has begun to listen, and a key that the player has taken cannot
  be taken again;
- **done** — the keys of the sound of the system are taken with a tap
  that only listens, so the tap needs no permission of the system that a
  tap that changes the events of it needs, and it works on every machine
  the player is put on;
- **done** — the keys of the keyboard reach the player only when the
  player has the keyboard of the system.  The letters of the keys (the
  keys of the transport of the player and the bands of the equalizer)
  are given to the window that has them and to no other one, so the
  player does not take the keys of the user while he is writing in
  another application
  (`WasabiView::wasabiHasKeyboard`,
  `Src/Wasabi/bfc/platform/apple/std_wnd.mm`).  The test
  `tests/wnd_key_focus_test.mm` gives a key to a window that does not
  have the keyboard and looks that the window procedure of it does not
  get it;
- **done** — the windows of the player (the windows of the list of the
  songs, of the equalizer, of the settings and the others) get the
  keyboard when they are opened.  macOS 14 has taken the old way of
  bringing an application to the front away, so the new way of it is
  used (`Wasabi::Std::Wnd::activateApp`);
- **done** — the sound of the player goes louder and quieter with the
  keys of the sound card and with the items of the menu of the player
  (`SkinWindow::volumeUp`, `SkinWindow::volumeDown`);
- **done** — the picture of the player that is shown when it starts, when
  the option of it is on, the same way the client of windows shows it.
  The picture is the one of the resources of the client of windows
  (`Src/Winamp/resource/splash2.bmp`) and it goes away by itself, and a
  click on it lets it go sooner (`ShowSplashScreen`,
  `WinampSplashWindow`);
- **done** — the player is a bundle of the macOS that holds everything it
  needs, so that it can be copied to any mac and be run there.  The
  plugins of the player are in `Contents/PlugIns` and the skin that is
  built into it is in `Contents/Resources/skins`, and the places of them
  are found out of the bundle that is run.  The bundle is made for the
  processors of both kinds of mac, and it is signed, so that the
  gatekeeper of the system lets it run.  It is made into a disk image and
  into a file that is unzipped, so that it can be given to other machines.

### M8 — the plugins of the player

- **done** — the plugins of the general kind that are ported: the icon in
  the dock of the system is the tray of the client of windows, and the
  keys of the sound of the system are the hotkeys of it;
- the plugins of the general kind that are not ported (the out_null,
  plLoadEx and coverdirectory ones) are not loaded: the player has its
  own output, its own reading of the files of the list of the songs and
  its own reading of the artwork, so the plugins of the general kind
  have no use here;
- **done** — the plugins of the visualiser: the player takes a plugin of
  the visualiser up out of the directory of the plugins of the player
  (`<plugins>/vis/`), tells it about the window of the player and gives
  it the sound of the song, the same way the client of windows does it.
  The interface of the plugin is the one of the client of windows
  (`Src/Winamp/vis.h`), so that a plugin that is written for it works
  here as well.  The plugin draws the sound in a window of its own, in
  the place of the analyser of the player, and the analyser of the player
  is not drawn while the plugin is there;
- the milk and the AVS of the client of windows are programs of windows,
  so they do not run here.  The analyser of the player is the one of the
  client of windows, with all of its options.

### The analyser of the window — done

The analyser of the client of windows has a thread of its own that takes
the sound apart every sixteen thousandths of a second, and the window is
drawn again with it. The port did the transform in the thread of the
sound and drew the window ten times a second, so the analyser was slow
and it held up the sound.

- the thread of the sound only keeps the samples now
  (`Spectrum::process`), and the thread that draws the window takes them
  apart (`Spectrum::update`), the same way the client of windows does it;
- the bands are spread out over the sound in the scale of the notes of
  the music, the same way the client of windows spreads them out
  (`2^(n/12)`, the band of the top of the sound at the note that is
  twelve times the band of the bottom);
- the bar of a band falls a little when the sound is less, and the mark
  of the top of it falls too, the same way the client of windows does it
  (`SkinRenderer::drawSpectrum`);
- the analyser of the window is drawn again thirty times a second, apart
  from the rest of the window (`SkinWindow::updateSpectrum`);
- the colour of the bands, the speed of their fall, the mark of their top
  and the width of them are the options of the page of the visualiser of
  the preferences, the same way the client of windows has them, and the
  shape of the sound is drawn with the points of it, with the lines
  between them or with the whole of it
  (`SkinRenderer::drawSpectrum`, `SkinState`, `Src/macapp/preferences.mm`).

The size of the bands is the size of the sound of the client of windows
itself: the source of it (`Src/Winamp/classic_vis.cpp`, `makeSpecData`)
takes the sound apart with a transform of nine steps, puts the size of
every part of it in the scale of half of the size of the sound, and
spreads the parts out over the bands with the ends of the bands in the
scale of the notes of the music.  The port does the same, down to the
way the parts of the sound at the ends of a band are put between the
parts that are next to them (`Spectrum::update`).  The bar of the
analyser is the size of the sound of it, and the place of the visualiser
is sixteen rows high (`SkinRenderer::drawSpectrum`).

### The place in the song — done

The client of windows lets the mouse drag the bar of the place in the
song, and the name of the song says where the song goes while it is
dragged. The port drew the bar but never went to the place.

- the name of the song says where the song goes while the bar is
  dragged, the same way the client of windows shows it
  (`SkinWindow::showSeekTarget`);
- the song goes to the place where the mouse let go of the bar;
- the place of the mouse is read with its sign, so that the bar of the
  place does not jump when the mouse is dragged out of the window.

### The mouse of the player — done

The client of windows gives the mouse of the player many things to do,
and the port only drew the buttons of it.

- the keys of the keyboard that are held down come with the message of
  the mouse, the same way they come in the client of windows (the api
  layer of the windows gives them with the message), so that the keys
  change what the buttons of the transport do;
- the time of the song changes the way it is shown when it is clicked:
  the time that is gone becomes the time that is left
  (`SkinRenderer::hitTest`, `SKIN_ACTION_TIME`);
- the wheel of the mouse makes the sound of the player louder or
  quieter, the same way the client of windows does it
  (`SkinWindow::wndProc`, `WM_MOUSEWHEEL`);
- the button that opens the files opens a place on the network with the
  control key and a folder with the shift key, the same way the client
  of windows does it;
- the little light in the corner of the window opens the window that
  says what this player is, the same way the client of windows does it
  (`SKIN_ACTION_ABOUT`);
- the close button with the shift key held down hides the window and the
  player keeps playing; the window comes back when the icon of the
  player in the dock is clicked
  (`SkinWindow::setHidden`, `applicationShouldHandleReopen`);
- a double click on the name of the song opens the information of it, and
  a double click on the time of the song changes the time that is shown,
  the same way the client of windows does it (`SkinWindow::wndProc`,
  `WM_LBUTTONDBLCLK`);
- a double click on the title of the window of the equalizer or of the
  list of the songs rolls it up into a bar, and a double click on a song
  of the list plays it, the same way the client of windows does it
  (`SkinEqualizerWindow::doubleClick`, `SkinPlaylistWindow::doubleClick`);
- a double click on a window of the player that is rolled up into a bar
  unrolls it again, the same way the client of windows does it: the time
  of the song and the buttons of the transport keep their own things, and
  so do the buttons of the title (`SkinWindow::wndProc`,
  `WM_LBUTTONDBLCLK`).

### The font of the name of the song — done

The client of windows writes the name of the song with a font of the
system, and it has an option that says that the font of the skin is used
for it instead.

- the text is written with the font that is chosen in the window, and the
  place of it is cleared with the background of the font before the name
  of the song is written in it, the same way the client of windows does
  it (`SkinDrawText`, `SkinRenderer::drawSongName`);
- the letters that are not in the font of the skin are put near the letter
  of the language of them that is in it, the same way the client of
  windows does it (`SkinRenderer::getXYFromChar`);
- the option of the client of windows is in the settings of the player
  (`bifont`) and in the window of the settings.

### The list of the songs that goes on by itself — done

The client of windows has a switch that says that the list of the songs
does not go on by itself when the song that plays is over.

- the setting of the client of windows is in the settings of the player
  (`pladv`), and the switch of it is in the menu of the player
  (`SkinWindow::rightMenuAt`, `SkinCreateRepeatMenu`);
- the player stops when the song that plays is over and the switch is on
  and the repeat is off, the same way the client of windows stops
  (`Playback::songEnded`).

### The options of the player that are of the client of windows — done

The client of windows has a few switches in the window of the settings
that change the way the player behaves.

- the wheel of the mouse does not make the sound of the player louder
  when the switch of it is on; the setting of the client of windows is
  `nomwheel` and the switch is in the window of the settings
  (`SkinWindow::wndProc`, `WM_MOUSEWHEEL`);
- the songs that are taken out of the disk go to the bin of the trash of
  the system when the switch of it is on; the setting of the client of
  windows is `playlist_recyclebin` and the switch is in the window of the
  settings (`SkinPlaylistWindow::removeFilesFromDisk`);
- the number of the song is written in front of its name in the list of
  the songs, and the numbers are filled with zeros when the switch of it
  is on; the settings of the client of windows are `shownumsinpl` and
  `zeropadplnum` and the switches are in the window of the settings
  (`SkinPlaylistWindow::drawList`).

### The name of the song in the list of the songs — done

The client of windows writes the name of a song as the one who made it
and the name of it, and the number of the song is written in front of it
when the option of that is on.

- the name of the song comes out of the tags of the file, and it is the
  one who made it and the name of it, the same way the client of windows
  writes it (`in_mac`, `in_vorbis`, `in_flac`);
- the number of the song is written in front of the name of it, as wide
  as the largest number of the list (`SkinPlaylistWindow::drawList`);
- the list of the songs is brought to the song that plays when it
  begins, the same way the client of windows brings it there
  (`SkinPlaylistWindow::scrollToSong`);
- the times of the list of the songs are written with the font of the
  skin, the same way the client of windows writes them
  (`SkinRenderer::drawFontTextTo`);
- the names of the songs of the list are shortened with three dots when
  they are longer than the place they are written in, the same way the
  client of windows shortens them.

### The order of the songs of the list — done

The client of windows has a rate of the shuffle in the page of the
options of the list: the order of the songs changes a little when it is
slow and a lot when it is fast.  It has a switch in it as well: the
songs that are put in the list are put in it in the order of their names.

- the rate of the shuffle is in the page of the options of the list, and
  the order of the songs changes as much as it says, the same way the
  client of windows does it (`Playlist::morphRandomTable`);
- the songs of the list are put in order with the menu of it: by the
  name of them, by the one who made them, by the album of them, by the
  rate that is given to them, by the name of the file, by the way to it
  and by the length of them, and the list is put in the other order or
  in a random one (`Playlist::sort`, `SkinCreatePlaylistSortMenu`);
- the songs that are put in the list are put in it in the order of their
  names, when the switch of it is on (`Playback::addFiles`).

### The options of the list of the songs — done

The page of the playlist of the preferences has the options that the
client of windows has for the list of the songs:

- the size of the font of the names of the songs (`pe_fontsize`);
- the font of the names of the songs (`playlist_custom_font` and
  `custom_plfont`);
- the way the names are written: from the left to the right, from the
  right to the left, or the way of the system (`pe_direction`);
- the number of the songs the wheel of the mouse scrolls
  (`plscrollsize`);
- the wheel of the mouse scrolls two songs at a time (`plmw2xscroll`).

The names of the songs of the list are written from the right to the
left when the way of the list is that, the time of the song is on the
left of the list and the name of it is written to the left of the time,
the same way the client of windows writes them there (`SkinPlaylistWindow::drawList`).

### The text of the system — done

The text of the player is written with the wide characters of the
system of windows, which are utf-32 on macOS, while the text of the
foundation of macOS is utf-16, so the characters outside of the basic
plane come as two of them. The port read the wide characters as utf-16
and lost every other character.

- the ways from the wide characters to the text of the foundation and
  back are written in one place and they handle the characters outside
  of the basic plane (`WinampStringFromWide`, `WinampWideFromString`);
- every place that writes the text of the player into the foundation
  of macOS uses them (`Src/macapp/main.mm`, `Src/macapp/preferences.mm`).

### The files of macOS — done

The files that a user gives to the player come in three forms: a song,
a shortcut of the finder that points at a song, and a directory that
holds the songs of the files in it.  The client of windows puts the
songs of a directory into the list of the songs when it is dropped on
the window of it, and the shortcut of the finder is a file that the
system says is a shortcut.

- the shortcut of the finder is followed: the player reads the file
  that it points at, and the list of the songs holds that file, the
  same way the client of windows reads the song of a directory.  The
  shortcut is followed by the player (`Src/Winamp/apple_files.h`) and
  by the plugin of the system (`Src/Plugins/SDK/in_mac/main.mm`);
- a directory is expanded: the songs of the files of the directory are
  put into the list of the songs when the directory is dropped on the
  window of the player, and the files that are not songs are not
  put in it;
- the same song is not put into the list twice when the player is
  opened with a file: macOS gives the song of a shortcut in the event
  of opening the files, and the way of the file of the shortcut is
  the way that is given by the system, so the two of them are the same
  song.

### The letters of the names — done

The names of the songs and the ways to them are in utf-8 in the files of
macOS, and the port kept every letter of them as one byte, so the
letters that are not of the latin alphabet were lost.

- the changes between the wide letters of the player and the bytes of
  utf-8 are written in one place (`Src/Winamp/text.h`), and every place
  that changes the letters uses them;
- the names of the songs, the ways to them, the names of the skins, the
  bookmarks, the places of the network and the list of the songs of the
  player keep the letters that are not of the latin alphabet;
- the tags of the songs are read in the way of their letters: the latin
  alphabet of one byte, the wide form with a mark of the way of the
  letters at the front of it, the wide form without the mark, and utf-8
  (`Src/Winamp/playback/tag.cpp`).  The tags of the first version of the
  format are in the latin alphabet of one byte, and they are made into
  utf-8 as well;
- the tags that the player writes are in utf-8, the same way the client
  of windows writes them when the file of them is in utf-8;
- the comments of the songs of the flac and of the ogg are in utf-8, the
  same way the format of them says (`Src/Plugins/SDK/in_flac`,
  `Src/Plugins/SDK/in_vorbis`);
- the files of the list of the songs are written in utf-8, and the mark
  of the way of the letters is put at the front of the file of the list
  of the songs when its name ends with "m3u8", the same way the client
  of windows writes it.  The files of the old times are in the latin
  alphabet of one byte or in the wide form, and they are read as well
  (`Src/Winamp/skin/skin_playlist_window.mm`).

The names of the songs were still not written, though.  The wide
functions of the printf of the system on macOS turn the wide strings
into the letters of the locale, and they fail when they are not of it,
so the name of a song with letters in it was not written at all.  The
`%s` of a wide format is a narrow string there too, so the wide
arguments of it are lost.

- the wide text of the player is made out of its parts, and not with the
  printf of the system: the numbers of it are written by the streams of
  the wide letters (`WideNumber` and `WideTime` in
  `Src/Winamp/text.h`);
- the places of the framework that made wide text with the printf of the
  system make it with the letters of it now
  (`Src/Wasabi/bfc/string/StringW.cpp`, `Src/Wasabi/bfc/std_file.cpp`);
- the player sets the kind of the letters of the language of the user
  (`setlocale(LC_CTYPE, "")` in `Src/macapp/main.mm`), so that the wide
  functions of the system turn the wide strings into letters that the
  system knows.

### The menu of the options — done

The menu of the options of the client of windows is the one that opens
under the button of the options of the clutter bar.

- the menu of the port has the items of the client of windows in the
  same order: the preferences, the skins, the time that is gone and
  the time that is left, the window that is always in front, the window
  that is twice the size, the window that follows the mouse, the repeat
  and the shuffle (`SkinCreateOptionsMenu`).

### The sign of mono and of stereo — done

The client of windows tells with a small sign if the song is in mono or
in stereo. The port drew the sign but never lit it.

- the plugin of the input tells the player how many channels the song
  has, the same way the plugins of the client of windows tell it
  (`In_Module::SetInfo`);
- the player keeps it (`Playback::getChannels`) and the window lights
  the sign with it (`SkinState::monoStereo`).

### The buttons of the transport — done

The client of windows lets the keys of the keyboard change what the
buttons of the transport do, and the port let them only play and stop.

- the keys that are held down come with the mouse (the api layer of the
  windows gives them with the message of the mouse, the way the client
  of windows does it), and the buttons of the transport do what the
  client of windows does with them: the song before with the control key
  goes to the beginning of the list and with the shift key goes back five
  seconds, the song that plays with the shift key opens the files and
  with the control key opens a place on the network, the stop with the
  shift key goes down little by little before it stops and with the
  control key stops after the song that plays, the song after goes to the
  end of the list with the control key and goes five seconds forward
  with the shift key, and the button that opens the files with the
  control key opens a place on the network and with the shift key opens a
  folder;
- the sound goes five seconds forward or back without leaving the song
  (`Playback::seekRelative`);
- the sound goes down little by little and the player stops, the same way
  the client of windows does it (`Playback::fadeOutAndStop`,
  `Playback::fadeDown`);
- the window of the player can be taken with the mouse from any place of
  it, the same way the client of windows takes it when the easy move is
  on (`SkinRenderer::hitTest`, the `easyMove` of the settings).

### The keys of the keyboard — done

The client of windows has keys for the transport of the player, for the
windows of it and for the options of it.

- the letters of the keys of the player do what the client of windows
  does with them: `z` is the song before, `x` is the song that plays, `c`
  pauses it, `v` stops it and `b` is the song after, `l` opens the files,
  `r` is the list that begins again and `s` is the order that is random,
  `j` is the song of the file that goes on;
- the keys with the control key held down are the ones of the client of
  windows: the control key with `t` changes the time of the song, with
  `a` puts the window in front of the other windows, with `d` makes it
  twice the size, with `e` changes the easy move, with `z` goes to the
  first song of the list, with `b` goes to the last one, with `v` stops
  the player after the song that plays, with `x` opens a place on the
  network and with `p` opens the window of the settings;
- the keys with the alt key held down open the windows of the player:
  `e` the list of the songs, `g` the equalizer, `v` the video, `s` the
  skins and `3` the information of the song;
- the number pad of the keyboard does the same as the letters of it, the
  same way the client of windows has it;
- the keys that have no letter of them are the ones of the client of
  windows: the insert key opens a folder, the F3 key looks through the
  list of the songs and the F5 key reads the skin of the player again;
- the keys of the list of the songs are the ones of the client of windows
  as well: the space key shows the song that plays, the return key plays
  the song that is chosen, the delete key takes the songs that are chosen
  out of the list, the home and the end keys go to the ends of the list,
  the control key with `l` puts a place on the network in the list and
  with `e` changes the name of a song.

### The menus of the player — done

The menu of the player is the menu of the client of windows, with the
parts of it: the files that are played, the information of the song, the
windows of the player, the options of it, the transport of it, the sound
of it, the list of the songs and the songs that are kept for later.

- the menu is made in `Src/Winamp/skin/skin_menu.mm`, and the test
  `tests/skin_menu_test.mm` looks for the parts of it that the client of
  windows has, so that a menu that loses one of them is caught;
- the menu of the name of the song opens with the right button of the
  mouse on the name of it, the same way the client of windows opens it,
  and it has the rate of the song in it;
- the menu of the other things with the list of the songs is flat, the
  same way the menu of the client of windows is flat;
- the menus open at the place of the button they belong to. The skin is
  drawn with its origin at the top left of the window, while the view of
  the window has its origin at the bottom left, so the place is turned
  over in `SkinMenuPlace` (`Src/Winamp/skin/skin_menu.mm`). The test
  `tests/skin_menu_place_test.mm` opens the menu of the player and looks
  at the place of it on the screen, and the test
  `tests/skin_menu_test.mm` looks at the place of a menu in a view.

### The plugins of the player — done

The client of windows lets the plugin that reads the songs and the plugin
that writes the sound be chosen.

- the page of the plugins of the window of the settings has the plugins of
  the folder of them in it, and the one that is chosen is written into the
  settings (`Src/macapp/preferences.mm`);
- the engine of the player reads the plugins that are chosen out of the
  settings (`Playback::setInputPlugin`, `Playback::setOutputPlugin`);
- the plugin that writes the sound has a window of its own, and the
  button of it in the page of the plugins opens that window;
- the plugin of the sound that goes into a file
  (`Src/Plugins/SDK/out_wave`) writes the sound of the player into a wave
  file, the same way the plugin of the client of windows does it.

### The name of a song of the list — done

The client of windows changes the file of a song of the list, and the name
of the song comes out of the new file.

- the window of the name of a song of the list has the old name of the
  file and the new one in it, the same way the window of the client of
  windows has them (`Src/macapp/main.mm`, `editPlaylistEntry`);
- the name and the time of the song are read out of the new file, and
  they are put into the list of the songs
  (`Playlist::setFile`, `SkinPlaylistWindow::setEntryFile`).

### The window of the video — done

The client of windows shows the picture of a song in a window of its own,
and the sound of the song comes out of the player itself.

- the window of the video is quiet, for the sound of the song comes out
  of the player, the same way the client of windows keeps the sound of a
  song in one place (`Src/macapp/video.mm`);
- the picture follows the sound, so the two are always at the same place
  of the song (`WinampVideoWindow::followSound`);
- the window of the video has the buttons of the play and of the pause,
  the button of the stop and the bar of the place of the song in it, and
  they act on the player;
- the song stops when the window of the video is closed, the same way the
  client of windows stops it;
- the page of the video of the preferences has the options of the window of
  the video in it: the video is wanted or not, the window of it opens by
  itself when the song plays, it goes away by itself when the song is
  over, the song stops when it is closed and it takes the size of the
  picture of the song (`Src/macapp/preferences.mm`,
  `WinampVideoWindow`);
- the window of the video takes the whole screen, the normal size, the
  half size or the double size, and the picture of it can be flipped
  vertically, with the menu of the window or with the keys of the
  keyboard, the same way the client of windows does it
  (`WinampVideoWindow`);
- the window of the video goes away by itself when the song is over, when
  the option of it is on, and the place of it is kept between the runs of
  the player (`WinampVideoWindow`, `Src/macapp/main.mm`).

### The names of a song that are made out of the name of its file — done

The client of windows has a button of the auto tag in the window that
changes the names of the song: the names of the song are made out of the
name of its file, the same way the client of windows does it when it tags
a song by itself.

- the button of the auto tag is in the window that changes the names of
  the song, and the names of the song are made out of the name of its
  file: the number of the song in the album of it, the one who made it
  and the name of it (`NamesFromFileName`,
  `Src/macapp/metadata.mm`).  The names of the client of windows that
  ask the service of Gracenote for them are not in the port.

### The picture of the album — done

The client of windows has a page of the artwork in the window of the
information of the song: the picture of the album is shown in it, and it
can be written into the file of the song, taken out of it, copied and
saved as a file of its own.

- the picture of the album of the song is read out of the file of it and
  it is shown in the window of the information of the song, the same way
  the client of windows shows it there
  (`TagReadPicture`, `Src/Winamp/skin/skin_window.mm`);
- the window of the information of the song has the kind of the file of
  the song and the number of the channels of it in it, the same way the
  client of windows has them in the page of the format of it;
- the window of the artwork has the picture of the album in it and the
  buttons that change it, that save it, that copy it and that take it
  out of the file of the song (`Src/Winamp/skin/skin_artwork.mm`);
- the picture of the album is written into the file of the song: it is in
  the tags of the second version of the format of the tags for the mp3,
  in the blocks of the metadata for the flac and in the comments for the
  ogg (`TagWritePicture`, `FlacPictureWrite`, `OggPictureWrite`).

The client of windows shows the picture of the album of the song in the
window of the information of the song.

- the picture is read out of the file of the song: the frame of the
  picture of the tags of the second version of the format, the block of
  the metadata of the flac and the comment of the block of the picture of
  the ogg (`TagReadPicture`);
- the picture is shown in the window of the information of the song
  (`SkinWindow::showFileInfo`).

### The names of a song — done

The client of windows has these names of a song in the window that
changes them: the number of the song in the album of it, the number of
the disc it is on, the beats of a minute of it, the name of the song, the
one who made it, the album it is in, the one who made the album, the year
it came out, the kind of the song, the remark of it, the one who wrote it
and the one who put it out.

- the window that changes the names of a song has all of them in it
  (`Src/macapp/metadata.mm`);
- the tags of the second version of the format, the comments of the flac
  and of the ogg are read out of the file with all of them in them, and
  they are written back into the file
  (`TagRead`, `TagWrite`, `FlacTagRead`, `FlacTagWrite`, `OggTagRead`,
  `OggTagWrite`).

### The page of the localization — done

The client of windows has a page of the preferences for the language of
the player: the language packs that are installed and the directory of
them.

- the page of the localization of the preferences has the language of the
  port in it and the note that there are no language packs to install,
  for the port is written in English (`Src/macapp/preferences.mm`).

### The names of the songs that are written — done

The client of windows has a page of the preferences for the names of the
songs: when the names of the tags of the files are read, the way the name
of a song is written out of them and the way the names of the files are
written.

- the page of the titles of the preferences has the four ways of reading
  the names of the tags in it, the format of the name of a song and the
  two switches of the names of the files
  (`Src/macapp/preferences.mm`);
- the name of a song is made out of the names of the tags, in the way the
  format says: the words of the format are the ones of the names of the
  tags, in between the marks of them, so "%artist% - %title%" is the name
  of the one who made the song and the name of it (`FormatSongTitle` in
  `Src/Winamp/playback/tag.cpp`);
- the names of the tags are read when the songs are put in the list, when
  they play or when they are looked at in the list, the same way the
  client of windows reads them (`Playback::titleOfFile`);
- the _ and the %20 of the names of the songs are written as spaces,
  when the client of windows does it.

### The file types — done

The client of windows has a page of the preferences for the kinds of the
files that the player reads.

- the page of the file types of the preferences has the kinds of the
  files that the player reads in it, the switch of the files that are
  opened with a double click and the note of the associations of the
  system (`Src/macapp/preferences.mm`);
- the files that are opened with a double click are put in the list of
  the songs, or they replace it, the same way the client of windows
  does it when the switch of it is off;
- the button of the page opens the system of macOS, so that the player
  can be chosen as the one that opens the files of the kinds that it
  reads.

### The sound that is played — done

The client of windows has a page of the preferences for the sound that is
played: the priority of the thread that plays it and the sound that is
put into one channel.

- the page of the playback of the preferences has the priority of the
  thread that plays the sound and the switch of the sound that is put
  into one channel in it (`Src/macapp/preferences.mm`);
- the sound is put into one channel before it is played, when the switch
  of it is on (`Playback::doSamples`);
- the thread that plays the sound has the priority of the one that is
  wanted, the same way the client of windows has it
  (`Src/Plugins/SDK/in_mac/main.mm`).  The 24 bits of the sound, the
  sound around and the dither are for the client of windows: the sound
  of the system has them;
- the song is opened in the thread of the sound, and not in the thread of
  the player, the same way the plugins of the input of the client of
  windows open the song in their own thread: a song on a share of the
  network can take a while to open, and the player must not be held up
  by it (the mouse of the player would be a spinning one for the time
  of it).  The song has to be there, so that the player can say at once
  that it cannot be played (`Src/Plugins/SDK/in_mac/main.mm`,
  `Src/Plugins/SDK/in_vorbis/main.mm` and
  `Src/Plugins/SDK/in_flac/main.mm`);
- the name of the song is not read out of the tags of the file again when
  the song plays, when the list of the songs has the name of it already:
  a file that is read twice is slow when it is on a share of the network
  (`Playback::hasTheNameOfTheSong`).

### The system — done

The client of windows is the program that opens the songs of the system.

- the player tells the system that it opens the songs, so that the songs
  of the finder open with it (`Src/macapp/Info.plist.in` and
  `application:openFiles:`).  The files of the kinds that the plugin of
  the input cannot read are left alone, the same way the client of
  windows leaves them.
- the icon of the player is the icon of the client of windows, and it is
  made out of it when the player is built (`Src/macapp/make-icon.cmake`),
  so that the icon of the player is in the dock of the system.
- the keys of the sound of the system are the hotkeys of the player, the
  same way the plugin of the hotkeys of the client of windows takes them
  (`Src/macapp/mediakeys.{h,mm}`): the play, the next, the previous, the
  fast forward and the rewind.  The keys of the sound of the system come
  to the player as the events of the system that carry the type of them,
  and the player listens for them with a tap of the session of the
  system.  The player takes no hot key of the system, for the hot keys
  of the system are the keys of the user: the keys of the sound of the
  system are not the letters Y and T of the keyboard, nor the numbers 1,
  2 and 3 of it, even though the numbers of them are the same.

### The tips of the windows — done

The client of windows shows the name of the thing that is under the mouse
of the user, when the switch of it is on.

- the tip is a window of its own that follows the mouse, and it comes
  after the mouse has been still for a moment
  (`Src/Winamp/skin/skin_tooltip.{h,mm}`).  The colours of it are the
  ones of the client of windows.
- the names of the things of the window of the player are the ones of
  the client of windows: the name of every button, of every bar and of
  the name of the song (`SkinTooltipForAction`).
- the window of the equalizer has the name of the volume in front of the
  bands, the frequency of every band and the names of the switches of it;
  the window of the list of the songs has the names of the buttons of
  the bottom of it.
- the switch of the tips is in the page of the player of the preferences
  and is kept between the runs (`ttips`).

### The windows that are put against each other — done

The client of windows puts the windows of the player against each other
when they are moved, so that they are in a row.

- the place of the window that is moved is put against the place of the
  other windows when they are near each other
  (`SkinWindow::snapRectToRect`).  The distance of the putting together
  is in the settings of the player (`snaplen`), and the switch of it is
  in the page of the player of the preferences (`snap`).  The key of the
  shift turns the switch of it around, the same way the client of
  windows does it.
- the windows of the player, of the equalizer and of the list of the
  songs are put against each other;
- a window that is put against the bottom of another one comes along
  with it when it is moved or when it changes its size, the same way the
  client of windows moves it (`SkinWindow::moveDockedWindows`).  A
  window that is rolled up into a bar is as high as a bar, so the
  windows that are put against it come closer to it: the equalizer and
  the list of the songs come under the window of the player when it is
  rolled up, and the list of the songs comes under the equalizer when it
  is rolled up.  A window that is not put against another one keeps the
  place it was put in.

### The plugins of the sound — done

The client of windows has plugins that change the sound of the song
before it is played.

- the libraries of them are opened the same way the client of windows
  opens them: the library has the way to get to the effects of it at
  the beginning of it (`DspPlugin`, `Src/Winamp/playback/dsp_plugin.{h,mm}`).
  The libraries are the ones of the client of windows: their names begin
  with `DSP_`.
- the effect that is chosen changes the sound of the song, the same way
  the client of windows lets it change it
  (`Playback::dspDoSamples`).
- the page of the sound effects of the preferences has the list of the
  libraries of them, the one that is chosen and the button that shows
  the window of the settings of the effect.

### The files of the equalizer — done

The client of windows reads the bands of the equalizer out of a file of
its own and writes them into one.

- the menu of the presets of the equalizer has the reading of a file and
  the writing of one in it ("From EQF..." and "To EQF..."), the same way
  the client of windows has them.  The file has the shape of the file of
  the client of windows: the name of it at the beginning and the preset
  that is named `Entry1` in it.
- the file of the presets of the equalizer has the same shape as the
  file of the client of windows (`Winamp.q1`), so that the presets can
  be moved from one to the other.

### The bands of the equalizer — done

The client of windows lets the bands of the equalizer be the ones of the
standard instead of the ones of its own.

- the picture of the window of the equalizer is the one of the standard
  bands when they are chosen, the same way the client of windows draws
  it (`eqmain_iso.bmp`), and the names of the bands in the tips of them
  are the ones of the standard.
- the switch of it is kept between the runs (`eq_frequencies`).

### The pointers of the mouse — done

The client of windows changes the pointer of the mouse over the places
of the windows that are taken with it.

- the pointers are the ones of the client of windows: they are read out
  of the files of the skin of the user (`VolBal.cur`, `Posbar.cur`,
  `Close.cur`, ...) and out of the ones that are built into the player
  (`LRSCROLL.CUR`, `DANGER.CUR`, `MOVE.CUR`, ...) when the skin does not
  have them of its own (`SkinCursorsLoad`,
  `Src/Winamp/skin/skin_cursor.{h,mm}`).  The place of the point of
  every one of them is the one that is in the file of it.
- the shape of the pointer is the one of the thing that is under the
  mouse: the window asks the client for it when the mouse moves over it,
  the same way the client of windows asks for it with the message of the
  cursor, and the client answers with the pointer of the place of the
  mouse (`SkinWindow::cursorSlot`, `SkinPanelWindow::cursorSlot`).
- the switch of it is in the page of the player of the preferences
  (`usecursors`).

### The little analyser of the list of the songs — done

The client of windows shows the sound in a little analyser at the right
of the bottom of the window of the list of the songs, when the window is
wide enough for it.

- the analyser is drawn in the same place that the client of windows
  draws it and shows the sound the same way the analyser of the window
  of the player shows it (`SkinPlaylistWindow::drawMiniAnalyser`).

### The bar of the title of the window — done

The skin has a bar of the title for the window of the player that is in
front and one for the window that is not, and the bar of a window that
is rolled up as well.

- the bar of the title is drawn out of the bitmap of the skin, the row of
  it depends on the window being in front or not
  (`SkinRenderer::drawTitleBar`, `SkinRenderer::drawShadeBar`);
- the window of the player is told when it comes to the front and when
  it goes back, the same way the client of windows is told with the
  message of the activation (`WASABIWindow::wasabiActivationChanged`,
  `SkinWindow::wndProc`).

### The secret word of the client of windows — done

The client of windows has a secret word: when it is written in the
window of the player, the bar of the title is drawn in another way.

- the word is `NULLSOFT`, and it is the same word as in the client of
  windows (`SkinWindow::wndProc`, the message of the character);
- the bar of the title is then drawn out of the other rows of the bitmap
  of the skin, the same way the client of windows draws it.

### The check of the code of the port — done

The code of the port is checked with the `antislop` tool, which looks for
the places that are left for later: the notes of a thing that is not
written yet, the stubs and the words that say that a thing is not sure.

- `.antislop.toml` — the settings of the check for this tree: the
  patterns are the ones of the tool, and the files that are read are the
  ones of the tool and the ones of the mac (`.mm`, `.m`, `.cxx`, `.cc`,
  `.hh`, `.inl`, `.ipp`), because the port is written in Objective-C++ and
  in C++: without them the check does not see the code of the port at
  all;
- the code of the port is free of the notes that the check looks for;
- the notes that are about the mac are gone out of the code of the client
  of windows as well, because the port is the client of windows on macOS
  now:
  - the tip of the windows is drawn by the player, which follows the
    events of the mouse, so the hover of the system of the client of
    windows has nothing to cancel on macOS
    (`Src/Wasabi/api/wnd/basewnd.cpp`);
  - the deferred callback of the api layer goes through the timer of the
    client of timers on macOS as well, the same way the client of
    windows does it (`Src/Wasabi/api/wnd/basewnd.cpp`);
  - the painting of the api layer uses the canvas of the mac, the same way
    the client of windows uses the one of the GDI
    (`Src/Wasabi/api/wnd/basewnd.cpp`);
  - the keys of the modifiers are the state of the whole session on
    macOS, which is what the client of windows reads with the
    asynchronous state (`Src/Wasabi/bfc/std_keyboard.cpp`);
  - the bounds of the displays are the whole area of the screen, the menu
    bar and the dock are not cut out of them, and the screens are counted
    out of the system of the window server instead of out of an array of
    a fixed size (`Src/Wasabi/bfc/wasabi_std.cpp`).

## The order

The settings come first because every window that comes after them has
settings of its own, and because a player that forgets the volume between
two runs feels broken. The window of the files comes before the window of
the settings because the settings window is of no use without the files.
The playlist comes before the information of the song because the song
that the information is about comes out of the playlist. The formats come
last of the features because the player reads and plays a song already: the
formats widen what it plays.

### The dialogs of the player — done

The windows of the player that the client of windows opens from its menu
are in the port:

- the window that says what the player is (the about box): the pages of
  the window of the client of windows are in it — the information of the
  player, the people that made it, the keys of the keyboard of it and
  the versions of it. The pages are shown with the buttons of the pages
  along the top of the window;
- the window of the information of the song: the page of the basic
  information of the song (the name of the file, the folder of it, and
  the rows of the information — the names of the song, the length of it,
  the sound of it, the format of it, the channels of it, the size of it,
  and the gain of the song and of the album when the song has them) and
  the page of the picture of the album of the song, the same way the
  client of windows has them;
- the window of the bookmarks: the bookmarks are in a list of them, with
  the name of the song and the way to it; the song that plays is added as
  a bookmark (the button of it), the name and the way of the bookmark
  that is chosen are changed in a window of its own (the button of the
  editing of it), the bookmark is taken out (the button of the delete of
  it) and the song of the bookmark plays;
- the window that asks for a place on the network (the Open Location
  window): the places that were used before are in a list in a field,
  the same way the client of windows has them; the place that is typed
  is put at the head of the list of the places that were used, the list
  is kept between the runs in the file of the settings of the player
  (the keys of the places in the section of the network), and the list
  is emptied with the button of the reset of it;
- the plugin of the sound that goes into a file (the wave file) keeps the
  name of the file it writes in it between the runs, in a file of its
  own in the place where the settings of the player are kept;
- the window of the list of the songs has the keys of the keyboard of
  the list: Ctrl+O reads the list of the songs, Ctrl+S writes it, and
  Ctrl+Shift+Delete takes the songs that are not there out of the list;
- the button of the files of the window of the player takes the place of
  the songs of the list and the songs that are chosen play, the same way
  the client of windows does it.  With the control key held down it opens
  a place on the network, and with the shift key held down it opens a
  folder of songs.  The commands of the menu of the list of the songs
  (Add file(s), Add folder, Add URL) leave the songs of the list alone,
  the same way the client of windows does it.

## What is not going to be ported

- the automation of COM and of ActiveX (Windows only);
- the DirectX and the Video for Windows of the original video;
- the plugins of the media library and the portable devices (they are
  about a store of music that macOS has its own way of doing);
- the encoders and the burners of the original (the disk image on macOS is
  made with the tools of the system).
