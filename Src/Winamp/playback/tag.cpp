/*
  The names of the songs.

  The names of a song come out of the file of it, the same way the client
  of windows reads them: the name of the song, the one who made it, the
  album it is in, the year it came out and the rate that is given to it
  are read out of the tags of the file.

  The tags of the second version of the format of the tags are read, and
  the ones of the first version as well.  The first version of the tags
  is at the end of the file, and it has the name of the song, the one who
  made it, the album, the year and the kind of the song in it.
*/

#include "tag.h"

#include "flac_tag.h"
#include "ogg_tag.h"

#include "../text.h"

#include <stdio.h>
#include <string.h>
#include <math.h>

#include <stdlib.h>
#include <vector>

#include <unistd.h>

/*
  The number of a tag is written as it is.
*/
static std::string NumberOfTag(int number)
{
  char text[16];
  snprintf(text, sizeof(text), "%d", number);

  return std::string(text);
}

/*
  The value of the name of a tag, the same way the client of windows
  writes it in the place of the word of the format.
*/
static std::string ValueOfTag(const SongTag &tag, const std::string &file,
                              const char *word)
{
  if (!strcmp(word, "title"))
    return tag.title;
  if (!strcmp(word, "artist"))
    return tag.artist;
  if (!strcmp(word, "album"))
    return tag.album;
  if (!strcmp(word, "albumartist"))
    return tag.albumArtist;
  if (!strcmp(word, "year"))
    return tag.year;
  if (!strcmp(word, "genre"))
    return tag.genre;
  if (!strcmp(word, "comment"))
    return tag.comment;
  if (!strcmp(word, "composer"))
    return tag.composer;
  if (!strcmp(word, "publisher"))
    return tag.publisher;
  if (!strcmp(word, "filename"))
    return file;
  if (!strcmp(word, "track"))
    return tag.track > 0 ? NumberOfTag(tag.track) : std::string();
  if (!strcmp(word, "disc"))
    return tag.disc > 0 ? NumberOfTag(tag.disc) : std::string();
  if (!strcmp(word, "bpm"))
    return tag.bpm > 0 ? NumberOfTag(tag.bpm) : std::string();
  if (!strcmp(word, "rating"))
    return tag.rating >= 0 ? NumberOfTag(tag.rating) : std::string();

  return std::string();
}

/*
  The kind of the file, in small letters.  The name of the file is what
  tells the ogg from the other files, the same way the client of windows
  tells them apart.
*/
static std::string KindOfFile(const std::string &path)
{
  size_t dot = path.find_last_of('.');
  if (dot == std::string::npos)
    return std::string();

  std::string kind;
  for (size_t at = dot + 1; at < path.size(); at++)
  {
    char letter = path[at];
    if (letter >= 'A' && letter <= 'Z')
      letter = (char)(letter - 'A' + 'a');

    kind += letter;
  }

  return kind;
}

/* the file is a song of the ogg */
static bool IsOggFile(const std::string &path)
{
  std::string kind = KindOfFile(path);
  return kind == "ogg" || kind == "oga";
}

/* the file is a song of the flac */
static bool IsFlacFile(const std::string &path)
{
  std::string kind = KindOfFile(path);
  return kind == "flac" || kind == "fla";
}

/* the names of the frames of the second version of the tags */
#define FRAME_TITLE   "TIT2"
#define FRAME_ARTIST  "TPE1"
#define FRAME_ALBUM   "TALB"
#define FRAME_YEAR    "TYER"
#define FRAME_YEAR2   "TDRC"
#define FRAME_GENRE   "TCON"
#define FRAME_POPM    "POPM"
#define FRAME_PICTURE "APIC"
#define FRAME_TRACK   "TRCK"
#define FRAME_DISC    "TPOS"
#define FRAME_BPM     "TBPM"
#define FRAME_COMPOSER     "TCOM"
#define FRAME_ALBUM_ARTIST "TPE2"
#define FRAME_PUBLISHER    "TPUB"
#define FRAME_COMMENT      "COMM"

/*
  The number of a song is in a frame with the number of it and the
  number of the things it is among in it, so only the first number of
  the frame is the number of the song.
*/
static int NumberOfFrame(const std::string &text)
{
  int number = 0;

  for (size_t at = 0; at < text.size(); at++)
  {
    char letter = text[at];

    if (letter < '0' || letter > '9')
      break;

    number = number * 10 + (letter - '0');
  }

  return number;
}

