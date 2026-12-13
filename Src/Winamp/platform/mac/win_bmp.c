/*
  The loader of the bitmaps of the skin on macOS.

  The skins of winamp are windows bitmap files: main.bmp, text.bmp,
  cbuttons.bmp and the rest.  They are read here without going through
  the image framework of the system, so that the pixels are exactly the
  ones of the file: the skins are drawn with the palette of the skin, and
  a conversion of the colours would show.

  Most of the bitmaps of a skin are compressed with the run length
  encoding of windows, so that is read here as well.
*/

#include "win_gdi.h"
#include "win_gdi_internal.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* the compression of a windows bitmap */
#define BI_RGB 0
#define BI_RLE8 1
#define BI_RLE4 2

static unsigned int ReadUint32(const unsigned char *p)
{
  return (unsigned int)p[0] | ((unsigned int)p[1] << 8) |
         ((unsigned int)p[2] << 16) | ((unsigned int)p[3] << 24);
}

static int ReadInt32(const unsigned char *p)
{
  return (int)ReadUint32(p);
}

/*
  The next byte of the file, or -1 when the file has no more bytes.  The
  file is read in pieces, so that a big skin does not need a buffer of the
  size of the whole of it.
*/
static int NextByte(FILE *file, unsigned char *chunk, size_t chunkSize,
                    size_t *chunkAt, size_t *chunkUsed, int *atEnd)
{
  if (*chunkAt >= *chunkUsed)
  {
    if (*atEnd)
      return -1;
    // the reading stops at the end of the file, so the file is never read after it
    *chunkUsed = fread(chunk, 1, chunkSize, file); // NOLINT(clang-analyzer-unix.Stream)
    *chunkAt = 0;
    if (*chunkUsed == 0)
    {
      *atEnd = 1;
      return -1;
    }
  }
  return chunk[(*chunkAt)++];
}

static unsigned short ReadUint16(const unsigned char *p)
{
  return (unsigned short)(p[0] | (p[1] << 8));
}

