/*
  The cursors of the pointer of the mouse.

  The cursors of the client of windows are files that hold the shape of a
  cursor.  They are read here and turned into the pictures that macOS
  wants.

  A file of a cursor holds the picture of it with the colours of a
  palette and a mask of the places of the picture that are not seen.  The
  rows of it are the other way up, the way the pictures of the client of
  windows are kept.
*/

#include "skin_cursor.h"
#include "skin_files.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/*
  The cursors of the player.  The name of the file of the skin of the
  user comes first and the name of the file that is built into the
  player comes second.
*/
static const struct
{
  const char *skin;
  const char *builtin;
}
kCursors[SKIN_CURSOR_COUNT] =
{
  /* the main window */
  { "VolBal.cur",   "LRSCROLL.CUR" },
  { "Posbar.cur",   "LRSCROLL.CUR" },
  { "WinBut.cur",   "DANGER1.CUR" },
  { "Min.cur",      "DANGER1.CUR" },
  { "Close.cur",    "DANGER.CUR" },
  { "MainMenu.cur", "MOVE.CUR" },
  { "TitleBar.cur", "MOVE.CUR" },
  { "SongName.cur", "LRSCROLL.CUR" },
  { "Normal.cur",   "DANGER1.CUR" },
  /* the main window, rolled up into a bar */
  { "WinBut.cur",   "DANGER1.CUR" },
  { "Min.cur",      "DANGER1.CUR" },
  { "WSPosbar.cur", "LRSCROLL.CUR" },
  { "Close.cur",    "DANGER.CUR" },
  { "MMenu.cur",    "DANGER1.CUR" },
  { "WSNormal.cur", "DANGER1.CUR" },
  /* the window of the list of the songs */
  { "PWinBut.cur",  "DANGER1.CUR" },
  { "PClose.cur",   "DANGER.CUR" },
  { "PTBar.cur",    "MOVE.CUR" },
  { "PVScroll.cur", "CUR00001.CUR" },
  { "PSize.cur",    "RESIZE.CUR" },
  { "PNormal.cur",  "DANGER1.CUR" },
  /* the window of the list of the songs, rolled up into a bar */
  { "PWinBut.cur",  "DANGER1.CUR" },
  { "PClose.cur",   "DANGER.CUR" },
  { "PWSSize.cur",  "LRSCROLL.CUR" },
  { "PWSNorm.cur",  "DANGER1.CUR" },
  /* the window of the sound */
  { "EQSlid.cur",   "CUR00001.CUR" },
  { "EQClose.cur",  "DANGER.CUR" },
  { "EQTitle.cur",  "MOVE.CUR" },
  { "EQNormal.cur", "DANGER1.CUR" },
};

/* the pictures of the cursors that are read */
static CGImageRef g_cursors[SKIN_CURSOR_COUNT];
static int g_hotX[SKIN_CURSOR_COUNT];
static int g_hotY[SKIN_CURSOR_COUNT];

static unsigned Read16(const unsigned char *p)
{
  return (unsigned)p[0] | ((unsigned)p[1] << 8);
}

static unsigned Read32(const unsigned char *p)
{
  return (unsigned)p[0] | ((unsigned)p[1] << 8) | ((unsigned)p[2] << 16) | ((unsigned)p[3] << 24);
}

/*
  The whole of a file is read into a piece of memory.
*/
static bool ReadWholeFile(const char *path, unsigned char **data, size_t *size)
{
  FILE *file = fopen(path, "rb");
  if (!file)
    return false;

  if (fseek(file, 0, SEEK_END))
  {
    fclose(file);
    return false;
  }

  long length = ftell(file);
  if (length <= 0 || fseek(file, 0, SEEK_SET))
  {
    fclose(file);
    return false;
  }

  unsigned char *buffer = (unsigned char *)malloc((size_t)length);
  if (!buffer)
  {
    fclose(file);
    return false;
  }

  size_t read = fread(buffer, 1, (size_t)length, file);
  fclose(file);

  if (read != (size_t)length)
  {
    free(buffer);
    return false;
  }

  *data = buffer;
  *size = (size_t)length;
  return true;
}

/*
  The buffer of a picture is let go of when the picture is.
*/
static void ReleaseBuffer(void *info, const void *data, size_t size)
{
  free((void *)data);
}

