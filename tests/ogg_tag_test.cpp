/*
  Checks the names of the songs of the ogg.

  The names of a song of the ogg are in the comments of the file of it.
  The test reads them out of a file of the ogg, writes other names into
  it, and reads them out again, the same way the client of windows reads
  the names of a song of the ogg with the plugin of the vorbis.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include <string>

#include <unistd.h>

#include "../Src/Winamp/playback/ogg_tag.h"
#include "../Src/Winamp/playback/tag.h"

extern "C" {
#include "../../Src/Plugins/Input/in_vorbis/vcedit.h"
}

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  if (ok)
  {
    printf("ok: %s\n", what);
  }
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

static wchar_t *Wide(const char *text)
{
  size_t length = strlen(text) + 1;
  wchar_t *wide = (wchar_t *)malloc(length * sizeof(wchar_t));
  size_t at = 0;
  while (text[at] && at < length - 1)
  {
    wide[at] = (wchar_t)(unsigned char)text[at];
    at++;
  }
  wide[at] = 0;
  return wide;
}

/*
  The bytes of the picture are turned into the text of the sixty and four
  letters, the same way the picture of a song of the ogg is kept in it.
*/
static std::string ToBase64(const unsigned char *data, size_t length)
{
  static const char *letters =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

  std::string out;
  size_t at = 0;

  while (at + 3 <= length)
  {
    unsigned int block = ((unsigned int)data[at] << 16) | ((unsigned int)data[at + 1] << 8) |
                         data[at + 2];

    out += letters[(block >> 18) & 0x3F];
    out += letters[(block >> 12) & 0x3F];
    out += letters[(block >> 6) & 0x3F];
    out += letters[block & 0x3F];

    at += 3;
  }

  if (at + 1 == length)
  {
    unsigned int block = (unsigned int)data[at] << 16;

    out += letters[(block >> 18) & 0x3F];
    out += letters[(block >> 12) & 0x3F];
    out += "==";
  }
  else if (at + 2 == length)
  {
    unsigned int block = ((unsigned int)data[at] << 16) | ((unsigned int)data[at + 1] << 8);

    out += letters[(block >> 18) & 0x3F];
    out += letters[(block >> 12) & 0x3F];
    out += letters[(block >> 6) & 0x3F];
    out += '=';
  }

  return out;
}

/*
  The block of the picture of the flac is made, the same way the picture
  of a song of the ogg is kept in the comments of it.
*/
static std::string PictureBlock(const unsigned char *picture, size_t length)
{
  std::string block;

  /* the kind of the picture */
  const unsigned int front = 3;
  block += (char)((front >> 24) & 0xFF);
  block += (char)((front >> 16) & 0xFF);
  block += (char)((front >> 8) & 0xFF);
  block += (char)(front & 0xFF);

  /* the kind of the picture */
  std::string mime = "image/png";
  const unsigned int mimeLength = (unsigned int)mime.size();
  block += (char)((mimeLength >> 24) & 0xFF);
  block += (char)((mimeLength >> 16) & 0xFF);
  block += (char)((mimeLength >> 8) & 0xFF);
  block += (char)(mimeLength & 0xFF);
  block += mime;

  /* the text of the picture */
  const unsigned int textLength = 0;
  block += (char)((textLength >> 24) & 0xFF);
  block += (char)((textLength >> 16) & 0xFF);
  block += (char)((textLength >> 8) & 0xFF);
  block += (char)(textLength & 0xFF);

  /* the width of the picture, the height of it, the depth of the colors
     of it and the number of the colors of it */
  for (int i = 0; i < 16; i++)
    block += (char)(0);

  /* the size of the picture */
  const unsigned int pictureLength = (unsigned int)length;
  block += (char)((pictureLength >> 24) & 0xFF);
  block += (char)((pictureLength >> 16) & 0xFF);
  block += (char)((pictureLength >> 8) & 0xFF);
  block += (char)(pictureLength & 0xFF);

  block.append((const char *)picture, length);

  return block;
}

