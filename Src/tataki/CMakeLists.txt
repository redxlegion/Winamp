# ---------------------------------------------------------------------------
# tataki - the 2D drawing library (bitmaps, canvas, regions, colors)
#
# The macOS backend is CoreGraphics/CoreText based; the Windows backend is
# GDI based and is not built here.
# ---------------------------------------------------------------------------

set(TATAKI_SOURCES
    bitmap/autobitmap.cpp
    bitmap/mac/osx_bitmap_cgimage.cpp
    blending/blending.cpp
    canvas/ifc_canvas.cpp
    canvas/mac/osx_canvas_quartz.cpp
    canvas/mac/osx_canvas_blt.cpp
    canvas/mac/PaintCanvas.mm
    color/filteredcolor.cpp
    color/skinclr.cpp
    region/api_region.cpp
    region/mac/osx_region_cgpath.cpp)

add_library(tataki STATIC ${TATAKI_SOURCES})

target_include_directories(tataki PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
    ${WINAMP_INCLUDE_DIRS})

target_compile_definitions(tataki PUBLIC __APPLE__)

target_link_libraries(tataki PUBLIC
    winamp_apple_frameworks
    winamp_no_deprecated_register
    winamp_arc)
