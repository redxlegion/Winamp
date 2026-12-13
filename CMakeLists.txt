cmake_minimum_required(VERSION 3.16)

project(Winamp
        VERSION 5.9.2
        DESCRIPTION "Winamp, ported to macOS"
        LANGUAGES C CXX OBJCXX)

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------

option(WINAMP_BUILD_APP "Build the Winamp desktop application" OFF)
option(WINAMP_BUILD_PLUGINS "Build the Wasabi plugin modules" OFF)

# The bundle of the player is made for the processors of both kinds of
# mac, so that it runs on any mac and not only on the one it is built on.
option(WINAMP_UNIVERSAL "Build the player for arm64 and x86_64" ON)

# The name of the signature of the bundle of the player.  Without one the
# bundle is signed with the signature of the machine that builds it, which
# is enough for it to run on any mac.
set(WINAMP_CODE_SIGN_IDENTITY "" CACHE STRING "The identity the bundle of the player is signed with")

# The bundle is sent to the notary of the apple, so that the gatekeeper of
# the system lets it run on a mac that is not the one it was built on.
option(WINAMP_NOTARIZE "Send the bundle of the player to the notary of the apple" OFF)
set(WINAMP_NOTARY_PROFILE "" CACHE STRING "The profile of the notary of the apple")

# The player runs on the macs of macOS 11 and of the ones after it, for
# the framework of the kinds of the files of the system came with it.
if(NOT CMAKE_OSX_DEPLOYMENT_TARGET)
  set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "The oldest mac the player runs on" FORCE)
endif()

if(APPLE AND WINAMP_UNIVERSAL AND NOT CMAKE_OSX_ARCHITECTURES)
  set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "The kinds of mac the player is made for" FORCE)
endif()

if(NOT APPLE)
  message(FATAL_ERROR "The CMake build of the player supports macOS only")
endif()

# ---------------------------------------------------------------------------
# The settings of the build
# ---------------------------------------------------------------------------

# The Wasabi code base predates C++17 and still uses the 'register' storage
# class specifier, so the whole tree is built as C++14.
set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_C_STANDARD 11)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "The kind of the build" FORCE)
endif()

# ---------------------------------------------------------------------------
# The layout of the tree
# ---------------------------------------------------------------------------

set(WINAMP_SRC_DIR ${CMAKE_CURRENT_SOURCE_DIR}/Src)

# Include roots shared by every target:
#   Src/Wasabi  -> <bfc/...> and <api/...>
#   Src         -> <replicant/...>
set(WINAMP_INCLUDE_DIRS
    ${WINAMP_SRC_DIR}/Wasabi
    ${WINAMP_SRC_DIR})

# The headers of the Wasabi framework still use the 'register' storage class
# specifier, which the compiler of the apple warns about.  The targets that
# use those headers take this option of their own, for the warning is of
# theirs and not of the whole tree.
add_library(winamp_no_deprecated_register INTERFACE)
target_compile_options(winamp_no_deprecated_register INTERFACE -Wno-deprecated-register)

# The pieces of the player that are written in Objective-C++ have their
# memory managed by the compiler.  They take the flag from this one place,
# so that every piece of the tree is built the same way.
add_library(winamp_arc INTERFACE)
target_compile_options(winamp_arc INTERFACE -fobjc-arc)

# The frameworks of the system that the pieces of the player are built with.
# They are written down in this one place and every target that needs one of
# them takes them from here.
add_library(winamp_apple_frameworks INTERFACE)
target_link_libraries(winamp_apple_frameworks INTERFACE
    "-framework AppKit"
    "-framework CoreFoundation"
    "-framework CoreGraphics"
    "-framework CoreText"
    "-framework Foundation"
    "-framework ImageIO"
    "-framework IOKit"
    "-framework QuartzCore")

# ---------------------------------------------------------------------------
# The pieces of the tree
# ---------------------------------------------------------------------------

add_subdirectory(Src/tataki)

# The library of the ogg and of the vorbis, which the plugin of the ogg
# and the names of the songs of the ogg both need.
add_subdirectory(Src/external_dependencies/libvorbis
                 ${CMAKE_BINARY_DIR}/external_dependencies/libvorbis)

# The library of the flac, which the plugin of the flac and the names of the
# songs of the flac both need.
add_subdirectory(Src/external_dependencies/libflac
                 ${CMAKE_BINARY_DIR}/external_dependencies/libflac)

add_subdirectory(Src/Wasabi)
add_subdirectory(Src/replicant)

# The classic skin of the desktop client and the engine that plays the songs.
add_subdirectory(Src/Winamp)

# The client is made after the plugins, for it puts them into its bundle.
if(WINAMP_BUILD_PLUGINS)
  add_subdirectory(Src/Plugins)
endif()

if(WINAMP_BUILD_APP)
  add_subdirectory(Src/macapp)
endif()

enable_testing()
add_subdirectory(tests)

# ---------------------------------------------------------------------------
# The packaging of the player
# ---------------------------------------------------------------------------
#
# The bundle of the player is made into a disk image and into a file that
# is unzipped, so that it can be given to other machines.
#
if(WINAMP_BUILD_APP)
  set(CPACK_PACKAGE_NAME "Winamp")
  set(CPACK_PACKAGE_VENDOR "Winamp")
  set(CPACK_PACKAGE_VERSION "${PROJECT_VERSION}")
  set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "${PROJECT_DESCRIPTION}")
  set(CPACK_PACKAGE_INSTALL_DIRECTORY "Winamp")
  set(CPACK_BUNDLE_NAME "Winamp")

  # The disk image that is made holds the bundle of the player, and the
  # icon of the applications of the system, to drag the bundle into.
  set(CPACK_GENERATOR "DragNDrop;ZIP")
  set(CPACK_DND_APPLICATIONS "Winamp")
  set(CPACK_DND_INSTALL_APPLICATIONS "Winamp")
  set(CPACK_DND_APPLICATIONS_DESTINATION "Applications")
  set(CPACK_DMG_FILE_NAME "Winamp-${PROJECT_VERSION}")
  set(CPACK_PACKAGE_FILE_NAME "Winamp-${PROJECT_VERSION}")
  # The bundle of the player is in the root of the file that is unzipped,
  # and not in a folder of its own.
  set(CPACK_INCLUDE_TOPLEVEL_DIRECTORY OFF)

  include(CPack)
endif()
