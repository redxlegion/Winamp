/*
  The tips of the windows of the player.

  The tip is a window of its own that follows the mouse of the user.
  The colours of it are the ones that the client of windows has: the
  background is dark blue, the frame of it is a little lighter and the
  words of it are white.
*/

#import <Cocoa/Cocoa.h>

#include "skin_tooltip.h"
#include "skin.h"

#include <memory>

/*
  The colours of the tip.  The background of it is a dark blue, the
  frame of it is a little lighter and the words of it are white.
*/
#define SKIN_TOOLTIP_BACKGROUND 0x383757
#define SKIN_TOOLTIP_FRAME 0x75748B
#define SKIN_TOOLTIP_TEXT 0xFFFFFF
#define SKIN_TOOLTIP_DELAY 0.6

@interface SkinTooltipView : NSView
@property (nonatomic, strong) NSAttributedString *words;
@end

@implementation SkinTooltipView

- (void)drawRect:(NSRect)dirtyRect
{
  if (!self.words)
    return;

  NSRect frame = NSMakeRect(0.5, 0.5, NSWidth([self bounds]) - 1, NSHeight([self bounds]) - 1);

  NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:frame xRadius:4 yRadius:4];

  [[NSColor colorWithDeviceRed:((SKIN_TOOLTIP_BACKGROUND >> 16) & 0xFF) / 255.0
                          green:((SKIN_TOOLTIP_BACKGROUND >> 8) & 0xFF) / 255.0
                           blue:(SKIN_TOOLTIP_BACKGROUND & 0xFF) / 255.0
                          alpha:1] setFill];
  [path fill];

  [[NSColor colorWithDeviceRed:((SKIN_TOOLTIP_FRAME >> 16) & 0xFF) / 255.0
                          green:((SKIN_TOOLTIP_FRAME >> 8) & 0xFF) / 255.0
                           blue:(SKIN_TOOLTIP_FRAME & 0xFF) / 255.0
                          alpha:1] setStroke];
  [path setLineWidth:1];
  [path stroke];

  [self.words drawAtPoint:NSMakePoint(6, 4)];
}

@end

/*
  The window of the tip and the timer of it.  The window is made when
  the tip is shown the first time, so that the player does not make a
  window of its own when the tips are not wanted.
*/
struct SkinTooltipImpl
{
  NSWindow *window;
  SkinTooltipView *view;
  NSTimer *timer;
  NSString *text;
  int x;
  int y;

  ~SkinTooltipImpl()
  {
    [timer invalidate];
    [window orderOut:nil];
  }
};

SkinTooltip::SkinTooltip() : impl(std::make_unique<SkinTooltipImpl>()), enabled(false)
{
  impl->window = nil;
  impl->view = nil;
  impl->timer = nil;
  impl->text = nil;
  impl->x = 0;
  impl->y = 0;
}

SkinTooltip::~SkinTooltip()
{
  clear();
}

/*
  The tip of the thing that is under the mouse of the user.  The tip
  comes after the mouse has been still for a moment.
*/
void SkinTooltip::setText(const wchar_t *text, int x, int y)
{
  if (!enabled || !text || !text[0])
  {
    clear();
    return;
  }

  /* the words of the tip are put into a string of the system */
  char narrow[512];
  size_t at = 0;
  for (; text[at] && at < sizeof(narrow) - 1; at++)
    narrow[at] = (char)(text[at] & 0xFF);
  narrow[at] = 0;

  NSString *words = [NSString stringWithUTF8String:narrow];
  if (!words)
    words = @"";

  /* the tip of the thing that is already shown does not change */
  if (impl->text && [impl->text isEqualToString:words] && impl->x == x && impl->y == y)
    return;

  impl->text = words;

  impl->x = x;
  impl->y = y;

  /* the tip that is shown goes away when the mouse is moved */
  hide();

  [impl->timer invalidate];
  impl->timer = nil;

  SkinTooltip *self = this;
  impl->timer = [NSTimer scheduledTimerWithTimeInterval:SKIN_TOOLTIP_DELAY
                                                repeats:NO
                                                  block:^(NSTimer *timer) {
    self->show(x, y);
  }];
}

/*
  The tip is let go.
*/
void SkinTooltip::clear()
{
  [impl->timer invalidate];
  impl->timer = nil;

  impl->text = nil;

  hide();
}

