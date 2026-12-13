/*
  The names of the songs of the ogg.

  The names of a song of the ogg are in the comments of the file of it,
  the same way the client of windows reads them out of them with the
  plugin of the vorbis.  The comments are read out of the file with the
  library of the vorbis, and they are written back into it with the
  editor of the comments, the same way the plugin of the client of
  windows does it.
*/

#include "ogg_tag.h"

#include "../text.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#include <string>
#include <vector>

#include <vorbis/codec.h>
#include <vorbis/vorbisfile.h>

/*
  The editor of the comments of the vorbis, the same one the plugin of
  the vorbis of the client of windows uses.  It is in the tree of the
  plugin of the vorbis of the client of windows.
*/
extern "C" {
#include "../../Plugins/Input/in_vorbis/vcedit.h"
}

/* the names of the comments, and the names of the tags they are in */
static const char *kCommentNames[] = {
  "TITLE", "ARTIST", "ALBUM", "DATE", "GENRE", "ALBUMARTIST", "COMPOSER",
  "COMMENT", "ORGANIZATION", NULL
};

static const char *kTagNames[] = {
  "title", "artist", "album", "year", "genre", "albumArtist", "composer",
  "comment", "publisher", NULL
};

/* the names of the comments that hold a number, and the names of the
   tags they are in */
static const char *kNumberCommentNames[] = {
  "TRACKNUMBER", "DISCNUMBER", "BPM", NULL
};

static const char *kNumberTagNames[] = {
  "track", "disc", "bpm", NULL
};

/* the file is read with the bytes of the system */
static std::string PathOf(const wchar_t *file)
{
  return Utf8FromWide(file ? file : L"");
}

/*
  The library of the vorbis reads the file with these calls, the same way
  the plugin of the vorbis of the client of windows reads it.
*/
static int SeekCallback(void *data, ogg_int64_t offset, int whence)
{
  FILE *file = (FILE *)data;
  if (!file)
    return -1;

  if (fseek(file, (long)offset, whence) != 0)
    return -1;

  return 0;
}

static int CloseCallback(void *data)
{
  FILE *file = (FILE *)data;
  if (!file)
    return 0;

  fclose(file);
  return 0;
}

static long TellCallback(void *data)
{
  FILE *file = (FILE *)data;
  if (!file)
    return -1;

  return ftell(file);
}

static const ov_callbacks g_callbacks = {
  (size_t (*)(void *, size_t, size_t, void *))fread,
  (int (*)(void *, ogg_int64_t, int))SeekCallback,
  (int (*)(void *))CloseCallback,
  (long (*)(void *))TellCallback
};

/*
  The name of the tag that goes with the name of the comment.  The names
  of the comments do not tell their letters apart, the same way the
  comments of the vorbis do not: the name of the comment of the name of
  a song can be written in small letters or in capital ones.
*/
static std::string TagName(const std::string &comment)
{
  for (int i = 0; kCommentNames[i]; i++)
  {
    if (strcasecmp(comment.c_str(), kCommentNames[i]) == 0)
      return kTagNames[i];
  }

  for (int i = 0; kNumberCommentNames[i]; i++)
  {
    if (strcasecmp(comment.c_str(), kNumberCommentNames[i]) == 0)
      return kNumberTagNames[i];
  }

  return std::string();
}

/*
  The tag that goes with the name of the tag.
*/
static const std::string *TagOf(const SongTag *tag, const std::string &name)
{
  if (name == "title")
    return &tag->title;
  if (name == "artist")
    return &tag->artist;
  if (name == "album")
    return &tag->album;
  if (name == "year")
    return &tag->year;
  if (name == "genre")
    return &tag->genre;
  if (name == "albumArtist")
    return &tag->albumArtist;
  if (name == "composer")
    return &tag->composer;
  if (name == "comment")
    return &tag->comment;
  if (name == "publisher")
    return &tag->publisher;

  return NULL;
}