/* the kinds of the songs */
static const char *kGenres[] = {
  "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge",
  "Hip-Hop", "Jazz", "Metal", "New Age", "Oldies", "Other", "Pop", "R&B",
  "Rap", "Reggae", "Rock", "Techno", "Industrial", "Alternative", "Ska",
  "Death Metal", "Pranks", "Soundtrack", "Euro-Techno", "Ambient",
  "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance", "Classical",
  "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
  "Alt. Rock", "Bass", "Soul", "Punk", "Space", "Meditative",
  "Instrumental Pop", "Instrumental Rock", "Ethnic", "Gothic", "Darkwave",
  "Techno-Industrial", "Electronic", "Pop-Folk", "Eurodance", "Dream",
  "Southern Rock", "Comedy", "Cult", "Gangsta Rap", "Top 40",
  "Christian Rap", "Pop/Funk", "Jungle", "Native American", "Cabaret",
  "New Wave", "Psychedelic", "Rave", "Showtunes", "Trailer", "Lo-Fi",
  "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical",
  "Rock & Roll", "Hard Rock"
};

/*
  The frame of the words of the user has the name of the words before the
  words themselves.  The name of them and the words that follow it are
  given back.
*/
static std::string TextFromTag(const unsigned char *bytes, size_t length, int encoding);

static void WordsOfUserFrame(const unsigned char *frame, size_t size,
                             std::string *what, std::string *words)
{
  if (size < 2)
    return;

  int encoding = frame[0];

  if (encoding == 1 || encoding == 2)
  {
    /* the letters of the name of the words are in the wide form */
    size_t at = 1;

    while (at + 1 < size && !(frame[at] == 0 && frame[at + 1] == 0))
      at += 2;

    if (at + 1 >= size)
      return;

    size_t length = at - 1;
    if (length & 1)
      length--;

    *what = TextFromTag(frame + 1, length, encoding);
    *words = TextFromTag(frame + at + 2, size - at - 2, encoding);
    return;
  }

  size_t at = 1;

  while (at < size && frame[at])
    at++;

  if (at >= size)
    return;

  *what = TextFromTag(frame + 1, at - 1, encoding);
  *words = TextFromTag(frame + at + 1, size - at - 1, encoding);
}

/*
  The letters of a text of a tag are turned into the bytes of UTF-8, for
  the names of the songs are kept in that form.  The tags of the files
  have their letters in one of four ways, and they are all made into the
  same one here.
*/
static std::string TextFromTag(const unsigned char *bytes, size_t length, int encoding)
{
  std::string text;

  if (encoding == 0)
  {
    /*
      The letters are in the latin alphabet of one byte.  Every one of
      them is the letter of the same number of the unicode, and they are
      put into the bytes of UTF-8.
    */
    for (size_t i = 0; i < length && bytes[i]; i++)
      AddUtf8Letter(&text, bytes[i]);

    return text;
  }

  if (encoding == 3)
  {
    /* the letters are already in UTF-8 */
    for (size_t i = 0; i < length && bytes[i]; i++)
      text += (char)bytes[i];

    return text;
  }

  /* the letters are in the wide form, with or without the mark of the
     way of them at the front */
  size_t at = 0;

  /* the wide form without a mark is in the big way of the letters */
  bool bigEndian = encoding == 2;

  if (encoding == 1 && length >= 2)
  {
    if (bytes[0] == 0xFF && bytes[1] == 0xFE)
    {
      bigEndian = false;
      at = 2;
    }
    else if (bytes[0] == 0xFE && bytes[1] == 0xFF)
    {
      bigEndian = true;
      at = 2;
    }
  }

  for (; at + 1 < length; at += 2)
  {
    unsigned int letter;

    if (bigEndian)
      letter = ((unsigned int)bytes[at] << 8) | bytes[at + 1];
    else
      letter = ((unsigned int)bytes[at + 1] << 8) | bytes[at];

    /* the letters that are not there are left out */
    if (!letter)
      continue;

    /* the letters that are out of the unicode are turned into a question
       mark */
    if (letter > 0x10FFFF || (letter >= 0xD800 && letter <= 0xDFFF))
    {
      text += '?';
      continue;
    }

    AddUtf8Letter(&text, letter);
  }

  return text;
}

/*
  The size of a frame of the second version of the tags is written in a
  way of its own, where every byte has seven bits of the size in it.
*/
static size_t SyncSafe(const unsigned char *bytes)
{
  return ((size_t)bytes[0] << 21) | ((size_t)bytes[1] << 14) |
         ((size_t)bytes[2] << 7) | (size_t)bytes[3];
}

/*
  The kind of a song is looked for in the names of the kinds, the same
  way the client of windows looks for it.
*/
static std::string GenreOf(int number)
{
  if (number >= 0 && number < (int)(sizeof(kGenres) / sizeof(kGenres[0])))
    return kGenres[number];

  return "";
}

/*
  The picture of the album of the song is taken out of the frame of it.
  The frame has the way of the letters of the text of it, the kind of the
  picture and the text of it before the picture itself.
*/
static bool PictureOfFrame(const unsigned char *frame, size_t size, int *pictureKind,
                           std::string *data, std::string *mime)
{
  if (size < 4)
    return false;

  int encoding = frame[0];
  size_t at = 1;

  /* the kind of the picture */
  std::string type;
  while (at < size && frame[at])
  {
    type += (char)frame[at];
    at++;
  }

  if (at >= size)
    return false;

  at++;

  /* the kind of the picture itself */
  if (at >= size)
    return false;

  *pictureKind = frame[at];
  at++;

  /* the text of the picture */
  if (encoding == 1 || encoding == 2)
  {
    while (at + 1 < size && !(frame[at] == 0 && frame[at + 1] == 0))
      at += 2;

    at += 2;
  }
  else
  {
    while (at < size && frame[at])
      at++;

    at++;
  }

  if (at >= size)
    return false;

  data->assign((const char *)frame + at, size - at);
  *mime = type;

  return true;
}

