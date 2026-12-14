# Building the player for macOS

The player of this tree is the classic Winamp of Nullsoft, run on macOS.
It is made with CMake, and the pieces of it are the ones of the original
player: the framework of the client of windows (`Src/Wasabi`), the
drawing of it (`Src/tataki`), the player itself (`Src/macapp`) and the
classic client of windows (`Src/Winamp`), which is kept for the parts of
it that are not in the port yet.

## The tools that are needed

- macOS 11 or later.  The framework of the kinds of the files of the
  system came with macOS 11, and the player needs it.
- The tools of the command line of Xcode:

  ```sh
  xcode-select --install
  ```

- CMake 3.16 or later (`cmake --version`):

  ```sh
  brew install cmake
  ```

- Ninja (`brew install ninja`) or make.  Make is in the tools of Xcode,
  so there is nothing to install for it.
- Python 3, for the scripts of the tree that check the code
  (`BuildTools/clang-tidy.py` and `BuildTools/syntax-check.py`):

  ```sh
  brew install python
  ```

- The tools of the developers of LLVM, for the check of the code with
  clang-tidy.  The ones of Xcode are of the same kind, but are of the
  version of the system:

  ```sh
  brew install llvm
  ```

## The getting of the sources

The tree is the one of the original Winamp, with the port of it in it:

```sh
git clone <this repository>
cd winamp
```

The libraries of the ogg and of the flac, which the plugins of them
need, are in the tree (`Src/external_dependencies/libvorbis` and
`Src/external_dependencies/libflac`), and they are a part of the
repository, so a clone of the tree has them.  The chapter below says
what the build needs and where it is to be had.

## The dependencies of the build

The build needs three kinds of things: the tools of the command line,
the frameworks of the system and the libraries of the ogg and of the
flac.

### The frameworks of the system

They are a part of macOS, so there is nothing to install for them.

| Framework | What it is used for |
|---|---|
| AppKit | the windows of the player, the menus and the settings |
| Foundation | the strings, the collections and the files |
| CoreFoundation | the pieces of the system that are below Foundation |
| CoreGraphics | the drawing of the windows |
| CoreText | the drawing of the text |
| ImageIO | the reading of the pictures of the skins and of the albums |
| QuartzCore | the layers of the drawing |
| IOKit | the parts of the system that the sound of the system is built on |
| AudioToolbox | the reading of the sound files |
| CoreAudio | the playing of the sound |
| Network | the streams of the internet |
| AVFoundation | the window of the video |
| Carbon | the parts of the system that the client of windows uses |
| UniformTypeIdentifiers | the kinds of the files of the system |

### The libraries of the ogg and of the flac

| Library | What it is for | Where it comes from |
|---|---|---|
| libogg 1.3.5 | the container of the ogg | <https://gitlab.xiph.org/xiph/ogg> |
| libvorbis 1.3.7 | the sound of the ogg | <https://github.com/xiph/vorbis> |
| libFLAC 1.4.3 | the sound of the flac | <https://gitlab.xiph.org/xiph/flac> |

The sources of them are in the tree, in `Src/external_dependencies/libvorbis`
and in `Src/external_dependencies/libflac`, and they are a part of the
repository, so the build needs nothing from the network.

Only the parts of them that the player needs are in the tree: the ogg
itself, the decoder of the vorbis, and the decoder and the metadata of
the flac.  The encoders are not there, for the player does not write
songs.  The README of each folder says what is kept and what is not.

If the folders are gone, they are put back out of the repository:

```sh
git checkout -- Src/external_dependencies/libvorbis Src/external_dependencies/libflac
```

They are needed by the build: without them the setting up of it stops
with the words *add_subdirectory given source ... which is not an
existing directory*, and the plugins of the ogg and of the flac cannot
be made.

To take them from the place they come from instead, the sources of the
versions of the table above are fetched:

```sh
git clone --depth 1 --branch v1.3.5 https://gitlab.xiph.org/xiph/ogg /tmp/ogg
git clone --depth 1 --branch v1.3.7 https://github.com/xiph/vorbis /tmp/vorbis
git clone --depth 1 --branch 1.4.3 https://gitlab.xiph.org/xiph/flac /tmp/flac
```

