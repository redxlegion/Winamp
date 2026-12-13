# ---------------------------------------------------------------------------
# The ogg and the vorbis
#
# The library of the ogg and the decoder of the vorbis, the same way the
# plugin of the input of the client of windows uses them.  The sources are
# in this folder, so that the player can be built without anything else.
# ---------------------------------------------------------------------------

set(VORBIS_DIR ${CMAKE_CURRENT_SOURCE_DIR})

# the editor of the comments of the vorbis, the same one the plugin of the
# vorbis of the client of windows uses
set(VCEDIT_DIR ${WINAMP_SRC_DIR}/Plugins/Input/in_vorbis)

add_library(vorbisdecoder STATIC
    ogg/bitwise.c
    ogg/framing.c
    vorbis/analysis.c
    vorbis/bitrate.c
    vorbis/block.c
    vorbis/codebook.c
    vorbis/envelope.c
    vorbis/floor0.c
    vorbis/floor1.c
    vorbis/info.c
    vorbis/lookup.c
    vorbis/lpc.c
    vorbis/lsp.c
    vorbis/mapping0.c
    vorbis/mdct.c
    vorbis/psy.c
    vorbis/registry.c
    vorbis/res0.c
    vorbis/sharedbook.c
    vorbis/smallft.c
    vorbis/synthesis.c
    vorbis/vorbisfile.c
    vorbis/window.c
    ${VCEDIT_DIR}/vcedit.c)

target_include_directories(vorbisdecoder PUBLIC
    ${VORBIS_DIR}/include
    ${VORBIS_DIR}/vorbis
    ${VCEDIT_DIR})

# the libraries of the ogg and of the vorbis are C
set_source_files_properties(
    ogg/bitwise.c
    ogg/framing.c
    vorbis/analysis.c
    vorbis/bitrate.c
    vorbis/block.c
    vorbis/codebook.c
    vorbis/envelope.c
    vorbis/floor0.c
    vorbis/floor1.c
    vorbis/info.c
    vorbis/lookup.c
    vorbis/lpc.c
    vorbis/lsp.c
    vorbis/mapping0.c
    vorbis/mdct.c
    vorbis/psy.c
    vorbis/registry.c
    vorbis/res0.c
    vorbis/sharedbook.c
    vorbis/smallft.c
    vorbis/synthesis.c
    vorbis/vorbisfile.c
    vorbis/window.c
    PROPERTIES LANGUAGE C)

# the editor of the comments is C as well
set_source_files_properties(${VCEDIT_DIR}/vcedit.c PROPERTIES LANGUAGE C)
