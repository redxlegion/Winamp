/*
  The window of the video.

  A song that has a picture in it shows it in a window of its own.  The
  picture is played by the system of the system, with the plugin of the video.

  The sound of the song comes out of the player itself, so the window of
  the video is quiet.  The picture follows the sound, so the two are
  always at the same place of the song.
*/

#include "video.h"

#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UTType.h>

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define
  function templates with the same names.  The bfc headers have been
  parsed already, so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include <bfc/wasabi_std_wnd.h>

#include "../Winamp/playback/tag.h"
#include "../Winamp/text.h"

#include <cmath>
#include <cstring>

#include "../Winamp/playback/playback.h"

/*
  The file is a film when the kind of it is one of the system.  The songs
  that have a picture of an album in them are not films.
*/
static bool IsFilm(NSString *path)
{
  NSURL *url = [NSURL fileURLWithPath:path];
  if (!url)
    return false;

  UTType *kind = nil;
  if (![url getResourceValue:&kind forKey:NSURLContentTypeKey error:nil] || !kind)
    return false;

  UTType *film = [UTType typeWithIdentifier:@"public.movie"];

  return film && [kind conformsToType:film];
}

/* the height of the bar of the buttons under the picture */
#define VIDEO_BAR_HEIGHT 26

/*
  The view of the picture and the bar of the buttons under it.  The
  picture is put in the view again when the window is made bigger.
*/
@interface WinampVideoContentView : NSView
{
  Playback *playback;

  AVPlayerLayer *_layer;

  /* the picture of the album of the song */
  NSImageView *_picture;

  NSButton *_playButton;
  NSButton *_stopButton;
  NSSlider *_position;
  NSTextField *_timeLabel;

  /* the bar of the buttons is in the window */
  BOOL _barShown;
}

- (id)initWithPlayback:(Playback *)thePlayback layer:(AVPlayerLayer *)layer;

/* the button of the play and of the pause */
- (void)setPlaying:(BOOL)playing;

/* the bar of the place of the song */
- (void)setPosition:(double)position;

/* the time of the song that plays */
- (void)setTimeText:(NSString *)text;

/* the picture of the album of the song is in the window */
- (void)setPicture:(NSImage *)picture;

/* the bar of the buttons is in the window, or it is not */
- (void)setBarShown:(BOOL)shown;

@end

@implementation WinampVideoContentView

- (id)initWithPlayback:(Playback *)thePlayback layer:(AVPlayerLayer *)layer
{
  self = [super initWithFrame:NSMakeRect(0, 0, 480, 360)];

  if (!self)
    return nil;

  playback = thePlayback;
  _layer = layer;
  _barShown = YES;

  [self setWantsLayer:YES];
  [[self layer] addSublayer:_layer];

  /* the picture of the album of the song */
  _picture = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, 480, 360)];
  [_picture setImageScaling:NSImageScaleProportionallyUpOrDown];
  [_picture setHidden:YES];
  [self addSubview:_picture];

  /* the button of the play and of the pause */
  _playButton = [[NSButton alloc] initWithFrame:NSMakeRect(8, 4, 26, 18)];
  [_playButton setBezelStyle:NSBezelStyleRounded];
  [_playButton setImage:[NSImage imageWithSystemSymbolName:@"play.fill"
                                   accessibilityDescription:@"Play"]];
  [_playButton setTarget:self];
  [_playButton setAction:@selector(playPressed:)];
  [self addSubview:_playButton];

  /* the button of the stop */
  _stopButton = [[NSButton alloc] initWithFrame:NSMakeRect(38, 4, 26, 18)];
  [_stopButton setBezelStyle:NSBezelStyleRounded];
  [_stopButton setImage:[NSImage imageWithSystemSymbolName:@"stop.fill"
                                  accessibilityDescription:@"Stop"]];
  [_stopButton setTarget:self];
  [_stopButton setAction:@selector(stopPressed:)];
  [self addSubview:_stopButton];

  /* the bar of the place of the song */
  _position = [[NSSlider alloc] initWithFrame:NSMakeRect(70, 6, 300, 14)];
  [_position setMinValue:0.0];
  [_position setMaxValue:1.0];
  [_position setContinuous:YES];
  [_position setTarget:self];
  [_position setAction:@selector(positionChanged:)];
  [self addSubview:_position];

  /* the time of the song that plays */
  _timeLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(380, 6, 90, 14)];
  [_timeLabel setEditable:NO];
  [_timeLabel setSelectable:NO];
  [_timeLabel setBezelStyle:NSTextFieldRoundedBezel];
  [_timeLabel setAlignment:NSTextAlignmentRight];
  [_timeLabel setStringValue:@"0:00 / 0:00"];
  [self addSubview:_timeLabel];

  [self setFrameSize:NSMakeSize(480, 360)];

  return self;
}

