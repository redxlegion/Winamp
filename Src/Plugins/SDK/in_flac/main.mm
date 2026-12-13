/*
  in_flac - an input plugin that reads the songs of the flac.

  The songs of the flac are read with the library of the flac, the same
  way the plugin of the client of windows reads them.  The frames are
  pushed into the output plugin as 16 bit stereo PCM at 44100 Hz, which
  is the format the player core opens the output with.

  The names of a song of the flac are in the comments of the file, the
  same way they are in a song of the ogg, so the name of the song comes
  out of them.

  The Winamp input plugin ABI has no way to report the properties of the
  decoded file back to the core, so the plugin exports two extra functions
  next to winampGetInModule2():

      int winampGetBitrate();      // kbps of the file being played, 0 if unknown
      int winampGetSampleRate();   // sample rate of the file being played, 0 if unknown

  The core looks them up with dlsym() and uses them when they are there.
*/

/* the plugin speaks the unicode variant of the interface */
#ifndef IN_ASCII_INPUT_PLUGIN
#define UNICODE_INPUT_PLUGIN 1
#endif

#include <bfc/platform/platform.h>
#include <bfc/string/utf8.h>
#include "../../winamp/in.h"

#include <FLAC/metadata.h>
#include <FLAC/stream_decoder.h>

#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <condition_variable>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include <sys/stat.h>

namespace {

const int kOutputRate = 44100;
const int kOutputChannels = 2;

/* the player never writes more than this in one go */
const int kMaxWriteBytes = 8192;

/* how many frames of the file are held at once */
const int kReadFrames = 4096;

/* ------------------------------------------------------------------ */
/* text helpers                                                        */
/* ------------------------------------------------------------------ */

std::string utf8FromWide(const wchar_t *text)
{
  std::string out;
  if (!text)
    return out;

  for (const wchar_t *p = text; *p; ++p) {
    uint32_t c = (uint32_t)(unsigned int)*p;
    if (c >= 0xD800 && c <= 0xDBFF && p[1] >= 0xDC00 && p[1] <= 0xDFFF) {
      uint32_t low = (uint32_t)(unsigned int)p[1];
      c = 0x10000 + ((c - 0xD800) << 10) + (low - 0xDC00);
      ++p;
    }
    if (c < 0x80) {
      out += (char)c;
    } else if (c < 0x800) {
      out += (char)(0xC0 | (c >> 6));
      out += (char)(0x80 | (c & 0x3F));
    } else if (c < 0x10000) {
      out += (char)(0xE0 | (c >> 12));
      out += (char)(0x80 | ((c >> 6) & 0x3F));
      out += (char)(0x80 | (c & 0x3F));
    } else {
      out += (char)(0xF0 | (c >> 18));
      out += (char)(0x80 | ((c >> 12) & 0x3F));
      out += (char)(0x80 | ((c >> 6) & 0x3F));
      out += (char)(0x80 | (c & 0x3F));
    }
  }
  return out;
}

/*
  The wide form of the bytes of UTF-8.  The comments of the files are in
  UTF-8, and the names of the songs are kept in the wide form.
*/
std::wstring wideFromUtf8(const char *bytes, size_t length)
{
  std::wstring out;

  if (!bytes || !length)
    return out;

  std::string text(bytes, length);
  wchar_t *wide = UTF8_to_WCHAR(text.c_str());
  if (!wide)
    return out;

  out = wide;
  free(wide);

  return out;
}

std::wstring wideFromUtf8(const char *bytes)
{
  if (!bytes)
    return std::wstring();

  return wideFromUtf8(bytes, strlen(bytes));
}

/* ------------------------------------------------------------------ */
/* the sound of the file                                               */
/* ------------------------------------------------------------------ */

/*
  The sound of the file is in the rate and in the number of the channels
  of it, and the player wants 44100 Hz in two channels.  The sound is
  changed into what the player wants here.
*/
class PcmConverter {
public:
  PcmConverter() : inRate_(0), inChannels_(0), position_(0) {}

  void configure(double inRate, int inChannels)
  {
    inRate_ = inRate;
    inChannels_ = inChannels;
    position_ = 0;
    previous_.assign((size_t)inChannels, 0);
  }

