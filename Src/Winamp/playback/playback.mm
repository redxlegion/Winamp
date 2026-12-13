/*
  The playback of the player.

  The engine loads the plugins of the player and drives them: the input
  plugin reads the song and gives the sound to the output plugin, which
  plays it on the device of the sound card.
*/

#include "playback.h"

#include "network.h"
#include "tag.h"

#include "../text.h"
#include "../apple_files.h"

#include <dirent.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

#include <algorithm>
#include <math.h>

/* the sound that the player asks for */
#define PLAYBACK_RATE     44100
#define PLAYBACK_CHANNELS 2
#define PLAYBACK_BITS     16

/* the entry point of the output plugin */
typedef Out_Module *(*GetOutModule)();
/* the entry point of the input plugin */
typedef In_Module *(*GetInModule)();

/*
  The engine of the player.  The plugin of the input gives the samples to
  the player through the entry points of the interface of the plugins, and
  those entry points have no place to keep the engine, so it is
  remembered here.
*/
static Playback *g_player = nullptr;

Playback::Playback()
  : equalizerPresets(nullptr),
    songStarted(nullptr),
    songStartedContext(nullptr),
    outputHandle(nullptr),
    inputHandle(nullptr),
    output(nullptr),
    input(nullptr),
    inputBitrate(nullptr),
    inputSampleRate(nullptr),
    volume(255),
    balance(0),
    channels(0),
    forceMono(false),
    replayGain(false),
    replayGainSource(0),
    replayGainPreferredOnly(false),
    replayGainNonRgGain(0.0f),
    replayGainPreamp(0.0f),
    replayGainFactor(1.0f),
    threadPriority(2),
    advancedTitleFormat(false),
    titleFormat("%artist% - %title%"),
    metadataReading(3),
    convertUnderscores(false),
    convertPercent20(false),
    shuffle(false),
    repeat(false),
    songOver(false),
    songOverWaits(0),
    stopAfterCurrent(false),
    sortFilesByName(false),
    fading(false),
    fadeStart(0),
    fadeCount(0),
    playing(false)
{
  g_player = this;
}

Playback::~Playback()
{
  if (g_player == this)
    g_player = nullptr;

  unloadPlugins();
}

/*
  The plugin of the input tells what it knows of the song: how fast it
  is, how many channels it has.
*/
void Playback::setInfo(int bitrate, int srate, int stereo, int synched)
{
  if (!g_player)
    return;

  /* the number of the channels of the song */
  if (stereo > 0)
    g_player->setChannels(stereo);
}

/*
  The sound of the equalizer is made by the player, the plugin of the
  input asks for it before it plays the samples.
*/
/*
  The player always wants the samples of the song: the equalizer changes
  them when it is on, and the spectrum of the sound is made out of them
  for the analyser of the window.
*/
int Playback::dspIsActive()
{
  return 1;
}

static std::string Narrow(const std::wstring &wide);

int Playback::dspDoSamples(short *samples, int count, int bps, int channels, int rate)
{
  if (!g_player || !samples || count <= 0)
    return count;

  g_player->spectrum.process(samples, count, channels, rate);
  g_player->equalizer.process(samples, count, channels, rate);

  /*
    The plugin of the sound effects changes the sound of the song, the
    same way the client of windows lets it change it.
  */
  if (g_player->dspPlugin.isOpen())
    return g_player->dspPlugin.modifySamples(samples, count, bps, channels, rate);

  return count;
}

/*
  The plugin of the sound effects is chosen.  The library of it is in
  the directory of the plugins.
*/
void Playback::setDspPlugin(const wchar_t *file, int number)
{
  dspPlugin.close();

  if (!file || !file[0])
    return;

  char path[1024];
  std::string name = Utf8FromWide(file);

  snprintf(path, sizeof(path), "%s/%s", Narrow(pluginDirectory).c_str(), name.c_str());

  dspPlugin.open(path, number);
}

/*
  The libraries of the sound effects that are in the directory of the
  plugins.
*/
std::vector<std::string> Playback::listDspPlugins()
{
  return DspPlugin::list(Narrow(pluginDirectory));
}

/*
  The plugins of the visualiser that are in the directory of the
  plugins.
*/
std::vector<std::wstring> Playback::listVisPlugins()
{
  return VisPlugin::list(pluginDirectory.c_str());
}

/*
  The plugin of the visualiser that draws the sound of the song in a
  window of its own.  An empty name means that the analyser of the
  player is used, when no
  plugin of the visualiser is chosen.
*/
void Playback::setVisPlugin(const wchar_t *name)
{
  visPluginName = name ? name : L"";

  visPlugin.quit();

  if (visPluginName.empty())
    return;

  std::wstring path(pluginDirectory);
  path += L"/vis/";
  path += visPluginName;
  path += L".dylib";

  visPlugin.load(path.c_str());
}

