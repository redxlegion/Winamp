# ---------------------------------------------------------------------------
# The Wasabi framework: the portable foundation (bfc) and the plugin API.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# bfc - the base foundation classes
# ---------------------------------------------------------------------------

set(BFC_SOURCES
    bfc/assert.cpp
    bfc/critsec.cpp
    bfc/depend.cpp
    bfc/depview.cpp
    bfc/file/filename.cpp
    bfc/file/readdir.cpp
    bfc/file/wildcharsenum.cpp
    bfc/foreach.cpp
    bfc/freelist.cpp
    bfc/loadlib.cpp
    bfc/memblock.cpp
    bfc/node.cpp
    bfc/nsguid.cpp
    bfc/parse/PathParseW.cpp
    bfc/parse/hierarchyparser.cpp
    bfc/parse/paramparser.cpp
    bfc/parse/pathparse.cpp
    bfc/platform/platform.cpp
    bfc/precomp_wasabi_bfc.cpp
    bfc/ptrlist.cpp
    bfc/stack.cpp
    bfc/std_file.cpp
    bfc/std_keyboard.cpp
    bfc/std_math.cpp
    bfc/std_string.cpp
    bfc/string/PathString.cpp
    bfc/string/StringW.cpp
    bfc/string/bigstring.cpp
    bfc/string/encodedstr.cpp
    bfc/string/playstring.cpp
    bfc/string/string.cpp
    bfc/string/url.cpp
    bfc/string/utf8.cpp
    bfc/thread.cpp
    bfc/util/base64.cpp
    bfc/wasabi_std.cpp
    bfc/wasabi_std_rect.cpp
    # the message box of the system and the window of the cocoa
    bfc/platform/apple/messagebox.mm
    bfc/platform/apple/std_wnd.mm)

add_library(bfc STATIC ${BFC_SOURCES})

target_include_directories(bfc PUBLIC
    ${WINAMP_INCLUDE_DIRS})

target_compile_definitions(bfc PUBLIC __APPLE__)

target_link_libraries(bfc PUBLIC
    winamp_apple_frameworks
    winamp_no_deprecated_register)
# the message box and the window of the cocoa are written in Objective-C++
target_link_libraries(bfc PRIVATE winamp_arc)

# ---------------------------------------------------------------------------
# Wasabi - the plugin API layer
# ---------------------------------------------------------------------------

set(WASABI_SOURCES
    api/config/items/attribute.cpp
    api/config/items/cfgitemi.cpp
    api/config/items/cfgitemx.cpp
    api/script/objcontroller.cpp
    api/script/objects/c_script/c_checkbox.cpp
    api/script/objects/c_script/c_container.cpp
    api/script/objects/c_script/c_edit.cpp
    api/script/objects/c_script/c_group.cpp
    api/script/objects/c_script/c_guiobject.cpp
    api/script/objects/c_script/c_layout.cpp
    api/script/objects/c_script/c_rootobj.cpp
    api/script/objects/c_script/c_slider.cpp
    api/script/objects/c_script/c_text.cpp
    api/script/objects/c_script/h_checkbox.cpp
    api/script/objects/c_script/h_edit.cpp
    api/script/objects/c_script/h_guiobject.cpp
    api/script/objects/c_script/h_rootobj.cpp
    api/script/objects/c_script/h_slider.cpp
    api/script/objects/c_script/scripthook.cpp
    api/script/scriptobj.cpp
    api/script/scriptobji.cpp
    api/script/scriptobjx.cpp
    api/service/api_service.cpp
    api/service/svcenum.cpp
    api/service/svcs/svc_wndcreate.cpp
    api/service/svcs/svc_xuiobject.cpp
    api/service/svc_enum.cpp
    api/service/waservicefactoryx.cpp
    api/skin/nakedobject.cpp
    api/syscb/callbacks/skincb.cpp
    api/syscb/callbacks/syscbx.cpp
    api/timer/timerclient.cpp
    api/wnd/basewnd.cpp
    api/wnd/di.cpp
    api/wnd/findobjectcb.cpp
    api/wnd/popup.cpp
    api/wnd/rootwnd.cpp
    api/wnd/virtualwnd.cpp
    api/wnd/wndclass/SelItemList.cpp
    api/wnd/wndclass/abstractwndhold.cpp
    api/wnd/wndclass/buttwnd.cpp
    api/wnd/wndclass/clickwnd.cpp
    api/wnd/wndclass/guiobjwnd.cpp
    api/wnd/wndclass/labelwnd.cpp
    api/wnd/wndclass/listwnd.cpp
    api/wnd/wndclass/rootwndholder.cpp
    api/wnd/wndclass/scbkgwnd.cpp
    api/wnd/wndclass/scrollbar.cpp
    api/wnd/wndclass/sepwnd.cpp
    api/wnd/wndclass/svcwndhold.cpp
    api/wnd/wndclass/tooltip.cpp
    api/wndmgr/skinwnd.cpp
    # the window of the canvas and the menu of the cocoa
    api/wnd/platform/osx/PaintCanvasBaseWnd.cpp
    api/wnd/platform/osx/WndCanvasBaseWnd.mm
    api/wnd/platform/osx/menu.mm)

add_library(wasabi STATIC ${WASABI_SOURCES})

target_include_directories(wasabi PUBLIC
    ${WINAMP_INCLUDE_DIRS})

target_compile_definitions(wasabi PUBLIC __APPLE__)

target_link_libraries(wasabi PRIVATE winamp_arc)

target_link_libraries(wasabi PUBLIC
    bfc
    tataki
    winamp_apple_frameworks
    winamp_no_deprecated_register)
