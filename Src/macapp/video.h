/*
  The window of the video.

  A song that has a picture in it shows it in a window of its own, the
  same way the client of windows shows it in a window of its own.  The
  picture is played by the system of the system, the same way the client
  of windows plays it with the plugin of the video.

  The sound of the song comes out of the player itself, so the window of
  the video is quiet, the same way the client of windows keeps the sound
  of a song in one place.  The picture follows the sound, so the two are
  always at the same place of the song.
*/

#ifndef NULLSOFT_WINAMP_MAC_VIDEO_H
#define NULLSOFT_WINAMP_MAC_VIDEO_H

#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>

class Playback;

/*
  The window of the video shows the picture of the song that plays.  When
  the song that plays has no picture in it, the window goes away.
*/
@interface WinampVideoWindow : NSWindow
{
  Playback *playback;

  AVPlayer *_player;
  AVPlayerLayer *_layer;
  NSString *_path;

  /* the timer that keeps the picture with the sound */
  NSTimer *_timer;

  /* the song stops when the window of the video is closed */
  BOOL _stopOnClose;

  /* the window of the video opens by itself when the song plays */
  BOOL _autoOpen;

  /* the window of the video goes away by itself when the song is over */
  BOOL _autoClose;

  /* the window of the video takes the size of the picture of the song */
  BOOL _updateSize;

  /* the window of the video takes the whole screen when it opens */
  BOOL _autoFullscreen;

  /* the window of the video leaves the whole screen when it closes */
  BOOL _removeFullscreenOnStop;

  /* the picture of the video is flipped vertically */
  BOOL _flip;

  /* the window of the video is twice the size of the picture */
  BOOL _doubleSize;

  /* the window of the video is half the size of the picture */
  BOOL _halfSize;

  /* the picture of the video is flipped vertically */
  BOOL _flipped;

  /* the place of the window of the video when the player was closed */
  NSRect _savedFrame;

  /* the window has already been put in the place of it */
  BOOL _placed;

  /* the size of the picture of the song, in points */
  CGSize _pictureSize;

  /* the number of the reading of the tracks of the song */
  NSUInteger _loadGeneration;

  /* the window shows the film of the song */
  BOOL _showingFilm;

  /* the window has the film of the song or the picture of its album in it */
  BOOL _contentShown;

  /* the user closed the window, so it stays closed for this song */
  BOOL _hidden;

  /* the picture of the album of the song is shown in the window */
  BOOL _albumArt;
}

- (id)initWithPlayback:(Playback *)thePlayback;

/*
  The file of the song is shown in the window: the film of it, or the
  picture of the album of it.  It says whether there was something to
  show.  A song that is not a film and that has no picture of an album
  in it has nothing to show.
*/
- (BOOL)showPath:(NSString *)path;

/* the window goes away, the same way the client of windows does it */
- (void)closeVideo;

/* the window is opened and closed with the key of the video */
- (void)toggle;

/*
  The options of the window of the video, the same way the client of
  windows has them in the page of the settings.
*/
- (void)setAutoOpen:(BOOL)value;
- (void)setAutoClose:(BOOL)value;
- (void)setStopOnClose:(BOOL)value;
- (void)setUpdateSize:(BOOL)value;
- (void)setAutoFullscreen:(BOOL)value;
- (void)setRemoveFullscreenOnStop:(BOOL)value;
- (void)setFlip:(BOOL)value;

/* the picture of the album of the song is shown in the window */
- (void)setAlbumArt:(BOOL)value;

/* the window takes the size of the picture, the half size or the double
   size, the same way the client of windows takes them */
- (void)setNormalSize;
- (void)setHalfSize;
- (void)setDoubleSize;
- (void)setFullscreen;

/* the picture of the video is flipped vertically */
- (void)toggleFlip;

/* the menu of the window opens with the right button of the mouse */
- (void)menu:(NSMenu *)menu withEvent:(NSEvent *)event;

/* the keys of the keyboard */
- (void)keyDown:(NSEvent *)event;

/* the window takes a size that does not pass the screen of the system */
- (NSSize)clampToScreen:(NSSize)size;

/* the place of the window of the video is remembered */
- (void)setSavedFrame:(NSRect)frame;

/*
  The picture is put in the place of the sound, the same way the client
  of windows puts the picture of the video in the place of the sound.
*/
- (void)followSound;

@end

#endif
