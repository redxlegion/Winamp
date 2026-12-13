/*
  Checks the names of the songs.

  The names of a song come out of the tags of the file of it, the same
  way the client of windows reads them.  The test makes a file with tags
  in it, reads them out and writes a rate into it.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <sys/stat.h>
#include <unistd.h>

#include "../Src/Winamp/playback/tag.h"

static int g_failures = 0;

static void Check(bool condition, const char *what)
{
  if (condition)
    printf("ok: %s\n", what);
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

/*
  The size of the tags is written in a way of its own, where every byte
  has seven bits of the size in it.
*/
static void WriteSyncSafe(unsigned char *out, size_t size)
{
  out[0] = (unsigned char)((size >> 21) & 0x7F);
  out[1] = (unsigned char)((size >> 14) & 0x7F);
  out[2] = (unsigned char)((size >> 7) & 0x7F);
  out[3] = (unsigned char)(size & 0x7F);
}

/*
  A frame of a tag is made, with the name of the song in it.
*/
static size_t WriteFrame(unsigned char *out, const char *name, const char *text)
{
  size_t length = strlen(text);

  memcpy(out, name, 4);

  size_t size = length + 2;
  out[4] = (unsigned char)((size >> 24) & 0xFF);
  out[5] = (unsigned char)((size >> 16) & 0xFF);
  out[6] = (unsigned char)((size >> 8) & 0xFF);
  out[7] = (unsigned char)(size & 0xFF);

  out[8] = 0;
  out[9] = 0;

  /* the way of the letters of the text */
  out[10] = 0;

  memcpy(out + 11, text, length);
  out[11 + length] = 0;

  return 10 + size;
}

/*
  A frame of a text is made, with the way of the letters of it in it, and
  the letters themselves in the way that is wanted.
*/
static size_t WriteFrameWithEncoding(unsigned char *out, const char *name,
                                      int encoding, const unsigned char *text,
                                      size_t length)
{
  memcpy(out, name, 4);

  size_t size = length + 2;
  out[4] = (unsigned char)((size >> 24) & 0xFF);
  out[5] = (unsigned char)((size >> 16) & 0xFF);
  out[6] = (unsigned char)((size >> 8) & 0xFF);
  out[7] = (unsigned char)(size & 0xFF);

  out[8] = 0;
  out[9] = 0;

  out[10] = (unsigned char)encoding;

  memcpy(out + 11, text, length);
  out[11 + length] = 0;

  return 10 + size;
}

/*
  A frame of a remark is made, with the language of it in it before the
  text.
*/
static size_t WriteCommentFrame(unsigned char *out, const char *name, const char *text)
{
  size_t length = strlen(text);

  memcpy(out, name, 4);

  size_t size = length + 5;
  out[4] = (unsigned char)((size >> 24) & 0xFF);
  out[5] = (unsigned char)((size >> 16) & 0xFF);
  out[6] = (unsigned char)((size >> 8) & 0xFF);
  out[7] = (unsigned char)(size & 0xFF);

  out[8] = 0;
  out[9] = 0;

  /* the way of the letters of the text */
  out[10] = 0;

  /* the language of the text */
  out[11] = 'e';
  out[12] = 'n';
  out[13] = 'g';

  memcpy(out + 14, text, length);
  out[14 + length] = 0;

  return 10 + size;
}

/*
  A frame of a picture is made, with the kind of the picture and the
  text of it in it before the picture itself.
*/
static size_t WritePictureFrame(unsigned char *out, int pictureKind, const char *mime,
                                const unsigned char *picture, size_t pictureLength)
{
  size_t mimeLength = strlen(mime);
  size_t textLength = 0;

  memcpy(out, "APIC", 4);

  /* the way of the letters, the kind of the picture, the text of it and
     the picture itself */
  size_t size = 1 + mimeLength + 1 + 1 + textLength + 1 + pictureLength;

  out[4] = (unsigned char)((size >> 24) & 0xFF);
  out[5] = (unsigned char)((size >> 16) & 0xFF);
  out[6] = (unsigned char)((size >> 8) & 0xFF);
  out[7] = (unsigned char)(size & 0xFF);

  out[8] = 0;
  out[9] = 0;

  size_t at = 10;

  /* the way of the letters of the text */
  out[at++] = 0;

  /* the kind of the picture */
  memcpy(out + at, mime, mimeLength);
  at += mimeLength;
  out[at++] = 0;

  /* the kind of the picture itself */
  out[at++] = (unsigned char)pictureKind;

  /* the text of the picture */
  out[at++] = 0;

  if (pictureLength)
    memcpy(out + at, picture, pictureLength);
  at += pictureLength;

  return at;
}