/*
  The picture is put in the view again when the view is made bigger.
*/
- (void)setFrameSize:(NSSize)size
{
  [super setFrameSize:size];

  if (!_barShown)
  {
    /* the picture of the album of the song fills the window */
    [_layer setFrame:CGRectZero];
    [_picture setFrame:NSMakeRect(0, 0, size.width, size.height)];
    return;
  }

  [_layer setFrame:CGRectMake(0, VIDEO_BAR_HEIGHT, size.width, size.height - VIDEO_BAR_HEIGHT)];

  CGFloat bar = size.width - 170;
  if (bar < 120)
    bar = 120;

  [_position setFrame:NSMakeRect(70, 6, bar, 14)];
  [_timeLabel setFrame:NSMakeRect(70 + bar + 6, 6, size.width - (70 + bar + 6) - 8, 14)];
}

/*
  The picture of the album of the song is in the window.
*/
- (void)setPicture:(NSImage *)picture
{
  [_picture setImage:picture];
  [_picture setHidden:picture ? NO : YES];
}

/*
  The bar of the buttons is in the window, or it is not.  A song that is
  not a film has no bar, for there is nothing to play or to seek in it.
*/
- (void)setBarShown:(BOOL)shown
{
  if (_barShown == shown)
    return;

  _barShown = shown;

  [_playButton setHidden:!shown];
  [_stopButton setHidden:!shown];
  [_position setHidden:!shown];
  [_timeLabel setHidden:!shown];

  [self setFrameSize:[self frame].size];
}

- (void)setPlaying:(BOOL)playing
{
  NSImage *image = playing ? [NSImage imageWithSystemSymbolName:@"pause.fill"
                                       accessibilityDescription:@"Pause"]
                            : [NSImage imageWithSystemSymbolName:@"play.fill"
                                       accessibilityDescription:@"Play"];

  if (image)
    [_playButton setImage:image];
}

/*
  The bar of the place is not moved while the mouse holds it, so the place
  the mouse puts it in stays there.
*/
- (void)setPosition:(double)position
{
  double held = [_position doubleValue];

  if (fabs(held - position) > 0.02)
    return;

  [_position setDoubleValue:position];
}

- (void)setTimeText:(NSString *)text
{
  if (text)
    [_timeLabel setStringValue:text];
}

/*
  The song plays or stops, with the buttons of the window of the video.
*/
- (void)playPressed:(id)sender
{
  if (!playback)
    return;

  if (playback->isPlaying() && !playback->isPaused())
    playback->pause();
  else
    playback->play();
}

- (void)stopPressed:(id)sender
{
  if (!playback)
    return;

  playback->stop();
}

/*
  The song goes to the place of the bar, when the place of the song is pulled.
*/
- (void)positionChanged:(id)sender
{
  if (!playback)
    return;

  double value = [_position doubleValue];

  if (value < 0.0)
    value = 0.0;
  if (value > 1.0)
    value = 1.0;

  int length = playback->getLength();
  if (length > 0)
    playback->seek((int)(value * (double)length));
}

@end

@implementation WinampVideoWindow

- (id)initWithPlayback:(Playback *)thePlayback
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 480, 360)
                            styleMask:(NSWindowStyleMaskTitled |
                                      NSWindowStyleMaskClosable |
                                      NSWindowStyleMaskResizable |
                                      NSWindowStyleMaskMiniaturizable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  playback = thePlayback;

  [self setTitle:@"Video"];
  [self setReleasedWhenClosed:NO];
  [self setMinSize:NSMakeSize(160, 120)];

  _path = nil;
  _player = nil;
  _timer = nil;
  _stopOnClose = YES;
  _autoOpen = YES;
  _autoClose = YES;
  _updateSize = NO;
  _autoFullscreen = NO;
  _removeFullscreenOnStop = YES;
  _flip = NO;
  _doubleSize = NO;
  _halfSize = NO;
  _flipped = NO;
  _savedFrame = NSZeroRect;
  _placed = NO;
  _pictureSize = CGSizeZero;
  _loadGeneration = 0;
  _showingFilm = NO;
  _contentShown = NO;
  _hidden = NO;
  _albumArt = YES;

  _layer = [AVPlayerLayer playerLayerWithPlayer:nil];
  [_layer setVideoGravity:AVLayerVideoGravityResizeAspect];

  WinampVideoContentView *view =
      [[WinampVideoContentView alloc] initWithPlayback:playback layer:_layer];
  [self setContentView:view];

  [self center];

  return self;
}

