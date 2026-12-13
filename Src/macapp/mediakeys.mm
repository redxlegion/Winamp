/*
  The hotkeys of the player.

  The keys of the sound of the system are the hotkeys of the player, with them.

  The keys of the sound of the system come to the player as the events of
  the system that carry the type of them.  The player takes no key of the
  user: the keys of the sound of the system are not hot keys of the
  system, and a hot key of the system is a key of the user that the
  player would take away from every other application.
*/

#include "mediakeys.h"

#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>

/*
  The types of the keys of the sound of the system.  They are the types of
  the system.

  The types are the numbers of the keys of the system, and they are not
  the numbers of the keys of the keyboard: the key of the play is the
  number 16 of the system and the letter Y of the keyboard is the number
  16 of the keyboard, and the two of them are not the same key.
*/
enum
{
  KEY_OF_SOUND_PLAY = 16,
  KEY_OF_SOUND_NEXT = 17,
  KEY_OF_SOUND_PREVIOUS = 18,
  KEY_OF_SOUND_FAST_FORWARD = 19,
  KEY_OF_SOUND_REWIND = 20
};

/*
  The type of the event of the system that carries the type of a key of the
  sound of the system.  It is the type of the events of the system
  (NX_SYSDEFINED).
*/
#define TYPE_OF_EVENT_OF_KEY_OF_SOUND 14

/*
  The kind of the event of the system that carries the type of a key of the
  sound of the system.
*/
#define KIND_OF_EVENT_OF_KEY_OF_SOUND 8

/*
  The state of the key of the sound of the system when the key goes down.
  The state of the key that comes up is 0x0B.
*/
#define STATE_OF_KEY_THAT_GOES_DOWN 0x0A

/*
  The action of a key of the sound of the system.  The code of the key is
  the one of the system, and the action is MEDIA_KEY_NONE when the key is
  not one of the player.
*/
int MediaKeyAction(unsigned int code)
{
  switch (code)
  {
    case KEY_OF_SOUND_PLAY:
      return MEDIA_KEY_PLAY;

    case KEY_OF_SOUND_NEXT:
      return MEDIA_KEY_NEXT;

    case KEY_OF_SOUND_PREVIOUS:
      return MEDIA_KEY_PREVIOUS;

    case KEY_OF_SOUND_FAST_FORWARD:
      return MEDIA_KEY_FORWARD;

    case KEY_OF_SOUND_REWIND:
      return MEDIA_KEY_BACK;

    default:
      return MEDIA_KEY_NONE;
  }
}

/*
  The tap of the events of the system that carry the type of a key of the
  sound of the system.  The event is given to the player as it is, for the
  player only listens to them.
*/
static CGEventRef MediaKeyTap(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context)
{
  WinampMediaKeys *keys = (__bridge WinampMediaKeys *)context;

  @try
  {
    NSEvent *nsEvent = [NSEvent eventWithCGEvent:event];
    if (nsEvent)
      [keys handleSystemDefined:nsEvent];
  }
  @catch (NSException *exception)
  {
    /* the event is not one of the keys of the sound of the system */
  }

  return event;
}

@implementation WinampMediaKeys

- (instancetype)initWithTarget:(id)target action:(SEL)action
{
  self = [super init];
  if (!self)
    return nil;

  _target = target;
  _action = action;
  _tap = nullptr;
  _source = nullptr;

  return self;
}

/*
  The player begins to listen for the keys of the sound of the system.

  The keys of the sound of the system come as the events of the system
  that carry the type of them, and the player listens for the events of
  that kind.  The player takes no hot key of the system: the hot keys of
  the system are the keys of the user, and the keys of the sound of the
  system are not among them.
*/
- (void)install
{
  if (_tap)
    return;

  /*
    The tap is on the events of the session of the system that carry the
    type of a key of the sound of the system.  The tap is a listener: the
    events are given to the player as they are, for the player takes no key
    of the user.  A tap that only listens needs no permission of the
    system, and one that changes the events of it needs one.
  */
  _tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionListenOnly,
                          CGEventMaskBit(TYPE_OF_EVENT_OF_KEY_OF_SOUND), MediaKeyTap,
                          (__bridge void *)self);
  if (!_tap)
  {
    printf("the keys of the sound of the system cannot be taken\n");
    return;
  }

  _source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, _tap, 0);
  CFRunLoopAddSource(CFRunLoopGetCurrent(), _source, kCFRunLoopCommonModes);

  CGEventTapEnable(_tap, true);
}

/*
  The player stops listening for the keys of the sound of the system.
*/
- (void)uninstall
{
  if (!_tap)
    return;

  CGEventTapEnable(_tap, false);

  if (_source)
  {
    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), _source, kCFRunLoopCommonModes);
    CFRelease(_source);
    _source = nullptr;
  }

  CFRelease(_tap);
  _tap = nullptr;
}

/*
  The event of the system that carries the type of a key of the sound of
  the system is given to the player.  The type of the key is in the upper
  half of the first number of the event and the state of the key is in
  the second byte of it, the same way the system puts them there.
*/
- (BOOL)handleSystemDefined:(NSEvent *)event
{
  if (!event || event.type != NSEventTypeSystemDefined)
    return NO;

  /* the kind of the event of a key of the sound of the system */
  if (event.subtype != KIND_OF_EVENT_OF_KEY_OF_SOUND)
    return NO;

  unsigned short code = (unsigned short)((event.data1 >> 16) & 0xFFFF);

  if (MediaKeyAction(code) == MEDIA_KEY_NONE)
    return NO;

  /* the key that comes up is not a key that is pressed */
  unsigned short state = (unsigned short)((event.data1 >> 8) & 0xFF);
  if (state != STATE_OF_KEY_THAT_GOES_DOWN)
    return NO;

  [self handleKey:code];

  return YES;
}

/*
  The key of the sound of the system that is pressed, so the player does
  what the key tells it to do.
*/
- (void)handleKey:(unsigned int)code
{
  int action = MediaKeyAction(code);
  if (action == MEDIA_KEY_NONE)
    return;

  if (_target && _action && [_target respondsToSelector:_action])
  {
    /* the number of the key is given to the action as a number */
    NSMethodSignature *signature = [_target methodSignatureForSelector:_action];
    if (signature != nil)
    {
      NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
      [invocation setSelector:_action];
      [invocation setTarget:_target];
      id argument = @(action);
      [invocation setArgument:&argument atIndex:2];
      [invocation invoke];
    }
  }
}

@end
