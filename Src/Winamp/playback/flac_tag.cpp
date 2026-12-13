/*
  The names of the songs of the flac.

  The names of a song of the flac are in the comments of the file of it,
  the same way the client of windows reads them out of them with the
  plugin of the flac.  The comments are read out of the file with the
  library of the flac, and they are written back into it with it, the
  same way the plugin of the client of windows does it.
*/

#include "flac_tag.h"

#include "../text.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <string>
#include <vector>

#include <FLAC/metadata.h>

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
  The comments of the file are in a block of the metadata of it.  The
  block is found with the library of the flac, the same way the plugin of
  the client of windows finds it.
*/
static FLAC__StreamMetadata *FindCommentBlock(FLAC__Metadata_Chain *chain)
{
  FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();
  if (!iterator)
    return NULL;

  FLAC__StreamMetadata *block = NULL;

  FLAC__metadata_iterator_init(iterator, chain);
  do {
    FLAC__StreamMetadata *current = FLAC__metadata_iterator_get_block(iterator);
    if (current && current->type == FLAC__METADATA_TYPE_VORBIS_COMMENT) {
      block = current;
      break;
    }
  } while (FLAC__metadata_iterator_next(iterator));

  FLAC__metadata_iterator_delete(iterator);
  return block;
}

/*
  The file has no comments, so a block of them is made and put after the
  information about the sound of the file.
*/
static FLAC__StreamMetadata *MakeCommentBlock(FLAC__Metadata_Chain *chain)
{
  FLAC__StreamMetadata *block =
      FLAC__metadata_object_new(FLAC__METADATA_TYPE_VORBIS_COMMENT);
  if (!block)
    return NULL;

  FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();
  if (!iterator) {
    FLAC__metadata_object_delete(block);
    return NULL;
  }

  FLAC__metadata_iterator_init(iterator, chain);

  /* the block of the sound of the file is the first one */
  if (FLAC__metadata_iterator_next(iterator))
    FLAC__metadata_iterator_insert_block_after(iterator, block);
  else
    FLAC__metadata_iterator_insert_block_before(iterator, block);

  FLAC__metadata_iterator_delete(iterator);
  return block;
}

/*
  The comments of the file are found, and they are made when the file has
  none.
*/
static FLAC__StreamMetadata *CommentBlockOf(FLAC__Metadata_Chain *chain)
{
  FLAC__StreamMetadata *block = FindCommentBlock(chain);
  if (block)
    return block;

  return MakeCommentBlock(chain);
}

/*
  The text of the comment of a name is taken out of the block.
*/
static bool ValueOfComment(const FLAC__StreamMetadata *block, const char *name,
                            std::string *value)
{
  const int at = FLAC__metadata_object_vorbiscomment_find_entry_from(block, 0, name);
  if (at < 0)
    return false;

  const FLAC__StreamMetadata_VorbisComment_Entry *entry =
      &block->data.vorbis_comment.comments[at];

  /* the comment is "NAME=the text of it" */
  const FLAC__byte *equals =
      (const FLAC__byte *)memchr(entry->entry, '=', entry->length);
  if (!equals)
    return false;

  value->assign((const char *)equals + 1, entry->length - (uint32_t)(equals - entry->entry) - 1);
  return true;
}

/*
  The tag that goes with the name of the comment.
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
  The tag that goes with the name of the comment, which is written into.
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
  The names of a song of the flac are read out of the comments of the file
  of it.
*/
bool FlacTagRead(const wchar_t *file, SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
  if (!chain)
    return false;

  bool found = false;

  if (FLAC__metadata_chain_read(chain, PathOf(file).c_str())) {
    FLAC__StreamMetadata *block = FindCommentBlock(chain);
    if (block) {
      for (int i = 0; kCommentNames[i]; i++) {
        std::string *field = TagToWrite(tag, kTagNames[i]);
        if (!field || !field->empty())
          continue;

        std::string value;
        if (ValueOfComment(block, kCommentNames[i], &value)) {
          *field = value;
          found = true;
        }
      }

      /* the comments that hold a number */
      for (int i = 0; kNumberCommentNames[i]; i++) {
        if (NumberOfTag(tag, kNumberTagNames[i]))
          continue;

        std::string value;
        if (ValueOfComment(block, kNumberCommentNames[i], &value)) {
          SetNumberOfTag(tag, kNumberTagNames[i], NumberInText(value));
          found = true;
        }
      }

      /* the gain of the song and of the album of it */
      {
        std::string value;

        if (ValueOfComment(block, "REPLAYGAIN_TRACK_GAIN", &value))
          tag->replayGainTrack = value;

        if (ValueOfComment(block, "REPLAYGAIN_ALBUM_GAIN", &value))
          tag->replayGainAlbum = value;
      }
    }
  }

  FLAC__metadata_chain_delete(chain);
  return found;
}