/*
  The file of the song is shown in the window: the film of it, or the
  picture of the album of it.

  It says whether there was something to show.  A song that is not a
  film and that has no picture of an album in it has nothing to show.
*/
- (BOOL)showPath:(NSString *)path
{
  if (!path || !path.length)
    return NO;

  /* the song that plays is the one that is shown already */
  if (_path && [_path isEqualToString:path])
  {
    /* the window stays closed when the user closed it */
    if (!_hidden)
      [self openWindow];

    return YES;
  }

  /* what was shown before is not shown any more */
  [self clearContent];

  _path = [path copy];
  _hidden = NO;

  /* the picture of the old song is of no use for the new one */
  _pictureSize = CGSizeZero;

  if (![self buildContent])
  {
    _path = nil;
    return NO;
  }

  /* the window of the video opens by itself when the song plays */
  if (_autoOpen)
    [self openWindow];

  return YES;
}

/*
  The film of the song or the picture of the album of it is put into the
  window.  It says whether there was something to put in it.
*/
- (BOOL)buildContent
{
  if (_contentShown)
    return YES;

  if (!_path)
    return NO;

  if (IsFilm(_path))
  {
    [self showFilm:_path];
    return YES;
  }

  /* the picture of the album of the song is not wanted */
  if (!_albumArt)
    return NO;

  return [self showPicture:_path];
}

/*
  The film of the song is played in the window.
*/
- (void)showFilm:(NSString *)path
{
  NSURL *url = [NSURL fileURLWithPath:path];
  if (!url)
    return;

  _showingFilm = YES;
  _contentShown = YES;

  /* the bar of the buttons is in the window, for the film plays in it */
  [[self pictureView] setBarShown:YES];
  [[self pictureView] setPicture:nil];

  _player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithURL:url]];

  /* the video stops when it is over.*/
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(videoEnded:)
                                               name:AVPlayerItemDidPlayToEndTimeNotification
                                             object:[_player currentItem]];

  /*
    The sound of the song comes out of the player itself, so the window of
    the video is quiet.
  */
  [_player setVolume:0.0];

  [_layer setPlayer:_player];

  /* the window of the video takes the size of the picture of the song */
  if (_updateSize)
    [self resizeToPicture];

  [_player play];

  [self followSound];
  [self startFollowing];
}

/*
  The picture of the album of the song is shown in the window.  It is
  read out of the file of the song, the same way the client of windows
  reads it out of the file of the song.
*/
- (BOOL)showPicture:(NSString *)path
{
  const char *bytes = [path UTF8String];
  std::wstring wide = WideFromUtf8(bytes, bytes ? strlen(bytes) : 0);

  std::string data;
  std::string kind;

  if (!TagReadPicture(wide.c_str(), &data, &kind) || data.empty())
    return NO;

  NSData *picture = [NSData dataWithBytes:data.data() length:data.size()];
  NSImage *art = picture ? [[NSImage alloc] initWithData:picture] : nil;
  if (!art)
    return NO;

  _showingFilm = NO;
  _contentShown = YES;

  /*
    The bar of the buttons is not in the window, for there is nothing to
    play or to seek in the picture of the album of the song.
  */
  [[self pictureView] setBarShown:NO];
  [[self pictureView] setPicture:art];

  /* the window of the video takes the size of the picture of the album */
  _pictureSize = [art size];

  if (_updateSize)
    [self applyPictureSize:_pictureSize];

  return YES;
}

/*
  The window of the video opens in front of the player.
*/
- (void)openWindow
{
  /* the place of the window of the video is the one it was */
  if (!_placed && !NSEqualRects(_savedFrame, NSZeroRect))
  {
    [self setFrame:_savedFrame display:YES];
    _placed = YES;
  }

  /*
    The player is brought to the front first, for a window of an
    application that is not in front does not get the keyboard.
  */
  Wasabi::Std::Wnd::activateApp();
  [self makeKeyAndOrderFront:nil];

  /* the window of the video takes the whole screen */
  if (_autoFullscreen)
    [self setFullscreen];
}