/*
  The tag that goes with the name of the tag, which is written into.
*/
static std::string *TagToWrite(SongTag *tag, const std::string &name)
{
  if (name == "title")
    return &tag->title;
  if (name == "artist")
    return &tag->artist;
  if (name == "album")
    return &tag->album;
  if (name == "year")
    return &tag->year;
  if (name == "genre")
    return &tag->genre;
  if (name == "albumArtist")
    return &tag->albumArtist;
  if (name == "composer")
    return &tag->composer;
  if (name == "comment")
    return &tag->comment;
  if (name == "publisher")
    return &tag->publisher;

  return NULL;
}

/*
  The number of the tag that goes with the name of the comment.
*/
static int NumberOfTag(const SongTag *tag, const std::string &name)
{
  if (name == "track")
    return tag->track;
  if (name == "disc")
    return tag->disc;
  if (name == "bpm")
    return tag->bpm;

  return 0;
}

/*
  The number of the tag is put into it.
*/
static void SetNumberOfTag(SongTag *tag, const std::string &name, int number)
{
  if (name == "track")
    tag->track = number;
  else if (name == "disc")
    tag->disc = number;
  else if (name == "bpm")
    tag->bpm = number;
}

/*
  The number in the text of a comment is taken out of it.  The number of
  a song is in the text with the number of the things it is among in it,
  so only the first number of the text is the number of the song.
*/
static int NumberInText(const std::string &text)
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

/*
  The text of the comment is put into the tag of it.
*/
static void CommentToTag(const char *entry, SongTag *tag)
{
  const char *equals = strchr(entry, '=');
  if (!equals)
    return;

  std::string name(entry, equals - entry);
  std::string value(equals + 1);

  /* the gain of the song and of the album of it */
  if (strcasecmp(name.c_str(), "REPLAYGAIN_TRACK_GAIN") == 0)
  {
    if (tag->replayGainTrack.empty())
      tag->replayGainTrack = value;

    return;
  }

  if (strcasecmp(name.c_str(), "REPLAYGAIN_ALBUM_GAIN") == 0)
  {
    if (tag->replayGainAlbum.empty())
      tag->replayGainAlbum = value;

    return;
  }

  std::string tagName = TagName(name);
  if (tagName.empty())
    return;

  /* the comments that hold a number */
  for (int i = 0; kNumberTagNames[i]; i++)
  {
    if (tagName != kNumberTagNames[i])
      continue;

    if (!NumberOfTag(tag, tagName))
      SetNumberOfTag(tag, tagName, NumberInText(value));

    return;
  }

  std::string *field = TagToWrite(tag, tagName);
  if (field && field->empty())
    *field = value;
}

bool OggTagRead(const wchar_t *file, SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  FILE *handle = fopen(PathOf(file).c_str(), "rb");
  if (!handle)
    return false;

  bool found = false;

  OggVorbis_File vorbis;
  if (ov_open_callbacks(handle, &vorbis, NULL, 0, g_callbacks) == 0)
  {
    vorbis_comment *comment = ov_comment(&vorbis, -1);
    if (comment)
    {
      for (int i = 0; i < comment->comments; i++)
      {
        const char *entry = comment->user_comments[i];
        if (!entry)
          continue;

        CommentToTag(entry, tag);
        found = true;
      }
    }

    ov_clear(&vorbis);
  }
  else
  {
    fclose(handle);
  }

  return found;
}