/*
  The tags of the second version of the format are read out of the file.
*/
static bool ReadVersion2(FILE *file, SongTag *tag, std::string *picture, std::string *kind)
{
  unsigned char header[10];

  /* the picture of the album that is not the one of the front */
  std::string front;
  std::string frontKind;

  if (fseek(file, 0, SEEK_SET) != 0)
    return false;

  if (fread(header, 1, sizeof(header), file) != sizeof(header))
    return false;

  if (header[0] != 'I' || header[1] != 'D' || header[2] != '3')
    return false;

  int version = header[3];

  /* the size of the tags is written in a way of its own */
  size_t size = SyncSafe(header + 6);

  /* the tags are not longer than the file */
  long fileSize = 0;
  fseek(file, 0, SEEK_END);
  fileSize = ftell(file);
  if (fileSize <= 0)
    return false;

  if ((long)size > fileSize)
    return false;

  /* the tags come after the head of them */
  if (fseek(file, 10, SEEK_SET) != 0)
    return false;

  unsigned char *body = (unsigned char *)malloc(size ? size : 1);
  if (!body)
    return false;

  if (fread(body, 1, size, file) != size)
  {
    free(body);
    return false;
  }

  size_t at = 0;

  /* the frame of the picture of the song */
  if (header[5] & 0x80)
  {
    /* the frame of the picture is not looked for, for the tag of the
       picture of the song is not needed */
  }

  while (at + 10 <= size)
  {
    char name[5];
    memcpy(name, body + at, 4);
    name[4] = 0;

    /* the end of the tags */
    if (!name[0])
      break;

    size_t frameSize = 0;
    size_t headerSize = 10;

    if (version == 2)
    {
      /* the frames of the first version of the second format have
         three letters and a size of three bytes */
      headerSize = 6;
      frameSize = ((size_t)body[at + 4] << 16) | ((size_t)body[at + 5] << 8) | body[at + 6];
    }
    else
    {
      frameSize = ((size_t)body[at + 4] << 24) | ((size_t)body[at + 5] << 16) |
                  ((size_t)body[at + 6] << 8) | body[at + 7];

      /* the size of the fourth version of the format is written in a way
         of its own */
      if (version >= 4)
        frameSize = SyncSafe(body + at + 4);
    }

    at += headerSize;

    if (frameSize == 0 || at + frameSize > size)
      break;

    const unsigned char *frame = body + at;

    if (version == 2)
    {
      /* the frames of the first version of the second format have other
         names */
      if (!strcmp(name, "TT2")) strcpy(name, FRAME_TITLE);
      else if (!strcmp(name, "TP1")) strcpy(name, FRAME_ARTIST);
      else if (!strcmp(name, "TAL")) strcpy(name, FRAME_ALBUM);
      else if (!strcmp(name, "TYE")) strcpy(name, FRAME_YEAR);
      else if (!strcmp(name, "TCO")) strcpy(name, FRAME_GENRE);
      else if (!strcmp(name, "PIC")) strcpy(name, FRAME_PICTURE);
    }

    if (!strcmp(name, FRAME_TITLE) && frameSize > 1)
      tag->title = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    else if (!strcmp(name, FRAME_ARTIST) && frameSize > 1)
      tag->artist = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    else if (!strcmp(name, FRAME_ALBUM) && frameSize > 1)
      tag->album = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    else if ((!strcmp(name, FRAME_YEAR) || !strcmp(name, FRAME_YEAR2)) && frameSize > 1)
    {
      if (tag->year.empty())
        tag->year = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    }
    else if (!strcmp(name, FRAME_GENRE) && frameSize > 1)
    {
      std::string genre = TextFromTag(frame + 1, frameSize - 1, frame[0]);

      /* the kind of the song can be a number */
      if (!genre.empty() && genre[0] >= '0' && genre[0] <= '9')
      {
        int number = (int)strtol(genre.c_str(), nullptr, 10);
        std::string named = GenreOf(number);
        if (!named.empty())
          genre = named;
      }

      if (tag->genre.empty())
        tag->genre = genre;
    }
    else if (!strcmp(name, FRAME_POPM) && frameSize > 2)
    {
      /* the rate of the song is in the second byte of the frame */
      int rating = frame[1];

      /* the rates that are out of the way are turned into the ones that
         are in it */
      if (rating > 5)
        rating = (int)lround((double)rating / 255.0 * 5.0);

      tag->rating = rating;
    }
    else if (!strcmp(name, FRAME_TRACK) && frameSize > 1)
    {
      if (!tag->track)
        tag->track = NumberOfFrame(TextFromTag(frame + 1, frameSize - 1, frame[0]));
    }
    else if (!strcmp(name, FRAME_DISC) && frameSize > 1)
    {
      if (!tag->disc)
        tag->disc = NumberOfFrame(TextFromTag(frame + 1, frameSize - 1, frame[0]));
    }
    else if (!strcmp(name, FRAME_BPM) && frameSize > 1)
    {
      if (!tag->bpm)
        tag->bpm = NumberOfFrame(TextFromTag(frame + 1, frameSize - 1, frame[0]));
    }
    else if (!strcmp(name, FRAME_COMPOSER) && frameSize > 1)
    {
      if (tag->composer.empty())
        tag->composer = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    }
    else if (!strcmp(name, FRAME_ALBUM_ARTIST) && frameSize > 1)
    {
      if (tag->albumArtist.empty())
        tag->albumArtist = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    }
    else if (!strcmp(name, FRAME_PUBLISHER) && frameSize > 1)
    {
      if (tag->publisher.empty())
        tag->publisher = TextFromTag(frame + 1, frameSize - 1, frame[0]);
    }
    else if (!strcmp(name, FRAME_COMMENT) && frameSize > 4)
    {
      /* the frame of the remark has the way of the letters of it and the
         language of it in it before the text */
      if (tag->comment.empty())
        tag->comment = TextFromTag(frame + 4, frameSize - 4, frame[0]);
    }
    else if (!strcmp(name, "TXXX") && frameSize > 1)
    {
      /* the frame of the words of the user has the name of the words
         before the words themselves */
      std::string what;
      std::string words;

      WordsOfUserFrame(frame, frameSize, &what, &words);

      /* the gain of the song and of the album of it are in the words */
      if (what == "REPLAYGAIN_TRACK_GAIN" && tag->replayGainTrack.empty())
        tag->replayGainTrack = words;
      else if (what == "REPLAYGAIN_ALBUM_GAIN" && tag->replayGainAlbum.empty())
        tag->replayGainAlbum = words;
    }
    else if (!strcmp(name, FRAME_PICTURE))
    {
      tag->hasPicture = true;

      /* the picture of the front of the album is the one that is wanted */
      if (picture && kind && picture->empty())
      {
        std::string data;
        std::string mime;
        int pictureKind = 0;

        if (PictureOfFrame(frame, frameSize, &pictureKind, &data, &mime))
        {
          if (pictureKind == 3)
          {
            picture->assign(data);
            kind->assign(mime);
          }
          else if (front.empty())
          {
            front = data;
            frontKind = mime;
          }
        }
      }
    }

    at += frameSize;
  }

  /* the picture of the front of the album is not there, so the picture
     that is there will do */
  if (picture && kind && picture->empty() && !front.empty())
  {
    picture->assign(front);
    kind->assign(frontKind);
  }

  free(body);

  return true;
}

