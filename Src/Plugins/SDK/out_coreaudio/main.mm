/*
  CoreAudio output plugin.

  The plugin drives an AudioUnit of type kAudioUnitSubType_HALOutput and
  feeds it from a ring buffer that the player writes into.  The render
  callback runs on the audio thread, so it may not allocate and may not
  wait for the player: the ring is a lock free single producer / single
  consumer queue and the callback plays silence when it runs dry.
*/

#include <bfc/platform/platform.h>

#include "../../winamp/out.h"

#include <AudioToolbox/AudioToolbox.h>
#include <CoreAudio/CoreAudio.h>

#include <atomic>
#include <cmath>
#include <cstring>
#include <vector>

namespace {

/*
  The player writes at most 8192 bytes at a time, so the plugin never
  promises more room than that.
*/
const size_t MAX_WRITE = 8192;

/*
  Ring buffer between the player thread and the audio thread.  There is
  exactly one producer and one consumer, so both sides can publish their
  own index without a lock: the audio callback must never wait for
  anybody.
*/
class RingBuffer {
public:
  void init(size_t capacity) {
    capacity_ = capacity;
    buffer_.resize(capacity);
    write_pos_.store(0, std::memory_order_relaxed);
    read_pos_.store(0, std::memory_order_relaxed);
  }

  void reset() {
    /* the memory is kept, the audio thread may still be inside a callback */
    capacity_ = 0;
    write_pos_.store(0, std::memory_order_relaxed);
    read_pos_.store(0, std::memory_order_relaxed);
  }

  size_t free_space() const {
    if (capacity_ == 0) return 0;
    size_t used = write_pos_.load(std::memory_order_acquire) -
                  read_pos_.load(std::memory_order_relaxed);
    return capacity_ - used;
  }

  /* returns the number of bytes that were taken */
  size_t write(const void *src, size_t len) {
    if (capacity_ == 0) return 0;
    size_t wp = write_pos_.load(std::memory_order_relaxed);
    size_t rp = read_pos_.load(std::memory_order_acquire);
    size_t space = capacity_ - (wp - rp);
    size_t n = len < space ? len : space;
    if (n == 0) return 0;

    const uint8_t *s = (const uint8_t *)src;
    size_t offset = wp % capacity_;
    size_t first = capacity_ - offset;
    if (first > n) first = n;
    memcpy(&buffer_[offset], s, first);
    if (n > first) memcpy(&buffer_[0], s + first, n - first);

    write_pos_.store(wp + n, std::memory_order_release);
    return n;
  }

  /* returns the number of bytes that were taken */
  size_t read(void *dst, size_t len) {
    if (capacity_ == 0) return 0;
    size_t rp = read_pos_.load(std::memory_order_relaxed);
    size_t wp = write_pos_.load(std::memory_order_acquire);
    size_t used = wp - rp;
    size_t n = len < used ? len : used;
    if (n == 0) return 0;

    uint8_t *d = (uint8_t *)dst;
    size_t offset = rp % capacity_;
    size_t first = capacity_ - offset;
    if (first > n) first = n;
    memcpy(d, &buffer_[offset], first);
    if (n > first) memcpy(d + first, &buffer_[0], n - first);

    read_pos_.store(rp + n, std::memory_order_release);
    return n;
  }

  /* throws away everything that is pending */
  void discard() {
    if (capacity_ == 0) return;
    size_t rp = read_pos_.load(std::memory_order_relaxed);
    size_t wp = write_pos_.load(std::memory_order_acquire);
    size_t used = wp - rp;
    if (used == 0) return;

    /* silence what is dropped, so that an audio callback that is in the
       middle of a copy plays silence instead of stale audio */
    size_t offset = rp % capacity_;
    size_t first = capacity_ - offset;
    if (first > used) first = used;
    memset(&buffer_[offset], 0, first);
    if (used > first) memset(&buffer_[0], 0, used - first);

    write_pos_.store(rp, std::memory_order_release);
  }

private:
  std::vector<uint8_t> buffer_;
  size_t capacity_ = 0;
  std::atomic<size_t> write_pos_{0};
  std::atomic<size_t> read_pos_{0};
};

class CoreAudioOutput {
public:
  CoreAudioOutput() = default;

