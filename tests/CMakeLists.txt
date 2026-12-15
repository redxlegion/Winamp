# ---------------------------------------------------------------------------
# The tests of the port of the player.
#
# Every test is a program of its own that is run by the test system of
# cmake; most of them are written in Objective-C++, for they open the
# windows of the player and drive the mouse and the keys of the system.
# ---------------------------------------------------------------------------

add_executable(bfc_smoke_test bfc_smoke_test.cpp)
target_link_libraries(bfc_smoke_test PRIVATE bfc)

if(APPLE)
  # the test loads a dylib at runtime to exercise the dynamic loader
  add_library(bfc_smoke_testlib SHARED bfc_smoke_testlib.c)
  set_target_properties(bfc_smoke_testlib PROPERTIES
      LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}
      PREFIX ""
      BUILD_WITH_INSTALL_NAME_DIR ON)
  add_dependencies(bfc_smoke_test bfc_smoke_testlib)
  target_compile_definitions(bfc_smoke_test PRIVATE
      WASABI_SMOKE_TESTLIB_DIR="${CMAKE_CURRENT_BINARY_DIR}")
  set_target_properties(bfc_smoke_test PROPERTIES
      BUILD_RPATH "${CMAKE_CURRENT_BINARY_DIR}")
endif()

add_test(NAME bfc_smoke COMMAND bfc_smoke_test)

if(APPLE AND WINAMP_BUILD_APP)
  # the bundle of the player is made of 64 bits only, so that it runs on
  # every machine of macOS
  add_test(NAME bundle_64bit
      COMMAND ${CMAKE_COMMAND}
        -DWINAMP_BUNDLE=${CMAKE_BINARY_DIR}/Src/macapp/Winamp.app
        -DWINAMP_ARCHS=${CMAKE_OSX_ARCHITECTURES}
        -P ${CMAKE_SOURCE_DIR}/Src/macapp/check-64bit.cmake)
endif()