/*
  The tags of the first version of the format are at the end of the
  file, and they have the name of the song, the one who made it, the
  album, the year, a remark and the kind of the song in them.
*/
static bool ReadVersion1(FILE *file, SongTag *tag)
{
  if (fseek(file, -128, SEEK_END) != 0)
    return false;

  unsigned char block[128];
  if (fread(block, 1, sizeof(block), file) != sizeof(block))
    return false;

  if (block[0] != 'T' || block[1] != 'A' || block[2] != 'G')
    return false;

  char text[32];

  /*
    The letters of the tags of the first version are in the latin
    alphabet of one byte, and they are put into the bytes of UTF-8, for
    the names of the songs are kept in that form.
  */
  memcpy(text, block + 3, 30);
  text[30] = 0;
  if (tag->title.empty())
    tag->title = Utf8FromLatin1(text, 30);

  memcpy(text, block + 33, 30);
  text[30] = 0;
  if (tag->artist.empty())
    tag->artist = Utf8FromLatin1(text, 30);

  memcpy(text, block + 63, 30);
  text[30] = 0;
  if (tag->album.empty())
    tag->album = Utf8FromLatin1(text, 30);

  memcpy(text, block + 93, 4);
  text[4] = 0;
  if (tag->year.empty())
    tag->year = Utf8FromLatin1(text, 4);

  /* the remark has the rate of the song in it, when the file was made
     with a program that writes it there */
  int genre = block[127];
  if (tag->genre.empty())
    tag->genre = GenreOf(genre);

  return true;
}

/*
  The names of a song are read out of the file of it.
*/
bool TagRead(const wchar_t *file, SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  /* the file is opened with the bytes of the system */
  std::string path = Utf8FromWide(file);

  /*
    The names of a song of the ogg are in the comments of the file of it,
    not in the tags of the format of the tags, so the ogg is read with
    the library of the vorbis.
  */
  if (IsOggFile(path))
    return OggTagRead(file, tag);

  /*
    The names of a song of the flac are in the comments of the file of it
    as well, so the flac is read with the library of the flac.
  */
  if (IsFlacFile(path))
    return FlacTagRead(file, tag);

  FILE *handle = fopen(path.c_str(), "rb");
  if (!handle)
    return false;

  bool found = false;

  if (ReadVersion2(handle, tag, NULL, NULL))
    found = true;

  if (ReadVersion1(handle, tag))
    found = true;

  fclose(handle);

  return found;
}

