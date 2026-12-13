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

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define
  function templates with the same names.  The bfc headers have been
  parsed already, so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include <bfc/wasabi_std_wnd.h>

#include <cmath>

#include "../Winamp/playback/playback.h"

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

  NSButton *_playButton;
  NSButton *_stopButton;
  NSSlider *_position;
  NSTextField *_timeLabel;
}

- (id)initWithPlayback:(Playback *)thePlayback layer:(AVPlayerLayer *)layer;

/* the button of the play and of the pause */
- (void)setPlaying:(BOOL)playing;

/* the bar of the place of the song */
- (void)setPosition:(double)position;

/* the time of the song that plays */
- (void)setTimeText:(NSString *)text;

@end

@implementation WinampVideoContentView

- (id)initWithPlayback:(Playback *)thePlayback layer:(AVPlayerLayer *)layer
{
  self = [super initWithFrame:NSMakeRect(0, 0, 480, 360)];

  if (!self)
    return nil;

  playback = thePlayback;
  _layer = layer;

  [self setWantsLayer:YES];
  [[self layer] addSublayer:_layer];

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

  [_layer setFrame:CGRectMake(0, VIDEO_BAR_HEIGHT, size.width, size.height - VIDEO_BAR_HEIGHT)];

  CGFloat bar = size.width - 170;
  if (bar < 120)
    bar = 120;

  [_position setFrame:NSMakeRect(70, 6, bar, 14)];
  [_timeLabel setFrame:NSMakeRect(70 + bar + 6, 6, size.width - (70 + bar + 6) - 8, 14)];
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

  _layer = [AVPlayerLayer playerLayerWithPlayer:nil];
  [_layer setVideoGravity:AVLayerVideoGravityResizeAspect];

  WinampVideoContentView *view =
      [[WinampVideoContentView alloc] initWithPlayback:playback layer:_layer];
  [self setContentView:view];

  [self center];

  return self;
}

/*
  The picture of the song that plays is shown in the window.
*/
- (void)showPath:(NSString *)path
{
  if (!path || !path.length)
    return;

  /* the song that plays is the one that is shown already */
  if (_path && [_path isEqualToString:path] && _player)
    return;

  _path = [path copy];

  NSURL *url = [NSURL fileURLWithPath:path];
  if (!url)
    return;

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

  /* the window of the video opens by itself when the song plays */
  if (_autoOpen)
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

  [_player play];

  [self followSound];
  [self startFollowing];
}

/*
  The window of the video takes the size of the picture of the song.
*/
- (void)resizeToPicture
{
  AVPlayerItem *item = [_player currentItem];
  if (!item)
    return;

  if (@available(macOS 12.0, *))
  {
    /* the tracks of the song are read out of it in the background */
    [item.asset loadTracksWithMediaType:AVMediaTypeVideo
                     completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
      [self resizeToTrack:tracks.firstObject];
    }];
    return;
  }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  NSArray<AVAssetTrack *> *tracks = [item.asset tracksWithMediaType:AVMediaTypeVideo];
#pragma clang diagnostic pop

  [self resizeToTrack:tracks.firstObject];
}

/*
  The window takes the size of the picture of the song.
*/
- (void)resizeToTrack:(AVAssetTrack *)track
{
  if (!track)
    return;

  CGSize size = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
  size = CGSizeMake(fabs(size.width), fabs(size.height));

  if (size.width < 1 || size.height < 1)
    return;

  /* the window does not become bigger than the screen of the system */
  NSSize screen = [[NSScreen mainScreen] visibleFrame].size;
  NSSize wanted = NSMakeSize(size.width, size.height + VIDEO_BAR_HEIGHT);

  if (wanted.width > screen.width)
    wanted.width = screen.width;
  if (wanted.height > screen.height)
    wanted.height = screen.height;

  [self setContentSize:wanted];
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
  [self resizeToPicture];
}

- (void)setHalfSize
{
  _halfSize = YES;
  _doubleSize = NO;
  [self resizeToPicture];

  NSSize size = [self contentRectForFrameRect:[self frame]].size;
  [self setContentSize:[self clampToScreen:NSMakeSize(size.width / 2.0, size.height / 2.0)]];
}

- (void)setDoubleSize
{
  _halfSize = NO;
  _doubleSize = YES;
  [self resizeToPicture];

  NSSize size = [self contentRectForFrameRect:[self frame]].size;
  [self setContentSize:[self clampToScreen:NSMakeSize(size.width * 2.0, size.height * 2.0)]];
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
    WinampVideoContentView *view = (WinampVideoContentView *)[self contentView];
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
  The window goes away.
*/
- (void)closeVideo
{
  [_timer invalidate];
  _timer = nil;

  /* the window of the video leaves the whole screen */
  if (_removeFullscreenOnStop && [self styleMask] & NSWindowStyleMaskFullScreen)
    [self toggleFullScreen:nil];

  [_player pause];
  [_player replaceCurrentItemWithPlayerItem:nil];
  [_layer setPlayer:nil];

  _player = nil;
  _path = nil;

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
    [self closeVideo];

    /* the song stops with the window.*/
    if (playback && _stopOnClose)
      playback->stop();
  }
  else if (_path)
    [self makeKeyAndOrderFront:nil];
}

/*
  The song stops when the window of the video is closed by the mouse.
*/
- (void)windowWillClose:(NSNotification *)notification
{
  if (_stopOnClose && playback)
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

  WinampVideoContentView *view = (WinampVideoContentView *)[self contentView];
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