/*
  The plugin of the visualiser is told about the window of the player,
  so that it can make its own window there.
*/
bool Playback::startVisPlugin(HWND parent)
{
  if (!visPlugin.isLoaded())
  {
    visPluginRunning = false;
    return false;
  }

  if (!visPlugin.init(parent, 44100, 2))
  {
    visPluginRunning = false;
    return false;
  }

  visPluginRunning = true;

  return true;
}

/*
  The plugin of the visualiser is let go of and taken up again, the same
  way the client of windows does it with the switch of it.
*/
bool Playback::toggleVisPlugin(HWND parent)
{
  if (visPluginRunning)
  {
    stopVisPlugin();
    return false;
  }

  return startVisPlugin(parent);
}

/*
  The plugin of the visualiser is told to show its own window of
  settings.
*/
bool Playback::configureVisPlugin()
{
  return visPlugin.configure();
}

/*
  The plugin of the visualiser is let go of.
*/
void Playback::stopVisPlugin()
{
  visPlugin.quit();
  visPluginRunning = false;
}

/*
  The sound of the last moment is given to the plugin of the visualiser,
  and the plugin draws it.
*/
void Playback::renderVisPlugin()
{
  if (!visPlugin.isLoaded())
    return;

  unsigned char spectrumData[VIS_PLUGIN_VALUES];
  unsigned char waveformData[VIS_PLUGIN_VALUES];

  const int *bands = spectrum.bands();
  for (int i = 0; i < SPECTRUM_BANDS && i < VIS_PLUGIN_VALUES; i++)
  {
    int value = bands[i];
    if (value < 0) value = 0;
    if (value > 255) value = 255;
    spectrumData[i] = (unsigned char)value;
  }

  for (int i = SPECTRUM_BANDS; i < VIS_PLUGIN_VALUES; i++)
    spectrumData[i] = 0;

  spectrum.copyWaveform(waveformData, VIS_PLUGIN_VALUES);

  visPlugin.render(spectrumData, waveformData);
}

/*
  Whether the equalizer of the player is on.
*/
/*
  The balance of the sound is the place of the sound between the two
  speakers of the player.
*/
void Playback::setBalance(int balance)
{
  if (balance < -127) balance = -127;
  if (balance > 127) balance = 127;

  this->balance = balance;

  if (output)
    output->SetPan(balance);
}

bool Playback::isEqualizerActive()
{
  return equalizer.isEnabled();
}

/*
  The sound of the equalizer is put on the samples of the song.  This is
  what the plugin of the input calls before it plays the samples.
*/
int Playback::doSamples(short *samples, int count, int bps, int channels, int rate)
{
  if (!samples || count <= 0)
    return count;

  /*
    The sound is put into one channel, when the switch of it is on.
  */
  if (forceMono && channels > 1)
  {
    for (int at = 0; at < count; at++)
    {
      int sum = 0;
      for (int channel = 0; channel < channels; channel++)
        sum += samples[at * channels + channel];

      sum /= channels;

      for (int channel = 0; channel < channels; channel++)
        samples[at * channels + channel] = (short)sum;
    }
  }

  /*
    The gain of the song is put into the sound, when the switch of it is on.
  */
  if (replayGainFactor != 1.0f)
  {
    for (int at = 0; at < count * channels; at++)
    {
      float value = (float)samples[at] * replayGainFactor;

      if (value > 32767.0f) value = 32767.0f;
      if (value < -32768.0f) value = -32768.0f;

      samples[at] = (short)value;
    }
  }

  equalizer.process(samples, count, channels, rate);
  return count;
}

/* the path of a plugin of the player */
/*
  The name of a plugin is made of the bytes of it, the same way the
  names of the files are made of the bytes of them.
*/
static std::string Narrow(const std::wstring &wide)
{
  return Utf8FromWide(wide);
}

static std::wstring Wide(const std::string &narrow)
{
  return WideFromUtf8(narrow);
}

static void PluginPath(const wchar_t *directory, const char *name, char *path, size_t length)
{
  std::string wide = Utf8FromWide(directory ? directory : L"");

  snprintf(path, length, "%s/%s.dylib", wide.c_str(), name);
}

void Playback::setPluginDirectory(const wchar_t *directory)
{
  pluginDirectory = directory ? directory : L"";
}

/*
  The plugin that reads the songs is the one that is chosen.
*/
void Playback::setInputPlugin(const wchar_t *name)
{
  inputPlugin = name ? name : L"";
}

/*
  The plugin that writes the sound is the one that is chosen.
*/
void Playback::setOutputPlugin(const wchar_t *name)
{
  outputPlugin = name ? name : L"";
}

