/*
  Checks the hotkeys of the player.

  The keys of the sound of the system are the hotkeys of the player: the
  play, the next, the previous, the fast forward and the rewind.  The
  test looks at the action of every key of them and at what the player
  does when the key is pressed.

  The test looks at the keys of the user as well: the player must take
  none of them, for a player that takes the keys of the user while he is
  writing in another application is of no use to him.
*/

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <CoreGraphics/CoreGraphics.h>

#include <stdio.h>

#include "../Src/macapp/mediakeys.h"
#include "session_locked.h"

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  if (ok)
  {
    printf("ok: %s\n", what);
  }
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

/*
  The object that has the window of the player.  It keeps the action of
  the key that was pressed, so that the test can look at it.
*/
@interface KeyTarget : NSObject
{
  int _action;
}
- (int)action;
- (void)reset;
- (void)mediaKey:(NSNumber *)action;
@end

@implementation KeyTarget

- (instancetype)init
{
  self = [super init];
  _action = MEDIA_KEY_NONE;
  return self;
}

- (int)action
{
  return _action;
}

- (void)reset
{
  _action = MEDIA_KEY_NONE;
}

- (void)mediaKey:(NSNumber *)action
{
  _action = [action intValue];
}

@end

/*
  The event of the system that carries the type of a key of the sound of
  the system.  The type of the key is in the upper half of the first
  number of the event and the state of the key is in the second byte of
  it, the same way the system puts them there.
*/
static NSEvent *EventOfKeyOfSound(unsigned short code, unsigned short state)
{
  return [NSEvent otherEventWithType:NSEventTypeSystemDefined
                             location:NSZeroPoint
                        modifierFlags:0
                            timestamp:0
                         windowNumber:0
                              context:nil
                              subtype:8
                                data1:((NSInteger)code << 16) | ((NSInteger)state << 8)
                                data2:-1];
}

int main(void)
{
  Check(MediaKeyAction(16) == MEDIA_KEY_PLAY, "the key of the play plays the song");
  Check(MediaKeyAction(17) == MEDIA_KEY_NEXT, "the key of the next goes to the song after");
  Check(MediaKeyAction(18) == MEDIA_KEY_PREVIOUS, "the key of the previous goes to the song before");
  Check(MediaKeyAction(19) == MEDIA_KEY_FORWARD, "the key of the fast forward goes five seconds forward");
  Check(MediaKeyAction(20) == MEDIA_KEY_BACK, "the key of the rewind goes five seconds back");
  Check(MediaKeyAction(65) == MEDIA_KEY_NONE, "a key that is not one of the sound does nothing");

  /*
    The key of the sound of the system that is pressed is told to the
    object that has the window of the player.
  */
  {
    KeyTarget *target = [[KeyTarget alloc] init];
    WinampMediaKeys *keys = [[WinampMediaKeys alloc] initWithTarget:target
                                                              action:@selector(mediaKey:)];

    [keys handleKey:16];
    Check([target action] == MEDIA_KEY_PLAY, "the player is told that the key of the play is pressed");

    [keys handleKey:17];
    Check([target action] == MEDIA_KEY_NEXT, "the player is told that the key of the next is pressed");

    [keys handleKey:65];
    Check([target action] == MEDIA_KEY_NEXT, "the player is not told of a key that is not one of the sound");
  }

  /*
    The keys of the sound of the system come to the player as the events
    of the system that carry the type of them.
  */
  {
    KeyTarget *target = [[KeyTarget alloc] init];
    WinampMediaKeys *keys = [[WinampMediaKeys alloc] initWithTarget:target
                                                              action:@selector(mediaKey:)];

    Check([keys handleSystemDefined:EventOfKeyOfSound(16, 0x0A)],
          "the event of the key of the play is taken by the player");
    Check([target action] == MEDIA_KEY_PLAY, "the player is told that the key of the play is pressed");

    [target reset];

    Check([keys handleSystemDefined:EventOfKeyOfSound(17, 0x0A)],
          "the event of the key of the next is taken by the player");
    Check([target action] == MEDIA_KEY_NEXT, "the player is told that the key of the next is pressed");

    [target reset];

    Check(![keys handleSystemDefined:EventOfKeyOfSound(16, 0x0B)],
          "the event of the key of the play that comes up is not taken by the player");
    Check([target action] == MEDIA_KEY_NONE, "the player is not told of a key that comes up");
  }

  /*
    The player is told of the key of the sound of the system through the
    events of the system, the same way the system tells it.
  */
  if (SessionIsLocked())
  {
    printf("the session of the system is locked, so the events of it are not looked at\n");
  }
  else if (!CGPreflightListenEventAccess())
  {
    /*
      The system does not give the events of it to a process that is not
      trusted to listen to them, so the tap of the player is made and it
      hears nothing at all.
    */
    printf("the process is not trusted to listen to the events of the system, so they are not looked at\n");
  }
  else
  {
    KeyTarget *target = [[KeyTarget alloc] init];
    WinampMediaKeys *keys = [[WinampMediaKeys alloc] initWithTarget:target
                                                              action:@selector(mediaKey:)];

    [keys install];

    /* the event of the key of the play is put into the system */
    CGEventPost(kCGHIDEventTap, [EventOfKeyOfSound(16, 0x0A) CGEvent]);

    /* the tap of the player is called from the event loop of the app */
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];

    Check([target action] == MEDIA_KEY_PLAY,
          "the player is told of the key of the play through the events of the system");

    [keys uninstall];
  }

  /*
    The keys of the user must not be taken by the player.  The keys of the
    sound of the system are not hot keys of the system, and a hot key of
    the system is a key of the user that the player would take away from
    every other application.

    The player is put to listen for the keys of the sound of the system,
    and the keys of the user are looked at afterwards: a key that the
    player has taken cannot be taken again.
  */
  {
    KeyTarget *target = [[KeyTarget alloc] init];
    WinampMediaKeys *keys = [[WinampMediaKeys alloc] initWithTarget:target
                                                              action:@selector(mediaKey:)];

    [keys install];

    /* the keys of the user that the player took by mistake once */
    static const struct
    {
      unsigned int code;
      const char *name;
    } keysOfUser[] = {
      { 16, "the letter Y" },
      { 17, "the letter T" },
      { 18, "the number 1" },
      { 19, "the number 2" },
      { 20, "the number 3" },
    };

    for (size_t i = 0; i < sizeof(keysOfUser) / sizeof(keysOfUser[0]); i++)
    {
      EventHotKeyID id = { 'WAMP', (UInt32)i };
      EventHotKeyRef taken = nullptr;

      OSStatus status = RegisterEventHotKey(keysOfUser[i].code, 0, id,
                                            GetApplicationEventTarget(), 0, &taken);

      char what[128];
      snprintf(what, sizeof(what), "%s is not taken by the player", keysOfUser[i].name);
      Check(status == noErr, what);

      if (taken)
        UnregisterEventHotKey(taken);
    }

    [keys uninstall];
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