/*
  The frame of a text of a tag is made.  It has the name of the frame,
  the size of it, the marks of it and the text in it.
*/
static std::vector<unsigned char> MakeTextFrame(const char *name, const std::string &text)
{
  std::vector<unsigned char> frame;

  size_t length = text.size();

  /* the text has the way of its letters and the mark of its end in it */
  size_t size = length + 2;

  frame.resize(10 + size);

  memcpy(&frame[0], name, 4);

  frame[4] = (unsigned char)((size >> 24) & 0xFF);
  frame[5] = (unsigned char)((size >> 16) & 0xFF);
  frame[6] = (unsigned char)((size >> 8) & 0xFF);
  frame[7] = (unsigned char)(size & 0xFF);

  frame[8] = 0;
  frame[9] = 0;

  /* the way of the letters of the text: they are in UTF-8 */
  frame[10] = 3;

  if (length)
    memcpy(&frame[11], text.data(), length);

  frame[11 + length] = 0;

  return frame;
}

/*
  The frame of a remark is made.  It has the way of the letters of it and
  the language of it in it before the text.
*/
static std::vector<unsigned char> MakeCommentFrame(const char *name, const std::string &text)
{
  std::vector<unsigned char> frame;

  size_t length = text.size();

  /* the way of the letters, the language and the mark of the end of it */
  size_t size = length + 5;

  frame.resize(10 + size);

  memcpy(&frame[0], name, 4);

  frame[4] = (unsigned char)((size >> 24) & 0xFF);
  frame[5] = (unsigned char)((size >> 16) & 0xFF);
  frame[6] = (unsigned char)((size >> 8) & 0xFF);
  frame[7] = (unsigned char)(size & 0xFF);

  frame[8] = 0;
  frame[9] = 0;

  /* the way of the letters of the text: they are in UTF-8 */
  frame[10] = 3;

  /* the language of the text */
  frame[11] = 'e';
  frame[12] = 'n';
  frame[13] = 'g';

  if (length)
    memcpy(&frame[14], text.data(), length);

  frame[14 + length] = 0;

  return frame;
}

/*
  The tags of the second version of the format are read out of the file,
  and the frames that are in them are put into a list, the ones that are
  named in the list of the names of them are left out.
*/
static bool ReadFrames(FILE *handle, std::vector<unsigned char> &out,
                       const char *const *leaveOut, int leaveOutCount)
{
  unsigned char header[10];
  if (fread(header, 1, sizeof(header), handle) != sizeof(header))
    return false;

  if (header[0] != 'I' || header[1] != 'D' || header[2] != '3')
    return false;

  size_t bodySize = SyncSafe(header + 6);

  long fileSize = 0;
  fseek(handle, 0, SEEK_END);
  fileSize = ftell(handle);
  if (fileSize <= 0 || (long)bodySize > fileSize)
    return false;

  if (fseek(handle, 10, SEEK_SET) != 0)
    return false;

  unsigned char *body = (unsigned char *)malloc(bodySize ? bodySize : 1);
  if (!body)
    return false;

  if (fread(body, 1, bodySize, handle) != bodySize)
  {
    free(body);
    return false;
  }

  size_t at = 0;

  while (at + 10 <= bodySize)
  {
    char name[5];
    memcpy(name, body + at, 4);
    name[4] = 0;

    if (!name[0])
      break;

    size_t frameSize = ((size_t)body[at + 4] << 24) | ((size_t)body[at + 5] << 16) |
                       ((size_t)body[at + 6] << 8) | body[at + 7];

    if (frameSize == 0 || at + 10 + frameSize > bodySize)
      break;

    /* the frames that are written over are left out */
    bool keep = true;
    for (int i = 0; i < leaveOutCount; i++)
    {
      if (!strcmp(name, leaveOut[i]))
        keep = false;
    }

    if (keep)
      out.insert(out.end(), body + at, body + at + 10 + frameSize);

    at += 10 + frameSize;
  }

  free(body);

  return true;
}

