/*
  The test of the size of the window of the video.

  A song that has a picture in it shows it in a window of its own, and
  the window takes the size of the picture when the option of it is on.
  The picture of the song is read out of the song in the background, for
  the reading of it takes a while, so the window is given the size of it
  when the reading is over.

  The test makes a song with a picture of a known size in it, shows it in
  the window of the video, and checks the size of the window: the size of
  the picture, the half of it and the double of it.
*/

#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

#include <stdio.h>
#include <string.h>

#include "../Src/macapp/video.h"

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  printf("%s: %s\n", ok ? "ok" : "FAIL", what);

  if (!ok)
    g_failures++;
}

/* the size of the picture of the song of the test */
static const int kPictureWidth = 320;
static const int kPictureHeight = 240;

/* the height of the bar of the buttons under the picture */
static const int kBarHeight = 26;

/*
  Makes a song with a picture of the given size in it.  The picture is
  made with the writer of the system, for the test needs a song of the
  kind of the films for the window of the video to open.
*/
static bool MakeMovie(const char *path)
{
  NSURL *url = [NSURL fileURLWithPath:@(path)];
  [[NSFileManager defaultManager] removeItemAtURL:url error:nil];

  NSError *error = nil;
  AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url
                                                    fileType:AVFileTypeMPEG4
                                                       error:&error];
  if (!writer)
  {
    printf("the writer cannot be made: %s\n",
           error ? [[error localizedDescription] UTF8String] : "(no error)");
    return false;
  }

  NSDictionary *settings = @{
    AVVideoCodecKey: AVVideoCodecTypeH264,
    AVVideoWidthKey: @(kPictureWidth),
    AVVideoHeightKey: @(kPictureHeight)
  };

  AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                               outputSettings:settings];
  [writer addInput:input];

  AVAssetWriterInputPixelBufferAdaptor *adaptor =
      [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
                                                             sourcePixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32ARGB),
        (id)kCVPixelBufferWidthKey: @(kPictureWidth),
        (id)kCVPixelBufferHeightKey: @(kPictureHeight)
      }];

  if (![writer startWriting])
  {
    printf("the writer cannot start: %s\n",
           writer.error ? [[writer.error localizedDescription] UTF8String] : "(no error)");
    return false;
  }

  [writer startSessionAtSourceTime:kCMTimeZero];

  for (int frame = 0; frame < 10; frame++)
  {
    while (!input.isReadyForMoreMediaData)
      usleep(10000);

    CVPixelBufferRef buffer = NULL;
    CVReturn made = CVPixelBufferCreate(kCFAllocatorDefault, kPictureWidth, kPictureHeight,
                                        kCVPixelFormatType_32ARGB, NULL, &buffer);
    if (made != kCVReturnSuccess)
    {
      printf("the picture of the frame %d cannot be made: %d\n", frame, (int)made);
      return false;
    }

    CVPixelBufferLockBaseAddress(buffer, 0);
    memset(CVPixelBufferGetBaseAddress(buffer), 0x60, CVPixelBufferGetDataSize(buffer));
    CVPixelBufferUnlockBaseAddress(buffer, 0);

    [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 10)];
    CVPixelBufferRelease(buffer);
  }

  [input markAsFinished];
  [writer endSessionAtSourceTime:CMTimeMake(1, 1)];

  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC));

  if (writer.status != AVAssetWriterStatusCompleted)
    printf("the writer is in the state %d: %s\n", (int)writer.status,
           writer.error ? [[writer.error localizedDescription] UTF8String] : "(no error)");

  return writer.status == AVAssetWriterStatusCompleted;
}

/*
  Waits for the window to take the given size, for the size of it is
  given when the reading of the picture of the song is over.
*/
static bool WaitForSize(NSWindow *window, NSSize wanted, double seconds)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];

  while ([deadline timeIntervalSinceNow] > 0)
  {
    NSSize size = [window contentRectForFrameRect:[window frame]].size;

    if (fabs(size.width - wanted.width) < 1.0 && fabs(size.height - wanted.height) < 1.0)
      return true;

    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
  }

  return false;
}

int main(int argc, const char *argv[])
{
  @autoreleasepool
  {
    const char *path = argc > 1 ? argv[1] : "/tmp/winamp-video-resize-test.mp4";

    if (!MakeMovie(path))
    {
      printf("FAIL: the song with the picture in it cannot be made\n");
      return 1;
    }

    WinampVideoWindow *window = [[WinampVideoWindow alloc] initWithPlayback:nil];
    if (!window)
    {
      printf("FAIL: the window of the video cannot be made\n");
      return 1;
    }

    /* the window takes the size of the picture of the song */
    [window setUpdateSize:YES];

    [window showPath:@(path)];

    NSSize picture = NSMakeSize(kPictureWidth, kPictureHeight + kBarHeight);
    bool sized = WaitForSize(window, picture, 15.0);

    NSSize size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window is: %g x %g\n", size.width, size.height);

    Check(sized, "the window of the video takes the size of the picture of the song");

    /* the half size of the picture */
    [window setHalfSize];
    bool half = WaitForSize(window, NSMakeSize(picture.width / 2.0, picture.height / 2.0), 15.0);
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the half size is: %g x %g\n", size.width, size.height);
    Check(half && fabs(size.width - picture.width / 2.0) < 1.0 &&
          fabs(size.height - picture.height / 2.0) < 1.0,
          "the window of the video takes the half size of the picture of the song");

    /* the double size of the picture */
    [window setDoubleSize];
    bool doubled = WaitForSize(window, NSMakeSize(picture.width * 2.0, picture.height * 2.0), 15.0);
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the double size is: %g x %g\n", size.width, size.height);
    Check(doubled && fabs(size.width - picture.width * 2.0) < 1.0 &&
          fabs(size.height - picture.height * 2.0) < 1.0,
          "the window of the video takes the double size of the picture of the song");

    /* the size of the picture again */
    [window setNormalSize];
    bool normal = WaitForSize(window, picture, 15.0);
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the normal size is: %g x %g\n", size.width, size.height);
    Check(normal && fabs(size.width - picture.width) < 1.0 &&
          fabs(size.height - picture.height) < 1.0,
          "the window of the video takes the size of the picture of the song again");

    [window closeVideo];

    [[NSFileManager defaultManager] removeItemAtURL:[NSURL fileURLWithPath:@(path)] error:nil];

    if (g_failures)
    {
      printf("FAIL: %d of the checks of the size of the window of the video are not right\n", g_failures);
      return 1;
    }

    printf("OK\n");
  }
  return 0;
}