/*
  The names of the plugins of the player that are in the directory of
  them.  The names are the ones of the files of the plugins, without the
  end of them.
*/
void PluginNames(const wchar_t *directory, std::vector<std::wstring> &names)
{
  names.clear();

  if (!directory || !directory[0])
    return;

  /* the directory is made of the bytes of it */
  std::string narrow;
  for (size_t at = 0; directory[at]; at++)
    narrow += (char)(directory[at] & 0xFF);

  DIR *place = opendir(narrow.c_str());
  if (!place)
    return;

  struct dirent *entry;
  while ((entry = readdir(place)) != nullptr)
  {
    std::string name = entry->d_name;

    /* the plugins of the player are the libraries of the system */
    if (name.size() < 7)
      continue;

    if (name.compare(name.size() - 6, 6, ".dylib") != 0)
      continue;

    names.push_back(WideFromUtf8(name.substr(0, name.size() - 6)));
  }

  closedir(place);

  std::sort(names.begin(), names.end());
}

/*
  The plugin that writes the sound is told to show its own window, the
  same way the client of windows tells it.
*/
void Playback::configureOutputPlugin()
{
  if (!loadPlugins())
    return;

  if (output && output->Config)
    output->Config(mainWindow);
}

/*
  The plugin that reads the songs is told to show its own window, the same
  way the client of windows tells it.
*/
void Playback::configureInputPlugin()
{
  if (!loadPlugins())
    return;

  if (input && input->Config)
    input->Config(mainWindow);
}

/*
  The plugin that writes the sound is told to show its own window of
  information about it.
*/
void Playback::aboutOutputPlugin()
{
  if (!loadPlugins())
    return;

  if (output && output->About)
    output->About(mainWindow);
}

/*
  The plugin that reads the songs is told to show its own window of
  information about it.
*/
/*
  The name of the plugin that reads the songs that is actually loaded.
*/
const wchar_t *Playback::getLoadedInputPlugin() const
{
  if (inputPlugins.empty())
    return L"";

  return inputPlugins.front().name.c_str();
}

/*
  The name of the plugin that writes the sound that is actually loaded.
*/
const wchar_t *Playback::getLoadedOutputPlugin() const
{
  return loadedOutputPlugin.c_str();
}

void Playback::aboutInputPlugin()
{
  if (!loadPlugins())
    return;

  if (input && input->About)
    input->About(mainWindow);
}

/*
  The plugins of the player are loaded the way the player loads them: with
  dlopen() by path, and the entry points are looked up with dlsym().
*/
bool Playback::loadPlugins()
{
  if (output && !inputPlugins.empty())
    return true;

  char path[1024];

  /* the plugin that writes the sound is the one that is chosen */
  std::string outputName = Narrow(outputPlugin);
  if (outputName.empty())
    outputName = "out_coreaudio";

  PluginPath(pluginDirectory.c_str(), outputName.c_str(), path, sizeof(path));
  outputHandle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!outputHandle && outputName != "out_coreaudio")
  {
    /*
      The plugin of the settings is not there, so the one of the port is
      used, when the one of the settings is not there.
    */
    printf("the output plugin of the settings is not there: %s\n", outputName.c_str());

    outputName = "out_coreaudio";
    PluginPath(pluginDirectory.c_str(), outputName.c_str(), path, sizeof(path));
    outputHandle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  }

  if (!outputHandle)
  {
    printf("the output plugin of the player is not there: %s\n", dlerror());
    return false;
  }

  /* the name of the plugin that is actually loaded is remembered */
  loadedOutputPlugin = Wide(outputName);

  GetOutModule getOut = (GetOutModule)dlsym(outputHandle, "winampGetOutModule");
  if (!getOut)
  {
    printf("the output plugin of the player has no entry point\n");
    return false;
  }

  output = getOut();
  if (!output)
    return false;

  /*
    The plugins that read the songs are the ones that are in the directory
    of the plugins.  The one that is chosen in the settings comes first,
    so that it is the one that is tried first, and the rest of them come
    after it.
  */
  std::vector<std::string> candidates;
  {
    std::string chosen = Narrow(inputPlugin);
    if (!chosen.empty())
      candidates.push_back(chosen);

    /* the ogg is read with the plugin of the ogg, the flac with the
       plugin of the flac, and the rest with the plugin of the system */
    candidates.push_back("in_vorbis");
    candidates.push_back("in_flac");
    candidates.push_back("in_mac");

    /* the names are unique */
    std::vector<std::string> unique;
    for (size_t i = 0; i < candidates.size(); i++)
    {
      bool seen = false;
      for (size_t j = 0; j < unique.size(); j++)
      {
        if (unique[j] == candidates[i])
        {
          seen = true;
          break;
        }
      }

      if (!seen)
        unique.push_back(candidates[i]);
    }

    candidates = unique;
  }

  for (size_t i = 0; i < candidates.size(); i++)
  {
    PluginPath(pluginDirectory.c_str(), candidates[i].c_str(), path, sizeof(path));

    void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!handle)
    {
      /* the plugin is not there, so it is not used */
      continue;
    }

    GetInModule getIn = (GetInModule)dlsym(handle, "winampGetInModule2");
    if (!getIn)
    {
      dlclose(handle);
      continue;
    }

    In_Module *module = getIn();
    if (!module)
    {
      dlclose(handle);
      continue;
    }

    InputPlugin plugin;
    plugin.name = Wide(candidates[i]);
    plugin.handle = handle;
    plugin.module = module;

    /*
      The plugins of the player tell what they know of the song with these
      two entry points.  They are not part of the interface of the plugins
      of the windows, so they may not be there.
    */
    plugin.bitrateFn = (int (*)())dlsym(handle, "winampGetBitrate");
    plugin.sampleRateFn = (int (*)())dlsym(handle, "winampGetSampleRate");

    inputPlugins.push_back(plugin);
  }

  if (inputPlugins.empty())
  {
    printf("the input plugins of the player are not there\n");
    return false;
  }

  if (output->Open(PLAYBACK_RATE, PLAYBACK_CHANNELS, PLAYBACK_BITS, 200, 100) < 0)
  {
    printf("the sound card of the player cannot be opened\n");
    return false;
  }

  output->SetVolume(volume);
  output->SetPan(balance);

  return true;
}

