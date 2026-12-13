/*
  The playback of the player.

  The player plays the songs with the plugins, the same way the client of
  windows does it: an input plugin reads the song and gives the sound to
  an output plugin, which plays it on the device of the sound card.

  The engine keeps the list of the songs, loads the plugins and drives
  them: play, pause, stop, the next song, the one before and the place in
  the song.
*/

#ifndef NULLSOFT_WINAMP_PLAYBACK_H
#define NULLSOFT_WINAMP_PLAYBACK_H

#include <bfc/platform/platform.h>

#include <atomic>
#include <string>
#include <vector>

#include "../../Plugins/winamp/out.h"

/*
  The paths of the songs are wide characters, so the input plugin of the
  player is the one that takes wide characters.
*/
#define UNICODE_INPUT_PLUGIN
#include "../../Plugins/winamp/in.h"

#include "dsp_plugin.h"
#include "equalizer.h"
#include "eq_presets.h"
#include "playlist.h"
#include "spectrum.h"
#include "tag.h"
#include "vis_plugin.h"

/*
  The names of the plugins of the player that are in the directory of
  them.  The names are the ones of the files of the plugins, without the
  end of them.
*/
void PluginNames(const wchar_t *directory, std::vector<std::wstring> &names);

/*
  The plugins of the input that are loaded, and the one that is chosen
  for the song that plays.  The songs are read with the plugin that
  claims the file of them, the same way the client of windows does it.
*/
struct InputPlugin
{
  std::wstring name;
  void *handle;
  In_Module *module;
  int (*bitrateFn)();
  int (*sampleRateFn)();
};

/*
  The engine of the playback.  The songs are added to it, and it plays
  them one after the other.
*/
class Playback
{
public:
  Playback();
  ~Playback();

  /* the directory the plugins of the player are in */
  void setPluginDirectory(const wchar_t *directory);

  /*
    The plugins of the player that read the songs and write the sound,
    the same way the client of windows lets them be chosen.
  */
  void setInputPlugin(const wchar_t *name);
  void setOutputPlugin(const wchar_t *name);

  /*
    The window of the player is given to the plugins, for they can have
    their own windows, the same way the client of windows gives it to
    them.
  */
  void setMainWindow(HWND hwnd) { mainWindow = hwnd; }

  /* the plugin that writes the sound is told to show its own window */
  void configureOutputPlugin();

  /* the plugin that reads the songs is told to show its own window */
  void configureInputPlugin();

  /*
    The plugin that writes the sound is told to show its own window of
    information about it, the same way the client of windows tells it.
  */
  void aboutOutputPlugin();

  /*
    The plugin that reads the songs is told to show its own window of
    information about it, the same way the client of windows tells it.
  */
  void aboutInputPlugin();
  const wchar_t *getInputPlugin() const { return inputPlugin.c_str(); }
  const wchar_t *getOutputPlugin() const { return outputPlugin.c_str(); }

  /*
    The name of the plugin that reads the songs that is actually loaded,
    the same way the client of windows tells what it is doing.
  */
  const wchar_t *getLoadedInputPlugin() const;

  /* the name of the plugin that writes the sound that is actually loaded */
  const wchar_t *getLoadedOutputPlugin() const;

  /*
    The plugin of the sound effects is chosen, the same way the client of
    windows lets it be chosen: the library of it and the number of the
    effect in the library.
  */
  void setDspPlugin(const wchar_t *file, int number);
  DspPlugin *getDspPlugin() { return &dspPlugin; }

  /* the libraries of the sound effects that are in the directory */
  std::vector<std::string> listDspPlugins();

  /* the songs that are played */
  void addFiles(const wchar_t **files, int count);

  /*
    The songs that are dropped on the window of the player go into the
    list at the place of the drop, the same way the client of windows
    does it.  They are not put in order by their names, because the
    client of windows does not do that either when they are dropped.
  */
  void addFilesAt(int index, const wchar_t **files, int count);

  int getFileCount() const { return playlist.getCount(); }
  const wchar_t *getFile(int index) const;

  /*
    The name and the time of a song are read out of the file, without
    playing it, the same way the client of windows reads them with the
    plugin of the input.  The time is -1 when the file has none.
  */
  bool getFileInfo(const wchar_t *file, wchar_t *title, int maxCharacters, int *length,
                   bool readMetadata = true);

