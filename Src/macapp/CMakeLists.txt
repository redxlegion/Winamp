# ---------------------------------------------------------------------------
# Winamp for macOS - the desktop client
#
# The window of the desktop client, drawn by the skin renderer out of the
# bitmaps of a skin.
#
# The client is made as a bundle of the macOS that holds everything it
# needs: the plugins of the player, the skin that is built into it and
# the icon.  A bundle like that can be copied to any machine and be run
# there, for it does not need anything of the tree of the build.
# ---------------------------------------------------------------------------

add_executable(winamp-mac MACOSX_BUNDLE
    main.mm
    preferences.mm
    jump.mm
    bookmarks.mm
    metadata.mm
    video.mm
    search.mm
    mediakeys.mm
    about.mm
    openlocation.mm)

target_include_directories(winamp-mac PRIVATE
    ${WINAMP_INCLUDE_DIRS}
    ${WINAMP_SRC_DIR})

target_link_libraries(winamp-mac PRIVATE
    winamp_config
    winamp_skin
    winamp_apple_frameworks
    winamp_arc
    "-framework AVFoundation"
    "-framework Carbon"
    "-framework UniformTypeIdentifiers")

set_target_properties(winamp-mac PROPERTIES
    OUTPUT_NAME "Winamp"
    MACOSX_BUNDLE_BUNDLE_NAME "Winamp"
    MACOSX_BUNDLE_GUI_IDENTIFIER "org.winamp.client"
    MACOSX_BUNDLE_BUNDLE_VERSION "5.9.2"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "5.9.2"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in")

# the places of the things that are in the bundle
set(WINAMP_BUNDLE_PLUGINS "$<TARGET_BUNDLE_DIR:winamp-mac>/Contents/PlugIns")
set(WINAMP_BUNDLE_SKINS "$<TARGET_BUNDLE_DIR:winamp-mac>/Contents/Resources/skins")

# the icon of the player is the icon of the client of windows
set(WINAMP_ICON_SOURCE "${WINAMP_SRC_DIR}/Winamp/resource/WinampIcon.ico")
set(WINAMP_ICON_OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/winamp.icns")

add_custom_command(
  OUTPUT "${WINAMP_ICON_OUTPUT}"
  COMMAND ${CMAKE_COMMAND}
    -DWINAMP_ICON_SOURCE=${WINAMP_ICON_SOURCE}
    -DWINAMP_ICON_OUTPUT=${WINAMP_ICON_OUTPUT}
    -DCMAKE_BINARY_DIR=${CMAKE_BINARY_DIR}
    -P "${CMAKE_CURRENT_SOURCE_DIR}/make-icon.cmake"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/make-icon.cmake"
  COMMENT "Making the icon of the player")

add_custom_target(winamp-icon DEPENDS "${WINAMP_ICON_OUTPUT}")
add_dependencies(winamp-mac winamp-icon)

# the skin that is built into the player
target_compile_definitions(winamp-mac PRIVATE
    WINAMP_BUILTIN_SKIN="${WINAMP_SRC_DIR}/Winamp/resource")

# the plugins are loaded from the plugin directory of the build, when the
# player is run out of the bundle
target_compile_definitions(winamp-mac PRIVATE
    WINAMP_PLUGIN_DIR="${CMAKE_BINARY_DIR}/plugins")

# ---------------------------------------------------------------------------
# The bundle of the player
# ---------------------------------------------------------------------------

# the plugins of the player are in the bundle, so that they are found on
# any machine the bundle is copied to
get_property(WINAMP_PLUGIN_TARGETS GLOBAL PROPERTY WINAMP_PLUGIN_TARGETS)

# the skin that is built into the player is in the bundle too, for the
# player needs it when the skin of the user does not have all of it
file(GLOB WINAMP_BUILTIN_SKIN_FILES "${WINAMP_SRC_DIR}/Winamp/resource/*")

set(WINAMP_BUNDLE_COMMANDS
  COMMAND ${CMAKE_COMMAND} -E make_directory "${WINAMP_BUNDLE_PLUGINS}"
  COMMAND ${CMAKE_COMMAND} -E make_directory "${WINAMP_BUNDLE_SKINS}"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
          ${WINAMP_BUILTIN_SKIN_FILES} "${WINAMP_BUNDLE_SKINS}"
  COMMAND ${CMAKE_COMMAND} -E copy "${WINAMP_ICON_OUTPUT}"
          "$<TARGET_BUNDLE_CONTENT_DIR:winamp-mac>/Resources/winamp.icns")

if(WINAMP_PLUGIN_TARGETS)
  foreach(plugin ${WINAMP_PLUGIN_TARGETS})
    list(APPEND WINAMP_BUNDLE_COMMANDS
      COMMAND ${CMAKE_COMMAND} -E copy "$<TARGET_FILE:${plugin}>"
              "${WINAMP_BUNDLE_PLUGINS}/$<TARGET_FILE_NAME:${plugin}>")
  endforeach()
endif()

# the directory of the plugins of the visualiser is in the bundle, for the
# plugins of them are put in it
list(APPEND WINAMP_BUNDLE_COMMANDS
  COMMAND ${CMAKE_COMMAND} -E make_directory
          "${WINAMP_BUNDLE_PLUGINS}/vis")

# the bundle is filled every time the build is made, for the plugins of
# it are made on their own and the bundle would keep the older ones
add_custom_target(winamp-bundle ALL
  ${WINAMP_BUNDLE_COMMANDS}
  DEPENDS winamp-mac ${WINAMP_PLUGIN_TARGETS}
  COMMENT "Putting the plugins and the skin of the player into the bundle")

# the plugins are signed before the bundle is, for the signature of the
# bundle covers them

# the name of the signature of the bundle.  Without one, the bundle is
# signed with the signature of the machine that builds it, which is
# enough for it to run on any machine.
if(WINAMP_CODE_SIGN_IDENTITY)
  # the hardened runtime is needed for the bundle to be notarized, and
  # the notarization is needed for the gatekeeper of the system to let
  # the bundle run on a machine that is not the one it was built on
  set(WINAMP_SIGN_OPTIONS --options runtime --timestamp)
else()
  set(WINAMP_CODE_SIGN_IDENTITY "-")
  # the hardened runtime would not let the plugins of the bundle be
  # loaded, for the signature of the machine that builds the bundle is
  # of no use to the plugins that are in it
  set(WINAMP_SIGN_OPTIONS --timestamp=none)
endif()

set(WINAMP_SIGN_COMMANDS)
if(WINAMP_PLUGIN_TARGETS)
  foreach(plugin ${WINAMP_PLUGIN_TARGETS})
    list(APPEND WINAMP_SIGN_COMMANDS
      COMMAND codesign --force ${WINAMP_SIGN_OPTIONS}
              --sign "${WINAMP_CODE_SIGN_IDENTITY}"
              "${WINAMP_BUNDLE_PLUGINS}/$<TARGET_FILE_NAME:${plugin}>")
  endforeach()
endif()

list(APPEND WINAMP_SIGN_COMMANDS
  COMMAND codesign --force ${WINAMP_SIGN_OPTIONS}
          --sign "${WINAMP_CODE_SIGN_IDENTITY}"
          "$<TARGET_BUNDLE_DIR:winamp-mac>")

add_custom_target(winamp-sign ALL
  ${WINAMP_SIGN_COMMANDS}
  DEPENDS winamp-bundle
  COMMENT "Signing the bundle of the player")

# the bundle has to be of 64 bits only, for the machines of macOS of
# both kinds are of 64 bits.  The look is made every time the bundle is
# built, for the plugins of it are made on their own.
add_custom_target(winamp-check-64bit ALL
  COMMAND ${CMAKE_COMMAND}
    -DWINAMP_BUNDLE=$<TARGET_BUNDLE_DIR:winamp-mac>
    -DWINAMP_ARCHS=${CMAKE_OSX_ARCHITECTURES}
    -P "${CMAKE_CURRENT_SOURCE_DIR}/check-64bit.cmake"
  DEPENDS winamp-sign
  COMMENT "Looking at the pieces of code of the bundle of the player")

# the bundle is sent to the notary of the apple, for the gatekeeper of
# the system lets the bundle run on a machine that is not the one it
# was built on
if(WINAMP_NOTARIZE)
  if(NOT WINAMP_CODE_SIGN_IDENTITY)
    message(FATAL_ERROR
      "The bundle can only be notarized when it is signed with the "
      "identity of a developer")
  endif()
  if(NOT WINAMP_NOTARY_PROFILE)
    message(FATAL_ERROR
      "The name of the profile of the notary of the apple is needed "
      "for the notarization")
  endif()

  add_custom_target(winamp-notarize ALL
    COMMAND xcrun notarytool submit "$<TARGET_BUNDLE_DIR:winamp-mac>"
            --keychain-profile "${WINAMP_NOTARY_PROFILE}" --wait
    COMMAND xcrun stapler staple "$<TARGET_BUNDLE_DIR:winamp-mac>"
    DEPENDS winamp-sign
    COMMENT "Sending the bundle of the player to the notary of the apple")
endif()

# ---------------------------------------------------------------------------
# The installation of the player
# ---------------------------------------------------------------------------

install(TARGETS winamp-mac
    BUNDLE DESTINATION .)