/*
  The comments of the file are written into a file of its own.  The file
  is written into a file of its own first, for a file that is written
  into while it is read cannot be read, and the file of its own takes
  the place of it when it is written well.
*/
static bool WriteComments(const wchar_t *file,
                          const std::vector<std::string> &entries)
{
  std::string path = PathOf(file);

  FILE *handle = fopen(path.c_str(), "rb");
  if (!handle)
    return false;

  vcedit_state *state = vcedit_new_state();
  if (!state)
  {
    fclose(handle);
    return false;
  }

  bool ok = false;
  std::string temporary = path + ".tmp";

  if (vcedit_open(state, handle) >= 0)
  {
    vorbis_comment *comment = vcedit_comments(state);
    if (comment)
    {
      vorbis_comment_clear(comment);
      vorbis_comment_init(comment);

      for (size_t i = 0; i < entries.size(); i++)
        vorbis_comment_add(comment, entries[i].c_str());

      /* the file is written into a file of its own */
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

    vcedit_clear(state);
  }

  fclose(handle);

  if (!ok)
    return false;

  /* the file of its own takes the place of the file */
  if (rename(temporary.c_str(), path.c_str()) != 0)
  {
    remove(temporary.c_str());
    return false;
  }

  return true;
}

/*
  The comments that are in the file are read out of it, and the name of
  every comment is told apart from the text of it.
*/
static bool ReadComments(const wchar_t *file, std::vector<std::string> &entries)
{
  FILE *handle = fopen(PathOf(file).c_str(), "rb");
  if (!handle)
    return false;

  bool ok = false;

  OggVorbis_File vorbis;
  if (ov_open_callbacks(handle, &vorbis, NULL, 0, g_callbacks) == 0)
  {
    vorbis_comment *comment = ov_comment(&vorbis, -1);
    if (comment)
    {
      for (int i = 0; i < comment->comments; i++)
      {
        if (comment->user_comments[i])
          entries.push_back(comment->user_comments[i]);
      }

      ok = true;
    }

    ov_clear(&vorbis);
  }
  else
  {
    fclose(handle);
  }

  return ok;
}

/*
  The names of the song are written into the comments of the file of it.
  The names that are not in the file are written into it, and the ones
  that are in it are written over.
*/
bool OggTagWrite(const wchar_t *file, const SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  std::vector<std::string> entries;
  if (!ReadComments(file, entries))
    return false;

  /* the comments that are there are kept, and the names of the song that
     are given are written over them */
  std::vector<std::string> written;
  for (size_t i = 0; i < entries.size(); i++)
  {
    const std::string &entry = entries[i];

    const char *equals = strchr(entry.c_str(), '=');
    if (!equals)
    {
      written.push_back(entry);
      continue;
    }

    std::string name(entry.c_str(), equals - entry.c_str());
    std::string tagName = TagName(name);

    std::string value = (equals + 1);
    if (!tagName.empty())
    {
      const std::string *given = TagOf(tag, tagName);
      if (given)
        value = *given;
      else
      {
        /* the comments that hold a number */
        int number = NumberOfTag(tag, tagName);
        if (number > 0)
        {
          char text[16];
          snprintf(text, sizeof(text), "%d", number);
          value = text;
        }
      }
    }

    written.push_back(name);
    written.back() += '=';
    written.back() += value;
  }

  /* the names that the file has not got are written into it */
  for (int i = 0; kTagNames[i]; i++)
  {
    const std::string *given = TagOf(tag, kTagNames[i]);
    if (!given || given->empty())
      continue;

    bool have = false;
    for (size_t j = 0; j < written.size(); j++)
    {
      const char *equals = strchr(written[j].c_str(), '=');
      if (!equals)
        continue;

      if (strcasecmp(std::string(written[j].c_str(),
                                 equals - written[j].c_str()).c_str(),
                     kCommentNames[i]) == 0)
      {
        have = true;
        break;
      }
    }

    if (have)
      continue;

    written.push_back(std::string(kCommentNames[i]) + "=" + *given);
  }

  /* the numbers of the song are written into it */
  for (int i = 0; kNumberTagNames[i]; i++)
  {
    int number = NumberOfTag(tag, kNumberTagNames[i]);
    if (number <= 0)
      continue;

    bool have = false;
    for (size_t j = 0; j < written.size(); j++)
    {
      const char *equals = strchr(written[j].c_str(), '=');
      if (!equals)
        continue;

      if (strcasecmp(std::string(written[j].c_str(),
                                 equals - written[j].c_str()).c_str(),
                     kNumberCommentNames[i]) == 0)
      {
        have = true;
        break;
      }
    }

    if (have)
      continue;

    char text[16];
    snprintf(text, sizeof(text), "%d", number);

    written.push_back(std::string(kNumberCommentNames[i]) + "=" + text);
  }

  return WriteComments(file, written);
}

/*
  The text of the sixty and four letters is turned into the bytes of it.
*/
static bool FromBase64(const std::string &text, std::string *out)
{
  static const char *letters =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

  int bits = 0;
  unsigned int buffer = 0;

  for (size_t at = 0; at < text.size(); at++)
  {
    char letter = text[at];

    /* the end of the text */
    if (letter == '=')
      break;

    const char *where = strchr(letters, letter);
    if (!where || !letter)
      continue;

    buffer = (buffer << 6) | (unsigned int)(where - letters);
    bits += 6;

    if (bits >= 8)
    {
      bits -= 8;
      out->push_back((char)((buffer >> bits) & 0xFF));
    }
  }

  return !out->empty();
}

/*
  The picture of the album is in the block of it, the same way the block
  of the flac is made: the kind of the picture and the size of the text of
  it are in it before the picture itself.
*/
static bool PictureOfBlock(const std::string &block, std::string *data, std::string *kind)
{
  if (block.size() < 8)
    return false;

  /* the kind of the picture is not needed */
  size_t at = 4;

  /* the size of the kind of the picture */
  unsigned int length = 0;
  for (int i = 0; i < 4; i++)
    length = (length << 8) | (unsigned char)block[at + i];

  at += 4;

  if (at + length > block.size())
    return false;

  std::string mime(block, at, length);
  at += length;

  /* the size of the text of the picture */
  if (at + 4 > block.size())
    return false;

  length = 0;
  for (int i = 0; i < 4; i++)
    length = (length << 8) | (unsigned char)block[at + i];

  at += 4;

  if (at + length > block.size())
    return false;

  at += length;

  /* the width of the picture, the height of it, the depth of the colors
     of it and the number of the colors of it */
  at += 16;

  if (at + 4 > block.size())
    return false;

  /* the size of the picture */
  length = 0;
  for (int i = 0; i < 4; i++)
    length = (length << 8) | (unsigned char)block[at + i];

  at += 4;

  if (at + length > block.size())
    return false;

  data->assign(block, at, length);
  *kind = mime;

  return true;
}

/*
  The bytes of a picture are turned into the text of the sixty and four
  letters, the same way the client of windows does it.
*/
static std::string ToBase64(const std::string &text)
{
  static const char *letters =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

  std::string out;

  size_t at = 0;
  while (at < text.size())
  {
    unsigned int n = (unsigned char)text[at++];
    n <<= 16;
    int size = 1;

    if (at < text.size())
    {
      n |= (unsigned int)(unsigned char)text[at++] << 8;
      size = 2;
    }

    if (at < text.size())
    {
      n |= (unsigned int)(unsigned char)text[at++];
      size = 3;
    }

    out += letters[(n >> 18) & 0x3F];
    out += letters[(n >> 12) & 0x3F];

    if (size > 1)
      out += letters[(n >> 6) & 0x3F];
    else
      out += '=';

    if (size > 2)
      out += letters[n & 0x3F];
    else
      out += '=';
  }

  return out;
}

/*
  The picture of the album of a song of the ogg is written into the
  comments of the file of it, the same way the client of windows writes
  it.  The picture that is in the file is written over.  The data is the
  bytes of the picture and the kind is the kind of it, like
  "image/jpeg".  The picture that is in the file is taken out when the
  data is nothing.
*/
bool OggPictureWrite(const wchar_t *file, const char *data, size_t length,
                     const char *kind)
{
  if (!file || !file[0])
    return false;

  std::vector<std::string> entries;
  if (!ReadComments(file, entries))
    return false;

  /* the pictures that are in the file are left out */
  std::vector<std::string> written;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (strncasecmp(entries[i].c_str(), "METADATA_BLOCK_PICTURE=", 23) == 0)
      continue;

    written.push_back(entries[i]);
  }

  if (data && length > 0)
  {
    /* the block of the picture: the kind of the picture, the size of the
       kind of it, the kind of it, the size of the text of it, the text
       of it, the size of the picture and the picture itself */
    const std::string mime = kind ? std::string(kind) : std::string("image/jpeg");

    std::string block;

    /* the kind of the picture: the front of the album */
    block += (char)((3 >> 24) & 0xFF);
    block += (char)((3 >> 16) & 0xFF);
    block += (char)((3 >> 8) & 0xFF);
    block += (char)(3 & 0xFF);

    unsigned int mimeLength = (unsigned int)mime.size();
    block += (char)((mimeLength >> 24) & 0xFF);
    block += (char)((mimeLength >> 16) & 0xFF);
    block += (char)((mimeLength >> 8) & 0xFF);
    block += (char)(mimeLength & 0xFF);
    block += mime;

    /* the text of the picture: nothing */
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;

    /* the width, the height, the depth of the colors and the number of
       the colors of the picture: the ones that are not known */
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;
    block += (char)0;

    unsigned int dataLength = (unsigned int)length;
    block += (char)((dataLength >> 24) & 0xFF);
    block += (char)((dataLength >> 16) & 0xFF);
    block += (char)((dataLength >> 8) & 0xFF);
    block += (char)(dataLength & 0xFF);

    block += std::string(data, length);

    written.push_back("METADATA_BLOCK_PICTURE=" + ToBase64(block));
  }

  return WriteComments(file, written);
}

