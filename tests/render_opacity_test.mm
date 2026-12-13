/*
  Checks that the window of the player is drawn opaque.

  The shell of the player used to leave the window transparent, so the
  desktop showed through it.  This test decodes the rendered png and checks
  that every pixel is fully opaque, which is what the window has to look
  like on the screen.
*/

#include <stdio.h>

#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>

static bool ReadAlpha(const char *path, int *width, int *height, int *opaque)
{
  CFStringRef pathString = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
  if (!pathString)
    return false;

  CFURLRef url = CFURLCreateWithFileSystemPath(NULL, pathString, kCFURLPOSIXPathStyle, false);
  CFRelease(pathString);
  if (!url)
    return false;

  CGImageSourceRef source = CGImageSourceCreateWithURL(url, NULL);
  CFRelease(url);
  if (!source)
    return false;

  CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
  CFRelease(source);
  if (!image)
    return false;

  size_t w = CGImageGetWidth(image);
  size_t h = CGImageGetHeight(image);
  if (w == 0 || h == 0)
  {
    CGImageRelease(image);
    return false;
  }

  /*
    The image is drawn into a context with eight bits per component and
    the alpha as the last one, so the alpha of every pixel is the fourth
    byte of the row.
  */
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space,
                                               kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!context)
  {
    CGImageRelease(image);
    return false;
  }

  CGContextDrawImage(context, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), image);
  CGImageRelease(image);

  unsigned char *pixels = (unsigned char *)CGBitmapContextGetData(context);
  int total = 0;
  int transparent = 0;
  for (size_t i = 0; i < w * h; i++)
  {
    unsigned char alpha = pixels[i * 4 + 3];
    total++;
    if (alpha != 255)
      transparent++;
  }

  CGContextRelease(context);

  if (width) *width = (int)w;
  if (height) *height = (int)h;
  if (opaque) *opaque = transparent;

  printf("image: %dx%d, transparent pixels: %d of %d\n", (int)w, (int)h, transparent, total);
  return true;
}

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *path = (argc > 1 ? argv[1] : "winamp.png");

    int width = 0;
    int height = 0;
    int transparent = 0;
    if (!ReadAlpha(path, &width, &height, &transparent))
    {
      printf("FAIL: cannot read %s\n", path);
      return 1;
    }

    if (transparent != 0)
    {
      printf("FAIL: %d pixels are not opaque\n", transparent);
      return 1;
    }

    printf("OK\n");
    return 0;
  }
}
