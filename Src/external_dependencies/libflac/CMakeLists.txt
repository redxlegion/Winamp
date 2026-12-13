# ---------------------------------------------------------------------------
# The flac
#
# The plugin of the input that reads the songs of the flac (`in_flac`) needs
# the library of the flac, the same way the plugin of the client of windows
# needs it.
#
# Only the parts of the library that the player needs are here: the decoder
# of the flac and the metadata of it (the names of a song are in the
# comments of the file, the same way they are in a song of the ogg).
#
# The licence of the library is the one of the BSD of the Xiph.Org
# Foundation, and it is in `COPYING.Xiph`.
# ---------------------------------------------------------------------------

set(FLAC_DIR ${CMAKE_CURRENT_SOURCE_DIR})

# the sources of the library, without the encoder of the flac, for the
# player does not write songs of the flac
set(flac_sources
    bitmath.c
    bitreader.c
    bitwriter.c
    cpu.c
    crc.c
    fixed.c
    fixed_intrin_avx2.c
    fixed_intrin_sse2.c
    fixed_intrin_sse42.c
    fixed_intrin_ssse3.c
    float.c
    format.c
    lpc.c
    lpc_intrin_avx2.c
    lpc_intrin_fma.c
    lpc_intrin_neon.c
    lpc_intrin_sse2.c
    lpc_intrin_sse41.c
    md5.c
    memory.c
    metadata_iterators.c
    metadata_object.c
    stream_decoder.c
    stream_encoder_framing.c
    window.c)

set(flac_files)
foreach(source ${flac_sources})
  list(APPEND flac_files ${FLAC_DIR}/src/libFLAC/${source})
endforeach()

#
# The library is built for the processor of the machine it is built on, the
# same way the library of the client of windows is built.  The processor
# is found out of the compiler, so that a binary that runs on more than
# one kind of processor is made with the right instructions in every one
# of them.
#
configure_file(${FLAC_DIR}/config.h.in ${CMAKE_CURRENT_BINARY_DIR}/config.h)

add_library(flacdecoder STATIC ${flac_files})

target_include_directories(flacdecoder PUBLIC
    ${FLAC_DIR}/include
    ${FLAC_DIR}/include/share)

target_include_directories(flacdecoder PRIVATE
    ${FLAC_DIR}/src/libFLAC/include
    ${CMAKE_CURRENT_BINARY_DIR})

target_compile_definitions(flacdecoder PRIVATE HAVE_CONFIG_H)

target_link_libraries(flacdecoder PUBLIC m)