/*
  The names of a song of the flac are written into the comments of the
  file of it.  The names that are not in the file are written into it,
  and the ones that are in it are written over.
*/
bool FlacTagWrite(const wchar_t *file, const SongTag *tag)
{
  if (!file || !file[0] || !tag)
    return false;

  FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
  if (!chain)
    return false;

  bool ok = false;

  if (FLAC__metadata_chain_read(chain, PathOf(file).c_str())) {
    FLAC__StreamMetadata *block = CommentBlockOf(chain);

    if (block) {
      for (int i = 0; kCommentNames[i]; i++) {
        const std::string *given = TagOf(tag, kTagNames[i]);
        if (!given)
          continue;

        FLAC__StreamMetadata_VorbisComment_Entry comment;
        if (!FLAC__metadata_object_vorbiscomment_entry_from_name_value_pair(
                &comment, kCommentNames[i], given->c_str()))
          continue;

        /* the comment that is there is written over */
        const int at =
            FLAC__metadata_object_vorbiscomment_find_entry_from(block, 0, kCommentNames[i]);
        if (at >= 0) {
          if (!FLAC__metadata_object_vorbiscomment_set_comment(block, (uint32_t)at,
                                                                 comment, true))
            continue;
        } else {
          if (!FLAC__metadata_object_vorbiscomment_append_comment(block, comment, true))
            continue;
        }
      }

      /* the comments that hold a number */
      for (int i = 0; kNumberCommentNames[i]; i++) {
        int number = NumberOfTag(tag, kNumberTagNames[i]);
        if (number <= 0)
          continue;

        char text[16];
        snprintf(text, sizeof(text), "%d", number);

        FLAC__StreamMetadata_VorbisComment_Entry comment;
        if (!FLAC__metadata_object_vorbiscomment_entry_from_name_value_pair(
                &comment, kNumberCommentNames[i], text))
          continue;

        const int at =
            FLAC__metadata_object_vorbiscomment_find_entry_from(block, 0, kNumberCommentNames[i]);
        if (at >= 0) {
          if (!FLAC__metadata_object_vorbiscomment_set_comment(block, (uint32_t)at,
                                                                 comment, true))
            continue;
        } else {
          if (!FLAC__metadata_object_vorbiscomment_append_comment(block, comment, true))
            continue;
        }
      }

      /*
        The file is written with the comments in it.  The library of the
        flac writes the file into a file of its own when the comments do
        not fit in the place of the old ones.
      */
      ok = FLAC__metadata_chain_write(chain, true, true);
    }
  }

  FLAC__metadata_chain_delete(chain);
  return ok;
}

/*
  The picture of the album of a song of the flac is read out of the blocks
  of the metadata of the file of it, the same way the client of windows
  reads it out of them.
*/
bool FlacPictureRead(const wchar_t *file, std::string *data, std::string *kind)
{
  if (!file || !file[0] || !data || !kind)
    return false;

  FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
  if (!chain)
    return false;

  bool found = false;

  if (FLAC__metadata_chain_read(chain, PathOf(file).c_str()))
  {
    FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();

    if (iterator)
    {
      FLAC__metadata_iterator_init(iterator, chain);

      do
      {
        FLAC__StreamMetadata *block = FLAC__metadata_iterator_get_block(iterator);
        if (!block || block->type != FLAC__METADATA_TYPE_PICTURE)
          continue;

        const FLAC__StreamMetadata_Picture *of = &block->data.picture;

        if (!of->data || !of->data_length)
          continue;

        /* the picture of the front of the album is the one that is
           wanted, but any picture will do when there is none of it */
        if (found && of->type != FLAC__STREAM_METADATA_PICTURE_TYPE_FRONT_COVER)
          continue;

        data->assign((const char *)of->data, of->data_length);

        if (of->mime_type)
          kind->assign(of->mime_type);
        else
          kind->assign("image/jpeg");

        found = true;

        if (of->type == FLAC__STREAM_METADATA_PICTURE_TYPE_FRONT_COVER)
          break;
      }
      while (FLAC__metadata_iterator_next(iterator));

      FLAC__metadata_iterator_delete(iterator);
    }
  }

  FLAC__metadata_chain_delete(chain);

  return found;
}