  int open(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms);
  void close();
  int write(const char *buf, int len);
  int can_write();
  int is_playing();
  int pause(int pause);
  void set_volume(int volume);
  void set_pan(int pan);
  void flush(int t);
  int get_output_time();
  int get_written_time();

private:
  static OSStatus render(void *refcon, AudioUnitRenderActionFlags *ioActionFlags,
                          const AudioTimeStamp *inTimeStamp, UInt32 inBusNumber,
                          UInt32 inNumberFrames, AudioBufferList *ioData);
  void update_targets();
  void apply_gain(uint8_t *data, size_t bytes);

  AudioUnit unit_ = nullptr;
  bool started_ = false;
  bool paused_ = false;

  int samplerate_ = 0;
  int channels_ = 0;
  int bytes_per_frame_ = 0;
  uint64_t bytes_per_sec_ = 0;

  RingBuffer ring_;
  std::atomic<uint64_t> played_{0};
  std::atomic<uint64_t> written_{0};

  int volume_ = 255;
  int pan_ = 0;
  std::atomic<float> target_left_{1.0f};
  std::atomic<float> target_right_{1.0f};
  /* the gains that are actually applied, only the audio thread touches them */
  float gain_left_ = 1.0f;
  float gain_right_ = 1.0f;
};

int CoreAudioOutput::open(int samplerate, int numchannels, int bitspersamp,
                           int bufferlenms, int prebufferms) {
  close();

  /* the player only ever asks for 16 bit samples */
  if (samplerate <= 0 || numchannels <= 0 || bitspersamp != 16) return -1;

  AudioComponentDescription desc;
  memset(&desc, 0, sizeof(desc));
  desc.componentType = kAudioUnitType_Output;
  desc.componentSubType = kAudioUnitSubType_HALOutput;
  desc.componentManufacturer = kAudioUnitManufacturer_Apple;

  AudioComponent component = AudioComponentFindNext(nullptr, &desc);
  if (component == nullptr) return -1;

  AudioUnit unit = nullptr;
  if (AudioComponentInstanceNew(component, &unit) != noErr || unit == nullptr)
    return -1;

  AudioStreamBasicDescription format;
  memset(&format, 0, sizeof(format));
  format.mSampleRate = samplerate;
  format.mFormatID = kAudioFormatLinearPCM;
  format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
  format.mFramesPerPacket = 1;
  format.mChannelsPerFrame = numchannels;
  format.mBitsPerChannel = bitspersamp;
  format.mBytesPerFrame = numchannels * (bitspersamp / 8);
  format.mBytesPerPacket = format.mBytesPerFrame;

  if (AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                            &format, sizeof(format)) != noErr) {
    AudioComponentInstanceDispose(unit);
    return -1;
  }

