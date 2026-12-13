
# Winamp

## macOS port

The Win32 foundation of the player is being ported to macOS with CMake.  The
layers that the user interface is built on are ported and run on macOS:

| Layer | Directory | macOS backend |
| --- | --- | --- |
| `bfc` - base foundation classes | `Src/Wasabi/bfc` | POSIX, CoreFoundation |
| `replicant` - component framework | `Src/replicant` | POSIX |
| `tataki` - 2D drawing | `Src/tataki` | CoreGraphics, CoreText |
| `Wasabi::Std::Wnd` - window abstraction | `Src/Wasabi/bfc/platform/apple` | AppKit |
| `Wasabi` - plugin API layer | `Src/Wasabi/api` | Cocoa |

The api layer keeps the Win32 message model: the Cocoa backend translates the
AppKit events into the same window messages and hands them to the window
procedure of the Wasabi window, so the window classes, the skin rendering and
the popup menus work the same on both platforms.

### The desktop client

The main window of the desktop client is ported as well.  It is drawn by the
skin renderer, which puts the bitmaps of a skin together the same way the
client of windows does:

| Part | Directory |
| --- | --- |
| the GDI of the windows that the drawing needs | `Src/Winamp/platform/mac` |
| the skin renderer | `Src/Winamp/skin` |
| the window of the player | `Src/Winamp/skin/skin_window.mm` |

The places of the pieces of the window, the places the mouse reacts to and the
shape of the window from `region.txt` are the ones of the client of windows,
and the tests compare the drawing with the bitmaps of the skin piece by piece.

The buttons of the title bar do what they do in the client of windows: the
button of the menu opens the menu of the player, the button that rolls the
window up makes a bar of it with the time of the song on it, the button that
makes the window smaller sends it to the dock, and the button that closes it
ends the player.  The name of the song scrolls in its place when it is too
long for it, and the bar of the place in the song shows the place of the
song and seeks it when it is dragged.

A skin is a directory with the bitmaps of the window in it, or a file with the
extension `wsz`, which is an archive of the same kind as a zip file.  The
archive is unpacked and the skin is read out of it.

The skin that is built into the player is the one in `Src/Winamp/resource`.
Its `main.bmp`, `pledit.bmp` and `eqmain.bmp` are the ones of the classic
skin `base-2.91`, so the windows are drawn the way the client of windows
draws them.  The name of the song in the window of the player is written
with a font of the system, the same way the client of windows writes it;
the option "Use the font of the skin for the title" in the settings of the
player writes it with the font of the skin instead, the way the client of
windows does it when the option of it is on.

### The sound

The player plays the songs with the plugins, the same way the client of
windows does it: an input plugin reads the song and gives the sound to an
output plugin, which plays it on the device of the sound card.

| Plugin | Directory | What it does |
| --- | --- | --- |
| `in_mac` | `Src/Plugins/SDK/in_mac` | reads the song with AudioToolbox |
| `out_coreaudio` | `Src/Plugins/SDK/out_coreaudio` | plays the sound with CoreAudio |

The engine that drives them is in `Src/Winamp/playback`.  The songs are
played when they are dropped on the window of the player, and the buttons of
the transport, the bar of the volume and the bar of the place in the song
work the same as in the client of windows.

### The equalizer and the playlist

The equalizer and the playlist are windows of their own, the same way they
are in the client of windows.  They are opened with the buttons of the main
window or with the menu of the player, and they come under the window of the
player.

| Part | Directory |
| --- | --- |
| the window that the player opens | `Src/Winamp/skin/skin_panel_window.mm` |
| the equalizer | `Src/Winamp/skin/skin_equalizer_window.mm` |
| the playlist | `Src/Winamp/skin/skin_playlist_window.mm` |
| the bands and the sound of them | `Src/Winamp/playback/equalizer.cpp` |
| the list of the songs | `Src/Winamp/playback/playlist.cpp` |

The equalizer is drawn out of `eqmain.bmp` of the skin, with the sliders, the
switches and the curve of the bands in the places of the client of windows.
The sound of the bands is made by the library of the client of windows
(`eq10dsp`), and the plugin of the input gives the samples to the player
before it plays them, the same way the client of windows does it.

The playlist is drawn out of `pledit.bmp` of the skin.  The songs are written
with the font of the skin, or with a font of the system when the skin has no
font of its own, and the colours of them come out of `pledit.txt`.  The
songs are chosen with the mouse, and a song that is chosen twice plays.

The buttons of the bottom of the playlist open a stack of the things that
they can do, the same way the client of windows opens them.  The stack
grows above the button, and every thing of it is eighteen pixels high.
The stack is drawn out of the bitmap of the skin.

