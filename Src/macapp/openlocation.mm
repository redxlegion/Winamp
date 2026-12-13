/*
  The window that asks for a place on the network.

  It has the places that were used before in it.  The places are kept in the settings of the
  player, with the names the client of windows gives them.
*/

#include "openlocation.h"

#include <vector>

/*
  The headers of the api layer of the player come first, for the macros
  of the system do not get in the way of the ones of the layer.
*/
#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/wasabi_std_wnd.h>

#import <AppKit/AppKit.h>

#include "../Winamp/config/config.h"
#include "../Winamp/config/settings.h"
#include "../Winamp/text.h"

/* the number of the places that are kept */
static const int kPlacesKept = 10;

/*
  The window that asks for a place on the network.
*/
@interface WinampOpenLocationWindow : NSWindow
{
  Config *config;
  std::wstring *place;

  NSComboBox *field;
  std::vector<std::wstring> places;
}

- (id)initWithConfig:(Config *)theConfig place:(std::wstring *)thePlace;

/* the place that is written in the field is opened */
- (void)openPlace:(id)sender;

/* the window is closed without a place */
- (void)cancel:(id)sender;

/* the list of the places that were used is emptied */
- (void)resetPlaces:(id)sender;

@end

@implementation WinampOpenLocationWindow

/*
  The window is made.  The places that were used before are put in it.
*/
- (id)initWithConfig:(Config *)theConfig place:(std::wstring *)thePlace
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 480, 160)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  config = theConfig;
  place = thePlace;

  [self setTitle:@"Open Location"];

  NSView *content = [self contentView];

  NSTextField *label = [NSTextField labelWithString:@"Enter the address of the place:"];
  [label setFrame:NSMakeRect(20, 115, 300, 20)];
  [content addSubview:label];

  field = [[NSComboBox alloc] initWithFrame:NSMakeRect(20, 85, 440, 26)];
  [field setEditable:YES];
  [content addSubview:field];

  /* the places that were used before are read out of the settings */
  for (int at = 1; at <= kPlacesKept; at++)
  {
    char key[32];
    snprintf(key, sizeof(key), "RecentURL%d", at);

    wchar_t text[1024];
    config->getString(SETTINGS_SECTION_NETWORK, key, text, 1024, L"");
    if (!text[0])
      break;

    places.push_back(text);

    NSString *recent = [NSString stringWithUTF8String:Utf8FromWide(text).c_str()];
    if (recent)
      [field addItemWithObjectValue:recent];
  }

  NSButton *open = [[NSButton alloc] initWithFrame:NSMakeRect(390, 20, 70, 28)];
  [open setTitle:@"Open"];
  [open setBezelStyle:NSBezelStyleRounded];
  [open setKeyEquivalent:@"\r"];
  [open setTarget:self];
  [open setAction:@selector(openPlace:)];
  [content addSubview:open];

  NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(310, 20, 70, 28)];
  [cancel setTitle:@"Cancel"];
  [cancel setBezelStyle:NSBezelStyleRounded];
  [cancel setKeyEquivalent:@"\033"];
  [cancel setTarget:self];
  [cancel setAction:@selector(cancel:)];
  [content addSubview:cancel];

  NSButton *reset = [[NSButton alloc] initWithFrame:NSMakeRect(210, 20, 90, 28)];
  [reset setTitle:@"Reset"];
  [reset setBezelStyle:NSBezelStyleRounded];
  [reset setTarget:self];
  [reset setAction:@selector(resetPlaces:)];
  [content addSubview:reset];

  [self center];

  return self;
}

/*
  The place that is written in the field is opened.  It is put in the list
  of the places that were used.
*/
- (void)openPlace:(id)sender
{
  NSString *text = [[field stringValue] stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
  if (!text || !text.length)
  {
    [self cancel:sender];
    return;
  }

  std::wstring wide = WideFromUtf8([text UTF8String]);

  /* the place is put at the head of the list of the places */
  for (size_t i = 0; i < places.size(); i++)
  {
    if (places[i] == wide)
    {
      places.erase(places.begin() + i);
      break;
    }
  }

  places.insert(places.begin(), wide);

  if ((int)places.size() > kPlacesKept)
    places.resize(kPlacesKept);

  /* the list of the places is written into the settings */
  for (int at = 1; at <= kPlacesKept; at++)
  {
    char key[32];
    snprintf(key, sizeof(key), "RecentURL%d", at);

    if (at <= (int)places.size())
      config->setString(SETTINGS_SECTION_NETWORK, key, places[(size_t)at - 1].c_str());
    else
      config->setString(SETTINGS_SECTION_NETWORK, key, L"");
  }

  config->save();

  if (place)
    *place = wide;

  [NSApp stopModalWithCode:NSModalResponseOK];
}

/*
  The window is closed without a place.
*/
- (void)cancel:(id)sender
{
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

/*
  The list of the places that were used is emptied.
*/
- (void)resetPlaces:(id)sender
{
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Do you want to clear the list of the places that were used?"];
  [alert addButtonWithTitle:@"Yes"];
  [alert addButtonWithTitle:@"No"];

  if ([alert runModal] != NSAlertFirstButtonReturn)
    return;

  places.clear();

  for (int at = 1; at <= kPlacesKept; at++)
  {
    char key[32];
    snprintf(key, sizeof(key), "RecentURL%d", at);
    config->setString(SETTINGS_SECTION_NETWORK, key, L"");
  }

  config->save();

  [field removeAllItems];
}

@end

/*
  The place on the network is asked for.
*/
NSWindow *WinampCreateLocationWindow(Config *config, std::wstring *place)
{
  return [[WinampOpenLocationWindow alloc] initWithConfig:config place:place];
}

void WinampAskForLocation(Config *config, std::wstring *place)
{
  @autoreleasepool
  {
    NSWindow *window = WinampCreateLocationWindow(config, place);
    if (!window)
      return;

    [NSApp runModalForWindow:window];
    [window close];
  }
}