/*
  The tags of the second version of the format are written into the
  file, and the sound of the song moves, for the tags are of another
  size than they were.
*/
static bool WriteFrames(const wchar_t *file, const std::vector<unsigned char> &out)
{
  if (!file || !file[0])
    return false;

  std::string path = Utf8FromWide(file);

  FILE *handle = fopen(path.c_str(), "rb+");
  if (!handle)
    return false;

  bool written = false;

  unsigned char header[10];
  if (fread(header, 1, sizeof(header), handle) == sizeof(header) &&
      header[0] == 'I' && header[1] == 'D' && header[2] == '3')
  {
    size_t bodySize = SyncSafe(header + 6);

    long fileSize = 0;
    fseek(handle, 0, SEEK_END);
    fileSize = ftell(handle);

    if (fileSize > 0 && (long)bodySize <= fileSize)
    {
      /* the size of the tags is written in a way of its own */
      unsigned char newHeader[10];
      memcpy(newHeader, header, sizeof(newHeader));
      newHeader[6] = (unsigned char)((out.size() >> 21) & 0x7F);
      newHeader[7] = (unsigned char)((out.size() >> 14) & 0x7F);
      newHeader[8] = (unsigned char)((out.size() >> 7) & 0x7F);
      newHeader[9] = (unsigned char)(out.size() & 0x7F);

      /* the sound of the song moves, for the tags are of another size */
      long soundStart = 10 + (long)bodySize;
      long newSoundStart = 10 + (long)out.size();
      long soundLength = fileSize - soundStart;

      bool moved = true;

      if (soundLength > 0 && newSoundStart != soundStart)
      {
        const size_t chunk = 64 * 1024;
        std::vector<unsigned char> buffer(chunk);

        if (newSoundStart > soundStart)
        {
          /* the sound moves to the back, so it is copied from its end */
          long at = soundLength;
          while (at > 0)
          {
            size_t take = (size_t)((at < (long)chunk) ? at : (long)chunk);
            at -= (long)take;

            if (fseek(handle, soundStart + at, SEEK_SET) != 0)
            {
              moved = false;
              break;
            }
            if (fread(&buffer[0], 1, take, handle) != take)
            {
              moved = false;
              break;
            }

            if (fseek(handle, newSoundStart + at, SEEK_SET) != 0)
            {
              moved = false;
              break;
            }
            if (fwrite(&buffer[0], 1, take, handle) != take)
            {
              moved = false;
              break;
            }
          }
        }
        else
        {
          /* the sound moves to the front, so it is copied from its
             beginning */
          long at = 0;
          while (at < soundLength)
          {
            size_t take = (size_t)((soundLength - at < (long)chunk) ?
                                    (soundLength - at) : (long)chunk);

            if (fseek(handle, soundStart + at, SEEK_SET) != 0)
            {
              moved = false;
              break;
            }
            if (fread(&buffer[0], 1, take, handle) != take)
            {
              moved = false;
              break;
            }

            if (fseek(handle, newSoundStart + at, SEEK_SET) != 0)
            {
              moved = false;
              break;
            }
            if (fwrite(&buffer[0], 1, take, handle) != take)
            {
              moved = false;
              break;
            }

            at += (long)take;
          }
        }
      }

      if (moved && fseek(handle, 0, SEEK_SET) == 0 &&
          fwrite(newHeader, 1, sizeof(newHeader), handle) == sizeof(newHeader))
      {
        if (out.empty() ||
            fwrite(&out[0], 1, out.size(), handle) == out.size())
        {
          /* the file is cut down to its new size */
          fflush(handle);
          ftruncate(fileno(handle), (off_t)newSoundStart + (off_t)soundLength);

          written = true;
        }
      }
    }
  }

  fclose(handle);

  return written;
}

/*
  The picture of the album of the song is read out of the file of it, the
  same way the client of windows reads it out of the file of the song.
*/
bool TagReadPicture(const wchar_t *file, std::string *data, std::string *kind)
{
  if (!file || !file[0] || !data || !kind)
    return false;

  std::string path = Utf8FromWide(file);

  /*
    The picture of a song of the ogg is in the comments of the file of it,
    so the ogg is read with the library of the vorbis.
  */
  if (IsOggFile(path))
    return OggPictureRead(file, data, kind);

  /*
    The picture of a song of the flac is in the blocks of the metadata of
    it, so the flac is read with the library of the flac.
  */
  if (IsFlacFile(path))
    return FlacPictureRead(file, data, kind);

  FILE *handle = fopen(path.c_str(), "rb");
  if (!handle)
    return false;

  SongTag tag;
  bool have = ReadVersion2(handle, &tag, data, kind);

  fclose(handle);

  return have && !data->empty();
}