/*
  The plugin of the input tells that it has read the whole song.
*/
static void songOverFromPlugin()
{
  if (g_player)
    g_player->setSongOver();
}

/*
  The plugin of the input that claims the song is the one that reads it.  The plugins are tried in the order that they are loaded in.
*/
bool Playback::selectInput(const wchar_t *file)
{
  if (!file || !file[0])
    return false;

  for (size_t i = 0; i < inputPlugins.size(); i++)
  {
    In_Module *module = inputPlugins[i].module;
    if (!module || !module->IsOurFile)
      continue;

    if (!module->IsOurFile(file))
      continue;

    /* the plugin is told what the song is and how the sound is given */
    module->outMod = output;
    module->SetInfo = setInfo;
    module->dsp_dosamples = dspDoSamples;
    module->dsp_isactive = dspIsActive;

    /* a plugin that does not have the member of the end of the song is left alone */
    if (module->version >= IN_VER_EOF)
      module->SongOver = songOverFromPlugin;

    input = module;
    inputHandle = inputPlugins[i].handle;
    inputBitrate = inputPlugins[i].bitrateFn;
    inputSampleRate = inputPlugins[i].sampleRateFn;
    return true;
  }

  return false;
}

void Playback::unloadPlugins()
{
  /*
    The plugin of the input that is playing is told to stop and let go.
  */
  if (input)
  {
    input->Stop();
    input->Quit();
    input = nullptr;
  }

  if (output)
  {
    output->Close();
    output->Quit();
    output = nullptr;
  }

  for (size_t i = 0; i < inputPlugins.size(); i++)
  {
    if (inputPlugins[i].handle)
      dlclose(inputPlugins[i].handle);
  }

  inputPlugins.clear();
  inputHandle = nullptr;
  inputBitrate = nullptr;
  inputSampleRate = nullptr;

  if (outputHandle)
  {
    dlclose(outputHandle);
    outputHandle = nullptr;
  }
}

void Playback::shutdown()
{
  unloadPlugins();
}

/*
  The songs that are dropped on the window are put in the list of the
  player.  The first one that is put in an empty list starts to play.
*/
void Playback::addFiles(const wchar_t **names, int count)
{
  /*
    A shortcut of the finder is the file that it points at, and a
    directory holds the songs of the files in it, the same way the client
    of windows puts the songs of a directory into the list of the songs.
  */
  std::vector<std::wstring> paths;
  for (int i = 0; i < count; i++)
    if (names[i] && names[i][0])
      paths.push_back(names[i]);

  std::vector<std::wstring> songs = SongsOfFiles(paths);

  /*
    The songs are put in the list in the order of their names, when the
    switch of it is on.
  */
  std::vector<const wchar_t *> ordered;
  if (sortFilesByName && songs.size() > 1)
  {
    std::sort(songs.begin(), songs.end());

    for (size_t i = 0; i < songs.size(); i++)
      ordered.push_back(songs[i].c_str());
  }
  else
  {
    for (size_t i = 0; i < songs.size(); i++)
      ordered.push_back(songs[i].c_str());
  }

  for (size_t i = 0; i < ordered.size(); i++)
  {
    int index = playlist.getCount();

    playlist.addFile(ordered[i]);

    /*
      The name and the time of the song are read out of the file, so
      that the list of the songs can say how long they are before they
      play.
    */
    wchar_t title[512];
    int length = -1;

    if (getFileInfo(ordered[i], title, 512, &length, readsMetadataWhenLoaded()))
      playlist.setInfo(index, title, length > 0 ? length / 1000 : -1);
  }
}

