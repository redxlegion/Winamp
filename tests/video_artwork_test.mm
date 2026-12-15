/*
  The test of the picture of the album of the song in the window of the
  video.

  A song that has a picture of an album in it shows it in the window of
  the video, the same way a song that is a film shows the film in it.
  There is nothing to play or to seek in a picture, so the bar of the
  buttons is not in the window, and the picture fills it.

  The test makes a song with a picture of an album in it, shows it in the
  window of the video, and checks the size of the window: the size of the
  picture, the half of it and the double of it.  It also checks that the
  window stays closed when the user closes it.
*/

#import <AppKit/AppKit.h>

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

/* the size of the picture of the album of the song of the test */
static const int kPictureWidth = 200;
static const int kPictureHeight = 150;

/*
  A picture of the album of the song is made, in the way of the pictures
  of the system.
*/
static NSData *MakePicture()
{
  NSBitmapImageRep *picture = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                      pixelsWide:kPictureWidth
                                                                      pixelsHigh:kPictureHeight
                                                                   bitsPerSample:8
                                                                 samplesPerPixel:4
                                                                        hasAlpha:YES
                                                                        isPlanar:NO
                                                                  colorSpaceName:NSCalibratedRGBColorSpace
                                                                     bytesPerRow:kPictureWidth * 4
                                                                    bitsPerPixel:32];
  if (!picture)
    return nil;

  unsigned char *pixels = [picture bitmapData];
  if (!pixels)
    return nil;

  for (int y = 0; y < kPictureHeight; y++)
  {
    for (int x = 0; x < kPictureWidth; x++)
    {
      unsigned char *pixel = pixels + y * kPictureWidth * 4 + x * 4;
      pixel[0] = 0x40;
      pixel[1] = 0x80;
      pixel[2] = 0xC0;
      pixel[3] = 0xFF;
    }
  }

  return [picture representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

/*
  The size of the tags of the second version of the format is put into
  the bytes of them.
*/
static void WriteSyncSafe(unsigned char *out, size_t size)
{
  out[0] = (unsigned char)((size >> 21) & 0x7F);
  out[1] = (unsigned char)((size >> 14) & 0x7F);
  out[2] = (unsigned char)((size >> 7) & 0x7F);
  out[3] = (unsigned char)(size & 0x7F);
}

/*
  A song with a picture of an album in it is made.  The picture is in
  the tags of the second version of the format, in the frame of the
  picture of the front of the album.
*/
static bool MakeSongWithPicture(const char *path, NSData *png)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return false;

  const unsigned char *bytes = (const unsigned char *)[png bytes];
  size_t length = [png length];

  const char *mime = "image/png";
  size_t mimeLength = strlen(mime);

  unsigned char body[4096];
  size_t at = 0;

  memcpy(body + at, "APIC", 4);
  at += 4;

  /* the kind of the letters, the kind of the picture, the text of it and
     the picture itself */
  size_t size = 1 + mimeLength + 1 + 1 + 1 + length;

  body[at++] = (unsigned char)((size >> 24) & 0xFF);
  body[at++] = (unsigned char)((size >> 16) & 0xFF);
  body[at++] = (unsigned char)((size >> 8) & 0xFF);
  body[at++] = (unsigned char)(size & 0xFF);

  body[at++] = 0;
  body[at++] = 0;

  /* the way of the letters of the text */
  body[at++] = 0;

  memcpy(body + at, mime, mimeLength);
  at += mimeLength;
  body[at++] = 0;

  /* the picture is the one of the front of the album */
  body[at++] = 3;

  /* the text of the picture */
  body[at++] = 0;

  memcpy(body + at, bytes, length);
  at += length;

  unsigned char header[10];
  header[0] = 'I';
  header[1] = 'D';
  header[2] = '3';
  header[3] = 3;
  header[4] = 0;
  header[5] = 0;
  WriteSyncSafe(header + 6, at);

  fwrite(header, 1, sizeof(header), file);
  fwrite(body, 1, at, file);

  /* the sound of the song */
  unsigned char sound[404];
  memset(sound, 0, sizeof(sound));
  sound[0] = 0xFF;
  sound[1] = 0xFB;
  fwrite(sound, 1, sizeof(sound), file);

  fclose(file);

  return true;
}

int main(int argc, const char *argv[])
{
  @autoreleasepool
  {
    const char *path = argc > 1 ? argv[1] : "/tmp/winamp-video-artwork-test.mp3";

    NSData *png = MakePicture();
    if (!png || !MakeSongWithPicture(path, png))
    {
      printf("FAIL: the song with the picture of the album in it cannot be made\n");
      return 1;
    }

    WinampVideoWindow *window = [[WinampVideoWindow alloc] initWithPlayback:nil];
    if (!window)
    {
      printf("FAIL: the window of the video cannot be made\n");
      return 1;
    }

    /* the window takes the size of the picture of the album */
    [window setUpdateSize:YES];

    bool shown = [window showPath:@(path)];
    Check(shown, "the window of the video shows the picture of the album of the song");

    NSSize size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window is: %g x %g\n", size.width, size.height);

    /* the picture fills the window, for the bar of the buttons is not in it */
    Check(fabs(size.width - kPictureWidth) < 1.0 &&
              fabs(size.height - kPictureHeight) < 1.0,
          "the window of the video takes the size of the picture of the album of the song");

    /* the half size of the picture */
    [window setHalfSize];
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the half size is: %g x %g\n", size.width, size.height);
    Check(fabs(size.width - kPictureWidth / 2.0) < 1.0 &&
              fabs(size.height - kPictureHeight / 2.0) < 1.0,
          "the window of the video takes the half size of the picture of the album of the song");

    /* the double size of the picture */
    [window setDoubleSize];
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the double size is: %g x %g\n", size.width, size.height);
    Check(fabs(size.width - kPictureWidth * 2.0) < 1.0 &&
              fabs(size.height - kPictureHeight * 2.0) < 1.0,
          "the window of the video takes the double size of the picture of the album of the song");

    /* the size of the picture again */
    [window setNormalSize];
    size = [window contentRectForFrameRect:[window frame]].size;
    printf("the size of the window at the normal size is: %g x %g\n", size.width, size.height);
    Check(fabs(size.width - kPictureWidth) < 1.0 &&
              fabs(size.height - kPictureHeight) < 1.0,
          "the window of the video takes the size of the picture of the album of the song again");

    /*
      The window goes away when the user closes it, and it does not come
      back by itself with the song that plays.
    */
    [window closeVideo];
    Check(![window isVisible], "the window of the video goes away when it is closed");

    [window showPath:@(path)];
    Check(![window isVisible],
          "the window of the video stays closed for the song that plays");

    [window toggle];
    Check([window isVisible],
          "the window of the video opens again with the key of the video");

    [window closeVideo];

    [[NSFileManager defaultManager] removeItemAtURL:[NSURL fileURLWithPath:@(path)] error:nil];

    if (g_failures)
    {
      printf("FAIL: %d of the checks of the picture of the album of the song are not right\n",
             g_failures);
      return 1;
    }

    printf("OK\n");
  }
  return 0;
}