  /* converts the interleaved frames of the file into stereo frames at the
     rate of the player, returns the number of frames written */
  int convert(const int16_t *in, int inFrames, int16_t *out, int outCapacity)
  {
    if (inRate_ <= 0 || inChannels_ <= 0 || inFrames <= 0)
      return 0;

    /* the last frame of the previous chunk is kept, it is needed to
       interpolate the first frame of this chunk */
    const int combinedFrames = 1 + inFrames;
    std::vector<int16_t> combined((size_t)combinedFrames * inChannels_);
    memcpy(&combined[0], previous_.data(), previous_.size() * sizeof(int16_t));
    memcpy(&combined[inChannels_], in, (size_t)inFrames * inChannels_ * sizeof(int16_t));

    const double step = inRate_ / (double)kOutputRate;
    int outFrames = 0;
    while (outFrames < outCapacity) {
      const double position = position_;
      long index = (long)floor(position);
      if (index < 0)
        index = 0;
      if (index + 1 >= combinedFrames)
        break;
      const double fraction = position - index;

      for (int channel = 0; channel < kOutputChannels; channel++) {
        const double a = mixChannel(&combined[(size_t)index * inChannels_], channel);
        const double b = mixChannel(&combined[(size_t)(index + 1) * inChannels_], channel);
        double value = a + (b - a) * fraction;
        if (value < -32768.0)
          value = -32768.0;
        else if (value > 32767.0)
          value = 32767.0;
        out[(size_t)outFrames * kOutputChannels + channel] = (int16_t)value;
      }
      outFrames++;
      position_ += step;
    }

    memcpy(previous_.data(), &combined[(size_t)(combinedFrames - 1) * inChannels_],
        (size_t)inChannels_ * sizeof(int16_t));
    position_ -= (combinedFrames - 1);
    return outFrames;
  }

private:
  double mixChannel(const int16_t *frame, int outChannel) const
  {
    if (inChannels_ == 1)
      return frame[0];
    if (inChannels_ == 2)
      return frame[outChannel < inChannels_ ? outChannel : 0];

    double sum = 0;
    for (int channel = 0; channel < inChannels_; channel++)
      sum += frame[channel];
    return sum / inChannels_;
  }

  double inRate_;
  int inChannels_;
  double position_;
  std::vector<int16_t> previous_;
};

/* ------------------------------------------------------------------ */
/* the file of the flac                                                */
/* ------------------------------------------------------------------ */

/*
  The library of the flac reads the file with these calls.  The file is in the
  context of the decoder, for the calls of the library all get the same
  thing.
*/
struct DecodeContext {
  std::mutex lock;

  /* the file that is read */
  FILE *file;

  /* the sound of the file that is waiting to be written out */
  std::vector<int16_t> samples;

  /* what is known about the file */
  int channels;
  int rate;
  uint64_t totalSamples;
  std::wstring title;
  bool failed;
};

FLAC__StreamDecoderReadStatus readCallback(const FLAC__StreamDecoder *decoder,
                                           FLAC__byte buffer[], size_t *bytes,
                                           void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context || !context->file)
    return FLAC__STREAM_DECODER_READ_STATUS_ABORT;

  *bytes = fread(buffer, 1, *bytes, context->file);
  if (*bytes == 0) {
    if (feof(context->file))
      return FLAC__STREAM_DECODER_READ_STATUS_END_OF_STREAM;
    return FLAC__STREAM_DECODER_READ_STATUS_ABORT;
  }

  return FLAC__STREAM_DECODER_READ_STATUS_CONTINUE;
}

FLAC__StreamDecoderSeekStatus seekCallback(const FLAC__StreamDecoder *decoder,
                                            FLAC__uint64 absoluteByteOffset,
                                            void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context || !context->file)
    return FLAC__STREAM_DECODER_SEEK_STATUS_ERROR;

  if (fseek(context->file, (long)absoluteByteOffset, SEEK_SET) != 0)
    return FLAC__STREAM_DECODER_SEEK_STATUS_ERROR;

  return FLAC__STREAM_DECODER_SEEK_STATUS_OK;
}

FLAC__StreamDecoderTellStatus tellCallback(const FLAC__StreamDecoder *decoder,
                                            FLAC__uint64 *absoluteByteOffset,
                                            void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context || !context->file)
    return FLAC__STREAM_DECODER_TELL_STATUS_ERROR;

  const long at = ftell(context->file);
  if (at < 0)
    return FLAC__STREAM_DECODER_TELL_STATUS_ERROR;

  *absoluteByteOffset = (FLAC__uint64)at;
  return FLAC__STREAM_DECODER_TELL_STATUS_OK;
}

FLAC__StreamDecoderLengthStatus lengthCallback(const FLAC__StreamDecoder *decoder,
                                                FLAC__uint64 *streamLength,
                                                void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context || !context->file)
    return FLAC__STREAM_DECODER_LENGTH_STATUS_ERROR;

  if (fseek(context->file, 0, SEEK_END) != 0)
    return FLAC__STREAM_DECODER_LENGTH_STATUS_ERROR;

  const long at = ftell(context->file);
  if (at < 0)
    return FLAC__STREAM_DECODER_LENGTH_STATUS_ERROR;

  *streamLength = (FLAC__uint64)at;

  if (fseek(context->file, 0, SEEK_SET) != 0)
    return FLAC__STREAM_DECODER_LENGTH_STATUS_ERROR;

  return FLAC__STREAM_DECODER_LENGTH_STATUS_OK;
}

FLAC__bool eofCallback(const FLAC__StreamDecoder *decoder, void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context || !context->file)
    return true;

  return feof(context->file) ? true : false;
}