  /* a small slice keeps the latency low, the player buffers anyway */
  UInt32 slice = 1024;
  if (bufferlenms > 0) {
    UInt32 wanted = (UInt32)((uint64_t)samplerate * bufferlenms / 1000);
    if (wanted < 256) wanted = 256;
    if (wanted > 2048) wanted = 2048;
    slice = wanted;
  }
  AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0,
                        &slice, sizeof(slice));

  AURenderCallbackStruct callback;
  memset(&callback, 0, sizeof(callback));
  callback.inputProc = render;
  callback.inputProcRefCon = this;
  if (AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
                            &callback, sizeof(callback)) != noErr) {
    AudioComponentInstanceDispose(unit);
    return -1;
  }

  /* the callback reads these, so they have to be there before the unit runs */
  samplerate_ = samplerate;
  channels_ = numchannels;
  bytes_per_frame_ = format.mBytesPerFrame;
  bytes_per_sec_ = (uint64_t)samplerate * bytes_per_frame_;

  /* two seconds of audio, so that the player can get a little ahead */
  size_t capacity = (size_t)bytes_per_sec_ * 2;
  if (capacity < 65536) capacity = 65536;
  ring_.init(capacity);

  if (AudioUnitInitialize(unit) != noErr) {
    AudioComponentInstanceDispose(unit);
    return -1;
  }

  if (AudioOutputUnitStart(unit) != noErr) {
    AudioUnitUninitialize(unit);
    AudioComponentInstanceDispose(unit);
    return -1;
  }

  unit_ = unit;
  started_ = true;
  paused_ = false;

  played_.store(0, std::memory_order_relaxed);
  written_.store(0, std::memory_order_relaxed);

  update_targets();
  gain_left_ = target_left_.load(std::memory_order_relaxed);
  gain_right_ = target_right_.load(std::memory_order_relaxed);

  UInt32 latency_size = sizeof(Float64);
  Float64 latency = 0;
  if (AudioUnitGetProperty(unit, kAudioUnitProperty_Latency, kAudioUnitScope_Global, 0,
                            &latency, &latency_size) != noErr)
    latency = 0;

  double frames = latency > 0 ? latency : 0;
  if (frames <= 0) {
    /* the HAL output unit does not report a usable latency, so the size of
       the buffer of the device is used instead */
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 device_size = sizeof(device);
    if (AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                              &device, &device_size) == noErr &&
        device != kAudioObjectUnknown) {
      UInt32 buffer_frames = 0;
      UInt32 buffer_size = sizeof(buffer_frames);
      AudioObjectPropertyAddress address;
      memset(&address, 0, sizeof(address));
      address.mSelector = kAudioDevicePropertyBufferFrameSize;
      address.mScope = kAudioObjectPropertyScopeGlobal;
      address.mElement = kAudioObjectPropertyElementMain;
      if (AudioObjectGetPropertyData(device, &address, 0, nullptr, &buffer_size, &buffer_frames) == noErr)
        frames += buffer_frames;
    }
    /* the unit holds one slice of its own */
    frames += slice;
  }

  int latency_ms = lround(frames * 1000.0 / samplerate);
  if (latency_ms < 0) latency_ms = 0;
  return latency_ms;
}

void CoreAudioOutput::close() {
  if (unit_ != nullptr) {
    if (started_) AudioOutputUnitStop(unit_);
    AudioUnitUninitialize(unit_);
    AudioComponentInstanceDispose(unit_);
    unit_ = nullptr;
  }
  started_ = false;
  paused_ = false;
  ring_.reset();
  played_.store(0, std::memory_order_relaxed);
  written_.store(0, std::memory_order_relaxed);
}

int CoreAudioOutput::write(const char *buf, int len) {
  if (unit_ == nullptr || buf == nullptr || len <= 0) return 1;

  size_t written = ring_.write(buf, (size_t)len);
  written_.fetch_add(written, std::memory_order_relaxed);
  return written == (size_t)len ? 0 : 1;
}

int CoreAudioOutput::can_write() {
  if (unit_ == nullptr) return 0;

  size_t space = ring_.free_space();
  if (space > MAX_WRITE) space = MAX_WRITE;
  return (int)space;
}

int CoreAudioOutput::is_playing() {
  return (started_ && !paused_) ? 1 : 0;
}

int CoreAudioOutput::pause(int pause) {
  int previous = paused_ ? 1 : 0;
  if (pause == previous) return previous;

  if (unit_ != nullptr && started_) {
    if (pause) AudioOutputUnitStop(unit_);
    else AudioOutputUnitStart(unit_);
  }
  paused_ = (pause != 0);
  return previous;
}

void CoreAudioOutput::set_volume(int volume) {
  if (volume < 0) volume = 0;
  if (volume > 255) volume = 255;
  volume_ = volume;
  update_targets();
}

void CoreAudioOutput::set_pan(int pan) {
  if (pan < -127) pan = -127;
  if (pan > 127) pan = 127;
  pan_ = pan;
  update_targets();
}

void CoreAudioOutput::flush(int t) {
  ring_.discard();
  uint64_t bytes = ((t < 0 ? 0 : t) * bytes_per_sec_ / 1000);
  played_.store(bytes, std::memory_order_relaxed);
  written_.store(bytes, std::memory_order_relaxed);
}

int CoreAudioOutput::get_output_time() {
  if (bytes_per_sec_ == 0) return 0;
  uint64_t played = played_.load(std::memory_order_relaxed);
  return (int)(played * 1000 / bytes_per_sec_);
}

