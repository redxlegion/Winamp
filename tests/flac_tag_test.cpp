/*
  Checks the names of the songs of the flac.

  The names of a song of the flac are in the comments of the file of it.
  The test reads them out of a file of the flac, writes other names into
  it, and reads them out again, the same way the client of windows reads
  the names of a song of the flac with the plugin of the flac.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include <string>

#include <unistd.h>

#include "../Src/Winamp/playback/flac_tag.h"
#include "../Src/Winamp/playback/tag.h"

#include <FLAC/metadata.h>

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

int main(int argc, char **argv)
{
  const char *song = (argc > 1 ? argv[1] : "flac-test.flac");

  /*
    The names are written into the file, so the test works on a copy of
    it and the file of the test is left as it is.
  */
  const char *copy = "/tmp/winamp-flac-tag-test.flac";
  {
    FILE *from = fopen(song, "rb");
    FILE *to = fopen(copy, "wb");

    if (!from || !to)
    {
      printf("FAIL: the copy of the song of the flac can be made\n");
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
    Check(FlacTagRead(wideSong, &tag), "the names of the song of the flac are read");
    Check(tag.title == "Flac Test Song", "the name of the song of the flac is in the file of it");
    Check(tag.artist == "Test Artist", "the one who made the song of the flac is in the file of it");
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

    Check(FlacTagWrite(wideSong, &tag), "the names of the song of the flac are written into it");

    SongTag read;
    Check(FlacTagRead(wideSong, &read), "the names of the song of the flac are read again");
    Check(read.title == "Another Name", "the name of the song of the flac is written over");
    Check(read.artist == "The Artist", "the one who made the song of the flac is written over");
    Check(read.album == "The Album", "the album of the song of the flac is written over");
    Check(read.year == "2024", "the year of the song of the flac is written over");
    Check(read.genre == "The Kind", "the kind of the song of the flac is written over");
    Check(read.albumArtist == "The Album One",
          "the one who made the album of the flac is written over");
    Check(read.composer == "The Writer",
          "the one who wrote the song of the flac is written over");
    Check(read.publisher == "The Publisher",
          "the one who put the song of the flac out is written over");
    Check(read.comment == "The Remark", "the remark of the song of the flac is written over");
    Check(read.track == 5, "the number of the song of the flac in the album is written over");
    Check(read.disc == 2, "the number of the disc of the song of the flac is written over");
    Check(read.bpm == 130, "the beats of a minute of the song of the flac are written over");
  }

  /* the rate that is given to a song is written into the file of it */
  {
    Check(TagWriteRating(wideSong, 4), "the rate of the song of the flac is written into it");
  }

  /* the gain of the song and of the album of it are read out of the file */
  {
    FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
    bool written = false;

    if (chain && FLAC__metadata_chain_read(chain, copy))
    {
      FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();

      if (iterator)
      {
        FLAC__metadata_iterator_init(iterator, chain);

        /* the block of the comments of the file */
        FLAC__StreamMetadata *block = FLAC__metadata_iterator_get_block(iterator);

        while (block && block->type != FLAC__METADATA_TYPE_VORBIS_COMMENT)
        {
          FLAC__metadata_iterator_next(iterator);
          block = FLAC__metadata_iterator_get_block(iterator);
        }

        if (block)
        {
          const char *names[2] = {"REPLAYGAIN_TRACK_GAIN", "REPLAYGAIN_ALBUM_GAIN"};
          const char *values[2] = {"-7.20 dB", "-6.10 dB"};

          for (int i = 0; i < 2; i++)
          {
            FLAC__StreamMetadata_VorbisComment_Entry comment;
            if (!FLAC__metadata_object_vorbiscomment_entry_from_name_value_pair(
                    &comment, names[i], values[i]))
              continue;

            if (!FLAC__metadata_object_vorbiscomment_append_comment(block, comment, true))
              continue;
          }

          written = FLAC__metadata_chain_write(chain, true, true);
        }

        FLAC__metadata_iterator_delete(iterator);
      }
    }

    if (chain)
      FLAC__metadata_chain_delete(chain);

    Check(written, "the gain of the song of the flac is put into the file of it");

    SongTag tag;
    Check(FlacTagRead(wideSong, &tag), "the names of the song of the flac are read again");
    Check(tag.replayGainTrack == "-7.20 dB",
          "the gain of the song of the flac is in the file of it");
    Check(tag.replayGainAlbum == "-6.10 dB",
          "the gain of the album of the song of the flac is in the file of it");
  }

  /* the picture of the album of the song is read out of the file of it */
  {
    unsigned char cover[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};

    /* a picture is put into the file of the flac */
    FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
    bool written = false;

    if (chain && FLAC__metadata_chain_read(chain, copy))
    {
      FLAC__StreamMetadata *picture =
          FLAC__metadata_object_new(FLAC__METADATA_TYPE_PICTURE);

      if (picture)
      {
        picture->data.picture.type = FLAC__STREAM_METADATA_PICTURE_TYPE_FRONT_COVER;
        FLAC__metadata_object_picture_set_mime_type(picture, (char *)"image/png", true);
        FLAC__metadata_object_picture_set_description(picture,
                                                     (FLAC__byte *)"The Cover", true);
        FLAC__metadata_object_picture_set_data(picture, cover, sizeof(cover), true);

        FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();
        if (iterator)
        {
          FLAC__metadata_iterator_init(iterator, chain);
          FLAC__metadata_iterator_insert_block_after(iterator, picture);
          FLAC__metadata_iterator_delete(iterator);
        }

        written = FLAC__metadata_chain_write(chain, true, true);
      }
    }

    if (chain)
      FLAC__metadata_chain_delete(chain);

    Check(written, "the picture of the album is put into the file of the flac");

    std::string data;
    std::string kind;

    Check(TagReadPicture(wideSong, &data, &kind),
          "the picture of the album of the song of the flac is read out of the file of it");
    Check(data.size() == sizeof(cover) &&
              memcmp(data.data(), cover, sizeof(cover)) == 0,
          "the picture of the album of the song of the flac is the one of the file of it");
    Check(kind == "image/png",
          "the kind of the picture of the album of the flac is the one of the file of it");
  }

  /* the picture of the album of the song is written into the file of it */
  {
    unsigned char cover[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};

    Check(TagWritePicture(wideSong, (const char *)cover, sizeof(cover), "image/png"),
          "the picture of the album of the song of the flac is written into the file of it");

    std::string data;
    std::string kind;

    Check(TagReadPicture(wideSong, &data, &kind),
          "the picture of the album of the song of the flac is read back out of the file of it");
    Check(data.size() == sizeof(cover) &&
              memcmp(data.data(), cover, sizeof(cover)) == 0,
          "the picture of the album of the song of the flac is the one that was written");
    Check(kind == "image/png",
          "the kind of the picture of the album of the flac is the one that was written");

    /* the picture is taken out of the file */
    Check(TagWritePicture(wideSong, nullptr, 0, nullptr),
          "the picture of the album of the song of the flac is taken out of the file of it");

    std::string gone;
    std::string kind2;

    Check(!TagReadPicture(wideSong, &gone, &kind2),
          "the picture of the album of the song of the flac is gone after it is taken out");
  }

  /* the file of the flac is still a song that plays after the names are
     written into it */
  {
    FILE *file = fopen(copy, "rb");
    Check(file != nullptr, "the song of the flac is there after the names are written into it");
    if (file)
    {
      char header[4] = {0};
      size_t read = fread(header, 1, 4, file);
      fclose(file);

      Check(read == 4 && memcmp(header, "fLaC", 4) == 0,
            "the song of the flac is still a song of the flac after the names are written into it");
    }
  }

  free(wideSong);
  unlink(copy);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