/* ------------------------------------------------------------------ */
/* what the decoder tells about the file                               */
/* ------------------------------------------------------------------ */

/*
  The library of the flac gives the sound of the file and the names of
  the song through the calls of the decoder.  The names of a song of the
  flac are in the comments of the file, the same way they are in a song
  of the ogg: the name of the comment and the text of it are in one
  line, with the sign of the equals between them.
*/
std::wstring titleOfComments(const FLAC__StreamMetadata *metadata)
{
  if (!metadata || metadata->type != FLAC__METADATA_TYPE_VORBIS_COMMENT)
    return std::wstring();

  const FLAC__StreamMetadata_VorbisComment *comment =
      &metadata->data.vorbis_comment;

  std::wstring title;
  std::wstring artist;

  for (uint32_t i = 0; i < comment->num_comments; i++) {
    const FLAC__StreamMetadata_VorbisComment_Entry *entry = &comment->comments[i];

    /* the comment is "TITLE=the name of the song" */
    const FLAC__byte *equals =
        (const FLAC__byte *)memchr(entry->entry, '=', entry->length);
    if (!equals)
      continue;

    const uint32_t nameLength = (uint32_t)(equals - entry->entry);

    if (nameLength == 5 && strncasecmp((const char *)entry->entry, "TITLE", 5) == 0)
      title = wideFromUtf8((const char *)entry->entry + nameLength + 1,
                           entry->length - nameLength - 1);
    else if (nameLength == 6 && strncasecmp((const char *)entry->entry, "ARTIST", 6) == 0)
      artist = wideFromUtf8((const char *)entry->entry + nameLength + 1,
                            entry->length - nameLength - 1);
  }

  /*
    The name of the song is the one who made it and the name of it, the
    same way the client of windows writes it.
  */
  if (!title.empty())
  {
    if (!artist.empty())
      return artist + L" - " + title;
    return title;
  }

  return std::wstring();
}

FLAC__StreamDecoderWriteStatus writeCallback(const FLAC__StreamDecoder *decoder,
                                              const FLAC__Frame *frame,
                                              const FLAC__int32 *const buffer[],
                                              void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context)
    return FLAC__STREAM_DECODER_WRITE_STATUS_ABORT;

  const int channels = frame->header.channels;
  const int bits = frame->header.bits_per_sample;
  const int blockSize = (int)frame->header.blocksize;

  /*
    The samples of the flac are 32 bits wide, they are changed into the
    16 bits that the player wants.  The library of the flac puts the
    samples of the file in the low bits of them, so the ones that are
    above them are thrown away.
  */
  const int shift = bits - 16;

  std::lock_guard<std::mutex> guard(context->lock);

  context->channels = channels;
  context->rate = (int)frame->header.sample_rate;

  const size_t at = context->samples.size();
  context->samples.resize(at + (size_t)blockSize * (size_t)channels);

  for (int sample = 0; sample < blockSize; sample++) {
    for (int channel = 0; channel < channels; channel++) {
      FLAC__int32 value = buffer[channel][sample];
      if (shift > 0)
        value >>= shift;
      else if (shift < 0)
        value <<= -shift;

      if (value > 32767)
        value = 32767;
      else if (value < -32768)
        value = -32768;

      context->samples[at + (size_t)sample * (size_t)channels + (size_t)channel] =
          (int16_t)value;
    }
  }

  return FLAC__STREAM_DECODER_WRITE_STATUS_CONTINUE;
}

void metadataCallback(const FLAC__StreamDecoder *decoder,
                      const FLAC__StreamMetadata *metadata, void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (!context)
    return;

  if (metadata->type == FLAC__METADATA_TYPE_STREAMINFO) {
    const FLAC__StreamMetadata_StreamInfo *info = &metadata->data.stream_info;

    context->channels = (int)info->channels;
    context->rate = (int)info->sample_rate;
    context->totalSamples = info->total_samples;
  } else if (metadata->type == FLAC__METADATA_TYPE_VORBIS_COMMENT) {
    if (context->title.empty())
      context->title = titleOfComments(metadata);
  }
}

void errorCallback(const FLAC__StreamDecoder *decoder,
                   FLAC__StreamDecoderErrorStatus status, void *clientData)
{
  DecodeContext *context = (DecodeContext *)clientData;
  if (context)
    context->failed = true;
}

/* the name of the file without the directory and without the extension */
std::wstring nameOfFile(const std::wstring &path)
{
  size_t start = path.find_last_of(L"/\\");
  start = (start == std::wstring::npos) ? 0 : start + 1;
  size_t end = path.find_last_of(L'.');
  if (end == std::wstring::npos || end < start)
    end = path.size();

  return path.substr(start, end - start);
}

/* ------------------------------------------------------------------ */
/* the state of the plugin                                             */
/* ------------------------------------------------------------------ */

