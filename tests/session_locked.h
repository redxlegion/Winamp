/*
  Says if the session of the system is locked.

  A screen that is locked does not give the events of the system to the
  process of the user, and the finder does not answer the events of the
  apple, so the tests that need them cannot run in it.  The tests that
  need them say that they are left out, instead of failing for a reason
  that has nothing to do with the code.
*/

#ifndef WINAMP_TESTS_SESSION_LOCKED_H
#define WINAMP_TESTS_SESSION_LOCKED_H

#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <CoreGraphics/CoreGraphics.h>

inline bool SessionIsLocked()
{
  /*
    The session of the window server.  Without it there is no screen, and
    the tests that need the events of the system cannot work at all.
  */
  CFDictionaryRef session = CGSessionCopyCurrentDictionary();
  if (!session)
    return true;

  /* the session says if the screen is locked */
  bool locked = false;
  CFTypeRef value = CFDictionaryGetValue(session, CFSTR("CGSSessionScreenIsLocked"));
  if (value && CFGetTypeID(value) == CFBooleanGetTypeID())
    locked = CFBooleanGetValue((CFBooleanRef)value);

  /* the session of another user has the screen, and this one does not */
  CFTypeRef console = CFDictionaryGetValue(session, kCGSessionOnConsoleKey);
  if (console && CFGetTypeID(console) == CFBooleanGetTypeID() &&
      !CFBooleanGetValue((CFBooleanRef)console))
    locked = true;

  CFRelease(session);

  if (locked)
    return true;

  /*
    The session does not tell on every system, so the window of the
    login of the system is looked for as well.
  */
  NSRunningApplication *front = [NSWorkspace sharedWorkspace].frontmostApplication;
  if (!front)
    return false;

  NSString *identifier = [front bundleIdentifier];
  if (!identifier)
    return false;

  /* the window of the login of the system is in front when it is locked */
  return [identifier isEqualToString:@"com.apple.loginwindow"];
}

#endif
