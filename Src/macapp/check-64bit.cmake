# ---------------------------------------------------------------------------
# Makes sure that the bundle of the player is made of 64 bits only.
#
# Every piece of code that is in the bundle is looked at, and the build
# fails when one of them is of 32 bits, or when it is not made for the
# kinds of machines that the bundle is meant to run on.
#
# The script is given the bundle to look at:
#
#   cmake -DWINAMP_BUNDLE=<the bundle> -P check-64bit.cmake
#
# and the kinds of machines the bundle is made for:
#
#   cmake -DWINAMP_ARCHS="arm64;x86_64" -P check-64bit.cmake
# ---------------------------------------------------------------------------

if(NOT WINAMP_BUNDLE)
  message(FATAL_ERROR "The bundle of the player is needed for the check")
endif()

if(NOT WINAMP_ARCHS)
  set(WINAMP_ARCHS "arm64;x86_64")
endif()

find_program(WINAMP_LIPO lipo)
find_program(WINAMP_OTOOL otool)
find_program(WINAMP_FILE file)

if(NOT WINAMP_LIPO OR NOT WINAMP_OTOOL OR NOT WINAMP_FILE)
  message(FATAL_ERROR "The tools of the system that look at the pieces of code are needed")
endif()

# the pieces of code that are in the bundle
file(GLOB WINAMP_MACHOS
     "${WINAMP_BUNDLE}/Contents/MacOS/*"
     "${WINAMP_BUNDLE}/Contents/PlugIns/*")

set(WINAMP_COUNT 0)

foreach(binary ${WINAMP_MACHOS})
  if(IS_DIRECTORY "${binary}")
    continue()
  endif()

  # the files that are not pieces of code are of no interest here
  execute_process(COMMAND "${WINAMP_FILE}" -b "${binary}"
                  OUTPUT_VARIABLE kind
                  RESULT_VARIABLE result
                  ERROR_QUIET)
  if(NOT result EQUAL 0)
    continue()
  endif()
  if(NOT kind MATCHES "Mach-O")
    continue()
  endif()

  # the kinds of machines the piece of code is made for
  execute_process(COMMAND "${WINAMP_LIPO}" -archs "${binary}"
                  OUTPUT_VARIABLE archs
                  RESULT_VARIABLE result
                  ERROR_QUIET)
  if(NOT result EQUAL 0)
    message(FATAL_ERROR "The pieces of code of ${binary} cannot be read")
  endif()

  string(STRIP "${archs}" archs)
  string(REPLACE " " ";" archs "${archs}")
  if(NOT archs)
    message(FATAL_ERROR "The pieces of code of ${binary} cannot be found")
  endif()

  # every piece of the file has to be of 64 bits
  foreach(arch ${archs})
    string(TOUPPER "${arch}" upper)

    execute_process(COMMAND "${WINAMP_OTOOL}" -hv -arch "${arch}" "${binary}"
                    OUTPUT_VARIABLE header
                    RESULT_VARIABLE result
                    ERROR_QUIET)
    if(NOT result EQUAL 0)
      message(FATAL_ERROR
        "The pieces of code of ${binary} for ${arch} cannot be read")
    endif()

    if(NOT header MATCHES "MH_MAGIC_64[ \t]+${upper}")
      message(FATAL_ERROR
        "The file ${binary} holds a piece of code that is not of 64 bits: ${arch}")
    endif()
  endforeach()

  # the file has to be made for every kind of machine that the bundle is
  # meant to run on
  foreach(arch ${WINAMP_ARCHS})
    if(NOT archs MATCHES "(^|;)${arch}(;|$)")
      message(FATAL_ERROR
        "The file ${binary} is not made for the machines of ${arch}")
    endif()
  endforeach()

  math(EXPR WINAMP_COUNT "${WINAMP_COUNT} + 1")
endforeach()

if(WINAMP_COUNT EQUAL 0)
  message(FATAL_ERROR "There are no pieces of code in the bundle ${WINAMP_BUNDLE}")
endif()

message(STATUS
  "The bundle of the player holds ${WINAMP_COUNT} pieces of code, and they are all of 64 bits")