/*
  Reads a windows bitmap file into a bitmap of the GDI.  The bitmap of
  windows is stored with the rows from the bottom up, and with the
  colours of the palette in the order blue, green, red.
*/
SkinBitmapHandle SkinLoadBitmapFile(const wchar_t *path)
{
  if (!path || !path[0])
    return NULL;

  /* the path is given in wide characters, the files are read as bytes */
  char filename[1024];
  size_t i = 0;
  for (; path[i] && i < sizeof(filename) - 1; i++)
    filename[i] = (char)(path[i] < 128 ? path[i] : '?');
  filename[i] = 0;

  FILE *file = fopen(filename, "rb");
  if (!file)
    return NULL;

  /* the header of the file is read byte by byte, because the structs of
     the compiler put the members at places that do not fit the file */
  unsigned char header[14];
  if (fread(header, 1, sizeof(header), file) != sizeof(header) ||
      header[0] != 'B' || header[1] != 'M')
  {
    fclose(file);
    return NULL;
  }

  unsigned int pixelOffset = ReadUint32(header + 10);

  unsigned char info[40];
  if (fread(info, 1, sizeof(info), file) != sizeof(info))
  {
    fclose(file);
    return NULL;
  }

  int width = ReadInt32(info + 4);
  int height = ReadInt32(info + 8);
  int bits = ReadUint16(info + 14);
  unsigned int compression = ReadUint32(info + 16);
  unsigned int colors = ReadUint32(info + 32);

  int top_down = 0;
  if (height < 0)
  {
    /* the rows are stored from the top down */
    top_down = 1;
    height = -height;
  }

  if (width <= 0 || height <= 0 ||
      (bits != 1 && bits != 4 && bits != 8 && bits != 24 && bits != 32) ||
      compression > BI_RLE4)
  {
    fclose(file);
    return NULL;
  }

  /* the palette of the bitmap, when it has one */
  unsigned char palette[256 * 4];
  int palette_entries = 0;
  if (bits <= 8)
  {
    palette_entries = (int)colors;
    if (palette_entries <= 0 || palette_entries > 256)
      palette_entries = 1 << bits;
    if (fread(palette, 4, palette_entries, file) != (size_t)palette_entries)
    {
      fclose(file);
      return NULL;
    }
  }

  /* the rows of the file are padded to a multiple of four bytes */
  int row_size = ((width * bits + 31) / 32) * 4;
  size_t data_size = (size_t)row_size * height;

  unsigned char *data = NULL;

  if (compression == BI_RGB)
  {
    data = (unsigned char *)malloc(data_size);
    if (!data)
    {
      fclose(file);
      return NULL;
    }

    /* the pixels can be in the middle of the file, when the palette of
       the bitmap is bigger than the one that is needed */
    if (fseek(file, (long)pixelOffset, SEEK_SET) != 0 ||
        fread(data, 1, data_size, file) != data_size)
    {
      free(data);
      fclose(file);
      return NULL;
    }

    /*
      The rows of a bitmap of windows come from the bottom up, so they
      are turned around.  After this the rows are in the order of the
      picture, from the top down.
    */
    if (!top_down)
    {
      unsigned char *row = (unsigned char *)malloc(row_size);
      if (!row)
      {
        free(data);
        fclose(file);
        return NULL;
      }

      for (int y = 0; y < height / 2; y++)
      {
        unsigned char *top = data + (size_t)y * row_size;
        unsigned char *bottom = data + (size_t)(height - 1 - y) * row_size;

        memcpy(row, top, row_size);
        memcpy(top, bottom, row_size);
        memcpy(bottom, row, row_size);
      }

      free(row);
    }
  }
  else
  {
    /*
      The pixels are compressed with the run length encoding of windows.
      The file holds a stream of pairs: the first one says how many
      pixels come, and the second one says which they are.  A pair with
      the first one zero is a command instead.
    */
    if (fseek(file, (long)pixelOffset, SEEK_SET) != 0)
    {
      fclose(file);
      return NULL;
    }

    /* the pixels come out of the encoding one row after the other */
    unsigned char *decoded = (unsigned char *)calloc(1, (size_t)width * height);
    if (!decoded)
    {
      fclose(file);
      return NULL;
    }

    /* the file is read in pieces, so that a big skin does not need a
       buffer of the size of the whole file */
    unsigned char chunk[65536];
    size_t chunk_size = 0;
    size_t chunk_at = 0;
    int at_end = 0;

    #define NEXT_BYTE(value)                                            \
      do {                                                              \
        int next = NextByte(file, chunk, sizeof(chunk), &chunk_at,      \
                            &chunk_size, &at_end);                      \
        if (next < 0)                                                  \
        {                                                               \
          (value) = 0;                                                  \
          goto done;                                                   \
        }                                                               \
        (value) = next;                                                \
      } while (0)

    int x = 0, y = 0;

    while (1)
    {
      int count, value;

      NEXT_BYTE(count);
      NEXT_BYTE(value);

      if (count > 0)
      {
        /* a run of pixels of the same colour */
        for (int i = 0; i < count; i++)
        {
          int index = value;
          if (bits == 4)
            index = (i & 1) ? (value & 0x0F) : (value >> 4);

          if (y < height && x < width)
            decoded[(size_t)y * width + x] = (unsigned char)index;
          x++;
        }
      }
      else
      {
        switch (value)
        {
          case 0: /* the end of the line */
            x = 0;
            y++;
            break;

          case 1: /* the end of the picture */
            goto done;

          case 2: /* a jump of the place of the pixels */
          {
            int dx, dy;
            NEXT_BYTE(dx);
            NEXT_BYTE(dy);
            x += dx;
            y += dy;
            break;
          }

          default: /* a run of pixels that are given one by one */
          {
            for (int i = 0; i < value; i++)
            {
              int index;
              if (bits == 4)
              {
                int byte;
                NEXT_BYTE(byte);
                index = (i & 1) ? (byte & 0x0F) : (byte >> 4);
              }
              else
              {
                NEXT_BYTE(index);
              }

              if (y < height && x < width)
                decoded[(size_t)y * width + x] = (unsigned char)index;
              x++;
            }
            /* the runs are padded to a whole number of bytes */
            if (value & 1)
            {
              int padding;
              NEXT_BYTE(padding);
            }
            break;
          }
        }
      }
    }

    #undef NEXT_BYTE

  done:
    fclose(file);
    file = NULL;

    /*
      The rows of the encoding come from the bottom up, the same way the
      rows of a bitmap that is not compressed do, so they are turned
      around here.
    */
    data = (unsigned char *)calloc(1, data_size);
    if (!data)
    {
      free(decoded);
      return NULL;
    }

    for (int row = 0; row < height; row++)
      memcpy(data + (size_t)row * row_size, decoded + (size_t)(height - 1 - row) * width, width);

    free(decoded);
  }

  if (file)
    fclose(file);

  SkinBitmapHandle bitmap = SkinCreateCompatibleBitmap(NULL, width, height);
  if (!bitmap)
  {
    free(data);
    return NULL;
  }

  for (int row = 0; row < height; row++)
  {
    /* the rows are in the order of the picture already */
    const unsigned char *source = data + (size_t)row * row_size;
    uint8_t *target = bitmap->bits + (size_t)row * bitmap->pitch;

    switch (bits)
    {
      case 32:
        for (int x = 0; x < width; x++)
        {
          /* the colour is blue, green, red, and the alpha is not used */
          target[x * 4 + 0] = source[x * 4 + 2];
          target[x * 4 + 1] = source[x * 4 + 1];
          target[x * 4 + 2] = source[x * 4 + 0];
          target[x * 4 + 3] = 0xFF;
        }
        break;

      case 24:
        for (int x = 0; x < width; x++)
        {
          target[x * 4 + 0] = source[x * 3 + 2];
          target[x * 4 + 1] = source[x * 3 + 1];
          target[x * 4 + 2] = source[x * 3 + 0];
          target[x * 4 + 3] = 0xFF;
        }
        break;

      case 8:
        for (int x = 0; x < width; x++)
        {
          // the index of the colour is a byte, and the palette has 256 of them
          const unsigned char *entry = &palette[source[x] * 4]; // NOLINT(clang-analyzer-security.ArrayBound)
          target[x * 4 + 0] = entry[2];
          target[x * 4 + 1] = entry[1];
          target[x * 4 + 2] = entry[0];
          target[x * 4 + 3] = 0xFF;
        }
        break;

      case 4:
        for (int x = 0; x < width; x++)
        {
          int index = (x & 1) ? (source[x / 2] & 0x0F) : (source[x / 2] >> 4);
          // the index of the colour is four bits, and the palette has 256 of them
          const unsigned char *entry = &palette[index * 4]; // NOLINT(clang-analyzer-security.ArrayBound)
          target[x * 4 + 0] = entry[2];
          target[x * 4 + 1] = entry[1];
          target[x * 4 + 2] = entry[0];
          target[x * 4 + 3] = 0xFF;
        }
        break;

      case 1:
        for (int x = 0; x < width; x++)
        {
          int index = (source[x / 8] >> (7 - (x & 7))) & 1;
          const unsigned char *entry = &palette[index * 4];
          target[x * 4 + 0] = entry[2];
          target[x * 4 + 1] = entry[1];
          target[x * 4 + 2] = entry[0];
          target[x * 4 + 3] = 0xFF;
        }
        break;
    	default:
    		break;
    }
  }

  free(data);
  return bitmap;
}