struct PluginState {
  std::mutex lock;
  std::condition_variable changed;
  std::thread worker;
  bool workerRunning;
  bool paused;
  bool finished;
  /* the thread of the sound is opening the file */
  bool opening;
  /* the file could not be opened */
  bool openFailed;
  /*
    The song that the thread of the sound is working on.  A thread that
    was let go of while it was opening a file is not waited for, so it
    can still be at work when another song is played: it must not touch
    the state of the plugin any more when that happens.
  */
  unsigned int generation;
  FILE *file;
  FLAC__StreamDecoder *decoder;
  DecodeContext *context;
  bool decoderOpen;
  std::string path;
  std::wstring widePath;
  std::wstring title;
  int lengthMs;
  int bitrate;
  int sampleRate;
  int infoBitrate;
  int infoSampleRate;
  double fileRate;
  int fileChannels;

  PluginState()
    : workerRunning(false), paused(false), finished(false), opening(false),
      openFailed(false), generation(0), file(nullptr),
      decoder(nullptr), context(nullptr), decoderOpen(false), lengthMs(0), bitrate(0),
      sampleRate(0), infoBitrate(0), infoSampleRate(0), fileRate(0),
      fileChannels(0) {}
};

PluginState &g_state() { static PluginState instance; return instance; }

/* the module of the plugin, the core fills in the outMod member */
extern In_Module g_module;

void decodeWorker();

void stopWorker()
{
  std::thread worker;
  bool opening = false;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    g_state().workerRunning = false;
    worker = std::move(g_state().worker);
    opening = g_state().opening;
  }

  g_state().changed.notify_all();

  if (!worker.joinable())
    return;

  /*
    The thread that is opening a file is not waited for here: a file on a
    share of the network can take a while to open, and the player must
    not wait for it.  The thread lets the file go of by itself when it is
    done with it, and the player waits for the thread when the plugin is
    let go of.
  */
  if (opening)
    worker.detach();
  else
    worker.join();
}

void closeFile()
{
  std::lock_guard<std::mutex> guard(g_state().lock);

  /* a thread that is let go of does not tell the player that the song is over */
  g_state().generation++;

  if (g_state().decoderOpen) {
    FLAC__stream_decoder_finish(g_state().decoder);
    FLAC__stream_decoder_delete(g_state().decoder);
    g_state().decoder = nullptr;
  }

  g_state().decoderOpen = false;

  if (g_state().file) {
    fclose(g_state().file);
    g_state().file = nullptr;
  }

  if (g_state().context) {
    delete g_state().context;
    g_state().context = nullptr;
  }
}

void startWorker()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  g_state().worker = std::thread(decodeWorker);
}

/* ------------------------------------------------------------------ */
/* opening a file for playback                                         */
/* ------------------------------------------------------------------ */

struct OpenedFile {
  FILE *file;
  FLAC__StreamDecoder *decoder;
  DecodeContext *context;
  double fileRate;
  int fileChannels;
  std::wstring title;
  int lengthMs;
  int bitrate;
  int sampleRate;

  OpenedFile()
    : file(nullptr), decoder(nullptr), context(nullptr), fileRate(0), fileChannels(0),
      lengthMs(0), bitrate(0), sampleRate(0) {}
};

/*
  The file is opened and the decoder is told about it.  The metadata of
  the file is read, the sound of it is not.
*/
bool openForPlayback(const std::string &path, OpenedFile *opened)
{
  FILE *file = fopen(path.c_str(), "rb");
  if (!file)
    return false;

  FLAC__StreamDecoder *decoder = FLAC__stream_decoder_new();
  if (!decoder) {
    fclose(file);
    return false;
  }

  DecodeContext *context = new DecodeContext();
  context->file = file;
  context->channels = 0;
  context->rate = 0;
  context->totalSamples = 0;
  context->failed = false;

  /*
    The names of a song are in the comments of the file, so the decoder
    has to be told to give them.
  */
  FLAC__stream_decoder_set_metadata_respond(decoder, FLAC__METADATA_TYPE_VORBIS_COMMENT);

  const FLAC__StreamDecoderInitStatus status =
      FLAC__stream_decoder_init_stream(decoder, readCallback, seekCallback,
                                       tellCallback, lengthCallback, eofCallback,
                                       writeCallback, metadataCallback,
                                       errorCallback, context);

  if (status != FLAC__STREAM_DECODER_INIT_STATUS_OK) {
    delete context;
    FLAC__stream_decoder_delete(decoder);
    fclose(file);
    return false;
  }

  /* the metadata of the file is read, the sound of it is not */
  FLAC__stream_decoder_process_until_end_of_metadata(decoder);

  {
    std::lock_guard<std::mutex> guard(context->lock);
    opened->fileRate = context->rate;
    opened->fileChannels = context->channels;
    opened->sampleRate = context->rate;
    opened->title = context->title;

    if (context->rate > 0 && context->totalSamples > 0)
      opened->lengthMs =
          (int)((double)context->totalSamples * 1000.0 / (double)context->rate);
  }

  if (opened->fileRate <= 0 || opened->fileChannels <= 0) {
    delete context;
    FLAC__stream_decoder_finish(decoder);
    FLAC__stream_decoder_delete(decoder);
    fclose(file);
    return false;
  }

  opened->file = file;
  opened->decoder = decoder;
  opened->context = context;

  /* the rate of the sound of the file comes out of its size and its time */
  struct stat info_stat;
  if (stat(path.c_str(), &info_stat) == 0 && opened->lengthMs > 0)
    opened->bitrate = (int)((double)info_stat.st_size * 8.0 /
                            ((double)opened->lengthMs / 1000.0) / 1000.0);

  return true;
}