| Button | The things of the stack, from the button up |
| --- | --- |
| `ADD` | the songs are chosen with a panel of the system · the folder is put in the list · the place on the network is opened |
| `REM` | the songs that are chosen are taken out of the list · the songs that are chosen are taken out of the disk · the list is emptied · the things that are done with the files of the songs |
| `SEL` | all the songs of the list are chosen · none of the songs are chosen · the songs that are chosen are let go |
| `MISC` | the other things that are done with the list · the information of the songs · the ways the songs can be put in order |
| `LIST` | the list of the songs is read · the list of the songs is written · the list is emptied |

The things of the stack are done when the mouse is pressed on the thing,
and the stack is closed.  The right button of the mouse opens the menu of
the button, the same way the client of windows opens it.

The button of the presets of the equalizer opens the menu of the presets of
the equalizer when the mouse is pressed on it, and it is drawn in the way
that a button that is pressed is drawn.

### Building

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
      -DWINAMP_BUILD_APP=ON -DWINAMP_BUILD_PLUGINS=ON
cmake --build build
ctest --test-dir build
```

The build produces `libbfc.a`, `libtataki.a`, `libreplicant_nu.a`,
`libreplicant_nx.a` and `libwasabi.a`, the plugins as dylibs in
`build/plugins` and the application as `build/Src/macapp/Winamp.app`.

The bundle of the player holds everything it needs: the plugins are in
`Contents/PlugIns` and the skin that is built into it is in
`Contents/Resources/skins`.  Nothing of the tree of the build is needed to
run it, so the bundle can be copied to any mac and be run there.

The bundle is made for the processors of both kinds of mac, so that it runs
on the macs of the kind of the apple silicon and on the ones of the kind of
the intel.  The build of only one kind of them is made with
`-DWINAMP_UNIVERSAL=OFF`.

Every piece of code of the bundle is of 64 bits, for the macs of both kinds
are of 64 bits.  The build looks at the bundle when it is made, and it
fails when a piece of code of it is of 32 bits or when it is not made for
both kinds of the macs (`Src/macapp/check-64bit.cmake`).  The same look is
made by the test `bundle_64bit`.

### Running

```sh
open build/Src/macapp/Winamp.app
```

The player can also be started from a terminal, which shows what it loads:

```sh
build/Src/macapp/Winamp.app/Contents/MacOS/Winamp
```

A skin of its own is given as the first thing that is not a switch, either as
a directory or as an archive:

```sh
build/Src/macapp/Winamp.app/Contents/MacOS/Winamp ~/skins/base-2.91.wsz
```

A song is played when it is dropped on the window of the player.  A song can
also be named on the command line:

```sh
build/Src/macapp/Winamp.app/Contents/MacOS/Winamp ~/music/a-song.mp3
```

`--snapshot <file>` photographs the window that is on the screen, so the
drawing of the window server can be checked as well.  The windows of the
equalizer and of the playlist are photographed with it when they are open.

`--preferences <page>` photographs the page of the preferences that is
named (`player`, `skins`, `playlist`, `plugins`, `video`, `titles`,
`playback`, `filetypes` or `localization`), `--metadata` photographs the
window that changes the names of the song that plays, `--fileinfo`
photographs the window of the information of the song and `--artwork`
photographs the window of the artwork of it.

`--equalizer` and `--playlist` open the windows of the equalizer and of the
playlist when the player starts.

### Packaging

The bundle of the player is made into a disk image and into a file that is
unzipped, so that it can be given to other machines:

```sh
cmake --build build --target package
```

The two of them are in the folder of the build: `Winamp-<version>.dmg` is
the disk image, and `Winamp-<version>.zip` is the file that is unzipped.
The disk image holds the bundle and the icon of the applications of the
system, to drag the bundle into it.

The bundle is signed with the signature of the machine that builds it, which
is enough for it to run on any mac.  A bundle that is given to other people
is signed with the identity of a developer and is sent to the notary of the
apple, for the gatekeeper of the system lets it run on a mac that is not the
one it was built on:

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
      -DWINAMP_BUILD_APP=ON -DWINAMP_BUILD_PLUGINS=ON \
      -DWINAMP_CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
      -DWINAMP_NOTARIZE=ON -DWINAMP_NOTARY_PROFILE=your-profile
```

The profile of the notary is made with the notary of the apple of the
system:

```sh
xcrun notarytool store-credentials your-profile \
      --apple-id you@example.com --team-id TEAMID --password <app-specific-password>
```

### Tests

`ctest` runs the tests of the port:

| Test | What it checks |
| --- | --- |
| `bfc_smoke` | the base foundation classes |
| `wnd_event_delivery` | the window procedure gets the paint message |
| `wnd_interaction` | the mouse events reach the window procedure |
| `wnd_drop` | the files that are dropped on the window reach it |
| `plugin_load` | the plugins are loaded the way the player loads them |
| `client_drop` | a song that is dropped on the window plays |
| `client_snapshot` | the window of the player is drawn |
| `client_snapshot_opaque` | the window on the screen is opaque |
| `playback` | the engine plays the song and knows what it is |
| `skin_render` | the skin renderer draws the window |
| `skin_render_opaque` | the window of the skin is opaque |
| `skin_sprite` | the pieces of the window are in the places of the client |
| `skin_mouse` | the controls of the skin react to the mouse |
| `skin_archive` | the skins that come as an archive are unpacked |
| `skin_region` | the shape of the window comes from the region of the skin |
| `skin_window_shape` | the window of the player has the shape of the skin |
| `skin_windows` | the equalizer and the playlist are drawn and react to the mouse |

### Not ported yet

* the other windows of the player (the options, the preferences and the
  dialogs of the plugins)
* most of the plugins (`Src/Plugins`) and the components (`Src/Components`)
* the parts of the api layer that are marked with `#warning port me` in the
  sources (drag and drop registration, some string conversions, the profiler)

## About

Winamp is a multimedia player launched in 1997, iconic for its flexibility and wide compatibility with audio formats. Originally developed by Nullsoft, it gained massive popularity with still millions of users. Its development slowed down, but now, its source code was opened to the community, allowing developers to improve and modernize the player to meet current user needs.

It really whips the llama's ass.

## Usage

Building of the Winamp desktop client is currently based around Visual Studio 2019 (VS2019) and Intel IPP libs (You need to use exactly v6.1.1.035). There are different options of how to build Winamp:

1. Use the `build_winampAll_2019.cmd` script file that makes 4 versions x86/x64 (Debug and Release). In this case, Visual Studio IDE is not required.
2. Use the `winampAll_2019.sln` file to build and debug in Visual Studio IDE.

### Dependencies

#### libdiscid

We take libdiscid from https://github.com/metabrainz/libdiscid/tree/v0.6.2, copy it in /Src/external_dependencies/libdiscid-0.6.2/

#### libvpx

We take libvpx from [https://github.com/ShiftMediaProject/libvpx](https://github.com/ShiftMediaProject/libvpx), modify it, and pack it to archive.
Run `unpack_libvpx_v1.8.2_msvc16.cmd` to unpack.

#### libmpg123

We take libmpg123 from [https://www.mpg123.de/download.shtml](https://www.mpg123.de/download.shtml), modify it, and pack it to archive.
Run `unpack_libmpg123.cmd` to unpack and process the DLLs.

#### OpenSSL

You need to use `openssl-1.0.1u`. For that, you need to build a static version of these libs.
Run `build_vs_2019_openssl_x86.cmd` and `build_vs_2019_openssl_64.cmd`.

To build OpenSSL, you need to install:

- 7-Zip ([https://www.7-zip.org/](https://www.7-zip.org/)) – Licensed under the GNU LGPL.
- NASM ([https://www.nasm.us/](https://www.nasm.us/)) – Licensed under the 2-Clause BSD License.
- Perl ([https://www.perl.org/](https://www.perl.org/)) – Licensed under the Artistic License or GPL.

#### DirectX 9 SDK

We take DirectX 9 SDK (June 2010) from Microsoft, modify it, and pack it to archive.
Run `unpack_microsoft_directx_sdk_2010.cmd` to unpack it.

#### Microsoft ATLMFC lib fix

In file `C:\Program Files (x86)\Microsoft Visual Studio\2019\Community\VC\Tools\MSVC\14.24.28314\atlmfc\include\atltransactionmanager.h`

Go to line 427 and change from:

```cpp
return ::DeleteFile((LPTSTR)lpFileName);
```

to:

```cpp
return DeleteFile((LPTSTR)lpFileName);
```

#### Intel IPP 6.1.1.035

We take Intel IPP 6.1.1.035, modify it, and pack it to archive.

Run `unpack_intel_ipp_6.1.1.035.cmd` to unpack it.

### Build Tools

Several external build tools are required to build Winamp. These tools are not bundled directly into the repository to comply with their respective licenses. You will need to download them separately from the following links:

- **7-Zip Portable**: Download from [https://www.7-zip.org/](https://www.7-zip.org/)  
  License: GNU LGPL

- **Git**: Download from [https://git-scm.com/download/win](https://git-scm.com/download/win)  
  License: GNU GPL v2

- **TortoiseSVN**: Download from [https://tortoisesvn.net/downloads.html](https://tortoisesvn.net/downloads.html)  
  License: GNU GPL v2

Make sure to install these tools as part of your build environment. You may need to modify the build scripts to reflect the correct paths to these tools on your system.
