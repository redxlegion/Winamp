/*
  in_mac - an input plugin that decodes audio files with AudioToolbox.

  Everything macOS understands can be played: mp3, m4a/aac, alac, wav, aiff,
  caf and so on.  The decoded frames are pushed into the output plugin as
  16 bit stereo PCM at 44100 Hz, which is the format the player core opens
  the output with.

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
#include "../../winamp/in.h"

#include "../../../Winamp/config/config.h"
#include "../../../Winamp/config/settings.h"

#import <Foundation/Foundation.h>

#include <AudioToolbox/AudioToolbox.h>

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

#include <pthread.h>
#include <sys/qos.h>
#include <sys/stat.h>

/* macOS 27 renamed the channel count of AudioStreamBasicDescription and
   dropped the writing flag of ExtAudioFileOpenURL, so the few places that
   touch them go through these helpers. */
#ifdef __MAC_27_0
#define IN_MAC_AUDIO_TOOLBOX_27 1
#endif

namespace {

const int kOutputRate = 44100;
const int kOutputChannels = 2;
const int kOutputBytesPerFrame = kOutputChannels * 2;

/* the player never writes more than this in one go */
const int kMaxWriteBytes = 8192;

/* how many frames are decoded at once */
const int kReadFrames = 2048;

void setChannelCount(AudioStreamBasicDescription &format, UInt32 channels)
{
#ifdef IN_MAC_AUDIO_TOOLBOX_27
  format.mChannelsPerFrame = channels;
#else
  format.mChannels = channels;
#endif
}

UInt32 getChannelCount(const AudioStreamBasicDescription &format)
{
#ifdef IN_MAC_AUDIO_TOOLBOX_27
  return format.mChannelsPerFrame;
#else
  return format.mChannels;
#endif
}

/* ------------------------------------------------------------------ */
/* text helpers                                                        */
/* ------------------------------------------------------------------ */

std::string utf8FromWide(const wchar_t *text)
{
  std::string out;
  if (!text)
    return out;

  for (const wchar_t *p = text; *p; ++p) {
    uint32_t c = (uint32_t)*p;
    if (c >= 0xD800 && c <= 0xDBFF && p[1] >= 0xDC00 && p[1] <= 0xDFFF) {
      uint32_t low = (uint32_t)p[1];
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

/* ------------------------------------------------------------------ */
/* AudioToolbox helpers                                                */
/* ------------------------------------------------------------------ */

/*
  The kind of the file, in small letters.  The name of the file is the
  only thing that tells the kinds of the files apart here.
*/
std::string extensionOf(const std::string &path)
{
  size_t dot = path.find_last_of('.');
  if (dot == std::string::npos)
    return std::string();

  std::string extension;
  for (size_t at = dot + 1; at < path.size(); at++)
  {
    char letter = path[at];
    if (letter >= 'A' && letter <= 'Z')
      letter = (char)(letter - 'A' + 'a');

    extension += letter;
  }

  return extension;
}

/*
  A shortcut of the finder is a file that points at another file, and the
  song that is in it is the song of the file it points at.
*/
std::string resolveShortcut(const std::string &path)
{
  if (path.empty())
    return path;

  NSString *name = [[NSString alloc] initWithBytes:path.c_str()
                                            length:path.size()
                                          encoding:NSUTF8StringEncoding];
  if (!name)
    return path;

  NSURL *url = [NSURL fileURLWithPath:name];
  if (!url)
    return path;

  /*
    The shortcut is the file that the system says is a shortcut of the
    finder.  A file that is not a shortcut is the file itself.
  */
  NSError *error = nil;
  id value = nil;
  if (![url getResourceValue:&value forKey:NSURLIsAliasFileKey error:&error] ||
      ![value boolValue])
    return path;

  NSURL *target = [NSURL URLByResolvingAliasFileAtURL:url options:0 error:&error];
  if (!target)
    return path;

  const char *resolved = target.fileSystemRepresentation;
  if (!resolved)
    return path;

  return std::string(resolved);
}

bool openExtAudioFile(const std::string &path, ExtAudioFileRef *out)
{
  /* the song of a shortcut of the finder is the song of the file of it */
  const std::string real = resolveShortcut(path);

  CFURLRef url = CFURLCreateFromFileSystemRepresentation(kCFAllocatorDefault,
      (const UInt8 *)real.c_str(), (CFIndex)real.size(), false);
  if (!url)
    return false;

  ExtAudioFileRef file = nullptr;
#ifdef IN_MAC_AUDIO_TOOLBOX_27
  OSStatus err = ExtAudioFileOpenURL(url, &file);
#else
  OSStatus err = ExtAudioFileOpenURL(url, false, &file);
#endif
  CFRelease(url);

  if (err != noErr || !file)
    return false;

  *out = file;
  return true;
}

/* the client format is the format the frames are read in */
bool applyClientFormat(ExtAudioFileRef file, double rate, int channels)
{
  AudioStreamBasicDescription format;
  memset(&format, 0, sizeof(format));
  format.mSampleRate = rate;
  format.mFormatID = kAudioFormatLinearPCM;
  format.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
  format.mBitsPerChannel = 16;
  setChannelCount(format, (UInt32)channels);
  format.mFramesPerPacket = 1;
  format.mBytesPerFrame = (UInt32)(channels * 2);
  format.mBytesPerPacket = format.mBytesPerFrame;

  OSStatus err = ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat,
      sizeof(format), &format);
  return err == noErr;
}

void fileFormat(ExtAudioFileRef file, double *rate, int *channels)
{
  AudioStreamBasicDescription format;
  UInt32 size = sizeof(format);
  if (ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileDataFormat, &size, &format) == noErr) {
    *rate = format.mSampleRate;
    *channels = (int)getChannelCount(format);
  }
}

int fileDurationMs(ExtAudioFileRef file)
{
  AudioFileID audioFile = 0;
  UInt32 size = sizeof(AudioFileID);
  if (ExtAudioFileGetProperty(file, kExtAudioFileProperty_AudioFile, &size, (void *)&audioFile) == noErr) {
    Float64 seconds = 0;
    size = sizeof(seconds);
    if (AudioFileGetProperty(audioFile, kAudioFilePropertyEstimatedDuration, &size, &seconds) == noErr &&
        seconds > 0)
      return (int)lround(seconds * 1000.0);
  }
  return 0;
}

int fileBitrateKbps(const std::string &path, int durationMs)
{
  struct stat info;
  if (durationMs <= 0)
    return 0;
  if (stat(path.c_str(), &info) != 0)
    return 0;
  return (int)((double)info.st_size * 8.0 / (double)durationMs);
}

/* ------------------------------------------------------------------ */
/* the fallback converter                                              */
/* ------------------------------------------------------------------ */

/* AudioToolbox converts the file to the format of the player for almost
   every file, but when it refuses we decode the file in its own format and
   resample and downmix the frames here. */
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
  /* the number of the song that is played: a thread that was let go of
     leaves the state alone when it is not the one of its song */
  unsigned int generation;
  ExtAudioFileRef file;
  std::string path;
  std::wstring widePath;
  int lengthMs;
  int bitrate;
  int sampleRate;
  int infoBitrate;
  int infoSampleRate;
  double clientRate;
  int clientChannels;

  PluginState()
    : workerRunning(false), paused(false), finished(false), opening(false),
      openFailed(false), generation(0), file(nullptr),
      lengthMs(0), bitrate(0), sampleRate(0), infoBitrate(0), infoSampleRate(0),
      clientRate(kOutputRate), clientChannels(kOutputChannels) {}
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
  ExtAudioFileRef file = nullptr;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);