/*
  The songs that are dropped go into the list at the place of the drop.
*/
void Playback::addFilesAt(int index, const wchar_t **names, int count)
{
  if (!names || count <= 0)
    return;

  /*
    A shortcut of the finder is the file that it points at, and a
    directory holds the songs of the files in it.
  */
  std::vector<std::wstring> paths;
  for (int i = 0; i < count; i++)
    if (names[i] && names[i][0])
      paths.push_back(names[i]);

  std::vector<std::wstring> songs = SongsOfFiles(paths);

  for (size_t i = 0; i < songs.size(); i++)
  {
    playlist.addFileAt(index, songs[i].c_str());
    int at = index;
    index++;

    /*
      The name and the time of the song are read out of the file, so
      that the list of the songs can say how long they are before they
      play.
    */
    wchar_t title[512];
    int length = -1;

    if (getFileInfo(songs[i].c_str(), title, 512, &length, readsMetadataWhenLoaded()))
      playlist.setInfo(at, title, length > 0 ? length / 1000 : -1);
  }
}

/*
  The name of a file, without the directory of it and without the ending
  of it.
*/
static std::string NameOfFile(const wchar_t *file)
{
  std::string path = Utf8FromWide(file ? file : L"");

  size_t start = path.find_last_of("/\\");
  start = (start == std::string::npos) ? 0 : start + 1;

  size_t end = path.find_last_of('.');
  if (end == std::string::npos || end < start)
    end = path.size();

  return path.substr(start, end - start);
}

/*
  The list of the songs has the name of the song already when the name
  of it in the list is not the name of the file: the name of the song is
  read out of the tags of the file, and the file has been read already
  when the song was put in the list.
*/
static bool hasTheNameOfTheSong(const Playlist &playlist, int index, const wchar_t *file)
{
  const wchar_t *inTheList = playlist.getTitle(index);
  if (!inTheList || !inTheList[0])
    return false;

  std::string name = NameOfFile(file);
  std::wstring wide = WideFromUtf8(name);

  return wcscmp(inTheList, wide.c_str()) != 0;
}

/*
  The names of the tags are read when the songs are put in the list.
*/
bool Playback::readsMetadataWhenLoaded() const
{
  return metadataReading == 0 || metadataReading == 3;
}

/*
  The names of the tags are read when the songs play.
*/
bool Playback::readsMetadataWhenPlayed() const
{
  return metadataReading == 1 || metadataReading == 2 || metadataReading == 3;
}

/*
  The names of the tags are read when the songs are looked at in the list
  of the songs.
*/
bool Playback::readsMetadataWhenViewed() const
{
  return metadataReading == 1 || metadataReading == 3;
}

/*
  The name of a song, in the way that it is wanted: the names of the tags
  of the file are read out of it and put in the place of the words of the
  format.  The name of the
  file is used when the file has no names in it.
*/
std::string Playback::titleOfFile(const wchar_t *file)
{
  std::string name = NameOfFile(file);

  SongTag tag;
  if (!TagRead(file, &tag) || tag.title.empty())
    return name;

  std::string title;

  if (advancedTitleFormat && !titleFormat.empty())
  {
    title = FormatSongTitle(tag, Utf8FromWide(file), titleFormat);
  }
  else if (!tag.artist.empty())
  {
    /* the name of the one who made the song and the name of it */
    title = tag.artist + " - " + tag.title;
  }
  else
    title = tag.title;

  return title;
}

/*
  The name of a song is written in the way that is wanted: the _ and the
  %20 of it are written as spaces, when the client of windows does it.
*/
static std::string WrittenTitle(const std::string &title, bool underscores, bool percent20)
{
  std::string out;

  for (size_t at = 0; at < title.size(); at++)
  {
    if (underscores && title[at] == '_')
    {
      out += ' ';
      continue;
    }

    if (percent20 && title.compare(at, 3, "%20") == 0)
    {
      out += ' ';
      at += 2;
      continue;
    }

    out += title[at];
  }

  return out;
}

/*
  The name and the time of a song are read out of the file with the
  plugin of the input, without playing it.
*/
bool Playback::getFileInfo(const wchar_t *file, wchar_t *title, int maxCharacters, int *length,
                           bool readMetadata)
{
  if (length)
    *length = -1;

  if (!file || !file[0])
    return false;

  /*
    A song that comes from the network has the place of it for its name.
  */
  if (wcsncmp(file, L"http://", 7) == 0 || wcsncmp(file, L"https://", 8) == 0)
  {
    if (title && maxCharacters > 0)
    {
      int at = 0;
      while (file[at] && at < maxCharacters - 1)
      {
        title[at] = file[at];
        at++;
      }
      title[at] = 0;
    }

    if (length)
      *length = -1;

    return true;
  }

  if (!loadPlugins())
    return false;

  /* the plugin of the input that claims the file is the one that reads it */
  if (!selectInput(file))
    return false;

  /* the plugin does not have to know how to read the information */
  if (!input || !input->GetFileInfo)
    return false;

  wchar_t buffer[GETFILEINFO_TITLE_LENGTH];
  int time = -1;

  input->GetFileInfo(file, buffer, &time);

  if (title && maxCharacters > 0)
  {
    /*
      The name of the song comes out of the tags of the file, when they
      are read at this time.
    */
    std::string name = readMetadata ? titleOfFile(file) : NameOfFile(file);
    name = WrittenTitle(name, convertUnderscores, convertPercent20);

    std::wstring wide = WideFromUtf8(name);

    int at = 0;
    while (at < (int)wide.size() && at < maxCharacters - 1)
    {
      title[at] = wide[at];
      at++;
    }
    title[at] = 0;
  }

  /* the plugin says that the file has no time with a negative number */
  if (length)
    *length = time < 0 ? -1 : time;

  return true;
}