/* ------------------------------------------------------------------ */
/* the file that is opened for the sound                               */
/* ------------------------------------------------------------------ */

struct OpenedFile;


/* ------------------------------------------------------------------ */
/* the decoding thread                                                 */
/* ------------------------------------------------------------------ */

void decodeWorker()
{
  /*
    The file is opened here, in the thread of the sound, and not in the
    thread of the player: the plugins of the client of windows open the
    song in their own thread too, and a file on a share of the network
    can take a while to open.  The player must not wait for it.
  */
  std::string path;
  unsigned int generation = 0;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    path = g_state().path;
    generation = g_state().generation;
  }

  OpenedFile opened;
  bool openedOk = openForPlayback(path, &opened);

  bool wanted = false;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);

    if (generation != g_state().generation)
    {
      /*
        Another song was played while this one was opening, and this
        thread was let go of.  It lets the file go of by itself and
        leaves the state of the plugin alone: the state belongs to the
        song that is played now.
      */
      if (openedOk)
      {
        FLAC__stream_decoder_finish(opened.decoder);
        FLAC__stream_decoder_delete(opened.decoder);
        if (opened.file)
          fclose(opened.file);
        delete opened.context;
      }

      return;
    }

    g_state().opening = false;

    if (openedOk && g_state().workerRunning)
    {
      wanted = true;
      g_state().file = opened.file;
      g_state().decoder = opened.decoder;
      g_state().context = opened.context;
      g_state().decoderOpen = true;
      g_state().title = opened.title;
      g_state().lengthMs = opened.lengthMs;
      g_state().bitrate = opened.bitrate;
      g_state().sampleRate = opened.sampleRate;
      g_state().fileRate = opened.fileRate;
      g_state().fileChannels = opened.fileChannels;
    }
    else if (openedOk)
    {
      /* the song was changed while the file was opening */
      FLAC__stream_decoder_finish(opened.decoder);
      FLAC__stream_decoder_delete(opened.decoder);
      if (opened.file)
        fclose(opened.file);
      delete opened.context;
    }
    else
    {
      /* the song cannot be played */
      g_state().openFailed = true;
      g_state().finished = true;
    }
  }

  g_state().changed.notify_all();

  if (!openedOk || !wanted)
    return;

  /* the player is told what the song is */
  if (g_module.SetInfo)
    g_module.SetInfo(opened.bitrate, opened.sampleRate, opened.fileChannels, 0);

  int fileChannels = 0;
  double fileRate = 0;
  DecodeContext *context = nullptr;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    fileChannels = g_state().fileChannels;
    fileRate = g_state().fileRate;
    context = g_state().context;
  }

  const bool converting = (fileChannels != kOutputChannels) || (fileRate != kOutputRate);

  PcmConverter converter;
  if (converting)
    converter.configure(fileRate, fileChannels);

  /* the sound of the file that is waiting to be written out */
  std::vector<int16_t> pending;
  size_t pendingOffset = 0;
  std::vector<int16_t> converted;

  /* the decoder has read the whole file, and the sound of it has been written out */
  bool decoderDone = false;
  bool atEnd = false;

  for (;;) {
    bool stop = false;
    bool pause = false;
    {
      std::lock_guard<std::mutex> guard(g_state().lock);
      stop = !g_state().workerRunning;
      pause = g_state().paused;
    }
    if (stop)
      break;
    if (pause) {
      std::this_thread::sleep_for(std::chrono::milliseconds(20));
      continue;
    }

    Out_Module *out = g_module.outMod;
    if (!out) {
      std::this_thread::sleep_for(std::chrono::milliseconds(20));
      continue;
    }

    if (pendingOffset >= pending.size()) {
      /* the sound of the file that the decoder has given is taken */
      {
        std::lock_guard<std::mutex> guard(context->lock);
        pending.swap(context->samples);
        context->samples.clear();
      }
      pendingOffset = 0;

      if (pending.empty()) {
        if (decoderDone) {
          std::lock_guard<std::mutex> guard(g_state().lock);
          g_state().finished = true;
          break;
        }

        /*
          There is nothing to write out, so more of the file is decoded.
          The decoder is asked for one frame at a time.
        */
        FLAC__StreamDecoder *decoder = nullptr;
        {
          std::lock_guard<std::mutex> guard(g_state().lock);
          decoder = g_state().decoderOpen ? g_state().decoder : nullptr;
        }

        if (!decoder) {
          std::lock_guard<std::mutex> guard(g_state().lock);
          g_state().finished = true;
          break;
        }

        FLAC__stream_decoder_process_single(decoder);

        const FLAC__StreamDecoderState decoderState =
            FLAC__stream_decoder_get_state(decoder);

        if (decoderState == FLAC__STREAM_DECODER_END_OF_STREAM ||
            decoderState == FLAC__STREAM_DECODER_ABORTED) {
          {
            std::lock_guard<std::mutex> guard(g_state().lock);
            g_state().finished = true;
          }

          /*
            The decoder cannot go on: the song is over.  The sound of the
            last frame is written out first.
          */
          atEnd = true;
          decoderDone = true;
          continue;
        }

        continue;
      }
    }

    /* the output plugin tells us how much it can take, we never block on it */
    int canWrite = out->CanWrite();
    if (canWrite <= 0) {
      std::this_thread::sleep_for(std::chrono::milliseconds(5));
      continue;
    }

    /*
      The sound of the file is changed into what the player wants, when it
      is not already in it.  The sound that is changed is put into its own
      place, so that the place of the sound in the file is not lost.
    */
    size_t samples = pending.size() - pendingOffset;
    const int16_t *source = &pending[pendingOffset];

    if (converting) {
      const int frames = (int)(samples / (size_t)fileChannels);
      const double slowest = (fileRate < kOutputRate) ? fileRate : (double)kOutputRate;
      const int capacity = (int)(frames * (double)kOutputRate / slowest) + 8;

      converted.assign((size_t)capacity * kOutputChannels, 0);
      const int outFrames = converter.convert(source, frames, converted.data(), capacity);
      samples = (size_t)outFrames * kOutputChannels;
      source = converted.data();

      /* the sound of the file that was changed is done with */
      pendingOffset += frames * (size_t)fileChannels;
    }

    if (samples == 0) {
      continue;
    }

    if (samples > (size_t)(kMaxWriteBytes / 2))
      samples = (size_t)(kMaxWriteBytes / 2);
    if ((size_t)canWrite < samples * 2)
      samples = (size_t)canWrite / 2;
    if (samples == 0) {
      std::this_thread::sleep_for(std::chrono::milliseconds(5));
      continue;
    }

    /*
      The player can change the samples before they are played, that is
      what the equalizer of the player does.
    */
    if (g_module.dsp_isactive && g_module.dsp_isactive() && g_module.dsp_dosamples) {
      const int frames = (int)(samples / kOutputChannels);
      const int done = g_module.dsp_dosamples((short int *)source, frames, 16,
                                              kOutputChannels, kOutputRate);
      if (done > 0 && (size_t)done <= (size_t)frames)
        samples = (size_t)done * kOutputChannels;
    }

    const int written = out->Write((char *)source, (int)(samples * 2));
    if (written == 0) {
      if (!converting)
        pendingOffset += samples;
      std::this_thread::sleep_for(std::chrono::milliseconds(1));
    } else {
      std::this_thread::sleep_for(std::chrono::milliseconds(5));
    }
  }

  /*
    The player is told that the song is over, when this thread read the
    whole song and no other song was played while it did.
  */
  if (atEnd)
  {
    bool current = false;
    {
      std::lock_guard<std::mutex> guard(g_state().lock);
      current = (generation == g_state().generation);
    }

    if (current && g_module.SongOver)
      g_module.SongOver();
  }
}