    /* a thread that is let go of does not tell the player that the song is over */
    g_state().generation++;

    file = g_state().file;
    g_state().file = nullptr;
  }
  if (file)
    ExtAudioFileDispose(file);
}

/*
  The priority of the thread that plays the sound.  The sound is written out with the priority of the user
  of the system, so that it is not late.
*/
void SetPriorityOfThread()
{
  Config config;
  config.open();

  int priority = config.getInt(SETTINGS_SECTION_PLAYER, "thread_priority", 2);
  if (priority < 0) priority = 0;
  if (priority > 2) priority = 2;

  qos_class_t kind = QOS_CLASS_USER_INTERACTIVE;
  if (priority == 0)
    kind = QOS_CLASS_UTILITY;
  else if (priority == 1)
    kind = QOS_CLASS_USER_INITIATED;

  pthread_set_qos_class_self_np(kind, 0);
}

void startWorker()
{
  std::lock_guard<std::mutex> guard(g_state().lock);
  g_state().worker = std::thread(decodeWorker);

  SetPriorityOfThread();
}

/* ------------------------------------------------------------------ */
/* the file that is opened for the sound                               */
/* ------------------------------------------------------------------ */

struct OpenedFile {
  ExtAudioFileRef file;
  double clientRate;
  int clientChannels;
  int fileChannels;
  int lengthMs;
  int bitrate;
  int sampleRate;