const wchar_t *Playback::getFile(int index) const
{
  return playlist.getFile(index);
}

void Playback::playFile(int index)
{
  const wchar_t *file = playlist.getFile(index);
  if (!file)
    return;

  if (!loadPlugins())
    return;

  /* the song that plays is not over yet */
  songOver = false;
  songOverWaits = 0;

  /* the song that was playing stops */
  if (input)
  {
    if (input->IsPaused())
      input->UnPause();

    if (playlist.getCurrent() >= 0 && playlist.getCurrent() != index)
      input->Stop();
  }

  /*
    A song that comes from the network is taken down into a file of the
    system first.
  */
  std::wstring downloaded;
  const wchar_t *source = file;

  if (wcsncmp(file, L"http://", 7) == 0 || wcsncmp(file, L"https://", 8) == 0)
  {
    downloaded = NetworkDownload(file);

    if (downloaded.empty())
    {
      printf("the song cannot be taken down\n");
      playing = false;
      return;
    }

    source = downloaded.c_str();
  }

  /*
    The song that was chosen stays the one that is chosen, when it cannot be played.
  */
  playlist.setCurrent(index);
  playing = true;

  /* the plugin of the input that claims the song is the one that reads it */
  if (!selectInput(source))
  {
    /* the name of the song is said, for the file that cannot be read is
       not told apart from the plugins that are not there */
    printf("no plugin reads the song: %s\n", Utf8FromWide(source).c_str());

    /*
      The error is shown in the window of the player.
    */
    const wchar_t *name = file;
    for (const wchar_t *at = file; *at; at++)
    {
      if (*at == L'/' || *at == L'\\')
        name = at + 1;
    }

    setError((std::wstring(L"Cannot play the file: ") + name).c_str());

    playing = false;
    return;
  }

  if (input->Play(source) != 0)
  {
    printf("the song cannot be played\n");

    /*
      The error is shown in the window of the player.
    */
    const wchar_t *name = file;
    for (const wchar_t *at = file; *at; at++)
    {
      if (*at == L'/' || *at == L'\\')
        name = at + 1;
    }

    setError((std::wstring(L"Cannot play the file: ") + name).c_str());

    /*
      The song stays the one that was chosen.
    */
    playing = false;
    return;
  }

  /* the song plays, so the error of the one before it is gone */
  setError(nullptr);

  /*
    The equalizer takes the preset of the song that plays by itself, when the switch of it is
    on.
  */
  if (equalizer.isAuto() && equalizerPresets)
    equalizerPresets->loadAuto(file, &equalizer);

  /*
    The name of the song is read out of the tags of the file, when the
    names of them are read at this time.  The file is not read again when the list of the
    songs has the name of the song already: a file that is read twice is
    slow when it is on a share of the network, and the player is held up
    by the reading of it.
  */
  if (readsMetadataWhenPlayed() && !hasTheNameOfTheSong(playlist, index, file))
  {
    std::string name = WrittenTitle(titleOfFile(file), convertUnderscores, convertPercent20);

    playlist.setInfo(index, WideFromUtf8(name).c_str(), playlist.getLength(index));
  }

  /*
    The gain of the song is read out of the tags of the file, when the switch of it is
    on.
  */
  updateReplayGain(file);

  /* the window of the player is told that a song begins */
  if (songStarted)
    songStarted(songStartedContext);
}

/*
  The gain that is put into the sound of the song that plays is worked
  out.
*/
void Playback::updateReplayGain(const wchar_t *file)
{
  replayGainFactor = 1.0f;

  if (!replayGain || !file || !file[0])
    return;

  float gain = 0.0f;
  bool found = false;

  SongTag tag;
  if (TagRead(file, &tag))
  {
    const std::string &value = replayGainSource == 1 ? tag.replayGainAlbum
                                                     : tag.replayGainTrack;

    if (!value.empty())
    {
      /* the gain of the song is a number of decibels */
      gain = (float)strtod(value.c_str(), nullptr);
      found = true;
    }
  }

  if (!found)
  {
    /* the songs that have no gain of them are made louder or quieter
       with the gain of the options of it */
    if (replayGainPreferredOnly)
      return;

    gain = replayGainNonRgGain;
  }

  gain += replayGainPreamp;

  /* the gain of the sound is the number of decibels of it */
  replayGainFactor = (float)pow(10.0, gain / 20.0);
}

/*
  The button that plays, when the player is stopped, the song
  plays again when it was paused, and it begins again when it plays.
*/
void Playback::play()
{
  if (!playing)
  {
    /* the song that is chosen plays */
    if (playlist.getCurrent() < 0)
    {
      if (playlist.getCount())
        playFile(0);
      return;
    }

    playFile(playlist.getCurrent());
    return;
  }

  if (!input)
    return;

  if (input->IsPaused())
    input->UnPause();
  else
    playFile(playlist.getCurrent());
}