/*
  A cursor of the client of windows is read and turned into a picture,
  with the place of the point of it.
*/
static bool DecodeCursor(const unsigned char *data, size_t size, CGImageRef *outImage,
                         int *outHotX, int *outHotY)
{
  if (size < 22)
    return false;

  unsigned type = Read16(data + 2);
  unsigned count = Read16(data + 4);
  if ((type != 1 && type != 2) || !count)
    return false;

  if (6 + (size_t)count * 16 > size)
    count = (unsigned)((size - 6) / 16);
  if (!count)
    return false;

  /* the picture that is used is the biggest one of the file */
  unsigned best = 0;
  unsigned bestArea = 0;
  for (unsigned i = 0; i < count; i++)
  {
    const unsigned char *entry = data + 6 + i * 16;
    unsigned w = entry[0] ? entry[0] : 256;
    unsigned h = entry[1] ? entry[1] : 256;
    if (w * h > bestArea)
    {
      bestArea = w * h;
      best = i;
    }
  }

  const unsigned char *entry = data + 6 + best * 16;
  int hotX = (int)Read16(entry + 4);
  int hotY = (int)Read16(entry + 6);
  unsigned offset = Read32(entry + 12);
  if (offset + 40 > size)
    return false;

  const unsigned char *dib = data + offset;
  int width = (int)Read32(dib + 4);
  int height = (int)Read32(dib + 8);
  unsigned bpp = Read16(dib + 14);
  if (width <= 0 || height <= 0)
    return false;

  /* the height of the picture is twice the height of it: the picture and
     the mask of it are kept together */
  height /= 2;
  if (height <= 0)
    return false;

  /* the colours of the palette */
  unsigned char palette[256][4];
  unsigned colors = 0;
  const unsigned char *pixels = dib + 40;
  if (bpp <= 8)
  {
    if (bpp <= 1) colors = 2;
    else if (bpp <= 4) colors = 16;
    else colors = 256;
    unsigned paletteSize = colors * 4;
    if (offset + 40 + paletteSize > size)
      return false;

    for (unsigned i = 0; i < colors; i++)
    {
      palette[i][0] = dib[40 + i * 4 + 2];   /* the red */
      palette[i][1] = dib[40 + i * 4 + 1];   /* the green */
      palette[i][2] = dib[40 + i * 4 + 0];   /* the blue */
      palette[i][3] = 255;
    }
    pixels = dib + 40 + paletteSize;
  }
  else if (bpp != 24 && bpp != 32)
  {
    return false;
  }

  size_t stride = ((size_t)width * bpp + 31) / 32 * 4;
  size_t maskStride = ((size_t)width + 31) / 32 * 4;
  size_t pictureSize = stride * height;
  if ((size_t)(pixels - data) + pictureSize > size)
    return false;

  const unsigned char *mask = pixels + pictureSize;
  if ((size_t)(mask - data) + maskStride * height > size)
    mask = 0;   /* there is no mask of the picture */

  /* the picture is made the right way up, with the colours of it */
  size_t length = (size_t)width * height * 4;
  unsigned char *rgba = (unsigned char *)calloc(length, 1);
  if (!rgba)
    return false;

  for (int y = 0; y < height; y++)
  {
    const unsigned char *row = pixels + (size_t)(height - 1 - y) * stride;
    const unsigned char *maskRow = mask ? mask + (size_t)(height - 1 - y) * maskStride : 0;

    for (int x = 0; x < width; x++)
    {
      unsigned char r = 0, g = 0, b = 0, a = 255;

      switch (bpp)
      {
        case 1:
        {
          unsigned v = (row[x >> 3] >> (7 - (x & 7))) & 1;
          r = palette[v][0]; g = palette[v][1]; b = palette[v][2];
          break;
        }
        case 4:
        {
          unsigned v = (row[x >> 1] >> ((x & 1) ? 0 : 4)) & 15;
          r = palette[v][0]; g = palette[v][1]; b = palette[v][2];
          break;
        }
        case 8:
        {
          unsigned v = row[x];
          r = palette[v][0]; g = palette[v][1]; b = palette[v][2];
          break;
        }
        case 24:
          b = row[x * 3]; g = row[x * 3 + 1]; r = row[x * 3 + 2];
          break;
        case 32:
          b = row[x * 4]; g = row[x * 4 + 1]; r = row[x * 4 + 2]; a = row[x * 4 + 3];
          break;
      	default:
      		break;
      }

      /* the places of the mask are the places of the picture that are not seen */
      if (maskRow && ((maskRow[x >> 3] >> (7 - (x & 7))) & 1))
        a = 0;

      /* the colours are made ready for a picture that keeps them with
         their own strength */
      if (a < 255)
      {
        r = (unsigned char)((r * a) / 255);
        g = (unsigned char)((g * a) / 255);
        b = (unsigned char)((b * a) / 255);
      }

      unsigned char *out = rgba + ((size_t)y * width + x) * 4;
      out[0] = r; out[1] = g; out[2] = b; out[3] = a;
    }
  }

  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  if (!space)
  {
    free(rgba);
    return false;
  }

  CGDataProviderRef provider = CGDataProviderCreateWithData(nullptr, rgba, length, ReleaseBuffer);
  if (!provider)
  {
    CGColorSpaceRelease(space);
    free(rgba);
    return false;
  }

  CGImageRef image = CGImageCreate((size_t)width, (size_t)height, 8, 32, (size_t)width * 4, space,
                                   (CGBitmapInfo)kCGImageAlphaPremultipliedLast | (CGBitmapInfo)kCGBitmapByteOrder32Big,
                                   provider, nullptr, false, kCGRenderingIntentDefault);

  CGDataProviderRelease(provider);
  CGColorSpaceRelease(space);

  if (!image)
    return false;

  *outImage = image;
  *outHotX = hotX;
  *outHotY = hotY;
  return true;
}