if(APPLE)
  # the windowing test needs the api layer and a window server connection
  add_executable(wnd_event_delivery_test wnd_event_delivery_test.mm)
  target_link_libraries(wnd_event_delivery_test PRIVATE winamp_arc)
  target_link_libraries(wnd_event_delivery_test PRIVATE
      wasabi
      winamp_apple_frameworks)
  add_test(NAME wnd_event_delivery COMMAND wnd_event_delivery_test)

  # the keys of the keyboard only reach the window that has them
  add_executable(wnd_key_focus_test wnd_key_focus_test.mm)
  target_link_libraries(wnd_key_focus_test PRIVATE winamp_arc)
  target_link_libraries(wnd_key_focus_test PRIVATE
      wasabi
      winamp_apple_frameworks)
  add_test(NAME wnd_key_focus COMMAND wnd_key_focus_test)

  # the mouse handling of the window is checked the same way
  add_executable(wnd_interaction_test MACOSX_BUNDLE wnd_interaction_test.mm)
  target_link_libraries(wnd_interaction_test PRIVATE winamp_arc)
  target_link_libraries(wnd_interaction_test PRIVATE
      wasabi
      winamp_apple_frameworks)
  set_target_properties(wnd_interaction_test PROPERTIES
      MACOSX_BUNDLE_BUNDLE_NAME "wnd_interaction_test"
      MACOSX_BUNDLE_GUI_IDENTIFIER "org.winamp.wnd_interaction_test"
      MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in")
  # the test needs to be a bundle, so that it can become the active
  # application and get the mouse events of the window server
  add_test(NAME wnd_interaction
      COMMAND wnd_interaction_test.app/Contents/MacOS/wnd_interaction_test)
  set_tests_properties(wnd_interaction PROPERTIES
      TIMEOUT 60
      SKIP_RETURN_CODE 77)

  # the files that are dropped on the window have to reach it
  add_executable(wnd_drop_test wnd_drop_test.mm)
  target_link_libraries(wnd_drop_test PRIVATE winamp_arc)
  target_link_libraries(wnd_drop_test PRIVATE
      wasabi
      winamp_apple_frameworks)
  add_test(NAME wnd_drop COMMAND wnd_drop_test)

  # the plugin test loads the plugins the way the player does
  add_executable(plugin_load_test plugin_load_test.cpp)
  target_link_libraries(plugin_load_test PRIVATE bfc ${CMAKE_DL_LIBS})
  add_dependencies(plugin_load_test out_null plLoadEx coverdirectory)
  add_test(NAME plugin_load COMMAND plugin_load_test ${CMAKE_BINARY_DIR}/plugins)

  # the plugin of the input gives the samples of one channel to the player
  add_executable(plugin_dsp_test plugin_dsp_test.cpp)
  target_link_libraries(plugin_dsp_test PRIVATE bfc ${CMAKE_DL_LIBS})
  add_dependencies(plugin_dsp_test in_mac)
  add_test(NAME plugin_dsp
      COMMAND plugin_dsp_test ${CMAKE_BINARY_DIR}/plugins
              ${CMAKE_CURRENT_BINARY_DIR}/plugin-dsp-test.wav)
  set_tests_properties(plugin_dsp PROPERTIES
      PASS_REGULAR_EXPRESSION "OK"
      TIMEOUT 60)

  # the window of the player has to be opaque, not see through
  add_executable(render_opacity_test render_opacity_test.mm)
  target_link_libraries(render_opacity_test PRIVATE winamp_arc)
  target_link_libraries(render_opacity_test PRIVATE
      winamp_apple_frameworks)

  # the window that is on the screen has to be opaque as well
  if(TARGET winamp-mac)
    # the skin that is built into the player is used, for the test does
    # not depend on the skin that the user has chosen
    add_test(NAME client_snapshot
        COMMAND winamp-mac --snapshot ${CMAKE_BINARY_DIR}/client.png
                ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(client_snapshot PROPERTIES
        PASS_REGULAR_EXPRESSION "snapshot: ok"
        TIMEOUT 60)

    add_test(NAME client_snapshot_opaque
        COMMAND render_opacity_test ${CMAKE_BINARY_DIR}/client.png)
    set_tests_properties(client_snapshot_opaque PROPERTIES
        DEPENDS client_snapshot)
  endif()

  # a song that is dropped on the window of the player has to play
  if(TARGET winamp_skin AND TARGET winamp_playback)
    add_executable(client_drop_test client_drop_test.mm)
    target_link_libraries(client_drop_test PRIVATE winamp_arc)
    target_link_libraries(client_drop_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME client_drop
        COMMAND client_drop_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/client-drop-test.wav)
    set_tests_properties(client_drop PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the files that the player opens have to take the place of the songs
    # of the list, and the files that are added to the list leave the
    # songs of it alone
    add_executable(client_files_test client_files_test.mm)
    target_link_libraries(client_files_test PRIVATE winamp_arc)
    target_link_libraries(client_files_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME client_files
        COMMAND client_files_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/client-files-test.wav
                ${CMAKE_CURRENT_BINARY_DIR}/client-files-test-folder)
    set_tests_properties(client_files PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the shape of the window of the player comes out of the region of the
    # skin, and a skin without a region has the whole window
    # the change of the skin gives the list of the songs the colours of the
    # skin that is in use then
    add_executable(skin_change_test skin_change_test.mm)
    target_link_libraries(skin_change_test PRIVATE winamp_arc)
    target_link_libraries(skin_change_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME skin_change
        COMMAND skin_change_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_CURRENT_BINARY_DIR}/skin-change-test-skin)
    set_tests_properties(skin_change PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    add_executable(playlist_transport_test playlist_transport_test.mm)
    target_link_libraries(playlist_transport_test PRIVATE winamp_arc)
    target_link_libraries(playlist_transport_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME playlist_transport
        COMMAND playlist_transport_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/playlist-transport-test.wav)
    set_tests_properties(playlist_transport PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the files that are dropped on the window of the list of the songs
    # have to go into the list at the place of the drop
    add_executable(playlist_drop_test playlist_drop_test.mm)
    target_link_libraries(playlist_drop_test PRIVATE winamp_arc)
    target_link_libraries(playlist_drop_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME playlist_drop
        COMMAND playlist_drop_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/playlist-drop-first.wav
                ${CMAKE_CURRENT_BINARY_DIR}/playlist-drop-second.wav
                ${CMAKE_CURRENT_BINARY_DIR}/playlist-drop-third.wav
                ${CMAKE_CURRENT_BINARY_DIR}/playlist-drop-new.wav)
    set_tests_properties(playlist_drop PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the keys of the keyboard of the player have to do their work
    add_executable(client_keys_test client_keys_test.mm)
    target_link_libraries(client_keys_test PRIVATE winamp_arc)
    target_link_libraries(client_keys_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME client_keys
        COMMAND client_keys_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/client-keys-test.wav)
    set_tests_properties(client_keys PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)
  endif()

  # a plugin of the visualiser has to be taken up and given the sound
  if(TARGET winamp_playback)
    add_library(vis_plugin_test_plugin SHARED vis_plugin_test_plugin.mm)
    target_link_libraries(vis_plugin_test_plugin PRIVATE winamp_arc)
    set_target_properties(vis_plugin_test_plugin PROPERTIES
        LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}
        PREFIX ""
        BUILD_WITH_INSTALL_NAME_DIR ON)
    target_include_directories(vis_plugin_test_plugin PRIVATE
        ${WINAMP_INCLUDE_DIRS}
        ${WINAMP_SRC_DIR})
    target_link_libraries(vis_plugin_test_plugin PRIVATE wasabi)

    add_executable(vis_plugin_test vis_plugin_test.mm)
    target_link_libraries(vis_plugin_test PRIVATE winamp_arc)
    target_link_libraries(vis_plugin_test PRIVATE
        winamp_playback
        bfc
        winamp_apple_frameworks)
    add_test(NAME vis_plugin
        COMMAND vis_plugin_test
                ${CMAKE_CURRENT_BINARY_DIR}/vis_plugin_test_plugin.dylib
                ${CMAKE_CURRENT_BINARY_DIR}/vis-plugin-test
                ${CMAKE_CURRENT_BINARY_DIR}/vis-plugin-test.bin)
    set_tests_properties(vis_plugin PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)
  endif()

  # the engine that plays the songs
  if(TARGET winamp_playback)
    add_executable(playback_test playback_test.cpp)
    target_link_libraries(playback_test PRIVATE winamp_playback bfc)
    add_test(NAME playback
        COMMAND playback_test ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_BINARY_DIR}/playback-test.wav)
    set_tests_properties(playback PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the bands of the equalizer change the sound of the song
    add_executable(equalizer_test equalizer_test.cpp)
    target_link_libraries(equalizer_test PRIVATE winamp_playback bfc)
    add_test(NAME equalizer COMMAND equalizer_test)
    set_tests_properties(equalizer PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the libraries of the sound effects are the ones of the client of windows
    add_executable(dsp_plugin_test dsp_plugin_test.cpp)
    target_link_libraries(dsp_plugin_test PRIVATE winamp_playback bfc)
    add_test(NAME dsp_plugin COMMAND dsp_plugin_test)
    set_tests_properties(dsp_plugin PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the names of the songs come out of the tags of the files
    add_executable(tag_test tag_test.cpp)
    target_link_libraries(tag_test PRIVATE winamp_playback bfc)
    add_test(NAME tag COMMAND tag_test)
    set_tests_properties(tag PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the names of the songs of the ogg come out of the comments of them
    add_executable(ogg_tag_test ogg_tag_test.cpp)
    target_link_libraries(ogg_tag_test PRIVATE winamp_playback bfc)
    add_test(NAME ogg_tag
        COMMAND ogg_tag_test ${CMAKE_CURRENT_SOURCE_DIR}/skins/ogg-test.ogg)
    set_tests_properties(ogg_tag PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the names of the songs of the flac are in the comments of the file
    add_executable(flac_tag_test flac_tag_test.cpp)
    target_link_libraries(flac_tag_test PRIVATE winamp_playback bfc)
    add_test(NAME flac_tag
        COMMAND flac_tag_test ${CMAKE_CURRENT_SOURCE_DIR}/skins/flac-test.flac)
    set_tests_properties(flac_tag PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the bookmarks of the player are kept in a file of their own
    add_executable(bookmarks_test bookmarks_test.cpp)
    target_link_libraries(bookmarks_test PRIVATE winamp_playback bfc)
    add_test(NAME bookmarks COMMAND bookmarks_test)
    set_tests_properties(bookmarks PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the letters of the names of the songs go from one form to the other
    add_executable(text_test text_test.cpp)
    target_link_libraries(text_test PRIVATE winamp_playback bfc)
    add_test(NAME text COMMAND text_test)
    set_tests_properties(text PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the songs that come from the network are taken down into files
    add_executable(network_test network_test.mm)
    target_link_libraries(network_test PRIVATE winamp_arc)
    target_include_directories(network_test PRIVATE
        ${CMAKE_SOURCE_DIR}/Src/Winamp/playback)
    target_link_libraries(network_test PRIVATE
        winamp_playback
        bfc
        winamp_apple_frameworks)
    add_test(NAME network COMMAND network_test)
    set_tests_properties(network PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)
  endif()

  # the settings of the player are kept between the runs
  if(TARGET winamp_config)
    add_executable(settings_test settings_test.mm)
    target_link_libraries(settings_test PRIVATE winamp_arc)
    target_link_libraries(settings_test PRIVATE
        winamp_config
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME settings
        COMMAND settings_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(settings PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)
  endif()

  # the classic skin of the desktop client
  if(TARGET winamp_skin)
    # the windows of the player are put against each other
    add_executable(skin_snap_test skin_snap_test.mm)
    target_link_libraries(skin_snap_test PRIVATE winamp_arc)
    target_link_libraries(skin_snap_test PRIVATE winamp_skin)
    add_test(NAME skin_snap COMMAND skin_snap_test)
    set_tests_properties(skin_snap PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    add_executable(skin_render_test skin_render_test.mm)
    target_link_libraries(skin_render_test PRIVATE winamp_arc)
    target_link_libraries(skin_render_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME skin_render
        COMMAND skin_render_test
                ${WINAMP_SRC_DIR}/Winamp/resource
                ${CMAKE_BINARY_DIR}/skin.png)
    set_tests_properties(skin_render PROPERTIES
        PASS_REGULAR_EXPRESSION "render: ok")

    # the window of the player has to be opaque, not see through
    if(TARGET render_opacity_test)
      add_test(NAME skin_render_opaque
          COMMAND render_opacity_test ${CMAKE_BINARY_DIR}/skin.png)
      set_tests_properties(skin_render_opaque PROPERTIES
          DEPENDS skin_render)
    endif()

    # the cursors of the pointer of the mouse are the ones of the client
    # of windows, and the window asks for them when the mouse moves
    add_executable(skin_cursor_test skin_cursor_test.mm)
    target_link_libraries(skin_cursor_test PRIVATE winamp_arc)
    target_link_libraries(skin_cursor_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME skin_cursor
        COMMAND skin_cursor_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_cursor PROPERTIES
        PASS_REGULAR_EXPRESSION "all checks passed"
        TIMEOUT 60)

    # the pieces of the window have to be in the places of the client
    add_executable(skin_sprite_test skin_sprite_test.cpp)
    target_link_libraries(skin_sprite_test PRIVATE winamp_skin)
    add_test(NAME skin_sprite
        COMMAND skin_sprite_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_sprite PROPERTIES
        PASS_REGULAR_EXPRESSION "OK")

    # the controls of the skin have to react to the mouse
    add_executable(skin_mouse_test skin_mouse_test.cpp)
    target_link_libraries(skin_mouse_test PRIVATE winamp_skin)
    add_test(NAME skin_mouse
        COMMAND skin_mouse_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_mouse PROPERTIES
        PASS_REGULAR_EXPRESSION "OK")

    # the buttons of the player have to be drawn out of the bitmaps
    add_executable(skin_buttons_test skin_buttons_test.cpp)
    target_link_libraries(skin_buttons_test PRIVATE winamp_skin)
    add_test(NAME skin_buttons
        COMMAND skin_buttons_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_buttons PROPERTIES
        PASS_REGULAR_EXPRESSION "OK")

    # the sound of the player goes into a file with the plugin of it
    add_executable(out_wave_test out_wave_test.cpp)
    target_include_directories(out_wave_test PRIVATE
        ${CMAKE_SOURCE_DIR}/Src/Plugins/winamp
        ${WINAMP_INCLUDE_DIRS})
    target_link_libraries(out_wave_test PRIVATE ${CMAKE_DL_LIBS})
    add_dependencies(out_wave_test out_wave)
    add_test(NAME out_wave
        COMMAND out_wave_test
                ${CMAKE_BINARY_DIR}/plugins/out_wave.dylib
                ${CMAKE_CURRENT_BINARY_DIR}/out-wave-test.wav)
    set_tests_properties(out_wave PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the plugins of the player are in a folder of their own
    add_executable(plugin_list_test plugin_list_test.cpp)
    target_link_libraries(plugin_list_test PRIVATE winamp_playback bfc)
    add_test(NAME plugin_list
        COMMAND plugin_list_test ${CMAKE_BINARY_DIR}/plugins)
    set_tests_properties(plugin_list PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the songs of the ogg are read with the plugin of the ogg
    add_executable(in_vorbis_test in_vorbis_test.cpp)
    target_include_directories(in_vorbis_test PRIVATE
      ${CMAKE_SOURCE_DIR}/Src/Plugins/winamp
      ${WINAMP_INCLUDE_DIRS})
    target_link_libraries(in_vorbis_test PRIVATE ${CMAKE_DL_LIBS})
    add_dependencies(in_vorbis_test in_vorbis)
    add_test(NAME in_vorbis
      COMMAND in_vorbis_test
      ${CMAKE_BINARY_DIR}/plugins/in_vorbis.dylib
      ${CMAKE_CURRENT_SOURCE_DIR}/skins/ogg-test.ogg)
    set_tests_properties(in_vorbis PROPERTIES
      PASS_REGULAR_EXPRESSION "OK"
      TIMEOUT 60)

    # the engine of the playback plays the songs of the ogg
    if(TARGET winamp_playback)
      add_executable(ogg_playback_test ogg_playback_test.cpp)
      target_link_libraries(ogg_playback_test PRIVATE winamp_playback bfc)
      add_dependencies(ogg_playback_test in_vorbis)
      add_test(NAME ogg_playback
        COMMAND ogg_playback_test ${CMAKE_BINARY_DIR}/plugins
                ${CMAKE_CURRENT_SOURCE_DIR}/skins/ogg-test.ogg)
      set_tests_properties(ogg_playback PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)
    endif()

    # the plugin of the input that reads the songs of the flac
    if(TARGET in_flac)
      add_executable(in_flac_test in_flac_test.cpp)
      target_include_directories(in_flac_test PRIVATE
        ${CMAKE_SOURCE_DIR}/Src/Plugins/winamp
        ${WINAMP_INCLUDE_DIRS})
      target_link_libraries(in_flac_test PRIVATE ${CMAKE_DL_LIBS})
      add_dependencies(in_flac_test in_flac)
      add_test(NAME in_flac
        COMMAND in_flac_test
        ${CMAKE_BINARY_DIR}/plugins/in_flac.dylib
        ${CMAKE_CURRENT_SOURCE_DIR}/skins/flac-test.flac)
      set_tests_properties(in_flac PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

      # the engine of the playback plays the songs of the flac
      if(TARGET winamp_playback)
        add_executable(flac_playback_test flac_playback_test.cpp)
        target_link_libraries(flac_playback_test PRIVATE winamp_playback bfc)
        add_dependencies(flac_playback_test in_flac)
        add_test(NAME flac_playback
          COMMAND flac_playback_test ${CMAKE_BINARY_DIR}/plugins
                  ${CMAKE_CURRENT_SOURCE_DIR}/skins/flac-test.flac)
        set_tests_properties(flac_playback PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)
      endif()
    endif()

    # the hotkeys of the player are the keys of the sound of the system
    add_executable(mediakeys_test mediakeys_test.mm
      ${CMAKE_SOURCE_DIR}/Src/macapp/mediakeys.mm)
    target_link_libraries(mediakeys_test PRIVATE winamp_arc)
    target_link_libraries(mediakeys_test PRIVATE
      winamp_apple_frameworks
      "-framework Carbon")
    add_test(NAME media_keys COMMAND mediakeys_test)
    set_tests_properties(media_keys PROPERTIES
      PASS_REGULAR_EXPRESSION "OK"
      TIMEOUT 60)

    # the sound of the player goes on the disk with the plugin of it
    add_executable(out_disk_test out_disk_test.cpp)
    target_include_directories(out_disk_test PRIVATE
      ${CMAKE_SOURCE_DIR}/Src/Plugins/winamp
      ${WINAMP_INCLUDE_DIRS})
    target_link_libraries(out_disk_test PRIVATE ${CMAKE_DL_LIBS})
    add_dependencies(out_disk_test out_disk)
    add_test(NAME out_disk
      COMMAND out_disk_test
      ${CMAKE_BINARY_DIR}/plugins/out_disk.dylib
      ${CMAKE_CURRENT_BINARY_DIR}/out-disk-test.pcm)
    set_tests_properties(out_disk PROPERTIES
      PASS_REGULAR_EXPRESSION "OK"
      TIMEOUT 60)

    # the menus of the player have the parts of the client of windows
    # the menus of the player have to open at the place of their buttons
    add_executable(skin_menu_place_test skin_menu_place_test.mm)
    target_link_libraries(skin_menu_place_test PRIVATE winamp_arc)
    target_link_libraries(skin_menu_place_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME skin_menu_place
        COMMAND skin_menu_place_test ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_menu_place PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        SKIP_RETURN_CODE 77
        TIMEOUT 60)

    add_executable(skin_menu_test skin_menu_test.mm)
    target_link_libraries(skin_menu_test PRIVATE winamp_arc)
    target_link_libraries(skin_menu_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME skin_menu COMMAND skin_menu_test)
    set_tests_properties(skin_menu PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the skins that come as an archive have to be unpacked
    add_executable(skin_archive_test skin_archive_test.cpp)
    target_link_libraries(skin_archive_test PRIVATE winamp_skin)
    add_test(NAME skin_archive
        COMMAND skin_archive_test ${CMAKE_CURRENT_BINARY_DIR})
    set_tests_properties(skin_archive PROPERTIES
        PASS_REGULAR_EXPRESSION "ok: the files of the archive come out of it")

    # the browser of the skins shows the skins that are in the directory
    add_executable(skin_list_test skin_list_test.cpp)
    target_link_libraries(skin_list_test PRIVATE winamp_skin)
    add_test(NAME skin_list
        COMMAND skin_list_test ${CMAKE_CURRENT_BINARY_DIR})
    set_tests_properties(skin_list PROPERTIES
        PASS_REGULAR_EXPRESSION "ok: the browser of the skins shows the skins of the directory")

    # the shape of the window comes out of the region.txt of the skin
    add_executable(skin_region_test skin_region_test.cpp)
    target_link_libraries(skin_region_test PRIVATE winamp_skin)
    add_test(NAME skin_region
        COMMAND skin_region_test ${CMAKE_CURRENT_SOURCE_DIR}/skins/testregion
                ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_region PROPERTIES
        PASS_REGULAR_EXPRESSION "ok: the shape of the window")

    # the window of the player has to have the shape of the skin
    add_executable(skin_window_shape_test skin_window_shape_test.mm)
    target_link_libraries(skin_window_shape_test PRIVATE winamp_arc)
    target_link_libraries(skin_window_shape_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME skin_window_shape
        COMMAND skin_window_shape_test ${CMAKE_CURRENT_SOURCE_DIR}/skins/testregion
                ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(skin_window_shape PROPERTIES
        PASS_REGULAR_EXPRESSION "ok: the shape of the window of the player")

    # the windows of the equalizer and of the playlist
    if(TARGET winamp_skin AND TARGET winamp_playback)
      add_executable(skin_windows_test skin_windows_test.mm)
      target_link_libraries(skin_windows_test PRIVATE winamp_arc)
      target_link_libraries(skin_windows_test PRIVATE
          winamp_skin
          winamp_playback
          winamp_apple_frameworks)
      add_test(NAME skin_windows
          COMMAND skin_windows_test
                  ${WINAMP_SRC_DIR}/Winamp/resource
                  ${CMAKE_BINARY_DIR}/plugins
                  ${CMAKE_CURRENT_BINARY_DIR}/windows-test.wav)
      set_tests_properties(skin_windows PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)
    endif()

    # the buttons at the bottom of the window of the list of the songs
    if(TARGET winamp_skin AND TARGET winamp_playback)
      add_executable(playlist_flyout_test playlist_flyout_test.mm)
      target_link_libraries(playlist_flyout_test PRIVATE winamp_arc)
      target_link_libraries(playlist_flyout_test PRIVATE
          winamp_skin
          winamp_playback
          winamp_apple_frameworks)
      add_test(NAME playlist_flyout
          COMMAND playlist_flyout_test ${WINAMP_SRC_DIR}/Winamp/resource)
      set_tests_properties(playlist_flyout PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)
    endif()

    # the files of the list of the songs keep the letters of the names of
    # the songs in UTF-8
    if(TARGET winamp_skin AND TARGET winamp_playback)
      add_executable(playlist_file_test playlist_file_test.mm)
      target_link_libraries(playlist_file_test PRIVATE winamp_arc)
      target_link_libraries(playlist_file_test PRIVATE
          winamp_skin
          winamp_playback
          winamp_apple_frameworks)
      add_test(NAME playlist_file COMMAND playlist_file_test)
      set_tests_properties(playlist_file PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)
    endif()
  endif()
endif()

if(TARGET skin_render_test)
    # the songs of a directory and the shortcuts of the finder
    add_executable(apple_files_test apple_files_test.mm)
    target_link_libraries(apple_files_test PRIVATE winamp_arc)
    target_link_libraries(apple_files_test PRIVATE
        winamp_skin
        winamp_apple_frameworks)
    add_test(NAME apple_files COMMAND apple_files_test)
    set_tests_properties(apple_files PROPERTIES
        PASS_REGULAR_EXPRESSION "OK"
        TIMEOUT 60)

    # the window of the video takes the size of the picture of the song
    if(TARGET winamp_playback)
      add_executable(video_resize_test video_resize_test.mm
                     ${WINAMP_SRC_DIR}/macapp/video.mm)
      target_include_directories(video_resize_test PRIVATE
          ${WINAMP_INCLUDE_DIRS}
          ${WINAMP_SRC_DIR})
      target_link_libraries(video_resize_test PRIVATE winamp_arc)
      target_link_libraries(video_resize_test PRIVATE
          wasabi
          winamp_playback
          winamp_apple_frameworks
          "-framework AVFoundation")
      add_test(NAME video_resize COMMAND video_resize_test)
      set_tests_properties(video_resize PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)

      # the picture of the album of the song is shown in the window of the video
      add_executable(video_artwork_test video_artwork_test.mm
                     ${WINAMP_SRC_DIR}/macapp/video.mm)
      target_include_directories(video_artwork_test PRIVATE
          ${WINAMP_INCLUDE_DIRS}
          ${WINAMP_SRC_DIR})
      target_link_libraries(video_artwork_test PRIVATE winamp_arc)
      target_link_libraries(video_artwork_test PRIVATE
          wasabi
          winamp_playback
          winamp_apple_frameworks
          "-framework AVFoundation")
      add_test(NAME video_artwork COMMAND video_artwork_test)
      set_tests_properties(video_artwork PROPERTIES
          PASS_REGULAR_EXPRESSION "OK"
          TIMEOUT 60)
    endif()

    # the names of the songs with letters in them have to be written
    add_executable(unicode_text_test unicode_text_test.mm)
    target_link_libraries(unicode_text_test PRIVATE winamp_arc)
    target_link_libraries(unicode_text_test PRIVATE
        winamp_skin
        winamp_playback
        winamp_apple_frameworks)
    add_test(NAME unicode_text
        COMMAND unicode_text_test
                ${WINAMP_SRC_DIR}/Winamp/resource)
    set_tests_properties(unicode_text PROPERTIES
        PASS_REGULAR_EXPRESSION "ok: the name of the song"
        TIMEOUT 60)
endif()
