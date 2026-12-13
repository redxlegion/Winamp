/*
  The hotkeys of the player.

  The keys of the sound of the system are the hotkeys of the player, the
  same way the plugin of the hotkeys of the client of windows takes them
  and does what the player does with them.

  The keys of the sound of the system come to the player as the events of
  the system that carry the type of them.  The player takes no key of the
  user, for a player that takes the keys of the user while he is writing
  in another application is of no use to him.
*/

#ifndef WINAMP_MAC_MEDIAKEYS_H
#define WINAMP_MAC_MEDIAKEYS_H

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

@class NSEvent;

/* the actions of the keys of the sound of the system */
enum
{
  MEDIA_KEY_NONE = 0,
  MEDIA_KEY_PLAY,
  MEDIA_KEY_NEXT,
  MEDIA_KEY_PREVIOUS,
  MEDIA_KEY_FORWARD,
  MEDIA_KEY_BACK
};

/*
  The action of a key of the sound of the system.  The code of the key is
  the one of the system, and the action is MEDIA_KEY_NONE when the key is
  not one of the player.
*/
int MediaKeyAction(unsigned int code);

@interface WinampMediaKeys : NSObject
{
  id _target;
  SEL _action;

  /* the tap of the events of the system that carry the type of a key of
     the sound of the system */
  CFMachPortRef _tap;
  CFRunLoopSourceRef _source;
}
- (instancetype)initWithTarget:(id)target action:(SEL)action;

/*
  The player begins to listen for the keys of the sound of the system.  No
  key of the user is taken: the keys of the sound of the system are not
  hot keys of the system, and a hot key of the system is a key of the user
  that the player would take away from every other application.
*/
- (void)install;

/* the player stops listening for the keys of the sound of the system */
- (void)uninstall;

/*
  The event of the system that carries the type of a key of the sound of
  the system is given to the player, and the player does what the key
  tells it to do.  The answer is YES when the event was a key of the
  sound of the system.
*/
- (BOOL)handleSystemDefined:(NSEvent *)event;

/* the key of the sound of the system that is pressed */
- (void)handleKey:(unsigned int)code;
@end

#endif