/*
  The rate that is given to a song is written into the comments of the
  file of it, the same way the client of windows writes it into the file
  of a song of the flac.
*/
bool FlacTagWriteRating(const wchar_t *file, int rating)
{
  if (!file || !file[0])
    return false;

  if (rating < 0)
    rating = 0;
  if (rating > 5)
    rating = 5;

  FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
  if (!chain)
    return false;

  bool ok = false;

  if (FLAC__metadata_chain_read(chain, PathOf(file).c_str())) {
    FLAC__StreamMetadata *block = CommentBlockOf(chain);

    if (block) {
      char text[16];
      snprintf(text, sizeof(text), "%d", rating);

      FLAC__StreamMetadata_VorbisComment_Entry comment;
      if (FLAC__metadata_object_vorbiscomment_entry_from_name_value_pair(
              &comment, "RATING", text)) {
        const int at =
            FLAC__metadata_object_vorbiscomment_find_entry_from(block, 0, "RATING");
        if (at >= 0) {
          ok = FLAC__metadata_object_vorbiscomment_set_comment(block, (uint32_t)at,
                                                                comment, true);
        } else {
          ok = FLAC__metadata_object_vorbiscomment_append_comment(block, comment, true);
        }

        if (ok)
          ok = FLAC__metadata_chain_write(chain, true, true);
      }
    }
  }

  FLAC__metadata_chain_delete(chain);
  return ok;
}

/*
  The picture of the album of a song of the flac is written into the
  blocks of the metadata of the file of it, the same way the client of
  windows writes it into the file of the song.  The picture that is in
  the file is written over.  The data is the bytes of the picture and
  the kind is the kind of it, like "image/jpeg".  The picture that is in
  the file is taken out when the data is nothing.
*/
bool FlacPictureWrite(const wchar_t *file, const char *data, size_t length,
                      const char *kind)
{
  if (!file || !file[0])
    return false;

  FLAC__Metadata_Chain *chain = FLAC__metadata_chain_new();
  if (!chain)
    return false;

  bool ok = false;

  if (FLAC__metadata_chain_read(chain, PathOf(file).c_str())) {
    FLAC__Metadata_Iterator *iterator = FLAC__metadata_iterator_new();

    if (iterator) {
      FLAC__metadata_iterator_init(iterator, chain);

      /* the pictures that are in the file are taken out */
      do
      {
        FLAC__StreamMetadata *block = FLAC__metadata_iterator_get_block(iterator);
        if (block && block->type == FLAC__METADATA_TYPE_PICTURE)
          FLAC__metadata_iterator_delete_block(iterator, false);
      }
      while (FLAC__metadata_iterator_next(iterator));

      /* the new picture is put in */
      if (data && length > 0)
      {
        FLAC__StreamMetadata *block = FLAC__metadata_object_new(FLAC__METADATA_TYPE_PICTURE);

        if (block) {
          if (!FLAC__metadata_object_picture_set_mime_type(
                  block, (char *)(kind ? kind : "image/jpeg"), true))
            block = NULL;

          if (block)
            block->data.picture.type = FLAC__STREAM_METADATA_PICTURE_TYPE_FRONT_COVER;

          if (block)
            FLAC__metadata_object_picture_set_description(block, (FLAC__byte *)"", true);

          if (block)
            FLAC__metadata_object_picture_set_data(block, (FLAC__byte *)data,
                                                   (FLAC__uint32)length, true);

          if (block)
            FLAC__metadata_iterator_insert_block_after(iterator, block);
          else
            FLAC__metadata_object_delete(block);
        }
      }

      FLAC__metadata_iterator_delete(iterator);
    }

    /* the file is written with the pictures in it */
    ok = FLAC__metadata_chain_write(chain, true, true);
  }

  FLAC__metadata_chain_delete(chain);
  return ok;
}