/*
  The picture of the album of a song of the ogg is read out of the
  comments of the file of it, the same way the client of windows reads it
  out of them.
*/
bool OggPictureRead(const wchar_t *file, std::string *data, std::string *kind)
{
  if (!file || !file[0] || !data || !kind)
    return false;

  std::vector<std::string> entries;
  if (!ReadComments(file, entries))
    return false;

  for (size_t i = 0; i < entries.size(); i++)
  {
    const std::string &entry = entries[i];

    if (strncasecmp(entry.c_str(), "METADATA_BLOCK_PICTURE=", 23) != 0)
      continue;

    std::string block;
    if (!FromBase64(entry.substr(23), &block))
      continue;

    if (PictureOfBlock(block, data, kind))
      return true;
  }

  return false;
}

/*
  The rate that is given to a song is written into the comments of the
  file of it, the same way the client of windows writes it into the file
  of a song of the ogg.
*/
bool OggTagWriteRating(const wchar_t *file, int rating)
{
  if (!file || !file[0])
    return false;

  if (rating < 0)
    rating = 0;
  if (rating > 5)
    rating = 5;

  std::vector<std::string> entries;
  if (!ReadComments(file, entries))
    return false;

  std::vector<std::string> written;
  for (size_t i = 0; i < entries.size(); i++)
  {
    const std::string &entry = entries[i];

    const char *equals = strchr(entry.c_str(), '=');
    if (!equals)
    {
      written.push_back(entry);
      continue;
    }

    std::string name(entry.c_str(), equals - entry.c_str());
    if (strcasecmp(name.c_str(), "RATING") == 0)
    {
      char text[16];
      snprintf(text, sizeof(text), "%d", rating);
      written.push_back(name + "=" + text);
      continue;
    }

    written.push_back(entry);
  }

  bool have = false;
  for (size_t i = 0; i < written.size(); i++)
  {
    const char *equals = strchr(written[i].c_str(), '=');
    if (!equals)
      continue;

    if (strcasecmp(std::string(written[i].c_str(),
                               equals - written[i].c_str()).c_str(),
                   "RATING") == 0)
    {
      have = true;
      break;
    }
  }

  if (!have)
  {
    char text[16];
    snprintf(text, sizeof(text), "%d", rating);
    written.push_back(std::string("RATING=") + text);
  }

  return WriteComments(file, written);
}