/*
  The button that pauses, when it plays, and it plays again when it is paused.
*/
void Playback::pause()
{
  if (!input || !playing)
    return;

  if (input->IsPaused())
    input->UnPause();
  else
    input->Pause();
}

/*
  The button that stops.
*/
void Playback::stop()
{
  /* the error of a song that could not be played is gone with it */
  setError(nullptr);

  if (!input || !playing)
    return;

  input->Stop();
  playing = false;
  songOver = false;
}

/*
  The button that goes to the next song, when the player plays,
  and the list begins again when the repeat is on.
*/
void Playback::next()
{
  if (!playlist.getCount())
    return;

  int next = -1;

  if (shuffle)
    next = playlist.getRandom(playlist.getCurrent());
  else
  {
    next = playlist.getCurrent() + 1;
    if (next >= playlist.getCount())
      next = repeat ? 0 : -1;
  }

  if (next < 0)
    return;

  if (playing)
    playFile(next);
  else
    playlist.setCurrent(next);
}

/*
  The button that goes to the song before.
*/
void Playback::previous()
{
  if (!playlist.getCount())
    return;

  int previous = -1;

  if (shuffle)
    previous = playlist.getRandomBack();
  else
  {
    previous = playlist.getCurrent() - 1;
    if (previous < 0)
      previous = repeat ? playlist.getCount() - 1 : -1;
  }

  if (previous < 0)
    return;

  if (playing)
    playFile(previous);
  else
    playlist.setCurrent(previous);
}

void Playback::seek(int timeInMs)
{
  if (!input || playlist.getCurrent() < 0)
    return;

  input->SetOutputTime(timeInMs);
}

/*
  The sound goes a number of seconds forward or back.
*/
void Playback::seekRelative(int seconds)
{
  if (!input || playlist.getCurrent() < 0)
    return;

  int time = getTime() + seconds * 1000;

  if (time < 0)
    time = 0;

  int length = getLength();
  if (length > 0 && time > length)
    time = length;

  input->SetOutputTime(time);
}

bool Playback::isPlaying() const
{
  if (!input || !playing || playlist.getCurrent() < 0)
    return false;

  return !input->IsPaused();
}

/*
  The song that is ten songs away plays.
*/
void Playback::jumpForward(int count)
{
  if (!playlist.getCount())
    return;

  int next = playlist.getCurrent();

  for (int i = 0; i < count; i++)
  {
    next++;
    if (next >= playlist.getCount())
    {
      if (!repeat)
        return;

      next = 0;
    }
  }

  if (next == playlist.getCurrent())
    return;

  if (playing)
    playFile(next);
  else
    playlist.setCurrent(next);
}

void Playback::jumpBack(int count)
{
  if (!playlist.getCount())
    return;

  int previous = playlist.getCurrent();

  for (int i = 0; i < count; i++)
  {
    previous--;
    if (previous < 0)
    {
      if (!repeat)
        return;

      previous = playlist.getCount() - 1;
    }
  }

  if (previous == playlist.getCurrent())
    return;

  if (playing)
    playFile(previous);
  else
    playlist.setCurrent(previous);
}

/*
  The first song of the list plays.
*/
void Playback::first()
{
  if (!playlist.getCount())
    return;

  if (playing)
    playFile(0);
  else
    playlist.setCurrent(0);
}

/*
  The last song of the list plays.
*/
void Playback::last()
{
  if (!playlist.getCount())
    return;

  int end = playlist.getCount() - 1;

  if (playing)
    playFile(end);
  else
    playlist.setCurrent(end);
}

/*
  The sound goes down little by little and the player stops, the same
  way the client of windows does it.  The sound goes down a little with
  every step of it, and the player stops when it is gone.
*/
void Playback::fadeOutAndStop()
{
  if (!playing || !input)
    return;

  fading = true;
  fadeStart = getVolume();
  fadeCount = 0;
}

/*
  The sound goes down a little further.  The player stops when the sound
  is gone, and it is told that it did.
*/
bool Playback::fadeDown()
{
  if (!fading)
    return false;

  /* the sound goes down in twenty steps.  The
     name of the song stays, the same way there too. */
  int count = fadeCount;
  fadeCount = count + 13;

  if (count < 243)
  {
    int volume = fadeStart * (243 - count) >> 8;
    if (volume > 255) volume = 255;
    if (volume < 0) volume = 0;
    this->volume = volume;
    if (output)
      output->SetVolume(volume);
    return true;
  }

  fading = false;
  volume = 0;
  if (output)
    output->SetVolume(0);
  error[0] = 0;
  if (input && playing)
    input->Stop();
  playing = false;
  return true;
}

void Playback::setSongOver()
{
  songOver = true;
}

