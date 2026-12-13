# ---------------------------------------------------------------------------
# Wasabi plugins
#
# A plugin is a shared library that the player loads at runtime.  On Windows
# that is a dll, on macOS a dylib with a bare install name, so that it can
# be loaded with dlopen() by path.  Only the entry points are exported, the
# rest of the plugin is hidden.
# ---------------------------------------------------------------------------

# The plugins that are made are told to the client of the macOS, for it
# puts them into its bundle.
function(wasabi_plugin name)
  cmake_parse_arguments(P "" "DIR" "SOURCES;DEFINES;INCLUDES;LIBS" ${ARGN})

  if(NOT P_DIR)
    set(P_DIR ${CMAKE_CURRENT_SOURCE_DIR})
  endif()

  # the sources are given relative to the directory of the plugin
  set(plugin_sources)
  foreach(source ${P_SOURCES})
    list(APPEND plugin_sources ${P_DIR}/${source})
  endforeach()

  add_library(${name} SHARED ${plugin_sources})

  set_target_properties(${name} PROPERTIES
      PREFIX ""
      LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/plugins
      BUILD_WITH_INSTALL_NAME_DIR ON
      C_VISIBILITY_PRESET hidden
      CXX_VISIBILITY_PRESET hidden
      VISIBILITY_INLINES_HIDDEN ON)

  # the plugin finds itself by the place it is in, so that it can be put
  # into the bundle of the player and be run from there
  set_target_properties(${name} PROPERTIES
      INSTALL_RPATH "@loader_path"
      BUILD_RPATH "@loader_path")

  target_compile_definitions(${name} PRIVATE ${P_DEFINES})
  target_include_directories(${name} PRIVATE
      ${P_INCLUDES}
      ${WINAMP_INCLUDE_DIRS}
      ${WINAMP_SRC_DIR})

  target_link_libraries(${name} PRIVATE wasabi ${P_LIBS})

  # the plugins that are written in Objective-C++ have their memory managed
  # by the compiler
  foreach(source ${plugin_sources})
    if(source MATCHES "\\.(mm|m)$")
      target_link_libraries(${name} PRIVATE winamp_arc)
      break()
    endif()
  endforeach()

  target_link_libraries(${name} PRIVATE winamp_apple_frameworks)

  set_property(GLOBAL APPEND PROPERTY WINAMP_PLUGIN_TARGETS ${name})
endfunction()

# ---------------------------------------------------------------------------
# The plugins that are ported
# ---------------------------------------------------------------------------

# the plugin that writes nothing, for the tests of the loader
wasabi_plugin(out_null
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/out_null
    SOURCES main.c)

# the plugin uses the C++ namespace of the base library; the compiler is
# told that the file of it is C++ although its name says that it is C,
# and the warning of the compiler about that is not wanted
set_source_files_properties(${CMAKE_CURRENT_SOURCE_DIR}/SDK/out_null/main.c
    PROPERTIES LANGUAGE CXX
    COMPILE_OPTIONS "-Wno-deprecated")

# the plugin that writes the sound with the audio unit of the system
wasabi_plugin(out_coreaudio
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/out_coreaudio
    SOURCES main.mm
    LIBS
        "-framework AudioToolbox"
        "-framework CoreAudio")

# the plugin that writes the sound into a file of the wave of the system
wasabi_plugin(out_wave
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/out_wave
    SOURCES main.mm)

# the plugin that writes the sound into a file of the system
wasabi_plugin(out_disk
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/out_disk
    SOURCES main.mm)

# the plugin that loads the plugins of the client of windows
wasabi_plugin(plLoadEx
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/plLoadEx
    SOURCES
        ExComponent.cpp
        SimpleHandler.cpp
        SimpleHandlerFactory.cpp
        SimpleLoader.cpp
        w5s.cpp)

# the plugin of the input that reads the songs of the mp3
wasabi_plugin(in_mac
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/in_mac
    SOURCES main.mm
    LIBS
        winamp_configfile
        winamp_playback
        "-framework AudioToolbox"
        "-framework CoreAudio")

# the plugin of the input that reads the songs of the ogg
wasabi_plugin(in_vorbis
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/in_vorbis
    SOURCES main.mm
    LIBS
        vorbisdecoder)

# the plugin of the input that reads the songs of the flac
wasabi_plugin(in_flac
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/in_flac
    SOURCES main.mm
    LIBS
        flacdecoder)

# the plugin that finds the picture of the album of the songs
wasabi_plugin(coverdirectory
    DIR ${CMAKE_CURRENT_SOURCE_DIR}/SDK/coverdirectory
    SOURCES
        CoverDirectory.cpp
        main.cpp)