/* ------------------------------------------------------------------ */
/* the Winamp interface                                                */
/* ------------------------------------------------------------------ */

void configPlugin(HWND hwndParent) {}

void aboutPlugin(HWND hwndParent) {}

int initPlugin()
{
  return IN_INIT_SUCCESS;
}

void quitPlugin()
{
  stopWorker();

  /*
    The thread that is opening a file is waited for here, so that the
    plugin can be let go of safely.
  */
  {
    std::unique_lock<std::mutex> lock(g_state().lock);
    g_state().changed.wait(lock, [] { return !g_state().opening; });
  }

  closeFile();
}

void getFileInfo(const in_char *file, in_char *title, int *lengthInMs)
{
  std::wstring path;
  int length = -1;
  std::wstring name;

  if (file) {
    path = file;

    /*
      The file is opened once, and the time of the song and the name of it
      come out of it.
    */
    FILE *handle = fopen(utf8FromWide(file).c_str(), "rb");
    if (handle) {
      FLAC__StreamDecoder *decoder = FLAC__stream_decoder_new();
      if (decoder) {
        DecodeContext context;
        context.file = handle;
        context.channels = 0;
        context.rate = 0;
        context.totalSamples = 0;
        context.failed = false;

        /*
          The names of a song are in the comments of the file, so the
          decoder has to be told to give them.
        */
        FLAC__stream_decoder_set_metadata_respond(decoder, FLAC__METADATA_TYPE_VORBIS_COMMENT);

        const FLAC__StreamDecoderInitStatus status =
            FLAC__stream_decoder_init_stream(decoder, readCallback, seekCallback,
                                             tellCallback, lengthCallback, eofCallback,
                                             writeCallback, metadataCallback,
                                             errorCallback, &context);

        if (status == FLAC__STREAM_DECODER_INIT_STATUS_OK) {
          /* the metadata of the file is read, the sound of it is not */
          FLAC__stream_decoder_process_until_end_of_metadata(decoder);

          {
            std::lock_guard<std::mutex> guard(context.lock);
            if (context.rate > 0 && context.totalSamples > 0)
              length = (int)((double)context.totalSamples * 1000.0 / (double)context.rate);

            name = context.title;
          }
        }

        FLAC__stream_decoder_finish(decoder);
        FLAC__stream_decoder_delete(decoder);
      }

      fclose(handle);
    }
  } else {
    std::lock_guard<std::mutex> guard(g_state().lock);
    path = g_state().widePath;
    length = g_state().lengthMs;
    name = g_state().title;
  }

  if (lengthInMs)
    *lengthInMs = length;

  if (title) {
    if (name.empty())
      name = nameOfFile(path);

    wcsncpy(title, name.c_str(), GETFILEINFO_TITLE_LENGTH - 1);
    title[GETFILEINFO_TITLE_LENGTH - 1] = 0;
  }
}