  OpenedFile()
    : file(nullptr), clientRate(kOutputRate), clientChannels(kOutputChannels),
      fileChannels(0), lengthMs(0), bitrate(0), sampleRate(0) {}
};

/* the file is opened for the sound */
bool openForPlayback(const std::string &path, OpenedFile *opened);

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
        ExtAudioFileDispose(opened.file);

      return;
    }

    g_state().opening = false;

    if (openedOk && g_state().workerRunning)
    {
      wanted = true;
      g_state().file = opened.file;
      g_state().lengthMs = opened.lengthMs;
      g_state().bitrate = opened.bitrate;
      g_state().sampleRate = opened.sampleRate;
      g_state().clientRate = opened.clientRate;
      g_state().clientChannels = opened.clientChannels;
    }
    else if (!openedOk)
    {
      /* the song cannot be played */
      g_state().openFailed = true;
      g_state().finished = true;
    }
  }

  g_state().changed.notify_all();

  if (!openedOk)
    return;

  if (!wanted)
  {
    /* the song was changed while the file was opening: the file is let go of */
    ExtAudioFileDispose(opened.file);
    return;
  }

  /* the player is told what the song is */
  if (g_module.SetInfo)
    g_module.SetInfo(opened.bitrate, opened.sampleRate, opened.fileChannels, 0);

  int clientChannels = kOutputChannels;
  double clientRate = kOutputRate;
  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    clientChannels = g_state().clientChannels;
    clientRate = g_state().clientRate;
  }
  if (clientChannels <= 0)
    clientChannels = kOutputChannels;

  const bool converting = (clientChannels != kOutputChannels) || (clientRate != kOutputRate);

  PcmConverter converter;
  if (converting)
    converter.configure(clientRate, clientChannels);

  std::vector<int16_t> input((size_t)kReadFrames * clientChannels);
  std::vector<int16_t> converted;
  std::vector<int16_t> pending;
  size_t pendingOffset = 0;

  /* the file has been read to its end by this thread */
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
      ExtAudioFileRef file = nullptr;
      {
        std::lock_guard<std::mutex> guard(g_state().lock);
        file = g_state().file;
      }
      if (!file)
        break;

      AudioBufferList bufferList;
      bufferList.mNumberBuffers = 1;
      bufferList.mBuffers[0].mNumberChannels = (UInt32)clientChannels;
      bufferList.mBuffers[0].mDataByteSize = (UInt32)(kReadFrames * clientChannels * 2);
      bufferList.mBuffers[0].mData = input.data();

      UInt32 frames = (UInt32)kReadFrames;
      OSStatus err = ExtAudioFileRead(file, &frames, &bufferList);
      if (err != noErr || frames == 0) {
        {
          std::lock_guard<std::mutex> guard(g_state().lock);
          g_state().finished = true;
        }

        /* the file gives no sound when it is read to its end, or it cannot be read any more */
        atEnd = true;
        break;
      }

      if (converting) {
        /* upsampling makes more frames than we read */
        const double slowest = (clientRate < kOutputRate) ? clientRate : (double)kOutputRate;
        const int capacity = (int)(kReadFrames * (double)kOutputRate / slowest) + 8;
        converted.assign((size_t)capacity * kOutputChannels, 0);
        const int outFrames = converter.convert(input.data(), (int)frames, converted.data(), capacity);
        pending.assign(converted.begin(), converted.begin() + (size_t)outFrames * kOutputChannels);
      } else {
        pending.assign(input.begin(), input.begin() + (size_t)frames * clientChannels);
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
      what the equalizer of the player does.  The core of the player
      fills in the entry points of the interface, so they are only there
      when the player is the one that asks for the samples.

      The number of the samples that is given to the player is the number
      of the samples of one channel.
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
/* opening a file for playback                                         */
/* ------------------------------------------------------------------ */

bool openForPlayback(const std::string &path, OpenedFile *opened)
{
  ExtAudioFileRef file = nullptr;
  if (!openExtAudioFile(path, &file))
    return false;

  double rate = 0;
  int channels = 0;
  fileFormat(file, &rate, &channels);
  if (channels <= 0)
    channels = kOutputChannels;
  if (rate <= 0)
    rate = kOutputRate;

  /* the player wants 44100 Hz stereo, that is what we decode to */
  if (applyClientFormat(file, kOutputRate, kOutputChannels)) {
    opened->clientRate = kOutputRate;
    opened->clientChannels = kOutputChannels;
  } else if (applyClientFormat(file, rate, channels)) {
    /* AudioToolbox would not convert the file, we do it ourselves */
    opened->clientRate = rate;
    opened->clientChannels = channels;
  } else {
    ExtAudioFileDispose(file);
    return false;
  }

  opened->file = file;
  opened->fileChannels = channels;
  opened->lengthMs = fileDurationMs(file);
  opened->bitrate = fileBitrateKbps(path, opened->lengthMs);
  opened->sampleRate = (int)(rate > 0 ? rate : 0);
  return true;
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

  if (file) {
    path = file;
    ExtAudioFileRef handle = nullptr;
    if (openExtAudioFile(utf8FromWide(file), &handle)) {
      length = fileDurationMs(handle);
      ExtAudioFileDispose(handle);
    }
  } else {
    std::lock_guard<std::mutex> guard(g_state().lock);
    path = g_state().widePath;
    length = g_state().lengthMs;
  }

  if (lengthInMs)
    *lengthInMs = length;

  if (title) {
    /*
      The name of the song is the name of the file without the directory
      of it and without the ending of it.  The names of the tags of the
      file are read by the player itself, for it knows the way the name of
      a song is to be written.
    */
    std::wstring name;

    size_t start = path.find_last_of(L"/\\");
    start = (start == std::wstring::npos) ? 0 : start + 1;
    size_t end = path.find_last_of(L'.');
    if (end == std::wstring::npos || end < start)
      end = path.size();

    name = path.substr(start, end - start);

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
    The ogg is read with the plugin of the ogg, with the plugin of the vorbis.  The system can open
    an ogg as well, but the plugin of the ogg knows the name of the song
    and the time of it, and the system does not.

    The flac is read with the plugin of the flac, with the plugin of the flac.  The system can open
    a flac as well, but the plugin of the flac knows the name of the song
    and the time of it, and the system does not.
  */
  const std::string kind = extensionOf(utf8FromWide(fn));
  if (kind == "ogg" || kind == "oga" || kind == "flac" || kind == "fla")
    return 0;

  ExtAudioFileRef file = nullptr;
  if (!openExtAudioFile(utf8FromWide(fn), &file))
    return 0;

  ExtAudioFileDispose(file);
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
    g_state().path = path;
    g_state().widePath = fn;
    g_state().lengthMs = 0;
    g_state().bitrate = 0;
    g_state().sampleRate = 0;
    g_state().clientRate = kOutputRate;
    g_state().clientChannels = kOutputChannels;
    g_state().finished = false;
    g_state().paused = false;
    g_state().openFailed = false;
    g_state().opening = true;
    g_state().workerRunning = true;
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
    is emptied, or the song would go on for a while after it was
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
    return;

  const SInt64 frame = (SInt64)((double)timeInMs * opened.clientRate / 1000.0);
  ExtAudioFileSeek(opened.file, frame);


  if (g_module.outMod)
    g_module.outMod->Flush(timeInMs);

  {
    std::lock_guard<std::mutex> guard(g_state().lock);
    ExtAudioFileRef old = g_state().file;
    g_state().file = opened.file;
    g_state().lengthMs = opened.lengthMs;
    g_state().bitrate = opened.bitrate;
    g_state().sampleRate = opened.sampleRate;
    g_state().clientRate = opened.clientRate;
    g_state().clientChannels = opened.clientChannels;
    g_state().finished = false;
    g_state().workerRunning = true;
    g_state().generation++;
    if (old)
      ExtAudioFileDispose(old);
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
    "mp3\0MPEG audio\0"
    "mp2\0MPEG audio\0"
    "mpg\0MPEG audio\0"
    "m4a\0AAC\0"
    "m4b\0Audiobook\0"
    "m4p\0AAC\0"
    "mp4\0AAC\0"
    "aac\0AAC\0"
    "alac\0Apple Lossless\0"
    "caf\0Core Audio\0"
    "wav\0Wave\0"
    "wave\0Wave\0"
    "aif\0AIFF\0"
    "aiff\0AIFF\0"
    "aifc\0AIFF-C\0"
    "flac\0FLAC\0"
    "\0";

In_Module g_module = {
    IN_VER_EOF,
    (char *)L"in_mac - AudioToolbox decoder v1.0",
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