/*
  The tip is shown at the place of the mouse of the user.
*/
void SkinTooltip::show(int x, int y)
{
  if (!impl->text)
    return;

  NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSColor colorWithDeviceRed:((SKIN_TOOLTIP_TEXT >> 16) & 0xFF) / 255.0
                           green:((SKIN_TOOLTIP_TEXT >> 8) & 0xFF) / 255.0
                            blue:(SKIN_TOOLTIP_TEXT & 0xFF) / 255.0
                           alpha:1], NSForegroundColorAttributeName,
    [NSFont systemFontOfSize:11], NSFontAttributeName, nil];

  NSAttributedString *words = [[NSAttributedString alloc] initWithString:impl->text
                                                              attributes:attributes];

  NSSize size = [words size];
  size.width = ceil(size.width) + 12;
  size.height = ceil(size.height) + 8;

  if (!impl->window)
  {
    impl->window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                                styleMask:NSWindowStyleMaskBorderless
                                                  backing:NSBackingStoreBuffered
                                                    defer:NO];
    [impl->window setOpaque:NO];
    [impl->window setBackgroundColor:[NSColor clearColor]];
    [impl->window setHasShadow:NO];
    [impl->window setLevel:NSStatusWindowLevel];
    [impl->window setIgnoresMouseEvents:YES];
    [impl->window setReleasedWhenClosed:NO];

    impl->view = [[SkinTooltipView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    [impl->window setContentView:impl->view];
  }
  else
  {
    [impl->window setFrame:NSMakeRect(0, 0, size.width, size.height) display:NO];
    [impl->view setFrame:NSMakeRect(0, 0, size.width, size.height)];
  }

  impl->view.words = words;

  /* the tip is a little away from the mouse of the user */
  [impl->window setFrameOrigin:NSMakePoint(x + 12, y - size.height - 20)];
  [impl->window orderFront:nil];
}

/*
  The tip is taken away from the screen.
*/
void SkinTooltip::hide()
{
  if (impl->window)
    [impl->window orderOut:nil];
}

/*
  The tips of the window of the player.  The names of them are the ones
  of the client of windows.
*/
const wchar_t *SkinTooltipForAction(int action, int x, int y)
{
  switch (action)
  {
    case SKIN_ACTION_SHADE:
      return L"Toggle Windowshade Mode";
    case SKIN_ACTION_MINIMIZE:
      return L"Minimize";
    case SKIN_ACTION_CLOSE:
      return L"Close";
    case SKIN_ACTION_MENU:
      return L"Winamp Menu";
    case SKIN_ACTION_EQ:
      return L"Toggle Graphical Equalizer";
    case SKIN_ACTION_PL:
      return L"Toggle Playlist Editor";
    case SKIN_ACTION_CLUTTER + 0:
      return L"Options Menu";
    case SKIN_ACTION_CLUTTER + 1:
      return L"Toggle Always-On-Top";
    case SKIN_ACTION_CLUTTER + 2:
      return L"File Info Box";
    case SKIN_ACTION_CLUTTER + 3:
      return L"Toggle Doublesize Mode";
    case SKIN_ACTION_CLUTTER + 4:
      return L"Visualization Menu";
    case SKIN_ACTION_VOLUME:
      return L"Volume Bar";
    case SKIN_ACTION_BALANCE:
      return L"Panning Bar";
    case SKIN_ACTION_POSITION:
      return L"Seeking Bar";
    case SKIN_ACTION_SHUFFLE:
      return L"Toggle Shuffle";
    case SKIN_ACTION_REPEAT:
      return L"Toggle Repeat";
    case SKIN_ACTION_ABOUT:
      return L"About Winamp";
    case SKIN_ACTION_EJECT:
      return L"Open file(s)";
    case SKIN_ACTION_BUTTON + 0:
      return L"Previous Track";
    case SKIN_ACTION_BUTTON + 1:
      return L"Play";
    case SKIN_ACTION_BUTTON + 2:
      return L"Pause";
    case SKIN_ACTION_BUTTON + 3:
      return L"Stop";
    case SKIN_ACTION_BUTTON + 4:
      return L"Next Track";
    case SKIN_ACTION_TIME:
      return L"Time Display (click to toggle elapsed/remaining)";
  	default:
  		break;
  }

  /* the name of the song that is shown in the window */
  if (x >= 105 && x <= 266 && y >= 24 && y <= 35)
    return L"Song Title (right-click for options)";

  return nullptr;
}