/*
  The window shows nothing: the film stops and the picture of the album
  of the song is taken away.
*/
- (void)clearContent
{
  [_timer invalidate];
  _timer = nil;

  /* the readings of the tracks that are on their way are of no use */
  ++_loadGeneration;

  if (_player)
  {
    [_player pause];
    [_player replaceCurrentItemWithPlayerItem:nil];
    [_layer setPlayer:nil];
    _player = nil;
  }

  [[NSNotificationCenter defaultCenter] removeObserver:self];

  _showingFilm = NO;
  _contentShown = NO;

  [[self pictureView] setPicture:nil];
  [[self pictureView] setBarShown:YES];
}

/*
  The view of the picture and of the bar of the buttons.
*/
- (WinampVideoContentView *)pictureView
{
  return (WinampVideoContentView *)[self contentView];
}

/*
  The size of the picture of the song, in points.  The turn of the
  camera is taken into the account, so the picture is the right way up.
*/
static CGSize PictureSizeOfTrack(AVAssetTrack *track)
{
  CGSize size = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
  return CGSizeMake(fabs(size.width), fabs(size.height));
}

/*
  The window of the video takes the size of the picture of the song.

  The tracks of the song are read out of it in the background, for the
  reading of them takes a while.  The size of the window is set in the
  main thread, for the windows of the app are made there.
*/
- (void)resizeToPicture
{
  /* the size that is known is used at once, for the window does not
     wait for the reading of the tracks */
  if (_pictureSize.width > 0.0)
    [self applyPictureSize:_pictureSize];

  AVPlayerItem *item = [_player currentItem];
  if (!item)
    return;

  AVAsset *asset = [item asset];
  if (!asset)
    return;

  /* each reading of the tracks has its own number, for the reading of
     an old song does not change the window of a new one */
  NSUInteger generation = ++_loadGeneration;

  __weak typeof(self) weakSelf = self;

  void (^found)(AVAssetTrack *) = ^(AVAssetTrack *track) {
    if (!track)
      return;

    /* the size of the picture is read in the background too, for the
       reading of it can take a while */
    [track loadValuesAsynchronouslyForKeys:@[@"naturalSize", @"preferredTransform"]
                         completionHandler:^{
      CGSize picture = PictureSizeOfTrack(track);

      dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_loadGeneration != generation)
          return;

        [strongSelf applyPictureSize:picture];
      });
    }];
  };

  if (@available(macOS 12.0, *))
  {
    [asset loadTracksWithMediaType:AVMediaTypeVideo
                 completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
      found(tracks.firstObject);
    }];
    return;
  }

  /*
    On the systems before macOS 12 the tracks are read out of the key of
    them, and the kind of each one of them is looked at by hand.
  */
  [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{
    AVAssetTrack *track = nil;

    for (AVAssetTrack *candidate in asset.tracks)
    {
      if ([[candidate mediaType] isEqualToString:AVMediaTypeVideo])
      {
        track = candidate;
        break;
      }
    }

    found(track);
  }];
}

/*
  The window of the video takes the size of the picture of the song, the
  half size or the double size of it.
*/
- (void)applyPictureSize:(CGSize)picture
{
  if (picture.width < 1.0 || picture.height < 1.0)
    return;

  _pictureSize = picture;

  NSSize wanted = NSMakeSize(picture.width, picture.height);

  /* the bar of the buttons is under the picture of the film */
  if (_showingFilm)
    wanted.height += VIDEO_BAR_HEIGHT;

  if (_halfSize)
    wanted = NSMakeSize(wanted.width / 2.0, wanted.height / 2.0);
  else if (_doubleSize)
    wanted = NSMakeSize(wanted.width * 2.0, wanted.height * 2.0);

  [self setContentSize:[self clampToScreen:wanted]];
}

/*
  The window of the video takes the size that is known now: the size of
  the picture of the film, or the size of the picture of the album of the
  song.
*/
- (void)applyKnownSize
{
  if (_showingFilm)
  {
    [self resizeToPicture];
    return;
  }

  [self applyPictureSize:_pictureSize];
}

/*
  The options of the window of the video.
*/
- (void)setAutoOpen:(BOOL)value
{
  _autoOpen = value;
}

- (void)setAutoClose:(BOOL)value
{
  _autoClose = value;
}

