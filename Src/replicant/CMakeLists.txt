# ---------------------------------------------------------------------------
# The Replicant component framework.
#
# Only the portable parts are built here; the platform specific variants
# (foundation/osx-amd64, nu/osx-amd64, nx/osx-amd64) are selected by the
# dispatcher headers in the parent directories.
# ---------------------------------------------------------------------------

set(REPLICANT_DIR ${CMAKE_CURRENT_SOURCE_DIR})

# ---------------------------------------------------------------------------
# foundation - header only
# ---------------------------------------------------------------------------

add_library(replicant_foundation INTERFACE)
# the replicant sources include their headers as <foundation/...> and <nu/...>
target_include_directories(replicant_foundation INTERFACE
    ${REPLICANT_DIR}
    ${WINAMP_INCLUDE_DIRS})
target_compile_definitions(replicant_foundation INTERFACE __APPLE__)

# ---------------------------------------------------------------------------
# nu - the low level utility layer
# ---------------------------------------------------------------------------

set(REPLICANT_NU_SOURCES
    nu/BitReader.cpp
    nu/ByteReader.c
    nu/ByteWriter.c
    nu/LockFreeFIFO.cpp
    nu/LockFreeLIFO.c
    nu/LockFreeRingBuffer.cpp
    nu/RingBuffer.cpp
    nu/lfitem.c
    nu/lfmpscq.c
    nu/lfringbuffer.c
    nu/nodelist.c
    nu/utf.c)

# nu/ProgressTracker.cpp is left out on purpose: it pulls in nx/nxuri.h and
# the nx/osx platform directory has not been ported yet.
add_library(replicant_nu STATIC ${REPLICANT_NU_SOURCES})
target_include_directories(replicant_nu PUBLIC ${WINAMP_INCLUDE_DIRS})
target_link_libraries(replicant_nu PUBLIC replicant_foundation)

# ---------------------------------------------------------------------------
# nx - the low level OS abstraction
#
# Only the "once" primitive has a macOS implementation; the rest of nx is
# still Windows only.
# ---------------------------------------------------------------------------

if(APPLE)
  add_library(replicant_nx STATIC nx/osx-amd64/nxonce.c)
  target_include_directories(replicant_nx PUBLIC ${WINAMP_INCLUDE_DIRS})
  target_link_libraries(replicant_nx PUBLIC replicant_foundation)
endif()