int CoreAudioOutput::get_written_time() {
  if (bytes_per_sec_ == 0) return 0;
  uint64_t written = written_.load(std::memory_order_relaxed);
  return (int)(written * 1000 / bytes_per_sec_);
}

void CoreAudioOutput::update_targets() {
  float volume = (float)volume_ / 255.0f;
  float pan = (float)pan_ / 127.0f;

  /* the pan moves the sound to one side, the other side keeps its level */
  float left = volume;
  float right = volume;
  if (pan > 0) left *= (1.0f - pan);
  else if (pan < 0) right *= (1.0f + pan);

  target_left_.store(left, std::memory_order_relaxed);
  target_right_.store(right, std::memory_order_relaxed);
}

void CoreAudioOutput::apply_gain(uint8_t *data, size_t bytes) {
  /* the gains are moved towards their target, a sudden change would click */
  float left = target_left_.load(std::memory_order_relaxed);
  float right = target_right_.load(std::memory_order_relaxed);
  gain_left_ += (left - gain_left_) / 16.0f;
  gain_right_ += (right - gain_right_) / 16.0f;

  size_t samples = bytes / 2;
  int16_t *s = (int16_t *)data;
  for (size_t i = 0; i < samples; i++) {
    float gain = gain_left_;
    if (channels_ >= 2 && (i & 1)) gain = gain_right_;
    int value = (int)lrintf((float)s[i] * gain);
    if (value > 32767) value = 32767;
    else if (value < -32768) value = -32768;
    s[i] = (int16_t)value;
  }
}

OSStatus CoreAudioOutput::render(void *refcon, AudioUnitRenderActionFlags *ioActionFlags,
                                  const AudioTimeStamp *inTimeStamp, UInt32 inBusNumber,
                                  UInt32 inNumberFrames, AudioBufferList *ioData) {
  CoreAudioOutput *self = (CoreAudioOutput *)refcon;
  if (ioData->mNumberBuffers == 0) return noErr;

  AudioBuffer &buffer = ioData->mBuffers[0];
  if (buffer.mData == nullptr) return noErr;

  size_t wanted = (size_t)inNumberFrames * (size_t)self->bytes_per_frame_;
  uint8_t *out = (uint8_t *)buffer.mData;

  size_t got = self->ring_.read(out, wanted);
  if (got < wanted) memset(out + got, 0, wanted - got);
  buffer.mDataByteSize = (UInt32)wanted;

  self->apply_gain(out, got);
  self->played_.fetch_add(got, std::memory_order_relaxed);
  return noErr;
}

CoreAudioOutput &g_output() { static CoreAudioOutput instance; return instance; }

void out_config(HWND hwnd) {}
void out_about(HWND hwnd) {}
void out_init() {}

void out_quit() {
  /* the audio unit has to go away before the plugin is unloaded */
  g_output().close();
}

int out_open(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms) {
  return g_output().open(samplerate, numchannels, bitspersamp, bufferlenms, prebufferms);
}

void out_close() {
  g_output().close();
}

int out_write(char *buf, int len) {
  return g_output().write(buf, len);
}

int out_canwrite() {
  return g_output().can_write();
}

int out_isplaying() {
  return g_output().is_playing();
}

int out_pause(int pause) {
  return g_output().pause(pause);
}

void out_setvolume(int volume) {
  g_output().set_volume(volume);
}

void out_setpan(int pan) {
  g_output().set_pan(pan);
}

void out_flush(int t) {
  g_output().flush(t);
}

int out_getoutputtime() {
  return g_output().get_output_time();
}

int out_getwrittentime() {
  return g_output().get_written_time();
}

}  // namespace

static Out_Module out = {
    OUT_VER,
    (char *)"CoreAudio Output v1.0",
    65,
    0, /* hmainwindow */
    0, /* hdllinstance */
    out_config,
    out_about,
    out_init,
    out_quit,
    out_open,
    out_close,
    out_write,
    out_canwrite,
    out_isplaying,
    out_pause,
    out_setvolume,
    out_setpan,
    out_flush,
    out_getoutputtime,
    out_getwrittentime};

extern "C" WASABI_PLUGIN_EXPORT Out_Module *winampGetOutModule() {
  return &out;
}