/*
  A frame of the words of the user is made, with the name of the words
  before the words themselves.
*/
static size_t WriteUserFrame(unsigned char *out, const char *what, const char *words)
{
  size_t length = strlen(words);
  size_t nameLength = strlen(what);

  memcpy(out, "TXXX", 4);

  size_t size = 1 + nameLength + 1 + length;
  out[4] = (unsigned char)((size >> 24) & 0xFF);
  out[5] = (unsigned char)((size >> 16) & 0xFF);
  out[6] = (unsigned char)((size >> 8) & 0xFF);
  out[7] = (unsigned char)(size & 0xFF);

  out[8] = 0;
  out[9] = 0;

  /* the way of the letters of the text */
  out[10] = 0;

  memcpy(out + 11, what, nameLength);
  out[11 + nameLength] = 0;

  memcpy(out + 12 + nameLength, words, length);

  return 10 + size;
}

/*
  A file with tags of the second version of the format in it is made.
*/
static void WriteTaggedFile(const char *path, const char *title, const char *artist,
                            const char *album, const char *year)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return;

  unsigned char body[1024];
  size_t at = 0;

  at += WriteFrame(body + at, "TIT2", title);
  at += WriteFrame(body + at, "TPE1", artist);
  at += WriteFrame(body + at, "TALB", album);
  at += WriteFrame(body + at, "TYER", year);
  at += WriteFrame(body + at, "TCON", "Rock");
  at += WriteFrame(body + at, "TRCK", "7");
  at += WriteFrame(body + at, "TPOS", "2");
  at += WriteFrame(body + at, "TBPM", "128");
  at += WriteFrame(body + at, "TCOM", "The One Who Wrote It");
  at += WriteFrame(body + at, "TPE2", "The One Who Made The Album");
  at += WriteFrame(body + at, "TPUB", "The One Who Put It Out");
  at += WriteCommentFrame(body + at, "COMM", "A Remark Of The Song");
  at += WriteUserFrame(body + at, "REPLAYGAIN_TRACK_GAIN", "-7.20 dB");
  at += WriteUserFrame(body + at, "REPLAYGAIN_ALBUM_GAIN", "-6.10 dB");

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
}

/*
  A file with a picture of the album of the song in it is made.
*/
static void WritePictureFile(const char *path, const unsigned char *picture, size_t length)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return;

  unsigned char body[1024];
  size_t at = 0;

  at += WriteFrame(body + at, "TIT2", "The Song With A Picture");
  at += WritePictureFrame(body + at, 3, "image/png", picture, length);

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
}

/*
  A file with tags of the first version of the format in it is made.
*/
static void WriteTaggedFileOld(const char *path, const char *title, const char *artist)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return;

  /* the sound of the song */
  unsigned char sound[404];
  memset(sound, 0, sizeof(sound));
  sound[0] = 0xFF;
  sound[1] = 0xFB;
  fwrite(sound, 1, sizeof(sound), file);

  /* the tags are at the end of the file */
  unsigned char block[128];
  memset(block, 0, sizeof(block));
  block[0] = 'T';
  block[1] = 'A';
  block[2] = 'G';

  strncpy((char *)block + 3, title, 30);
  strncpy((char *)block + 33, artist, 30);
  strncpy((char *)block + 63, "The Album", 30);
  strncpy((char *)block + 93, "2026", 4);
  block[127] = 17; /* the kind of the song */

  fwrite(block, 1, sizeof(block), file);

  fclose(file);
}

