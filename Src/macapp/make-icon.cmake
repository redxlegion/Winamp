# ---------------------------------------------------------------------------
# Makes the icon of the player for macOS
#
# The picture of the icon is the icon of the client of windows, the same
# way the client of windows takes the icon of itself out of the files of
# the skin.  The tools of macOS make the sizes of it that the dock of the
# system wants.
# ---------------------------------------------------------------------------

if(NOT APPLE)
  return()
endif()

set(working "${CMAKE_BINARY_DIR}/icon")
set(iconset "${working}/winamp.iconset")
set(source "${WINAMP_ICON_SOURCE}")
set(output "${WINAMP_ICON_OUTPUT}")

file(REMOVE_RECURSE "${working}")
file(MAKE_DIRECTORY "${iconset}")

# the picture of the icon comes out of the icon of the client of windows
execute_process(
  COMMAND sips -s format png "${source}" --out "${working}/icon.png"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output_text
  ERROR_VARIABLE error_text)

if(NOT result EQUAL 0)
  message(FATAL_ERROR "the icon of the player cannot be read: ${error_text}")
endif()

# the sizes of the icon, and the sizes that are twice as big
foreach(size 16 32 128 256 512)
  execute_process(
    COMMAND sips -z ${size} ${size} "${working}/icon.png" --out "${iconset}/icon_${size}x${size}.png"
    RESULT_VARIABLE result
    ERROR_VARIABLE error_text)

  if(NOT result EQUAL 0)
    message(FATAL_ERROR "the icon of the player cannot be made: ${error_text}")
  endif()

  math(EXPR double "${size} * 2")
  execute_process(
    COMMAND sips -z ${double} ${double} "${working}/icon.png" --out "${iconset}/icon_${size}x${size}@2x.png"
    RESULT_VARIABLE result
    ERROR_VARIABLE error_text)

  if(NOT result EQUAL 0)
    message(FATAL_ERROR "the icon of the player cannot be made: ${error_text}")
  endif()
endforeach()

# the icon of the player is put together out of the pictures of it
execute_process(
  COMMAND iconutil -c icns "${iconset}" -o "${output}"
  RESULT_VARIABLE result
  ERROR_VARIABLE error_text)

if(NOT result EQUAL 0)
  message(FATAL_ERROR "the icon of the player cannot be made: ${error_text}")
endif()