- (void)setStopOnClose:(BOOL)value
{
  _stopOnClose = value;
}

- (void)setUpdateSize:(BOOL)value
{
  _updateSize = value;
}

/*
  The window of the video takes the whole screen when the song begins, and
  leaves it when the song is over.
*/
- (void)setAutoFullscreen:(BOOL)value
{
  _autoFullscreen = value;
}

- (void)setRemoveFullscreenOnStop:(BOOL)value
{
  _removeFullscreenOnStop = value;
}

/* the picture of the video is flipped vertically */
- (void)setFlip:(BOOL)value
{
  if (_flip == value)
    return;

  _flip = value;
  [self toggleFlip];
}

/*
  The video is over, so it stops.
*/
- (void)videoEnded:(NSNotification *)notification
{
  [_player pause];
  [_player seekToTime:kCMTimeZero];

  /*
    The window of the video goes away when the song is over, when the option of it is on.
  */
  if (_autoClose)
    [self closeVideo];
}

/*
  The window takes the size of the picture of the song, the half size or the
  double size, with the keys of the window of the video.
*/
- (void)setNormalSize
{
  _halfSize = NO;
  _doubleSize = NO;
  [self applyKnownSize];
}

- (void)setHalfSize
{
  _halfSize = YES;
  _doubleSize = NO;
  [self applyKnownSize];
}

- (void)setDoubleSize
{
  _halfSize = NO;
  _doubleSize = YES;
  [self applyKnownSize];
}

/* the window does not become bigger than the screen of the system */
- (NSSize)clampToScreen:(NSSize)size
{
  NSSize screen = [[NSScreen mainScreen] visibleFrame].size;

  if (size.width > screen.width)
    size.width = screen.width;
  if (size.height > screen.height)
    size.height = screen.height;

  return size;
}

- (void)setFullscreen
{
  [self toggleFullScreen:nil];
}

/*
  The picture of the album of the song is shown in the window, or it is
  not.
*/
- (void)setAlbumArt:(BOOL)value
{
  _albumArt = value;
}

/*
  The picture of the video is flipped vertically, with the shift key and the F key.
*/
- (void)toggleFlip
{
  _flipped = !_flipped;

  if (!_layer)
    return;

  if (_flipped)
  {
    CGFloat h = _layer.bounds.size.height;
    CGAffineTransform t = CGAffineTransformConcat(
        CGAffineTransformMakeTranslation(0, h),
        CGAffineTransformMakeScale(1.0, -1.0));
    [_layer setAffineTransform:t];
  }
  else
  {
    [_layer setAffineTransform:CGAffineTransformIdentity];
  }
}

/* the place of the window of the video is remembered for the next time */
- (void)setSavedFrame:(NSRect)frame
{
  _savedFrame = frame;
}

/*
  The window of the video opens with the keys of the keyboard: the
  space and the return keys start and stop the song, the shift key and
  the F key flip the picture, the Alt key and the return key take the
  window full screen and the escape key closes it.
*/
- (void)keyDown:(NSEvent *)event
{
  NSString *characters = [event charactersIgnoringModifiers];

  if ([event modifierFlags] & NSEventModifierFlagShift && characters.length == 1 &&
      [characters caseInsensitiveCompare:@"f"] == NSOrderedSame)
  {
    [self toggleFlip];
    return;
  }

  if ([event modifierFlags] & NSEventModifierFlagOption &&
      ([event keyCode] == 36 || [event keyCode] == 76))
  {
    [self setFullscreen];
    return;
  }

  if ([event keyCode] == 53)
  {
    [self closeVideo];
    return;
  }

  if ([event keyCode] == 49)   /* the space key */
  {
    WinampVideoContentView *view = [self pictureView];
    [view playPressed:nil];
    return;
  }

  /* the sizes of the window */
  if (characters.length == 1)
  {
    if ([characters isEqualToString:@"1"])
    {
      [self setNormalSize];
      return;
    }

    if ([characters isEqualToString:@"2"])
    {
      [self setDoubleSize];
      return;
    }

    if ([characters isEqualToString:@"3"] || [characters isEqualToString:@"`"])
    {
      [self setHalfSize];
      return;
    }
  }

  [super keyDown:event];
}

