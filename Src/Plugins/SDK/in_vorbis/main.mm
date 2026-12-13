/*
  in_vorbis - an input plugin that reads the songs of the ogg.

  The songs of the ogg are read with the library of the vorbis, the same
  way the plugin of the client of windows reads them.  The frames are
  pushed into the output plugin as 16 bit stereo PCM at 44100 Hz, which
  is the format the player core opens the output with.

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

#include <vorbis/codec.h>
#include <vorbis/vorbisfile.h>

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
const int kOutputBytesPerFrame = kOutputChannels * 2;

/* the player never writes more than this in one go */
const int kMaxWriteBytes = 8192;

/* how many frames are decoded at once */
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
/* the file of the vorbis                                              */
/* ------------------------------------------------------------------ */

/*
  The library of the vorbis reads the file with the calls of these
  functions.
  The function that reads the sound is the one of the system, the same
  way the library of the vorbis uses it when the file is a file of the
  system.
*/
int seekCallback(void *data, ogg_int64_t offset, int whence)
{
  FILE *file = (FILE *)data;
  if (!file)
    return -1;

  if (fseek(file, (long)offset, whence) != 0)
    return -1;

  return 0;
}

int closeCallback(void *data)
{
  FILE *file = (FILE *)data;
  if (!file)
    return 0;

  fclose(file);
  return 0;
}

long tellCallback(void *data)
{
  FILE *file = (FILE *)data;
  if (!file)
    return -1;

  return ftell(file);
}

const ov_callbacks g_callbacks = {
  (size_t (*)(void *, size_t, size_t, void *))fread,
  (int (*)(void *, ogg_int64_t, int))seekCallback,
  (int (*)(void *))closeCallback,
  (long (*)(void *))tellCallback
};

/*
  The name of the song comes out of the comments of the file.
*/
std::wstring titleOfFile(OggVorbis_File *file, const std::wstring &path)
{
  vorbis_comment *comment = ov_comment(file, -1);
  if (comment)
  {
    std::wstring title;
    std::wstring artist;

    for (int i = 0; i < comment->comments; i++)
    {
      const char *entry = comment->user_comments[i];
      if (!entry)
        continue;

      if (strncasecmp(entry, "TITLE=", 6) == 0)
        title = wideFromUtf8(entry + 6);
      else if (strncasecmp(entry, "ARTIST=", 7) == 0)
        artist = wideFromUtf8(entry + 7);
    }

    /*
      The name of the song is the one who made it and the name of it.
    */
    if (!title.empty())
    {
      if (!artist.empty())
        return artist + L" - " + title;
      return title;
    }
  }

  /* the name of the file without the directory and without the extension */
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
  OggVorbis_File vorbis;
  bool vorbisOpen;
  std::string path;
  std::wstring widePath;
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
      vorbisOpen(false), lengthMs(0), bitrate(0), sampleRate(0),
      infoBitrate(0), infoSampleRate(0), fileRate(0), fileChannels(0) {}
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
  /*
    The library of the vorbis closes the file when it is let go, so there
    is nothing more to do with it.
  */
  std::lock_guard<std::mutex> guard(g_state().lock);

  /* a thread that is let go of does not tell the player that the song is over */
  g_state().generation++;

  if (g_state().vorbisOpen)
    ov_clear(&g_state().vorbis);

  g_state().vorbisOpen = false;
  g_state().file = nullptr;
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
  OggVorbis_File vorbis;
  double fileRate;
  int fileChannels;
  int lengthMs;
  int bitrate;
  int sampleRate;

  OpenedFile()
    : vorbis{}, file(nullptr), fileRate(0), fileChannels(0), lengthMs(0),
      bitrate(0), sampleRate(0) {}
};