and the files that the `CMakeLists.txt` of the folder names are put in
it — the lists are in `Src/external_dependencies/libvorbis/CMakeLists.txt`
and in `Src/external_dependencies/libflac/CMakeLists.txt`.  The flac
comes as it is in the sources of the upstream.  The ogg and the vorbis
are put in the folder `Src/external_dependencies/libvorbis` the way the
list of it wants them: the sources of the ogg in `ogg`, the sources of
the vorbis in `vorbis`, and the headers of them in `include/ogg` and in
`include/vorbis`.  In the sources of the upstream the ogg is in `src/`,
the vorbis in `lib/` and the flac in `src/libFLAC/`.

### The other trees of the libraries

The tree carries other libraries as well, for the client of windows:
`cpr`, `giflib`, `libmp4v2`, `openmpt-trunk`, the Intel IPP and the
DirectX SDK of the microsoft.  The build of macOS does not use any of
them, so they are not needed for it.

## The build of the player

### The options

| Option | What it does | The default |
|---|---|---|
| `WINAMP_BUILD_APP` | Makes the bundle of the player (`Winamp.app`) | `OFF` |
| `WINAMP_BUILD_PLUGINS` | Makes the plugins that the player loads (`in_mac`, `in_vorbis`, `in_flac`, `coverdirectory`, `plLoadEx`, `out_coreaudio`, `out_wave`, `out_disk`, `out_null`) | `OFF` |
| `WINAMP_UNIVERSAL` | Makes the bundle for the processors of both kinds of mac, so that it runs on any mac | `ON` |
| `WINAMP_CODE_SIGN_IDENTITY` | The name of the identity that the bundle is signed with | *none* |
| `WINAMP_NOTARIZE` | Sends the bundle to the notary of the apple, for the gatekeeper of the system lets it run on a mac that is not the one it was built on | `OFF` |
| `WINAMP_NOTARY_PROFILE` | The name of the profile of the notary of the apple | *none* |

Without a signature of its own the bundle is signed with the signature
of the machine that builds it, which is enough for it to run on that
machine.

### The steps

```sh
cmake --preset release
cmake --build --preset release
```

The presets are in `CMakePresets.json`.  The release preset builds the
player and its plugins, the debug preset builds them with the symbols of
them, and the libraries preset builds only the parts of the tree without
the player.  To make the player for the processors of both kinds of mac
only, the architectures are given to CMake:

```sh
cmake --preset release -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64"
```

The bundle of the player is then in `build/Src/macapp/Winamp.app`, and it
can be run from there:

```sh
open build/Src/macapp/Winamp.app
```

The bundle is checked to be of 64 bits only when it is built, for the
machines of macOS of both kinds are of 64 bits.  The look is made by
`build/Src/macapp/check-64bit.cmake` and it says what it found at the end
of the build.

### The pieces of the bundle

| Where | What is in it |
|---|---|
| `build/Src/macapp/Winamp.app` | The player itself |
| `build/Src/macapp/Winamp.app/Contents/PlugIns` | The plugins that the player loads |
| `build/plugins` | The plugins before they are put into the bundle |
| `build/tests` | The tests of the player |

## The tests

The tests are made with the build and are run with `ctest`:

```sh
ctest --test-dir build --output-on-failure
```

There are 51 of them.  The one of the windows of the player
(`wnd_interaction`) needs a session of the system with a window in it, so
it is left out when the tests are run without one.

Two of them need the session of the system to be open: `media_keys`,
which puts a key of the sound of the system into the system and waits
for the player to be told of it, and `apple_files`, which asks the
finder to make a shortcut.  A screen that is locked does not give the
events of the system to the process of the user, and the finder does
not answer, so those two parts are left out when the session is locked
and the tests say so.

The tests of the keys of the keyboard are worth knowing about:
`wnd_key_focus` checks that the keys of the user only reach the window
that has them, so that the player does not take the letters of the user
while he is writing in another application.

## The check of one file

The build writes down the command of the compiler for every file of it in
`build/compile_commands.json`.  The script
`BuildTools/syntax-check.py` takes those commands and asks the compiler to
look at the source alone, which is the quick way to see whether one file
stands up:

```sh
python3 BuildTools/syntax-check.py skin_window.mm
```

Without a name the whole tree is looked at.  The exit code is zero when
every file was free of errors.

## The check of the code with clang-tidy

The code is looked at with `clang-tidy` as well, which is a part of the
tools of the developers of LLVM (`brew install llvm`, or the tools of
Xcode).  The script `BuildTools/clang-tidy.py` takes the commands of the
build and looks at the files of the port with them:

```sh
python3 BuildTools/clang-tidy.py build
```

The names of the files that are looked at can be given after the
directory of the build, and the whole tree of the build is looked at
with `--all`:

```sh
python3 BuildTools/clang-tidy.py build skin_window.mm skin_playlist_window.mm
```

The checks that are made are in the file `.clang-tidy` of the tree.  They
follow the code of the client of windows: the names of the functions have
the first letter in upper case, and the checks that want the code to be
modern C++ are left out, for the player is the client of windows of the
tree, written in the C of it.  The checks that are left out are the ones
that do not fit the code of the client of windows, and the file says why
each one of them is not made.

The script gives the number of the findings at the end, and its exit
code is not zero when there is one of them, so it can be a part of the
loop of the building:

```sh
python3 BuildTools/clang-tidy.py build || exit 1
```

The build of the player is a build of two kinds of mac at once, and the
compiler of clang-tidy takes one kind of them at a time, so the script
makes the commands of the build into ones of one kind.

## The packages: the *.dmg and the *.zip

The two of them are made with `cpack`, which takes the bundle of the
player out of the build and puts it in the two of them:

```sh
cmake --build --preset release --target package
```

That makes both of them at once:

- `build/Winamp-5.9.2.dmg` — the disk image that holds the bundle of the
  player and the icon of the applications of the system, to drag the
  bundle into the folder of the applications;
- `build/Winamp-5.9.2.zip` — the same bundle in a file that is unzipped,
  with the bundle in the root of it.

To make only one of them, the generator is given to `cpack`:

```sh
cpack --config build/CPackConfig.cmake -G DragNDrop -B build   # the .dmg
cpack --config build/CPackConfig.cmake -G ZIP -B build           # the .zip
```

The name of the packages comes from the version of the player in
`CMakeLists.txt` (`PROJECT_VERSION`), so both of them are named
`Winamp-<version>`.

The packages are made of the bundle that is in the build, so the build
has to be made before them.

## The signature and the notarization

For the bundle to run on a mac that is not the one it was built on, it
has to be signed with the identity of a developer of apple and sent to
the notary of the apple:

```sh
cmake --preset release \
      -DWINAMP_CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
      -DWINAMP_NOTARIZE=ON \
      -DWINAMP_NOTARY_PROFILE="your-notary-profile"
cmake --build --preset release
```

The profile of the notary is made once with the tool of the notary:

```sh
xcrun notarytool store-credentials "your-notary-profile" \
    --apple-id "you@example.com" --team-id TEAMID --password
```

Without `WINAMP_NOTARIZE` the bundle is signed and stapled, but it is not
sent to the notary, so the gatekeeper of the system asks the user to let
it through the first time it is run on another mac.

## The problems that may come

- **The bundle is not made** — the option `WINAMP_BUILD_APP` is not `ON`,
  or the tree of `Src/macapp` is not there.
- **The plugins are not made** — the option `WINAMP_BUILD_PLUGINS` is not
  `ON`.  The libraries of the ogg and of the flac are needed by the build
  itself, so the setting up of it stops when they are not in the tree;
  the chapter of the dependencies above says how to put them back.
- **The build says that the frameworks are not there** — the tools of the
  command line of Xcode are not installed (`xcode-select --install`).
- **The build says that the version of CMake is too old** — CMake 3.16 or
  later is needed.
- **The bundle does not run on another mac** — it is not signed with the
  identity of a developer and notarized, so the gatekeeper of the system
  stops it.  See the chapter above about that.
- **The keys of the keyboard are taken while the user is writing in
  another application** — the guard of them is in
  `Src/Wasabi/bfc/platform/apple/std_wnd.mm`: the keys are only given to
  the window when the window has the keyboard and the application is in
  front.  The test `wnd_key_focus` holds that guard in place.