/*
  The comment of the picture is put into the file of the ogg.
*/
/*
  The comments of the gain of the song are put into the file of the ogg.
*/
static bool WriteGainComments(const char *path, const char *track, const char *album)
{
  FILE *handle = fopen(path, "rb");
  if (!handle)
    return false;

  vcedit_state *state = vcedit_new_state();
  if (!state)
  {
    fclose(handle);
    return false;
  }

  bool ok = false;
  std::string temporary = std::string(path) + ".tmp";

  if (vcedit_open(state, handle) >= 0)
  {
    vorbis_comment *comment = vcedit_comments(state);
    if (comment)
    {
      vorbis_comment_add(comment, track);
      vorbis_comment_add(comment, album);

      FILE *out = fopen(temporary.c_str(), "wb");
      if (out)
      {
        if (vcedit_write(state, out) == 0)
          ok = true;

        fclose(out);
      }

      if (!ok)
        remove(temporary.c_str());
    }
  }

  vcedit_clear(state);
  fclose(handle);

  if (ok)
  {
    /* the file of its own takes the place of the file */
    if (rename(temporary.c_str(), path) != 0)
      ok = false;
  }

  return ok;
}

static bool WritePictureComment(const char *path, const std::string &entry)
{
  FILE *handle = fopen(path, "rb");
  if (!handle)
    return false;

  vcedit_state *state = vcedit_new_state();
  if (!state)
  {
    fclose(handle);
    return false;
  }

  bool ok = false;
  std::string temporary = std::string(path) + ".tmp";

  if (vcedit_open(state, handle) >= 0)
  {
    vorbis_comment *comment = vcedit_comments(state);
    if (comment)
    {
      vorbis_comment_clear(comment);
      vorbis_comment_init(comment);
      vorbis_comment_add(comment, entry.c_str());

      FILE *out = fopen(temporary.c_str(), "wb");
      if (out)
      {
        if (vcedit_write(state, out) == 0)
          ok = true;

        fclose(out);
      }

      if (!ok)
        remove(temporary.c_str());
    }
  }

  vcedit_clear(state);
  fclose(handle);

  if (ok)
  {
    /* the file of its own takes the place of the file */
    if (rename(temporary.c_str(), path) != 0)
      ok = false;
  }

  return ok;
}