bool openForPlayback(const std::string &path, OpenedFile *opened)
{
  FILE *file = fopen(path.c_str(), "rb");
  if (!file)
    return false;

  OggVorbis_File vorbis;
  int openResult = ov_open_callbacks(file, &vorbis, nullptr, 0, g_callbacks);
  if (openResult != 0) {
    fclose(file);
    return false;
  }

  vorbis_info *info = ov_info(&vorbis, -1);
  if (!info || info->channels <= 0 || info->rate <= 0) {
    fprintf(stderr, "DEBUG info: %p channels=%d\n", (void *)info, info ? info->channels : -1);
    ov_clear(&vorbis);
    return false;
  }

  opened->file = file;
  opened->vorbis = vorbis;
  opened->fileRate = info->rate;
  opened->fileChannels = info->channels;
  opened->sampleRate = (int)info->rate;

  const double seconds = ov_time_total(&vorbis, -1);
  opened->lengthMs = (seconds > 0) ? (int)(seconds * 1000) : 0;

  /* the rate of the sound of the file comes out of its size and its time */
  struct stat info_stat;
  if (stat(path.c_str(), &info_stat) == 0 && seconds > 0)
    opened->bitrate = (int)((double)info_stat.st_size * 8.0 / seconds / 1000.0);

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
        ov_clear(&opened.vorbis);
        if (opened.file)
          fclose(opened.file);
      }

      return;
    }

    g_state().opening = false;

    if (openedOk && g_state().workerRunning)
    {
      wanted = true;
      g_state().file = opened.file;
      g_state().vorbis = opened.vorbis;
      g_state().vorbisOpen = true;
      g_state().lengthMs = opened.lengthMs;
      g_state().bitrate = opened.bitrate;
      g_state().sampleRate = opened.sampleRate;
      g_state().fileRate = opened.fileRate;
      g_state().fileChannels = opened.fileChannels;
    }
    else if (openedOk)
    {
      /* the song was changed while the file was opening */
      ov_clear(&opened.vorbis);
      if (opened.file)
        fclose(opened.file);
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
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    fileChannels = g_state().fileChannels;
    fileRate = g_state().fileRate;
  }

  const bool converting = (fileChannels != kOutputChannels) || (fileRate != kOutputRate);

  /* the file has been read to its end by this thread */
  bool atEnd = false;

  PcmConverter converter;
  if (converting)
    converter.configure(fileRate, fileChannels);

  std::vector<int16_t> input((size_t)kReadFrames * (fileChannels > 0 ? fileChannels : kOutputChannels));
  std::vector<int16_t> converted;
  std::vector<int16_t> pending;
  size_t pendingOffset = 0;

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
      const int wanted = (int)(sizeof(int16_t) * (long)kReadFrames * (long)fileChannels);
      long read = 0;
      bool done = false;

      {
        std::lock_guard<std::mutex> guard(g_state().lock);
        if (!g_state().vorbisOpen)
          break;

        /*
          The library of the vorbis keeps its own state, so the one that
          is kept in the state of the plugin is read, not a copy of it.
        */
        read = ov_read(&g_state().vorbis, (char *)input.data(), (int)wanted, 0, 2, 1, nullptr);
        if (read <= 0)
          done = true;
      }

      if (done) {
        {
          std::lock_guard<std::mutex> guard(g_state().lock);
          g_state().finished = true;
        }

        /* the library gives no sound when the file is read to its end, and less than nothing when it is broken */
        atEnd = true;
        break;
      }

      const int frames = (int)(read / (long)(sizeof(int16_t) * fileChannels));
      if (frames <= 0) {
        {
          std::lock_guard<std::mutex> guard(g_state().lock);
          g_state().finished = true;
        }

        /* the last part of the file has less than a frame of sound */
        atEnd = true;
        break;
      }

      if (converting) {
        /* upsampling makes more frames than we read */
        const double slowest = (fileRate < kOutputRate) ? fileRate : (double)kOutputRate;
        const int capacity = (int)(kReadFrames * (double)kOutputRate / slowest) + 8;
        converted.assign((size_t)capacity * kOutputChannels, 0);
        const int outFrames = converter.convert(input.data(), frames, converted.data(), capacity);
        pending.assign(converted.begin(), converted.begin() + (size_t)outFrames * kOutputChannels);
      } else {
        pending.assign(input.begin(), input.begin() + (size_t)frames * fileChannels);
      }
      pendingOffset = 0;
    }

    /* the output plugin tells us how much it can take, we never block on it */
    int canWrite = out->CanWrite();
    if (canWrite <= 0) {
      std::this_thread::sleep_for(std::chrono::milliseconds(5));
      continue;
    }

    size_t samples = pending.size() - pendingOffset;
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
      const int done = g_module.dsp_dosamples(&pending[pendingOffset], frames, 16,
                                              kOutputChannels, kOutputRate);
      if (done > 0 && (size_t)done <= (size_t)frames)
        samples = (size_t)done * kOutputChannels;
    }

    const int written = out->Write((char *)&pending[pendingOffset], (int)(samples * 2));
    if (written == 0)
      pendingOffset += samples;
    else
      std::this_thread::sleep_for(std::chrono::milliseconds(5));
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
      OggVorbis_File vorbis;
      if (ov_open_callbacks(handle, &vorbis, nullptr, 0, g_callbacks) == 0) {
        const double seconds = ov_time_total(&vorbis, -1);
        if (seconds > 0)
          length = (int)(seconds * 1000);

        if (title)
          name = titleOfFile(&vorbis, path);

        ov_clear(&vorbis);
      } else {
        fclose(handle);
      }
    }
  } else {
    std::lock_guard<std::mutex> guard(g_state().lock);
    path = g_state().widePath;
    length = g_state().lengthMs;

    if (title && g_state().vorbisOpen)
      name = titleOfFile(&g_state().vorbis, g_state().widePath);
  }

  if (lengthInMs)
    *lengthInMs = length;

  if (title) {
    if (name.empty()) {
      /* the name of the file without the directory and without the extension */
      size_t start = path.find_last_of(L"/\\");
      start = (start == std::wstring::npos) ? 0 : start + 1;
      size_t end = path.find_last_of(L'.');
      if (end == std::wstring::npos || end < start)
        end = path.size();

      name = path.substr(start, end - start);
    }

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

  FILE *file = fopen(utf8FromWide(fn).c_str(), "rb");
  if (!file)
    return 0;

  OggVorbis_File vorbis;
  if (ov_open_callbacks(file, &vorbis, nullptr, 0, g_callbacks) != 0) {
    fclose(file);
    return 0;
  }

  ov_clear(&vorbis);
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
    g_state().vorbisOpen = false;
    g_state().path = path;
    g_state().widePath = fn;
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

  ov_time_seek(&opened.vorbis, (double)timeInMs / 1000.0);

  if (g_module.outMod)
    g_module.outMod->Flush(timeInMs);

  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    if (g_state().vorbisOpen)
      ov_clear(&g_state().vorbis);

    g_state().file = opened.file;
    g_state().vorbis = opened.vorbis;
    g_state().vorbisOpen = true;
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
    "ogg\0Ogg Vorbis\0"
    "oga\0Ogg Vorbis\0"
    "\0";

In_Module g_module = {
    IN_VER_EOF,
    (char *)L"in_vorbis - Ogg Vorbis decoder v1.0",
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
