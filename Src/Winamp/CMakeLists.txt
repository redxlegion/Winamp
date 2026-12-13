# ---------------------------------------------------------------------------
# The classic skin of winamp, on macOS.
#
# The skin renderer draws the main window of the player out of the bitmaps
# of a skin, the same way the desktop client does on windows.  The GDI of
# windows that the drawing needs is implemented on top of CoreGraphics.
# ---------------------------------------------------------------------------

# the engine that plays the songs
add_library(winamp_playback STATIC
    playback/playback.mm
    playback/playlist.cpp
    playback/equalizer.cpp
    playback/spectrum.cpp
    playback/eq10dsp.cpp
    playback/eq_presets.mm
    playback/dsp_plugin.mm
    playback/bookmarks.cpp
    playback/network.mm
    playback/tag.cpp
    playback/flac_tag.cpp
    playback/ogg_tag.cpp
    playback/vis_plugin.mm)

target_link_libraries(winamp_playback PUBLIC
    vorbisdecoder
    flacdecoder
    winamp_apple_frameworks
    winamp_no_deprecated_register
    ${CMAKE_DL_LIBS}
    "-framework Network")

# the playback engine uses the base foundation classes of the same
# library, but its consumers get them through the api layer
target_link_libraries(winamp_playback PRIVATE bfc)

# the file of the settings of the player
add_library(winamp_configfile STATIC
    config/config.mm)

target_link_libraries(winamp_configfile PUBLIC
    winamp_apple_frameworks
    winamp_no_deprecated_register)

# the settings of the player, the file they are kept in
add_library(winamp_config STATIC
    config/settings.mm)

target_link_libraries(winamp_config PUBLIC
    winamp_skin
    winamp_playback
    winamp_configfile
    winamp_apple_frameworks
    winamp_no_deprecated_register)

add_library(winamp_skin STATIC
    skin/skin.cpp
    skin/skin_files.cpp
    skin/skin_archive.cpp
    skin/skin_window.mm
    skin/skin_menu.mm
    skin/skin_panel_window.mm
    skin/skin_equalizer_window.mm
    skin/skin_playlist_window.mm
    skin/skin_artwork.mm
    skin/skin_tooltip.mm
    skin/skin_cursor.mm
    platform/mac/win_gdi.mm
    platform/mac/win_bmp.c)

target_link_libraries(winamp_skin PUBLIC
    wasabi
    winamp_playback
    winamp_apple_frameworks
    winamp_no_deprecated_register
    z)

# the parts of the player that are written in Objective-C++ have their
# memory managed by the compiler
foreach(target winamp_playback winamp_configfile winamp_config winamp_skin)
  target_link_libraries(${target} PRIVATE winamp_arc)
endforeach()