  /*
    The way the names of the songs are written: the format of the names
    of the tags is wanted or not, the format itself, when the tags are
    read and the way the names of the files are written.
  */
  void setTitleFormat(const std::string &format) { titleFormat = format; }
  const std::string &getTitleFormat() const { return titleFormat; }
  void setAdvancedTitleFormat(bool value) { advancedTitleFormat = value; }
  bool isAdvancedTitleFormat() const { return advancedTitleFormat; }
  void setMetadataReading(int value) { metadataReading = value; }
  int getMetadataReading() const { return metadataReading; }
  void setConvertUnderscores(bool value) { convertUnderscores = value; }
  bool isConvertUnderscores() const { return convertUnderscores; }
  void setConvertPercent20(bool value) { convertPercent20 = value; }
  bool isConvertPercent20() const { return convertPercent20; }

  /*
    The name of a song, in the way that it is wanted: the names of the
    tags of the file are read out of it and put in the place of the words
    of the format, the same way the client of windows does it.  The name
    of the file is used when the file has no names in it.
  */
  std::string titleOfFile(const wchar_t *file);

  /*
    The names of the tags are read when the songs are put in the list,
    when they play or when they are looked at in the list, the same way
    the client of windows reads them.
  */
  bool readsMetadataWhenLoaded() const;
  bool readsMetadataWhenPlayed() const;
  bool readsMetadataWhenViewed() const;

  /* the list of the songs, with the ones that are chosen */
  Playlist *getPlaylist() { return &playlist; }

  /* the equalizer of the player */
  Equalizer *getEqualizer() { return &equalizer; }

  /*
    The presets of the equalizer are needed when the equalizer takes the
    preset of the song that plays by itself.
  */
  void setEqualizerPresets(EqPresets *presets) { equalizerPresets = presets; }

  /*
    The window of the player tells the engine when a song begins, so that
    the skin of the player can be another one when the switch of the
    random skin is on, the same way the client of windows does it.
  */
  void setOnSongStarted(void (*onSongStarted)(void *), void *context)
  {
    songStarted = onSongStarted;
    songStartedContext = context;
  }

  /* the spectrum of the sound that is played */
  const int *getSpectrum() const { return spectrum.bands(); }

  /* the shape of the sound that is played, for the oscilloscope */
  const int *getWaveform() const { return spectrum.waveform(); }

  /*
    The bands of the sound are worked out again.  This happens in the
    thread that draws the window, the same way the client of windows
    takes the sound apart in the thread of the analyser.
  */
  void updateSpectrum() { spectrum.update(); }

  /*
    The plugin of the visualiser that draws the sound of the song in a
    window of its own.  The names of the plugins that are in the
    directory of the plugins are the ones of the client of windows.
  */
  std::vector<std::wstring> listVisPlugins();

  /* the plugin of the visualiser that is used, an empty name for none */
  void setVisPlugin(const wchar_t *name);
  const wchar_t *getVisPlugin() const { return visPluginName.c_str(); }

  /*
    The plugin of the visualiser is told about the window of the player,
    so that it can make its own window there.
  */
  bool startVisPlugin(HWND parent);

  /*
    The plugin of the visualiser is let go of and taken up again, the
    same way the client of windows does it with the switch of it.
  */
  bool toggleVisPlugin(HWND parent);

  /* the plugin of the visualiser is up or it is not */
  bool isVisPluginRunning() const { return visPluginRunning; }

  /*
    The plugin of the visualiser is told to show its own window of
    settings, the same way the client of windows tells it.
  */
  bool configureVisPlugin();

  /* the plugin of the visualiser is let go of */
  void stopVisPlugin();

  /* the sound of the last moment is given to the plugin of the visualiser */
  void renderVisPlugin();

  /*
    The sound of the equalizer.  The plugin of the input gives the
    samples to the player before it plays them, the same way the client
    of windows does it.
  */
  bool isEqualizerActive();
  int doSamples(short *samples, int count, int bps, int channels, int rate);

  /*
    The plugin of the input tells that it has read the whole song.  It is
    called from the thread of the plugin, so it only sets a sign that the
    player looks at.
  */
  void setSongOver();

  /* the song that is playing */
  void playFile(int index);
  void play();
  void pause();
  void stop();
  void next();
  void previous();
  void seek(int timeInMs);

