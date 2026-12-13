#include "precomp_wasabi_bfc.h"
#include "std_keyboard.h"

int Std::keyDown(int code)
{
#ifdef WIN32
  return !!(GetKeyState(code) & 0x8000);
#elif defined(__APPLE__)
  // The mouse buttons are reported through the button state of the event
  // source; the modifier masks come with the combined session state and
  // every other code is a hardware key code.
  if (code == MK_LBUTTON)
    return CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft) != 0;
  if (code == MK_RBUTTON)
    return CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonRight) != 0;
  if (code == MK_MBUTTON)
    return CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonCenter) != 0;
  if (code == WASABI_MOD_SHIFT || code == WASABI_MOD_CONTROL ||
      code == WASABI_MOD_COMMAND || code == WASABI_MOD_ALT)
    return (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & (CGEventFlags)code) != 0;
  return CGEventSourceKeyState(kCGEventSourceStateCombinedSessionState, (CGKeyCode)code);
#elif defined(LINUX)
  if ( code == MK_RBUTTON || code == MK_LBUTTON ) {
    Window t1, t2;
    int rx, ry, wx, wy;
    unsigned int buttons;

    XQueryPointer( Linux::getDisplay(), Linux::RootWin(), &t1, &t2,
                   &rx, &ry, &wx, &wy, &buttons );

    if ( code == MK_RBUTTON )
      return buttons & Button3Mask;
    else
      return buttons & Button1Mask;
  }

  int code1 = XKeysymToKeycode( Linux::getDisplay(), code & 0xFFFF );
  int code2 = XKeysymToKeycode( Linux::getDisplay(), (code>>16) & 0xFFFF );

  char keys_return[32] = {0};
  XQueryKeymap( Linux::getDisplay(), keys_return );

  if ( code1 && code2 )
    return (keys_return[ (code1 >> 3) & 31 ] & (1 << (code1 & 7))) ||
      (keys_return[ (code2 >> 3) & 31 ] & (1 << (code2 & 7)));

  return (keys_return[ (code1 >> 3) & 31 ] & (1 << (code1 & 7)));
#else
  return 0;
#warning port me!
#endif
}

// The mac reports the state of the whole session for the keys of the
// modifiers, which is what the GetAsyncKeyState() of the client of windows
// reports as well.
bool Std::keyModifier(int code)
{
#ifdef WIN32
  return !!(GetKeyState(code) & 0x8000);
#elif defined(__APPLE__)
  // CGEventSourceFlagsState reports the modifiers currently held down for the
  // whole session, which is what the Win32 GetKeyState path reports too.
  return (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & (CGEventFlags)code) != 0;
#elif defined(LINUX)
#error port me
#endif
}