int main(int argc, char **argv)
{
  const char *song = (argc > 1 ? argv[1] : "ogg-test.ogg");

  /*
    The names are written into the file, so the test works on a copy of
    it and the file of the test is left as it is.
  */
  const char *copy = "/tmp/winamp-ogg-tag-test.ogg";
  {
    FILE *from = fopen(song, "rb");
    FILE *to = fopen(copy, "wb");

    if (!from || !to)
    {
      printf("FAIL: the copy of the song of the ogg can be made\n");
      if (from)
        fclose(from);
      if (to)
        fclose(to);
      return 1;
    }

    char buffer[4096];
    size_t read;
    // the file is copied until the end of it
    while ((read = fread(buffer, 1, sizeof(buffer), from)) > 0) // NOLINT(clang-analyzer-unix.Stream)
      fwrite(buffer, 1, read, to);

    fclose(from);
    fclose(to);
  }

  wchar_t *wideSong = Wide(copy);

  /* the names of the song are read out of the comments of the file */
  {
    SongTag tag;
    Check(OggTagRead(wideSong, &tag), "the names of the song of the ogg are read");
    Check(tag.title == "Ogg Test Song", "the name of the song of the ogg is in the file of it");
  }

  /* the names are written into the file, and read out of it again */
  {
    SongTag tag;
    tag.title = "Another Name";
    tag.artist = "The Artist";
    tag.album = "The Album";
    tag.year = "2024";
    tag.genre = "The Kind";
    tag.albumArtist = "The Album One";
    tag.composer = "The Writer";
    tag.publisher = "The Publisher";
    tag.comment = "The Remark";
    tag.track = 5;
    tag.disc = 2;
    tag.bpm = 130;

    Check(OggTagWrite(wideSong, &tag), "the names of the song of the ogg are written into it");

    SongTag read;
    Check(OggTagRead(wideSong, &read), "the names of the song of the ogg are read again");
    Check(read.title == "Another Name", "the name of the song of the ogg is written over");
    Check(read.artist == "The Artist", "the one who made the song of the ogg is written over");
    Check(read.album == "The Album", "the album of the song of the ogg is written over");
    Check(read.year == "2024", "the year of the song of the ogg is written over");
    Check(read.genre == "The Kind", "the kind of the song of the ogg is written over");
    Check(read.albumArtist == "The Album One",
          "the one who made the album of the ogg is written over");
    Check(read.composer == "The Writer",
          "the one who wrote the song of the ogg is written over");
    Check(read.publisher == "The Publisher",
          "the one who put the song of the ogg out is written over");
    Check(read.comment == "The Remark", "the remark of the song of the ogg is written over");
    Check(read.track == 5, "the number of the song of the ogg in the album is written over");
    Check(read.disc == 2, "the number of the disc of the song of the ogg is written over");
    Check(read.bpm == 130, "the beats of a minute of the song of the ogg are written over");
  }

  /* the rate that is given to a song is written into the file of it */
  {
    Check(TagWriteRating(wideSong, 4), "the rate of the song of the ogg is written into it");
  }

  /* the gain of the song and of the album of it are read out of the file */
  {
    Check(WriteGainComments(copy, "REPLAYGAIN_TRACK_GAIN=-7.20 dB",
                            "REPLAYGAIN_ALBUM_GAIN=-6.10 dB"),
          "the gain of the song of the ogg is put into the file of it");

    SongTag tag;
    Check(OggTagRead(wideSong, &tag), "the names of the song of the ogg are read again");
    Check(tag.replayGainTrack == "-7.20 dB",
          "the gain of the song of the ogg is in the file of it");
    Check(tag.replayGainAlbum == "-6.10 dB",
          "the gain of the album of the song of the ogg is in the file of it");
  }

  /* the picture of the album of the song is read out of the file of it */
  {
    unsigned char cover[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};

    std::string block = PictureBlock(cover, sizeof(cover));
    std::string entry = "METADATA_BLOCK_PICTURE=" + ToBase64((const unsigned char *)block.data(),
                                                            block.size());

    Check(WritePictureComment(copy, entry),
          "the picture of the album is put into the file of the ogg");

    std::string data;
    std::string kind;

    Check(TagReadPicture(wideSong, &data, &kind),
          "the picture of the album of the song of the ogg is read out of the file of it");
    Check(data.size() == sizeof(cover) &&
              memcmp(data.data(), cover, sizeof(cover)) == 0,
          "the picture of the album of the song of the ogg is the one of the file of it");
    Check(kind == "image/png",
          "the kind of the picture of the album of the ogg is the one of the file of it");
  }

  /* the picture of the album of the song is written into the file of it */
  {
    unsigned char cover[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};

    Check(TagWritePicture(wideSong, (const char *)cover, sizeof(cover), "image/png"),
          "the picture of the album of the song of the ogg is written into the file of it");

    std::string data;
    std::string kind;

    Check(TagReadPicture(wideSong, &data, &kind),
          "the picture of the album of the song of the ogg is read back out of the file of it");
    Check(data.size() == sizeof(cover) &&
              memcmp(data.data(), cover, sizeof(cover)) == 0,
          "the picture of the album of the song of the ogg is the one that was written");
    Check(kind == "image/png",
          "the kind of the picture of the album of the ogg is the one that was written");

    /* the picture is taken out of the file */
    Check(TagWritePicture(wideSong, nullptr, 0, nullptr),
          "the picture of the album of the song of the ogg is taken out of the file of it");

    std::string gone;
    std::string kind2;

    Check(!TagReadPicture(wideSong, &gone, &kind2),
          "the picture of the album of the song of the ogg is gone after it is taken out");
  }

  /* the file of the ogg is still a song that plays after the names are
     written into it */
  {
    FILE *file = fopen(copy, "rb");
    Check(file != nullptr, "the song of the ogg is there after the names are written into it");
    if (file)
    {
      char header[4] = {0};
      size_t read = fread(header, 1, 4, file);
      fclose(file);

      Check(read == 4 && memcmp(header, "OggS", 4) == 0,
            "the song of the ogg is still a song of the ogg after the names are written into it");
    }
  }

  free(wideSong);
  unlink(copy);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