/*
  The menu of the window opens with the right button of the mouse: the sizes
  of the window, the vertical flip and the things of the window.
*/
- (void)menu:(NSMenu *)menu withEvent:(NSEvent *)event
{
  NSMenu *popup = [[NSMenu alloc] init];

  NSMenuItem *fullscreen = [popup addItemWithTitle:@"Fullscreen" action:@selector(fullscreenPressed:) keyEquivalent:@"\r"];
  fullscreen.keyEquivalentModifierMask = NSEventModifierFlagOption;
  [popup addItem:[NSMenuItem separatorItem]];

  [popup addItemWithTitle:@"Normal Size" action:@selector(normalSizePressed:) keyEquivalent:@"1"];
  [popup addItemWithTitle:@"Half Size" action:@selector(halfSizePressed:) keyEquivalent:@"3"];
  [popup addItemWithTitle:@"Double Size" action:@selector(doubleSizePressed:) keyEquivalent:@"2"];
  [popup addItem:[NSMenuItem separatorItem]];

  NSMenuItem *flip = [popup addItemWithTitle:@"Vertically Flip" action:@selector(flipPressed:) keyEquivalent:@"f"];
  flip.keyEquivalentModifierMask = NSEventModifierFlagShift;

  [popup popUpMenuPositioningItem:nil atLocation:[event locationInWindow] inView:[self contentView]];
}

- (void)fullscreenPressed:(id)sender
{
  [self setFullscreen];
}

- (void)normalSizePressed:(id)sender
{
  [self setNormalSize];
}

- (void)halfSizePressed:(id)sender
{
  [self setHalfSize];
}

- (void)doubleSizePressed:(id)sender
{
  [self setDoubleSize];
}

- (void)flipPressed:(id)sender
{
  [self toggleFlip];
}

/*
  The window goes away.  The song that is in it stays where it is, for
  the window comes back with the key of the video.
*/
- (void)closeVideo
{
  /* the film stops with the window */
  [_player pause];

  /* the window stays closed for this song */
  _hidden = YES;

  /* the window of the video leaves the whole screen */
  if (_removeFullscreenOnStop && [self styleMask] & NSWindowStyleMaskFullScreen)
    [self toggleFullScreen:nil];

  [self orderOut:nil];
}

/*
  The window is opened and closed with the key of the video.  The song stops
  with the window.
*/
- (void)toggle
{
  if ([self isVisible])
  {
    /* the song stops with the window, but only when the film is in it */
    bool film = _showingFilm;

    [self closeVideo];

    if (film && playback && _stopOnClose)
      playback->stop();

    return;
  }

  /* the window opens with the song that plays */
  if (!_path)
    return;

  _hidden = NO;
  [self openWindow];
}

/*
  The song stops when the window of the video is closed by the mouse.  The
  picture of the album of the song is not the song itself, so the song
  plays on when the window of it goes away.
*/
- (void)windowWillClose:(NSNotification *)notification
{
  if (_showingFilm && _stopOnClose && playback)
    playback->stop();
}

/*
  The picture is put in the place of the sound.
*/
- (void)followSound
{
  if (!_player || !playback)
    return;

  int time = playback->getTime();
  int length = playback->getLength();

  bool playing = playback->isPlaying() && !playback->isPaused();

  double seconds = time / 1000.0;

  double videoTime = CMTimeGetSeconds([_player currentTime]);
  if (isnan(videoTime))
    videoTime = 0.0;

  /* the picture is put in the place of the sound when it goes out of it */
  if (fabs(videoTime - seconds) > 0.35)
  {
    CMTime place = CMTimeMakeWithSeconds(seconds, 600);
    [_player seekToTime:place
         toleranceBefore:CMTimeMakeWithSeconds(0.1, 600)
          toleranceAfter:CMTimeMakeWithSeconds(0.1, 600)];
  }

  if (playing && [_player rate] == 0.0)
    [_player play];
  else if (!playing && [_player rate] != 0.0)
    [_player pause];

  WinampVideoContentView *view = [self pictureView];
  if (!view)
    return;

  [view setPlaying:playing];
  [view setPosition:length > 0 ? (double)time / (double)length : 0.0];
  [view setTimeText:[NSString stringWithFormat:@"%d:%02d / %d:%02d",
                       time / 60000, (time / 1000) % 60,
                       length / 60000, (length / 1000) % 60]];
}

/*
  The picture follows the sound from time to time.
*/
- (void)startFollowing
{
  if (_timer)
    return;

  _timer = [NSTimer scheduledTimerWithTimeInterval:0.2
                                             target:self
                                           selector:@selector(followSound)
                                           userInfo:nil
                                            repeats:YES];
}

@end