/*
  The rate that is given to a song is written into the file of it, the
  same way the client of windows writes it.  The rate is written into the
  tags of the second version of the format, and when the file has none,
  the tags of the first version are made for it.
*/
bool TagWriteRating(const wchar_t *file, int rating)
{
  if (!file || !file[0])
    return false;

  if (rating < 0)
    rating = 0;
  if (rating > 5)
    rating = 5;

  std::string path = Utf8FromWide(file);

  /*
    The rate of a song of the ogg is in the comments of the file of it,
    so it is written there with the library of the vorbis.
  */
  if (IsOggFile(path))
    return OggTagWriteRating(file, rating);

  /*
    The rate of a song of the flac is in the comments of the file of it
    as well, so it is written there with the library of the flac.
  */
  if (IsFlacFile(path))
    return FlacTagWriteRating(file, rating);

  FILE *handle = fopen(path.c_str(), "rb+");
  if (!handle)
    return false;

  /*
    The frame of the rate is made.  It has the name of the frame, the
    size of it, the marks of it, the address of the one who wrote it,
    the rate of the song and the number of the times it was played.
  */
  std::vector<unsigned char> frame(16, 0);

  memcpy(&frame[0], FRAME_POPM, 4);

  size_t size = 6;
  frame[4] = (unsigned char)((size >> 24) & 0xFF);
  frame[5] = (unsigned char)((size >> 16) & 0xFF);
  frame[6] = (unsigned char)((size >> 8) & 0xFF);
  frame[7] = (unsigned char)(size & 0xFF);

  frame[10] = 0;                      /* the one who wrote the frame */
  frame[11] = (unsigned char)rating;  /* the rate of the song */
  frame[12] = 0;                      /* the number of the times it was played */

  /* the frames of the tags that are in the file are read */
  std::vector<unsigned char> out;
  const char *leaveOut[] = {FRAME_POPM};
  bool haveTags = ReadFrames(handle, out, leaveOut, 1);

  fclose(handle);

  if (!haveTags)
    return false;

  /* the frame of the rate is put at the end of the tags */
  out.insert(out.end(), frame.begin(), frame.end());

  return WriteFrames(file, out);
}