  /* the sound goes five seconds forward or back, the same way the client
     of windows does it */
  void seekRelative(int seconds);

  /*
    The player stops when the song is over instead of playing the next
    one, the same way the client of windows does it when the switch of
    the stop after the song that plays is on.
  */
  void setStopAfterCurrent(bool value) { stopAfterCurrent = value; }
  bool isStopAfterCurrent() const { return stopAfterCurrent; }

  /*
    The song that is ten songs away plays, the same way the client of
    windows plays it.
  */
  void jumpForward(int count);
  void jumpBack(int count);

  /*
    The first song of the list or the last one plays, the same way the
    client of windows plays it.
  */
  void first();
  void last();

  /*
    The sound goes down little by little and the player stops, the same
    way the client of windows does it.
  */
  void fadeOutAndStop();

  /* the sound goes down a little further, and the player stops when it
     is gone */
  bool fadeDown();

  /* the sound is going down */
  bool isFading() const { return fading; }

  /*
    The songs play in a random order, and the list begins again when it
    is over, the same way the client of windows does it.
  */
  void setShuffle(bool value) { shuffle = value; }
  void setShuffleMorphRate(int value) { playlist.setShuffleMorphRate(value); }
  int getShuffleMorphRate() const { return playlist.getShuffleMorphRate(); }

  /*
    The songs that are put in the list are put in it in the order of
    their names, when the switch of it is on, the same way the client of
    windows does it.
  */
  void setSortFilesByName(bool value) { sortFilesByName = value; }
  bool isSortFilesByName() const { return sortFilesByName; }
  void setRepeat(bool value) { repeat = value; }
  void setManualAdvance(bool value) { manualAdvance = value; }
  void setRecycleBin(bool value) { recycleBin = value; }
  bool isRecycleBin() const { return recycleBin; }
  void setShowNumbers(bool value) { showNumbers = value; }
  void setForceMono(bool value) { forceMono = value; }
  bool isForceMono() const { return forceMono; }

  /*
    The gain of the song is the one that is written in the tags of the
    file, the same way the client of windows uses it: the gain of the
    song or the one of the album of it, and the gain of the songs that
    have none of them.
  */
  void setReplayGain(bool value) { replayGain = value; }
  bool isReplayGain() const { return replayGain; }
  void setReplayGainSource(int value) { replayGainSource = value; }
  int getReplayGainSource() const { return replayGainSource; }
  void setReplayGainPreferredOnly(bool value) { replayGainPreferredOnly = value; }
  bool isReplayGainPreferredOnly() const { return replayGainPreferredOnly; }
  void setReplayGainNonRgGain(float value) { replayGainNonRgGain = value; }
  float getReplayGainNonRgGain() const { return replayGainNonRgGain; }
  void setReplayGainPreamp(float value) { replayGainPreamp = value; }
  float getReplayGainPreamp() const { return replayGainPreamp; }

  /* the gain of the song that plays is worked out again */
  void updateReplayGain(const wchar_t *file);
  void setThreadPriority(int value) { threadPriority = value; }
  int getThreadPriority() const { return threadPriority; }
  bool isShowNumbers() const { return showNumbers; }
  void setZeroPadNumbers(bool value) { zeroPadNumbers = value; }
  bool isZeroPadNumbers() const { return zeroPadNumbers; }
  bool isShuffle() const { return shuffle; }
  bool isRepeat() const { return repeat; }
  bool isManualAdvance() const { return manualAdvance; }

  bool isPlaying() const;
  bool isPaused() const;

  /*
    The song has ended: the player stops and the place in the song goes
    back to the beginning, the same way the client of windows does it.
  */
  void songEnded();

  /* the time of the song that is playing, in milliseconds */
  int getTime() const;
  int getLength() const;

  /* the place in the song, from 0 to 256 */
  int getPosition() const;

  /* the volume of the player, from 0 to 255 */
  int getVolume() const { return volume; }
  void setVolume(int volume);

  /* the balance of the sound, from -127 to 127 */
  int getBalance() const { return balance; }
  void setBalance(int balance);

  /* the bitrate and the sample rate of the song that is playing */
  int getBitrate() const;
  int getSampleRate() const;