int infoBox(const in_char *file, HWND hwndParent)
{
  return 0;
}

int isOurFile(const in_char *fn)
{
  if (!fn)
    return 0;

  /*
    A file of the flac begins with the mark of the flac.
  */
  FILE *file = fopen(utf8FromWide(fn).c_str(), "rb");
  if (!file)
    return 0;

  char mark[4] = {0};
  const size_t read = fread(mark, 1, 4, file);
  fclose(file);

  if (read != 4 || memcmp(mark, "fLaC", 4) != 0)
    return 0;

  return 1;
}

int playFile(const in_char *fn)
{
  if (!fn)
    return -1;

  const std::string path = utf8FromWide(fn);
  if (path.empty())
    return -1;

  stopWorker();
  closeFile();

  /*
    The sound of the song before is still in the output plugin, so it is
    emptied, and the clock of the output plugin starts again at zero.
  */
  if (g_module.outMod)
    g_module.outMod->Flush(0);

  /*
    The song has to be there, so that the player can say at once that it
    cannot be played.  The opening of the file is left to the thread of
    the sound: the plugins of the client of windows do it that way too,
    and the player is not held up by a file that is slow to open.
  */
  {
    struct stat info;
    if (stat(path.c_str(), &info) != 0)
      return -1;
  }

  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    g_state().file = nullptr;
    g_state().decoderOpen = false;
    g_state().path = path;
    g_state().widePath = fn;
    g_state().title.clear();
    g_state().lengthMs = 0;
    g_state().bitrate = 0;
    g_state().sampleRate = 0;
    g_state().fileRate = 0;
    g_state().fileChannels = 0;
    g_state().finished = false;
    g_state().paused = false;
    g_state().openFailed = false;
    g_state().opening = true;
    g_state().workerRunning = true;

    /* a thread that is still opening the song before is let go of */
    g_state().generation++;
  }

  /* the thread of the sound opens the file and plays it */
  startWorker();
  return 0;
}

void pauseStream()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  g_state().paused = true;

  /*
    The sound that is already in the buffer of the output has to stop
    too, or the time of the song would go on while it is paused.
  */
  if (g_module.outMod)
    g_module.outMod->Pause(1);
}

void unpauseStream()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  g_state().paused = false;

  if (g_module.outMod)
    g_module.outMod->Pause(0);
}

int isPaused()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  return g_state().paused ? 1 : 0;
}

void stopStream()
{
  stopWorker();
  closeFile();

  /*
    The output plugin still has the sound that was written into it, so it
    is emptied, or the song would go on for a while after it is
    stopped.
  */
  if (g_module.outMod)
    g_module.outMod->Flush(0);
}

int getLength()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  return g_state().lengthMs;
}

/*
  The time of the song is the time the sound of the output plugin has
  been playing.  The clock of the output plugin is emptied when another
  song is played, so that the time of the song starts at zero again.
*/
int getOutputTime()
{
  if (!g_module.outMod)
    return 0;
  return g_module.outMod->GetOutputTime();
}

