/*
  Renders the classic skin of winamp into a png file, so that the drawing
  of the skin can be looked at.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>

#include "../Src/Winamp/skin/skin.h"

static bool WritePNG(const char *path, SkinDCHandle dc, int width, int height)
{
  uint8_t *bits = SkinGetBits(dc);
  int pitch = SkinGetPitch(dc);
  if (!bits)
    return false;

  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, pitch, space,
                                               (CGBitmapInfo)kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!context)
    return false;

  /* the pixels of the device context go into the context */
  memcpy(CGBitmapContextGetData(context), bits, (size_t)pitch * height);

  CGImageRef image = CGBitmapContextCreateImage(context);
  CGContextRelease(context);
  if (!image)
    return false;

  CFStringRef pathString = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
  CFURLRef url = CFURLCreateWithFileSystemPath(NULL, pathString, kCFURLPOSIXPathStyle, false);
  CFRelease(pathString);
  if (!url)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
  CFRelease(url);
  if (!destination)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationAddImage(destination, image, NULL);
  bool ok = CGImageDestinationFinalize(destination) != 0;

  CFRelease(destination);
  CGImageRelease(image);
  return ok;
}

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *skinDir = (argc > 1 ? argv[1] : ".");
    const char *outPath = (argc > 2 ? argv[2] : "skin.png");

    /* the path of the directory as wide characters */
    wchar_t wide[1024];
    size_t i = 0;
    for (; skinDir[i] && i < sizeof(wide) - 1; i++)
      wide[i] = (wchar_t)(unsigned char)skinDir[i];
    wide[i] = 0;

    SkinRenderer skin;
    if (!skin.load(wide, wide))
    {
      printf("FAIL: cannot load the skin of %s\n", skinDir);
      return 1;
    }

    printf("skin loaded from %s\n", skinDir);
    printf("region points: %d\n", skin.getRegion()->numPoints);

    /* the state of a player that plays a song */
    SkinState *state = skin.getState();
    wcscpy(state->songTitle, L"Porting Winamp to macOS");
    state->minutes = 3;
    state->seconds = 42;
    state->bitrate = 320;
    state->mixrate = 44;
    state->position = 100;
    state->volume = 200;
    state->balance = 0;
    state->playState = 1;
    state->monoStereo = 2;
    state->shuffle = 1;
    state->repeat = 1;

    /* the window is drawn into a context of its own */
    SkinDCHandle dc = SkinCreateDCForContext(NULL, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    if (!dc)
    {
      printf("FAIL: cannot make the context\n");
      return 1;
    }

    skin.paint(dc);

    bool ok = WritePNG(outPath, dc, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    printf("render: %s\n", ok ? "ok" : "failed");

    SkinDeleteDC(dc);
    return ok ? 0 : 1;
  }
}