int main()
{
  /* the names of a song are read out of the file of it */
  {
    const char *path = "/tmp/winamp-tag-test.mp3";
    WriteTaggedFile(path, "The Name Of The Song", "The One Who Made It", "The Album", "2026");

    SongTag tag;
    Check(TagRead(L"/tmp/winamp-tag-test.mp3", &tag),
          "the names of a song are read out of the file of it");

    Check(tag.title == "The Name Of The Song",
          "the name of the song is the one of the tags");
    Check(tag.artist == "The One Who Made It",
          "the one who made the song is the one of the tags");
    Check(tag.album == "The Album",
          "the album of the song is the one of the tags");
    Check(tag.year == "2026",
          "the year of the song is the one of the tags");
    Check(tag.genre == "Rock",
          "the kind of the song is the one of the tags");
    Check(tag.track == 7,
          "the number of the song in the album is the one of the tags");
    Check(tag.disc == 2,
          "the number of the disc of the song is the one of the tags");
    Check(tag.bpm == 128,
          "the beats of a minute of the song are the ones of the tags");
    Check(tag.composer == "The One Who Wrote It",
          "the one who wrote the song is the one of the tags");
    Check(tag.albumArtist == "The One Who Made The Album",
          "the one who made the album is the one of the tags");
    Check(tag.publisher == "The One Who Put It Out",
          "the one who put the song out is the one of the tags");
    Check(tag.comment == "A Remark Of The Song",
          "the remark of the song is the one of the tags");
    Check(tag.rating == -1,
          "the song has no rate when its tags have none");
    Check(tag.replayGainTrack == "-7.20 dB",
          "the gain of the song is the one of the tags");
    Check(tag.replayGainAlbum == "-6.10 dB",
          "the gain of the album of the song is the one of the tags");

    /* the rate of the song is written into the file of it */
    Check(TagWriteRating(L"/tmp/winamp-tag-test.mp3", 4),
          "the rate of the song is written into the file of it");

    SongTag again;
    TagRead(L"/tmp/winamp-tag-test.mp3", &again);
    Check(again.rating == 4,
          "the rate of the song is read back out of the file of it");

    /* the names of the song are still there after the rate is written */
    Check(again.title == "The Name Of The Song",
          "the name of the song is still there after the rate is written");

    /* the sound of the song is still there too */
    FILE *file = fopen(path, "rb");
    long size = 0;
    if (file)
    {
      fseek(file, 0, SEEK_END);
      size = ftell(file);
      fclose(file);
    }
    Check(size > 500, "the sound of the song is still there after the rate is written");

    unlink(path);
  }

  /* the tags of the first version of the format are read as well */
  {
    const char *path = "/tmp/winamp-tag-test-old.mp3";
    WriteTaggedFileOld(path, "The Old Song", "The Old One");

    SongTag tag;
    Check(TagRead(L"/tmp/winamp-tag-test-old.mp3", &tag),
          "the names of a song are read out of the tags of the first version");
    Check(tag.title == "The Old Song",
          "the name of the song is the one of the tags of the first version");
    Check(tag.artist == "The Old One",
          "the one who made the song is the one of the tags of the first version");
    Check(tag.album == "The Album",
          "the album of the song is the one of the tags of the first version");

    unlink(path);
  }

  /* a file that is not there has no names */
  {
    SongTag tag;
    Check(!TagRead(L"/tmp/winamp-tag-test-missing.mp3", &tag),
          "a file that is not there has no names");
  }

  /* the names of a song are made out of the name of its file */
  {
    SongTag tag;

    Check(NamesFromFileName("The One Who Made It - The Name Of The Song", &tag),
          "the names of a song are made out of the name of its file");
    Check(tag.artist == "The One Who Made It",
          "the one who made the song is in the name of the file");
    Check(tag.title == "The Name Of The Song",
          "the name of the song is in the name of the file");
    Check(tag.track == 0,
          "the song has no number in the album when its name has none");

    Check(NamesFromFileName("07 - The One Who Made It - The Name Of The Song", &tag),
          "the names of a song are made out of the name of its file with a number in it");
    Check(tag.track == 7,
          "the number of the song in the album is in the name of the file");
    Check(tag.artist == "The One Who Made It",
          "the one who made the song is in the name of the file with a number in it");
    Check(tag.title == "The Name Of The Song",
          "the name of the song is in the name of the file with a number in it");

    Check(NamesFromFileName("The Name Of The Song", &tag),
          "the names of a song are made out of the name of its file without a mark");
    Check(tag.artist.empty(),
          "the song has no one who made it when the name of the file has no mark");
    Check(tag.title == "The Name Of The Song",
          "the name of the song is the name of the file when it has no mark");
  }

  /* the name of a song is made out of the names of it, in the way of the
     format */
  {
    SongTag tag;
    tag.title = "The Name Of The Song";
    tag.artist = "The One Who Made It";
    tag.album = "The Album";
    tag.albumArtist = "The One Who Made The Album";
    tag.year = "2026";
    tag.genre = "Rock";
    tag.comment = "A Remark";
    tag.composer = "The One Who Wrote It";
    tag.publisher = "The One Who Put It Out";
    tag.track = 7;
    tag.disc = 2;
    tag.bpm = 128;
    tag.rating = 4;

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%artist% - %title%") ==
              "The One Who Made It - The Name Of The Song",
          "the name of a song is the one who made it and the name of it");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%title%") ==
              "The Name Of The Song",
          "the name of a song is the word of the format that is wanted");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%album% (%year%)") ==
              "The Album (2026)",
          "the names of the album and of the year are put in the place of the words");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%track% %disc% %bpm% %rating%") ==
              "7 2 128 4",
          "the numbers of the song are put in the place of the words");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%filename%") ==
              "/music/the-song.mp3",
          "the place of the file is put in the place of the word");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%comment% %composer% %publisher%") ==
              "A Remark The One Who Wrote It The One Who Put It Out",
          "the remark and the ones who wrote it and put it out are put in the place of the words");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%albumartist%") ==
              "The One Who Made The Album",
          "the one who made the album is put in the place of the word");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "no words in it") ==
              "no words in it",
          "a format without the words of the tags is used as it is");

    Check(FormatSongTitle(tag, "/music/the-song.mp3", "%artist% %unknown%") ==
              "The One Who Made It %unknown%",
          "a word of the format that is not the name of a tag is left as it is");

    /* the name of a tag that the song does not have is nothing */
    SongTag empty;
    Check(FormatSongTitle(empty, "/music/the-song.mp3", "[%track%]") == "[]",
          "the number of a song that has none is nothing");
  }

  /* the picture of the album of the song is read out of the file of it */
  {
    const char *path = "/tmp/winamp-tag-test-picture.mp3";

    unsigned char picture[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    WritePictureFile(path, picture, sizeof(picture));

    std::string data;
    std::string kind;

    Check(TagReadPicture(L"/tmp/winamp-tag-test-picture.mp3", &data, &kind),
          "the picture of the album of the song is read out of the file of it");
    Check(data.size() == sizeof(picture) &&
              memcmp(data.data(), picture, sizeof(picture)) == 0,
          "the picture of the album of the song is the one of the tags");
    Check(kind == "image/png",
          "the kind of the picture of the album is the one of the tags");

    unlink(path);
  }

  /* the picture of the album of a song is written into the file of it */
  {
    const char *path = "/tmp/winamp-tag-test-picture-write.mp3";
    WriteTaggedFile(path, "The Name Of The Song", "The One Who Made It", "The Album", "2026");

    unsigned char picture[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};

    Check(TagWritePicture(L"/tmp/winamp-tag-test-picture-write.mp3",
                           (const char *)picture, sizeof(picture), "image/png"),
          "the picture of the album of the song is written into the file of it");

    std::string data;
    std::string kind;

    Check(TagReadPicture(L"/tmp/winamp-tag-test-picture-write.mp3", &data, &kind),
          "the picture of the album of the song is read back out of the file of it");
    Check(data.size() == sizeof(picture) &&
              memcmp(data.data(), picture, sizeof(picture)) == 0,
          "the picture of the album of the song is the one that was written");
    Check(kind == "image/png",
          "the kind of the picture of the album is the one that was written");

    /* the picture is taken out of the file */
    Check(TagWritePicture(L"/tmp/winamp-tag-test-picture-write.mp3", NULL, 0, NULL),
          "the picture of the album of the song is taken out of the file of it");

    std::string gone;
    std::string kind2;

    Check(!TagReadPicture(L"/tmp/winamp-tag-test-picture-write.mp3", &gone, &kind2),
          "the picture of the album of the song is gone after it is taken out");

    /* the names of the song are still there after the picture is taken out */
    SongTag tag;
    TagRead(L"/tmp/winamp-tag-test-picture-write.mp3", &tag);
    Check(tag.title == "The Name Of The Song",
          "the name of the song is still there after the picture is taken out");

    unlink(path);
  }

  /* the names of a song are written into the file of it */
  {
    const char *path = "/tmp/winamp-tag-test-write.mp3";
    WriteTaggedFile(path, "The Old Name", "The Old One", "The Old Album", "2020");

    SongTag names;
    names.title = "The New Name";
    names.artist = "The New One";
    names.album = "The New Album";
    names.year = "2026";
    names.genre = "Jazz";
    names.albumArtist = "The New Album One";
    names.composer = "The New Writer";
    names.publisher = "The New Publisher";
    names.comment = "The New Remark";
    names.track = 3;
    names.disc = 1;
    names.bpm = 140;

    Check(TagWrite(L"/tmp/winamp-tag-test-write.mp3", &names),
          "the names of a song are written into the file of it");

    SongTag tag;
    TagRead(L"/tmp/winamp-tag-test-write.mp3", &tag);
    Check(tag.title == "The New Name",
          "the name of the song is the one that was written");
    Check(tag.artist == "The New One",
          "the one who made the song is the one that was written");
    Check(tag.album == "The New Album",
          "the album of the song is the one that was written");
    Check(tag.year == "2026",
          "the year of the song is the one that was written");
    Check(tag.genre == "Jazz",
          "the kind of the song is the one that was written");
    Check(tag.albumArtist == "The New Album One",
          "the one who made the album is the one that was written");
    Check(tag.composer == "The New Writer",
          "the one who wrote the song is the one that was written");
    Check(tag.publisher == "The New Publisher",
          "the one who put the song out is the one that was written");
    Check(tag.comment == "The New Remark",
          "the remark of the song is the one that was written");
    Check(tag.track == 3,
          "the number of the song in the album is the one that was written");
    Check(tag.disc == 1,
          "the number of the disc of the song is the one that was written");
    Check(tag.bpm == 140,
          "the beats of a minute of the song are the ones that were written");

    /* the sound of the song is still there */
    bool hasSound = false;
    FILE *file = fopen(path, "rb");
    if (file)
    {
      unsigned char head[10];
      if (fread(head, 1, sizeof(head), file) == sizeof(head))
      {
        /* the size of the tags is written in a way of its own */
        size_t bodySize = ((size_t)(head[6] & 0x7F) << 21) | ((size_t)(head[7] & 0x7F) << 14) |
                          ((size_t)(head[8] & 0x7F) << 7) | (head[9] & 0x7F);

        /* the sound of the song comes after the tags */
        fseek(file, 10 + (long)bodySize, SEEK_SET);

        unsigned char sound[4];
        if (fread(sound, 1, sizeof(sound), file) == sizeof(sound))
          hasSound = sound[0] == 0xFF && sound[1] == 0xFB;
      }
      fclose(file);
    }
    Check(hasSound, "the sound of the song is still there after the names are written");

    unlink(path);
  }

  /* the letters of the tags are in the way that is wanted */
  {
    const char *path = "/tmp/winamp-tag-test-utf8.mp3";
    const char *name = "Bj\xc3\xb6rk";       /* the name in UTF-8 */
    const char *latin = "Bj\xf6rk";            /* the name in latin */
    const unsigned char wide[] = {0xFF, 0xFE, 'B', 0x00, 'j', 0x00,
                                  0xf6, 0x00, 'r', 0x00, 'k', 0x00};
    const unsigned char wideBig[] = {0x00, 'B', 0x00, 'j', 0x00, 0xf6,
                                     0x00, 'r', 0x00, 'k'};

    /* a file with the name of the song in the latin alphabet of one byte */
    {
      FILE *file = fopen(path, "wb");
      unsigned char body[256];
      size_t at = WriteFrameWithEncoding(body, "TIT2", 0,
                                          (const unsigned char *)latin,
                                          strlen(latin));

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

      unsigned char sound[404];
      memset(sound, 0, sizeof(sound));
      sound[0] = 0xFF;
      sound[1] = 0xFB;
      fwrite(sound, 1, sizeof(sound), file);
      fclose(file);
    }

    SongTag tag;
    Check(TagRead(L"/tmp/winamp-tag-test-utf8.mp3", &tag),
          "the name of a song in the latin alphabet is read out of the file of it");
    Check(tag.title == name,
          "the name of a song in the latin alphabet is in UTF-8");

    /* a file with the name of the song in the wide form with a mark */
    {
      FILE *file = fopen(path, "wb");
      unsigned char body[256];
      size_t at = WriteFrameWithEncoding(body, "TIT2", 1, wide, sizeof(wide));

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

      unsigned char sound[404];
      memset(sound, 0, sizeof(sound));
      sound[0] = 0xFF;
      sound[1] = 0xFB;
      fwrite(sound, 1, sizeof(sound), file);
      fclose(file);
    }

    Check(TagRead(L"/tmp/winamp-tag-test-utf8.mp3", &tag),
          "the name of a song in the wide form is read out of the file of it");
    Check(tag.title == name,
          "the name of a song in the wide form with a mark is in UTF-8");

    /* a file with the name of the song in the wide form without a mark */
    {
      FILE *file = fopen(path, "wb");
      unsigned char body[256];
      size_t at = WriteFrameWithEncoding(body, "TIT2", 2, wideBig, sizeof(wideBig));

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

      unsigned char sound[404];
      memset(sound, 0, sizeof(sound));
      sound[0] = 0xFF;
      sound[1] = 0xFB;
      fwrite(sound, 1, sizeof(sound), file);
      fclose(file);
    }

    Check(TagRead(L"/tmp/winamp-tag-test-utf8.mp3", &tag),
          "the name of a song in the wide form without a mark is read out of the file of it");
    Check(tag.title == name,
          "the name of a song in the wide form without a mark is in UTF-8");

    /* a file with the name of the song in UTF-8 */
    {
      FILE *file = fopen(path, "wb");
      unsigned char body[256];
      size_t at = WriteFrameWithEncoding(body, "TIT2", 3,
                                          (const unsigned char *)name,
                                          strlen(name));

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

      unsigned char sound[404];
      memset(sound, 0, sizeof(sound));
      sound[0] = 0xFF;
      sound[1] = 0xFB;
      fwrite(sound, 1, sizeof(sound), file);
      fclose(file);
    }

    Check(TagRead(L"/tmp/winamp-tag-test-utf8.mp3", &tag),
          "the name of a song in UTF-8 is read out of the file of it");
    Check(tag.title == name,
          "the name of a song in UTF-8 is in UTF-8");

    /* the names of a song are written out and read back */
    {
      SongTag written;
      written.title = name;
      written.artist = name;

      Check(TagWrite(L"/tmp/winamp-tag-test-utf8.mp3", &written),
            "the names of a song in UTF-8 are written into the file of it");

      SongTag again;
      TagRead(L"/tmp/winamp-tag-test-utf8.mp3", &again);
      Check(again.title == name,
            "the name of a song in UTF-8 is the same after it is written and read");
      Check(again.artist == name,
            "the one who made a song in UTF-8 is the same after it is written and read");
    }

    unlink(path);
  }

  /* the tags of the first version of the format are in the latin alphabet */
  {
    const char *path = "/tmp/winamp-tag-test-old-utf8.mp3";

    FILE *file = fopen(path, "wb");
    if (file)
    {
      unsigned char sound[404];
      memset(sound, 0, sizeof(sound));
      sound[0] = 0xFF;
      sound[1] = 0xFB;
      fwrite(sound, 1, sizeof(sound), file);

      unsigned char block[128];
      memset(block, 0, sizeof(block));
      block[0] = 'T';
      block[1] = 'A';
      block[2] = 'G';

      strncpy((char *)block + 3, "Bj\xf6rk", 30);
      block[127] = 17;

      fwrite(block, 1, sizeof(block), file);
      fclose(file);
    }

    SongTag tag;
    Check(TagRead(L"/tmp/winamp-tag-test-old-utf8.mp3", &tag),
          "the name of a song in the latin alphabet is read out of the tags of the first version");
    Check(tag.title == "Bj\xc3\xb6rk",
          "the name of a song in the latin alphabet of the first version is in UTF-8");

    unlink(path);
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