/*
  The names of a song are written into the file of it, the same way the
  client of windows writes them.  The names that are not in the file are
  written into it, and the ones that are in it are written over.
*/
bool TagWrite(const wchar_t *file, const SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  std::string path = Utf8FromWide(file);

  /*
    The names of a song of the ogg are in the comments of the file of it,
    not in the tags of the format of the tags, so the ogg is written with
    the library of the vorbis.
  */
  if (IsOggFile(path))
    return OggTagWrite(file, tag);

  /*
    The names of a song of the flac are in the comments of the file of it
    as well, so the flac is written with the library of the flac.
  */
  if (IsFlacFile(path))
    return FlacTagWrite(file, tag);

  FILE *handle = fopen(path.c_str(), "rb+");
  if (!handle)
    return false;

  /* the frames of the tags that are in the file are read */
  std::vector<unsigned char> out;
  const char *leaveOut[] = {FRAME_TITLE, FRAME_ARTIST, FRAME_ALBUM, FRAME_YEAR,
                            FRAME_YEAR2, FRAME_GENRE, FRAME_TRACK, FRAME_DISC,
                            FRAME_BPM, FRAME_COMPOSER, FRAME_ALBUM_ARTIST,
                            FRAME_PUBLISHER, FRAME_COMMENT};
  bool haveTags = ReadFrames(handle, out, leaveOut, 13);

  fclose(handle);

  if (!haveTags)
    return false;

  /* the names of the song are written into the tags */
  if (!tag->title.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_TITLE, tag->title);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->artist.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_ARTIST, tag->artist);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->album.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_ALBUM, tag->album);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->year.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_YEAR, tag->year);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->genre.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_GENRE, tag->genre);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->albumArtist.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_ALBUM_ARTIST, tag->albumArtist);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->composer.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_COMPOSER, tag->composer);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->publisher.empty())
  {
    std::vector<unsigned char> frame = MakeTextFrame(FRAME_PUBLISHER, tag->publisher);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (!tag->comment.empty())
  {
    std::vector<unsigned char> frame = MakeCommentFrame(FRAME_COMMENT, tag->comment);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  /* the numbers of the song are written as they are */
  if (tag->track > 0)
  {
    char text[16];
    snprintf(text, sizeof(text), "%d", tag->track);

    std::vector<unsigned char> frame = MakeTextFrame(FRAME_TRACK, text);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (tag->disc > 0)
  {
    char text[16];
    snprintf(text, sizeof(text), "%d", tag->disc);

    std::vector<unsigned char> frame = MakeTextFrame(FRAME_DISC, text);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  if (tag->bpm > 0)
  {
    char text[16];
    snprintf(text, sizeof(text), "%d", tag->bpm);

    std::vector<unsigned char> frame = MakeTextFrame(FRAME_BPM, text);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  return WriteFrames(file, out);
}

/*
  The names of a song are made out of the name of its file, the same way
  the client of windows does it when it tags a song by itself: the number
  of the song in the album of it, the one who made it and the name of it.
  The name of the file is the name of it without the directory of it and
  without the ending of it.
*/
bool NamesFromFileName(const std::string &name, SongTag *tag)
{
  if (!tag)
    return false;

  tag->title.clear();
  tag->artist.clear();
  tag->track = 0;

  std::string rest = name;

  /* the number of the song is in the front of the name of it */
  size_t at = 0;
  while (at < rest.size() && rest[at] >= '0' && rest[at] <= '9')
    at++;

  if (at > 0 && at < rest.size())
  {
    bool mark = false;
    size_t end = at;

    while (end < rest.size() && (rest[end] == ' ' || rest[end] == '.' ||
                                 rest[end] == '-' || rest[end] == '_'))
    {
      if (rest[end] == '-' || rest[end] == '_')
        mark = true;

      end++;
    }

    if (mark && end < rest.size())
    {
      for (size_t digit = 0; digit < at; digit++)
        tag->track = tag->track * 10 + (rest[digit] - '0');

      rest = rest.substr(end);
    }
  }

  /* the one who made the song and the name of it are in the name of the
     file, with a mark between them */
  size_t mark = rest.find(" - ");
  if (mark == std::string::npos)
    mark = rest.find("_-_");

  if (mark != std::string::npos)
  {
    tag->artist = rest.substr(0, mark);
    tag->title = rest.substr(mark + 3);
  }
  else
    tag->title = rest;

  return !tag->title.empty();
}

/*
  The name of a song is made out of the names of it, in the way that the
  format says: the names of the tags are put in the place of the words
  of the format, the same way the client of windows does it.

  The words of the format are the ones of the names of the tags, in
  between the marks of them: "%artist% - %title%" is the name of the one
  who made the song and the name of it.
*/
std::string FormatSongTitle(const SongTag &tag, const std::string &file,
                             const std::string &format)
{
  /* the names of the tags that the format can have in it */
  static const char *words[] = {
    "albumartist", "filename", "comment", "composer", "publisher",
    "artist", "title", "album", "track", "disc", "year", "genre",
    "rating", "bpm"
  };

  std::string out;

  for (size_t at = 0; at < format.size();)
  {
    /* a word of the format that has the name of a tag in it */
    if (format[at] == '%')
    {
      bool found = false;

      for (size_t word = 0; word < sizeof(words) / sizeof(words[0]); word++)
      {
        size_t length = strlen(words[word]);
        if (format.compare(at + 1, length, words[word]) != 0)
          continue;
        if (format[at + 1 + length] != '%')
          continue;

        out += ValueOfTag(tag, file, words[word]);
        at += length + 2;
        found = true;
        break;
      }

      if (found)
        continue;
    }

    out += format[at];
    at++;
  }

  return out;
}

/*
  The frame of the picture is made: the name of the frame, the size of
  it, the way of the letters of the text of it, the kind of the picture,
  the kind of the picture itself, the text of it and the picture itself.
*/
static std::vector<unsigned char> MakePictureFrame(const char *mime,
                                                    const unsigned char *data,
                                                    size_t length)
{
  size_t mimeLength = strlen(mime);

  /* the way of the letters, the kind of the picture, the null, the kind
     of the picture itself, the text of it (nothing), the null and the
     picture itself */
  size_t size = 1 + mimeLength + 1 + 1 + 1 + length;

  std::vector<unsigned char> frame(10 + size, 0);

  memcpy(&frame[0], "APIC", 4);

  frame[4] = (unsigned char)((size >> 24) & 0xFF);
  frame[5] = (unsigned char)((size >> 16) & 0xFF);
  frame[6] = (unsigned char)((size >> 8) & 0xFF);
  frame[7] = (unsigned char)(size & 0xFF);

  /* the way of the letters of the text */
  frame[10] = 0;

  /* the kind of the picture */
  memcpy(&frame[11], mime, mimeLength);

  size_t at = 11 + mimeLength + 1;

  /* the kind of the picture itself: the front of the album */
  frame[at++] = 0;

  /* the text of the picture: nothing */
  frame[at++] = 0;

  memcpy(&frame[at], data, length);

  return frame;
}

/*
  The picture of the album of a song is written into the file of it, the
  same way the client of windows writes it into the file of the song.
  The picture that is in the file is written over.  The data is the
  bytes of the picture and the kind is the kind of it, like
  "image/jpeg".  The picture that is in the file is taken out when the
  data is nothing.
*/
bool TagWritePicture(const wchar_t *file, const char *data, size_t length,
                     const char *kind)
{
  if (!file || !file[0])
    return false;

  std::string path = Utf8FromWide(file);

  /* the picture of a song of the ogg is in the comments of the file of it */
  if (IsOggFile(path))
    return OggPictureWrite(file, data, length, kind);

  /* the picture of a song of the flac is in the blocks of the metadata */
  if (IsFlacFile(path))
    return FlacPictureWrite(file, data, length, kind);

  FILE *handle = fopen(path.c_str(), "rb+");
  if (!handle)
    return false;

  /* the frames of the pictures that are in the file are left out */
  std::vector<unsigned char> out;
  const char *leaveOut[] = {"APIC"};
  bool haveTags = ReadFrames(handle, out, leaveOut, 1);

  fclose(handle);

  if (!haveTags)
    return false;

  /* the new picture is put at the end of the tags */
  if (data && length > 0)
  {
    std::vector<unsigned char> frame = MakePictureFrame(kind ? kind : "image/jpeg",
                                                         (const unsigned char *)data, length);
    out.insert(out.end(), frame.begin(), frame.end());
  }

  return WriteFrames(file, out);
}
