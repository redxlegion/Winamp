#ifndef NULLSOFT_WASABI_STD_KEYBOARD_H
#define NULLSOFT_WASABI_STD_KEYBOARD_H

#ifdef _WIN32
#include <windows.h>
enum
{
  STDKEY_SHIFT = VK_SHIFT,
  STDKEY_ALT = VK_MENU,
  STDKEY_CONTROL = VK_CONTROL,

    STDKEY_UP = VK_UP,
  STDKEY_DOWN = VK_DOWN,
  STDKEY_LEFT = VK_LEFT,
  STDKEY_RIGHT = VK_RIGHT,

  STDKEY_HOME = VK_HOME,
  STDKEY_END = VK_END,

  STDKEY_RETURN = VK_RETURN,
};

#elif defined(__APPLE__)
#include <bfc/platform/macos.h>
enum
{
  // modifier masks
  STDKEY_SHIFT = WASABI_MOD_SHIFT,
  STDKEY_ALT = WASABI_MOD_COMMAND, // yes, I know the option call has "alt" written on it, but Mac programs use Apple key like windows Alt key
  STDKEY_CONTROL = WASABI_MOD_CONTROL,

  // hardware key codes
    STDKEY_UP = WASABI_VK_UP,
  STDKEY_DOWN = WASABI_VK_DOWN,
  STDKEY_LEFT = WASABI_VK_LEFT,
  STDKEY_RIGHT = WASABI_VK_RIGHT,

  STDKEY_HOME = WASABI_VK_HOME,
  STDKEY_END = WASABI_VK_END,

  STDKEY_RETURN = WASABI_VK_RETURN,
};

#else
#error port me
#endif
namespace Std
{
  int keyDown(int code);
  bool keyModifier(int code);
}
#endif