  /*
    The number of the channels of the song that is playing: 1 when it is
    in mono, 2 when it is in stereo, and 0 when the player does not know.
  */
  int getChannels() const { return channels; }
  void setChannels(int value) { channels = value; }

  /* the name of the song that is playing */
  bool getSongName(wchar_t *name, int maxCharacters) const;

  /*
    The error of the song that cannot be played.  The text of it is shown
    in the window of the player, the same way the client of windows shows
    the error of the plugin of the input there.
  */
  const wchar_t *getError() const { return error; }
  void setError(const wchar_t *text);

  /*
    Stops the song and lets the plugins go.  The player does it before it
    ends, so that the sound card and the threads of the plugins are free
    before the process goes.
  */
  void shutdown();

private:
  /* the plugins of the player */
  bool loadPlugins();
  void unloadPlugins();

  /* the plugin of the input that claims the song is chosen */
  bool selectInput(const wchar_t *file);

  /* the songs of the list */
  Playlist playlist;

  /* the equalizer of the player */
  Equalizer equalizer;

  /* the presets of the equalizer, for the ones that are taken by themselves */
  EqPresets *equalizerPresets;

  /* the window of the player is told when a song begins */
  void (*songStarted)(void *);
  void *songStartedContext;

  /* the plugins */
  void *outputHandle;
  void *inputHandle;
  Out_Module *output;
  In_Module *input;

  /* the plugins of the input that are loaded */
  std::vector<InputPlugin> inputPlugins;

  /* the extra entry points of the input plugin */
  int (*inputBitrate)();
  int (*inputSampleRate)();

  /* the directory the plugins are in */
  std::wstring pluginDirectory;

  /* the plugins that read the songs and write the sound */
  std::wstring inputPlugin;
  std::wstring outputPlugin;

  /* the name of the plugin that writes the sound that is actually loaded */
  std::wstring loadedOutputPlugin;

  /* the plugin of the sound effects */
  DspPlugin dspPlugin;

  /* the plugin of the visualiser that draws the sound of the song */
  VisPlugin visPlugin;
  std::wstring visPluginName;

  /* the plugin of the visualiser is up */
  bool visPluginRunning;

  /* the window of the player, for the plugins have their own windows */
  HWND mainWindow;

  int volume;
  int balance;

  /* the number of the channels of the song that plays */
  int channels;

  /* the error of the song that cannot be played */
  wchar_t error[256];

  /* the songs play in a random order, and the list begins again */
  bool shuffle;
  bool repeat;

  /* the plugin of the input has read the whole song */
  std::atomic<bool> songOver;
  /* the number of times the player looked at the sign of the song that is over */
  int songOverWaits;

  /* the list of the songs does not go on by itself when the song is over */
  bool manualAdvance;

  /* the songs that are taken out of the disk go to the bin of the trash */
  bool recycleBin;

  /* the number of the song is written in front of its name in the list */
  bool showNumbers;
  bool zeroPadNumbers;

  /* the sound is put into one channel */
  bool forceMono;

  /* the gain of the song is used, the same way the client of windows
     uses it */
  bool replayGain;
  int replayGainSource;
  bool replayGainPreferredOnly;
  float replayGainNonRgGain;
  float replayGainPreamp;

  /* the gain that is put into the sound */
  float replayGainFactor;

  /* the priority of the thread that plays the sound: 0 is the lowest,
     1 is the normal one and 2 is the highest */
  int threadPriority;

  /* the way the names of the songs are written */
  bool advancedTitleFormat;
  std::string titleFormat;
  int metadataReading;
  bool convertUnderscores;
  bool convertPercent20;

  /* the player stops when the song that plays is over */
  bool stopAfterCurrent;

  /* the songs that are put in the list are put in it in the order of
     their names */
  bool sortFilesByName;

  /* the sound is going down and the player stops when it is gone */
  bool fading;
  int fadeStart;
  int fadeCount;
  /* the song is playing */
  bool playing;

  /* the spectrum of the sound */
  Spectrum spectrum;

  /* the entry points that the plugin of the input calls */
  static int dspIsActive();
  static int dspDoSamples(short *samples, int count, int bps, int channels, int rate);

  /*
    The plugin of the input tells what it knows of the song, the same way
    the client of windows is told.
  */
  static void setInfo(int bitrate, int srate, int stereo, int synched);
};

#endif