void setOutputTime(int timeInMs)
{
  /* the thread has to be stopped, the file is reopened and seeked */
  stopWorker();

  std::string path;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    path = g_state().path;
  }
  if (path.empty())
    return;

  OpenedFile opened;
  if (!openForPlayback(path, &opened))
  {
    /* the file cannot be read again, so the song goes on where it was */
    {
      std::lock_guard<std::mutex> guard(g_state().lock);
      g_state().workerRunning = true;

      /* a thread that is still opening the file is let go of */
      g_state().generation++;
    }
    startWorker();
    return;
  }

  /* the place of the sound in the file is in the samples of it */
  if (opened.fileRate > 0) {
    const FLAC__uint64 sample =
        (FLAC__uint64)(timeInMs * opened.fileRate / 1000.0);
    FLAC__stream_decoder_seek_absolute(opened.decoder, sample);
  }

  if (g_module.outMod)
    g_module.outMod->Flush(timeInMs);

  {
    std::lock_guard<std::mutex> guard(g_state().lock);

    /* the file that was open is let go of */
    if (g_state().decoderOpen) {
      FLAC__stream_decoder_finish(g_state().decoder);
      FLAC__stream_decoder_delete(g_state().decoder);
    }
    if (g_state().file)
      fclose(g_state().file);
    delete g_state().context;

    g_state().file = opened.file;
    g_state().decoder = opened.decoder;
    g_state().context = opened.context;
    g_state().decoderOpen = true;
    g_state().title = opened.title;
    g_state().lengthMs = opened.lengthMs;
    g_state().bitrate = opened.bitrate;
    g_state().sampleRate = opened.sampleRate;
    g_state().fileRate = opened.fileRate;
    g_state().fileChannels = opened.fileChannels;
    g_state().finished = false;
    g_state().workerRunning = true;

    /* a thread that is still opening the file is let go of */
    g_state().generation++;
  }

  startWorker();
}

void setVolume(int volume)
{
  if (g_module.outMod)
    g_module.outMod->SetVolume(volume);
}

void setPan(int pan)
{
  if (g_module.outMod)
    g_module.outMod->SetPan(pan);
}

/*
  The player makes the spectrum of the sound out of the samples that it
  plays and it runs the effects of the sound with the libraries of its
  own, so the plugin has no visualisation and no effect of its own to
  fill in.  The entries below are the ones that the interface of the
  plugin has, and they do nothing.
*/
void savsaInit(int maxlatencyInMs, int srate) {}
void savsaDeInit() {}
void saAddPCMData(void *pcmData, int nch, int bps, int timestamp) {}
int saGetMode() { return 0; }
int saAdd(void *data, int timestamp, int csa) { return 0; }
void vsaAddPCMData(void *pcmData, int nch, int bps, int timestamp) {}
int vsaGetMode(int *specNch, int *waveNch) { return 0; }
int vsaAdd(void *data, int timestamp) { return 0; }
void vsaSetInfo(int srate, int nch) {}

int dspIsActive() { return 0; }
int dspDoSamples(short int *samples, int numSamples, int bps, int nch, int srate) { return 0; }
void eqSet(int on, char data[10], int preamp) {}

void setInfo(int bitrate, int srate, int stereo, int synched)
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  g_state().infoBitrate = bitrate;
  g_state().infoSampleRate = srate;
}

char kFileExtensions[] =
    "flac\0FLAC\0"
    "fla\0FLAC\0"
    "\0";

In_Module g_module = {
    IN_VER_EOF,
    (char *)L"in_flac - FLAC decoder v1.0",
    0,                     /* hMainWindow */
    0,                     /* hDllInstance */
    kFileExtensions,
    1,                     /* is_seekable */
    IN_MODULE_FLAG_USES_OUTPUT_PLUGIN,
    configPlugin,
    aboutPlugin,
    initPlugin,
    quitPlugin,
    getFileInfo,
    infoBox,
    isOurFile,
    playFile,
    pauseStream,
    unpauseStream,
    isPaused,
    stopStream,
    getLength,
    getOutputTime,
    setOutputTime,
    setVolume,
    setPan,
    savsaInit,
    savsaDeInit,
    saAddPCMData,
    saGetMode,
    saAdd,
    vsaAddPCMData,
    vsaGetMode,
    vsaAdd,
    vsaSetInfo,
    dspIsActive,
    dspDoSamples,
    eqSet,
    setInfo,
    0                      /* outMod, filled in by the core */
};

} /* namespace */

/* ------------------------------------------------------------------ */
/* the exports                                                         */
/* ------------------------------------------------------------------ */

extern "C" WASABI_PLUGIN_EXPORT In_Module * winampGetInModule2()
{
  return &g_module;
}

extern "C" WASABI_PLUGIN_EXPORT int winampGetBitrate()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  return g_state().bitrate ? g_state().bitrate : g_state().infoBitrate;
}

extern "C" WASABI_PLUGIN_EXPORT int winampGetSampleRate()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  return g_state().sampleRate ? g_state().sampleRate : g_state().infoSampleRate;
}