/*
  A cursor of a file is read.
*/
static CGImageRef LoadCursorFile(const char *path, int *hotX, int *hotY)
{
  if (!path || !path[0])
    return 0;

  unsigned char *data = 0;
  size_t size = 0;
  if (!ReadWholeFile(path, &data, &size))
    return 0;

  CGImageRef image = 0;
  bool ok = DecodeCursor(data, size, &image, hotX, hotY);
  free(data);

  return ok ? image : 0;
}

void SkinCursorsUnload()
{
  for (int i = 0; i < SKIN_CURSOR_COUNT; i++)
  {
    if (g_cursors[i])
      CGImageRelease(g_cursors[i]);
    g_cursors[i] = 0;
    g_hotX[i] = 0;
    g_hotY[i] = 0;
  }
}

void SkinCursorsLoad(const wchar_t *skinDirectory, const wchar_t *builtinDirectory)
{
  SkinCursorsUnload();

  for (int i = 0; i < SKIN_CURSOR_COUNT; i++)
  {
    CGImageRef image = 0;
    int hotX = 0, hotY = 0;

    /* the file of the skin of the user is the one that is wanted */
    if (skinDirectory && skinDirectory[0])
    {
      char path[1024];
      SkinPath(path, sizeof(path), skinDirectory, kCursors[i].skin);
      image = LoadCursorFile(path, &hotX, &hotY);
    }

    /* the file that is built into the player is the one that is used
       when the skin of the user does not have one */
    if (!image && builtinDirectory && builtinDirectory[0])
    {
      char path[1024];
      SkinPath(path, sizeof(path), builtinDirectory, kCursors[i].builtin);
      image = LoadCursorFile(path, &hotX, &hotY);
    }

    g_cursors[i] = image;
    g_hotX[i] = hotX;
    g_hotY[i] = hotY;
  }
}

bool SkinCursorGet(int slot, CGImageRef *image, int *hotX, int *hotY)
{
  if (slot < 0 || slot >= SKIN_CURSOR_COUNT)
    return false;

  if (!g_cursors[slot])
    return false;

  if (image) *image = g_cursors[slot];
  if (hotX) *hotX = g_hotX[slot];
  if (hotY) *hotY = g_hotY[slot];

  return true;
}

void SkinCursorSet(HWND hWnd, int slot)
{
  if (slot < 0 || slot >= SKIN_CURSOR_COUNT)
    slot = SKIN_CURSOR_DEFAULT;

  CGImageRef image = g_cursors[slot];
  if (!image)
  {
    /* the ordinary pointer of the system is used when the player has no
       picture of a cursor of its own */
    Wasabi::Std::Wnd::setSystemCursor((OSWINDOWHANDLE)hWnd, IDC_ARROW);
    return;
  }

  Wasabi::Std::Wnd::setCursorImage((OSWINDOWHANDLE)hWnd, image, g_hotX[slot], g_hotY[slot]);
}