void Playback::songEnded()
{
  if (!input || !playing || playlist.getCurrent() < 0)
    return;

  /* the song is paused, it has not ended */
  if (input->IsPaused())
    return;

  int length = getLength();

  /*
    The song is over when the time of it reached the length that the
    plugin tells, or when the plugin says that it read the whole song and
    the sound of it has been played.  The length of a song is an estimate
    for some kinds of files, so the time of it can stop short of the
    length, and the player would wait for a song that is over.
  */
  bool over = length > 0 && getTime() >= length;

  if (!over && songOver)
  {
    songOverWaits++;

    /* the sound that the plugin wrote has been played, or the output is not playing it */
    int written = output ? output->GetWrittenTime() : 0;
    over = getTime() >= written || songOverWaits > 20;
  }

  /* the song is still going */
  if (!over)
    return;

  /*
    The player stops when the song that plays is over and the switch of
    the stop after it is on.
  */
  if (stopAfterCurrent)
  {
    stopAfterCurrent = false;
    input->Stop();
    playing = false;
    return;
  }

  /*
    The list of the songs does not go on by itself when the song is over, when the switch of the
    manual advance is on.
  */
  if (manualAdvance && !repeat)
  {
    input->Stop();
    playing = false;
    return;
  }

  /*
    The song is over: the next one plays.  The player stops when the list is over and the
    repeat is not on.
  */
  int next;

  if (shuffle)
  {
    /*
      The songs play in a random order.
    */
    next = playlist.getRandom(playlist.getCurrent());

    /*
      There is no other song to play and the repeat is not on, so the
      player stops.
    */
    if (next == playlist.getCurrent() && !repeat)
    {
      input->Stop();
      playing = false;
      return;
    }
  }
  else
  {
    next = playlist.getCurrent() + 1;

    if (next >= playlist.getCount())
      next = repeat ? 0 : -1;
  }

  if (next < 0)
  {
    input->Stop();
    playing = false;
    return;
  }

  playFile(next);
}

bool Playback::isPaused() const
{
  if (!input || !playing || playlist.getCurrent() < 0)
    return false;

  return input->IsPaused() != 0;
}

int Playback::getTime() const
{
  if (!input || playlist.getCurrent() < 0)
    return 0;

  return input->GetOutputTime();
}

int Playback::getLength() const
{
  if (!input || playlist.getCurrent() < 0)
    return 0;

  return input->GetLength();
}

/*
  The place in the song, from 0 to 256.  The bar of the skin is that wide,
  and the place is shown
*/
int Playback::getPosition() const
{
  int length = getLength();
  if (length <= 0)
    return 0;

  int time = getTime();
  if (time < 0)
    time = 0;
  if (time > length)
    time = length;

  return (time * 256) / length;
}

void Playback::setVolume(int volume)
{
  if (volume < 0) volume = 0;
  if (volume > 255) volume = 255;

  this->volume = volume;

  if (output)
    output->SetVolume(volume);
}

/*
  The name of the song that is playing.  The plugin of the input gives it,
  and the name of the file is the one to fall back on.
*/
bool Playback::getSongName(wchar_t *name, int maxCharacters) const
{
  if (!name || maxCharacters <= 0)
    return false;

  name[0] = 0;

  if (!input || playlist.getCurrent() < 0)
    return false;

  /*
    The plugin of the input fills the whole buffer that it is given, so
    it gets one of its own.  The name is then cut to what the caller
    asked for.
  */
  wchar_t title[GETFILEINFO_TITLE_LENGTH];
  title[0] = 0;

  input->GetFileInfo(nullptr, title, nullptr);

  if (title[0])
  {
    int length = (int)wcslen(title);
    if (length > maxCharacters - 1)
      length = maxCharacters - 1;

    memcpy(name, title, length * sizeof(wchar_t));
    name[length] = 0;
    return true;
  }

  /* the name of the file without the directory and without the ending */
  const wchar_t *file = getFile(playlist.getCurrent());
  if (!file)
    return false;

  const wchar_t *start = file;
  for (const wchar_t *c = file; *c; c++)
  {
    if (*c == '/' || *c == '\\')
      start = c + 1;
  }

  int at = 0;
  for (; start[at] && at < maxCharacters - 1; at++)
  {
    if (start[at] == '.')
      break;
    name[at] = start[at];
  }
  name[at] = 0;

  return name[0] != 0;
}

/*
  The error of the song that cannot be played is kept, so that the window
  of the player can show it.
*/
void Playback::setError(const wchar_t *text)
{
  if (!text || !text[0])
  {
    error[0] = 0;
    return;
  }

  wcsncpy(error, text, (int)sizeof(error) / sizeof(*error) - 1);
  error[(int)sizeof(error) / sizeof(*error) - 1] = 0;
}

int Playback::getBitrate() const
{
  if (!inputBitrate)
    return 0;

  return inputBitrate();
}

int Playback::getSampleRate() const
{
  if (!inputSampleRate)
    return 0;

  return inputSampleRate();
}
