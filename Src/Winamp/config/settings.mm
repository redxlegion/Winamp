/*
  The settings of the player.

  The settings of the client of windows are in a file of text, and these
  are the ones of the port: the volume and the balance of the sound, the
  switches of the player, the skin, the place of the window, the bands
  of the equalizer and the place of the window of the list of the songs.
*/

#include "settings.h"

#include "config.h"

#include "../skin/skin_window.h"
#include "../playback/playback.h"

void LoadSettings(Config &config, SkinWindow *window, Playback *playback)
{
  if (!window)
    return;

  SkinState *state = window->getSkin()->getState();

  /* the volume and the balance of the sound */
  int volume = config.getInt(SETTINGS_SECTION_PLAYER, "volume", state->volume);
  if (volume < 0) volume = 0;
  if (volume > 255) volume = 255;
  state->volume = volume;

  int balance = config.getInt(SETTINGS_SECTION_PLAYER, "balance", state->balance);
  if (balance < -127) balance = -127;
  if (balance > 127) balance = 127;
  state->balance = balance;

  /* the switches of the player */
  state->shuffle = config.getBool(SETTINGS_SECTION_PLAYER, "shuffle", state->shuffle) ? 1 : 0;

  /*
    The rate of the shuffle: the order of the songs changes a little when
    it is slow and a lot when it is fast.  The songs that are put in the list are put in it in
    the order of their names, when the switch of it is on.
  */
  if (playback)
  {
    int rate = config.getInt(SETTINGS_SECTION_PLAYER, "shuffle_morph_rate", 50);
    if (rate < 0) rate = 0;
    if (rate > 50) rate = 50;
    playback->setShuffleMorphRate(rate);

    playback->setSortFilesByName(
        config.getBool(SETTINGS_SECTION_PLAYER, "sort_files_by_name", false));
  }
  state->repeat = config.getBool(SETTINGS_SECTION_PLAYER, "repeat", state->repeat) ? 1 : 0;

  /*
    The setting of the original player: when it is off, the list of the
    songs goes on by itself when the song is over.
  */
  state->manualAdvance = config.getBool(SETTINGS_SECTION_PLAYER, "pladv", true) ? 0 : 1;

  /* the wheel of the mouse does not make the sound of the player louder */
  state->noMouseWheel = config.getBool(SETTINGS_SECTION_PLAYER, "nomwheel", false) ? 1 : 0;

  /*
    The windows of the player are put against each other when they are
    moved.
  */
  state->snap = config.getBool(SETTINGS_SECTION_PLAYER, "snap", true) ? 1 : 0;

  {
    int length = config.getInt(SETTINGS_SECTION_PLAYER, "snaplen", state->snapLength);
    if (length < 0) length = 0;
    if (length > 100) length = 100;
    state->snapLength = length;
  }

  /* the tips of the windows of the player are shown */
  state->tooltips = config.getBool(SETTINGS_SECTION_PLAYER, "ttips", false) ? 1 : 0;

  /* the pointers of the mouse are the ones of the skin */
  state->skinnedCursors = config.getBool(SETTINGS_SECTION_PLAYER, "usecursors", true) ? 1 : 0;

  /*
    The bands of the equalizer are the ones of the client of windows or
    the ones of the standard.
  */
  state->eqFrequencies = config.getInt(SETTINGS_SECTION_PLAYER, "eq_frequencies", 0) ? 1 : 0;

  /*
    The songs that are taken out of the disk go to the bin of the trash
    of the system.
  */
  state->recycleBin = config.getBool(SETTINGS_SECTION_PLAYER, "playlist_recyclebin", true) ? 1 : 0;

  /*
    The number of the song is written in front of its name in the list
    of the songs.
  */
  state->showNumbersInPlaylist = config.getBool(SETTINGS_SECTION_PLAYER, "shownumsinpl", true) ? 1 : 0;
  state->zeroPadNumbers = config.getBool(SETTINGS_SECTION_PLAYER, "zeropadplnum", false) ? 1 : 0;

  /*
    The way the list of the songs is written: the size of the font of the
    names of the songs, the font itself, the way the names are written
    and the size of the bar that scrolls the list.
  */
  {
    int size = config.getInt(SETTINGS_SECTION_PLAYER, "pe_fontsize", state->playlistFontSize);
    if (size < 6) size = 6;
    if (size > 36) size = 36;
    state->playlistFontSize = size;

    state->playlistCustomFont = config.getBool(SETTINGS_SECTION_PLAYER, "custom_plfont", false) ? 1 : 0;

    config.getString(SETTINGS_SECTION_PLAYER, "playlist_custom_font", state->playlistFontName,
                     (int)(sizeof(state->playlistFontName) / sizeof(state->playlistFontName[0])),
                     L"Arial");

    int scroll = config.getInt(SETTINGS_SECTION_PLAYER, "plscrollsize", state->playlistScrollSize);
    if (scroll < 0) scroll = 0;
    if (scroll > 40) scroll = 40;
    state->playlistScrollSize = scroll;

    int direction = config.getInt(SETTINGS_SECTION_PLAYER, "pe_direction", state->playlistDirection);
    if (direction < 0) direction = 0;
    if (direction > 2) direction = 0;
    state->playlistDirection = direction;

    state->playlistWheelDouble = config.getBool(SETTINGS_SECTION_PLAYER, "plmw2xscroll", true) ? 1 : 0;
  }

  /*
    The way the visualiser shows the sound: the bands of the spectrum,
    the shape of the sound, or nothing at all.
  */
  {
    int mode = config.getInt(SETTINGS_SECTION_PLAYER, "analysermode", state->analyserMode);
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 1;
    state->analyserMode = mode;
  }

  /*
    The sound of the player: it is put into one channel or not, the gain
    of the song is used or not, and the priority of the thread that plays
    it.
  */
  if (playback)
  {
    playback->setForceMono(config.getBool(SETTINGS_SECTION_PLAYER, "force_mono", false));

    /*
      The gain of the song is the one that is in the tags of the file.
    */
    playback->setReplayGain(config.getBool(SETTINGS_SECTION_PLAYER, "replaygain", false));

    int source = config.getInt(SETTINGS_SECTION_PLAYER, "replaygain_source", 0);
    if (source < 0) source = 0;
    if (source > 1) source = 0;
    playback->setReplayGainSource(source);

    playback->setReplayGainPreferredOnly(
        config.getBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only", false));

    playback->setReplayGainNonRgGain(
        config.getInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain", 0) / 1000.0f);

    playback->setReplayGainPreamp(
        config.getInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp", 0) / 1000.0f);

    int priority = config.getInt(SETTINGS_SECTION_PLAYER, "thread_priority", 2);
    if (priority < 0) priority = 0;
    if (priority > 2) priority = 2;
    playback->setThreadPriority(priority);
  }

  /*
    The way the names of the songs are written: the format of the names
    of the tags is wanted or not, the format itself, when the tags are
    read and the way the names of the files are written.
  */
  if (playback)
  {
    playback->setAdvancedTitleFormat(
        config.getBool(SETTINGS_SECTION_PLAYER, "advanced_title_format", false));

    playback->setTitleFormat(
        config.getText(SETTINGS_SECTION_PLAYER, "title_format", "%artist% - %title%"));

    int reading = config.getInt(SETTINGS_SECTION_PLAYER, "metadata_reading", 3);
    if (reading < 0) reading = 0;
    if (reading > 3) reading = 3;
    playback->setMetadataReading(reading);

    playback->setConvertUnderscores(
        config.getBool(SETTINGS_SECTION_PLAYER, "convert_underscores", false));

    playback->setConvertPercent20(
        config.getBool(SETTINGS_SECTION_PLAYER, "convert_percent20", false));
  }

  /* the window of the player twice the size */
  if (config.getBool(SETTINGS_SECTION_PLAYER, "dsize", false) != (state->doubleSize != 0))
  {
    state->doubleSize = config.getBool(SETTINGS_SECTION_PLAYER, "dsize", false) ? 1 : 0;
    window->setDoubleSize(state->doubleSize != 0);
  }

  /* the time that is left instead of the time that is gone */
  if (config.getBool(SETTINGS_SECTION_PLAYER, "timeleft", false) != (state->timeLeftMode != 0))
  {
    state->timeLeftMode = config.getBool(SETTINGS_SECTION_PLAYER, "timeleft", false) ? 1 : 0;
    window->setTimeLeftMode(state->timeLeftMode != 0);
  }

  /* the name of the song scrolls by itself */
  state->autoScroll = config.getBool(SETTINGS_SECTION_PLAYER, "autoscroll", true) ? 1 : 0;

  /* the buttons of the bottom of the playlist work with a single click */
  bool oldSchoolButtons = config.getBool(SETTINGS_SECTION_PLAYER, "oldschoolbuttons", false);
  window->setOldSchoolPlaylistButtons(oldSchoolButtons);

  /*
    The window of the list of the songs is made another size freely,
    and not in the steps of the pieces of the skin, when the option of it is on.
  */
  window->getPlaylistWindow()->setFreeSize(
      config.getBool(SETTINGS_SECTION_PLAYER, "freesize", false));

  /* the window of the equalizer is twice the size when the main window
     is twice the size */
  window->setEqualizerDoubleSize(config.getBool(SETTINGS_SECTION_PLAYER, "eqdsize", true));

  /* the place of the song in the list of the songs is shown with the
     name of it */
  window->getSkin()->getState()->showSongNumber =
    config.getBool(SETTINGS_SECTION_PLAYER, "dotitlenum", true);

  /*
    The font of the skin is used for the name of the song, when the option of it is on.
  */
  window->getSkin()->getState()->skinFont =
    config.getBool(SETTINGS_SECTION_PLAYER, "bifont", false);

  /*
    The bar of the title of the windows is dimmed when they are not in
    front, when the option of
    it is on.
  */
  state->dimTitleBar = config.getBool(SETTINGS_SECTION_PLAYER, "hilite", true);
  window->setDimTitleBar(state->dimTitleBar);

  /*
    The bar of the buttons at the left of the window of the player is
    shown, when the option
    of it is on.
  */
  state->showClutterBar = config.getBool(SETTINGS_SECTION_PLAYER, "clutterbar", true);

  /* the window of the player follows the mouse from any place of it */
  state->easyMove = config.getBool(SETTINGS_SECTION_PLAYER, "easymove", true) ? 1 : 0;

  /* the window of the player always in front of the other windows */
  if (config.getBool(SETTINGS_SECTION_PLAYER, "alwaysontop", false) != window->isAlwaysOnTop())
    window->setAlwaysOnTop(config.getBool(SETTINGS_SECTION_PLAYER, "alwaysontop", false));

  /* the place of the window on the screen */
  int x = config.getInt(SETTINGS_SECTION_PLAYER, "main_x", -1);
  int y = config.getInt(SETTINGS_SECTION_PLAYER, "main_y", -1);
  if (x >= 0 && y >= 0)
    window->setPosition(x, y);

  if (playback)
  {
    playback->setVolume(state->volume);
    playback->setBalance(state->balance);

    /* the bands of the equalizer */
    Equalizer *bands = playback->getEqualizer();
    if (bands)
    {
      bool enabled = config.getBool(SETTINGS_SECTION_EQUALIZER, "enabled", bands->isEnabled());
      bands->setEnabled(enabled);

      for (int i = 0; i < EQUALIZER_BANDS; i++)
      {
        char key[32];
        snprintf(key, sizeof(key), "band%d", i);

        int value = config.getInt(SETTINGS_SECTION_EQUALIZER, key, bands->getBand(i));
        if (value < 0) value = 0;
        if (value > 64) value = 64;
        bands->setBand(i, value);
      }

      int preamp = config.getInt(SETTINGS_SECTION_EQUALIZER, "preamp", bands->getPreamp());
      if (preamp < 0) preamp = 0;
      if (preamp > 64) preamp = 64;
      bands->setPreamp(preamp);

      /*
        The settings of the song that plays are used by the equalizer
        when the switch of it is on.
      */
      bands->setAuto(config.getBool(SETTINGS_SECTION_PLAYER, "autoload_eq", false));
    }
  }

  /* the window rolled up into a bar */
  bool shade = config.getBool(SETTINGS_SECTION_PLAYER, "windowshade", false);
  if (shade && !window->getSkin()->isShaded())
    window->toggleShade();

  window->refresh();
}

void SaveSettings(Config &config, SkinWindow *window, Playback *playback,
                  const wchar_t *skinDirectory)
{
  if (skinDirectory)
    config.setString(SETTINGS_SECTION_PLAYER, "skin", skinDirectory);

  if (!window)
    return;

  SkinState *state = window->getSkin()->getState();

  /* the volume and the balance of the sound */
  config.setInt(SETTINGS_SECTION_PLAYER, "volume", state->volume);
  config.setInt(SETTINGS_SECTION_PLAYER, "balance", state->balance);

  /* the switches of the player */
  config.setBool(SETTINGS_SECTION_PLAYER, "shuffle", state->shuffle != 0);

  /* the rate of the shuffle and the order of the songs that are put in
     the list */
  if (playback)
  {
    config.setInt(SETTINGS_SECTION_PLAYER, "shuffle_morph_rate", playback->getShuffleMorphRate());
    config.setBool(SETTINGS_SECTION_PLAYER, "sort_files_by_name", playback->isSortFilesByName());
  }
  config.setBool(SETTINGS_SECTION_PLAYER, "repeat", state->repeat != 0);
  config.setBool(SETTINGS_SECTION_PLAYER, "pladv", state->manualAdvance == 0);

  /* the wheel of the mouse does not make the sound of the player louder */
  config.setBool(SETTINGS_SECTION_PLAYER, "nomwheel", state->noMouseWheel != 0);

  /* the windows of the player are put against each other when they are moved */
  config.setBool(SETTINGS_SECTION_PLAYER, "snap", state->snap != 0);
  config.setInt(SETTINGS_SECTION_PLAYER, "snaplen", state->snapLength);

  /* the tips of the windows of the player are shown */
  config.setBool(SETTINGS_SECTION_PLAYER, "ttips", state->tooltips != 0);

  /* the pointers of the mouse are the ones of the skin */
  config.setBool(SETTINGS_SECTION_PLAYER, "usecursors", state->skinnedCursors != 0);

  /* the bands of the equalizer */
  config.setInt(SETTINGS_SECTION_PLAYER, "eq_frequencies", state->eqFrequencies);

  /* the songs that are taken out of the disk go to the bin of the trash */
  config.setBool(SETTINGS_SECTION_PLAYER, "playlist_recyclebin", state->recycleBin != 0);

  /* the number of the song is written in front of its name in the list */
  config.setBool(SETTINGS_SECTION_PLAYER, "shownumsinpl", state->showNumbersInPlaylist != 0);
  config.setBool(SETTINGS_SECTION_PLAYER, "zeropadplnum", state->zeroPadNumbers != 0);

  /* the gain of the song is used. */
  if (playback)
  {
    config.setBool(SETTINGS_SECTION_PLAYER, "replaygain", playback->isReplayGain());
    config.setInt(SETTINGS_SECTION_PLAYER, "replaygain_source", playback->getReplayGainSource());
    config.setBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only",
                   playback->isReplayGainPreferredOnly());
    config.setInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain",
                  (int)(playback->getReplayGainNonRgGain() * 1000.0f));
    config.setInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp",
                  (int)(playback->getReplayGainPreamp() * 1000.0f));
  }

  /*
    The way the bands of the spectrum are drawn, with the options of it.
  */
  config.setInt(SETTINGS_SECTION_PLAYER, "safire",
                state->analyserStyle | (state->oscilloscopeStyle << 2) |
                (state->analyserWideBands << 5));
  config.setInt(SETTINGS_SECTION_PLAYER, "safalloff", state->analyserFalloff);
  config.setBool(SETTINGS_SECTION_PLAYER, "sa_peaks", state->analyserPeaks != 0);
  config.setInt(SETTINGS_SECTION_PLAYER, "sa_peak_falloff", state->analyserPeakFalloff);

  /* the way the list of the songs is written */
  config.setInt(SETTINGS_SECTION_PLAYER, "pe_fontsize", state->playlistFontSize);
  config.setBool(SETTINGS_SECTION_PLAYER, "custom_plfont", state->playlistCustomFont != 0);
  config.setString(SETTINGS_SECTION_PLAYER, "playlist_custom_font", state->playlistFontName);
  config.setInt(SETTINGS_SECTION_PLAYER, "plscrollsize", state->playlistScrollSize);
  config.setInt(SETTINGS_SECTION_PLAYER, "pe_direction", state->playlistDirection);
  config.setBool(SETTINGS_SECTION_PLAYER, "plmw2xscroll", state->playlistWheelDouble != 0);

  /* the way the visualiser shows the sound */
  config.setInt(SETTINGS_SECTION_PLAYER, "analysermode", state->analyserMode);

  /* the sound of the player */
  if (playback)
  {
    config.setBool(SETTINGS_SECTION_PLAYER, "force_mono", playback->isForceMono());
    config.setInt(SETTINGS_SECTION_PLAYER, "thread_priority", playback->getThreadPriority());
  }

  /* the way the names of the songs are written */
  if (playback)
  {
    config.setBool(SETTINGS_SECTION_PLAYER, "advanced_title_format",
                   playback->isAdvancedTitleFormat());
    config.setText(SETTINGS_SECTION_PLAYER, "title_format",
                   playback->getTitleFormat().c_str());
    config.setInt(SETTINGS_SECTION_PLAYER, "metadata_reading",
                  playback->getMetadataReading());
    config.setBool(SETTINGS_SECTION_PLAYER, "convert_underscores",
                   playback->isConvertUnderscores());
    config.setBool(SETTINGS_SECTION_PLAYER, "convert_percent20",
                   playback->isConvertPercent20());
  }

  /* the window of the player twice the size */
  config.setBool(SETTINGS_SECTION_PLAYER, "dsize", state->doubleSize != 0);

  /* the time that is left instead of the time that is gone */
  config.setBool(SETTINGS_SECTION_PLAYER, "timeleft", state->timeLeftMode != 0);

  /* the name of the song scrolls by itself */
  config.setBool(SETTINGS_SECTION_PLAYER, "autoscroll", state->autoScroll != 0);

  /* the window of the player follows the mouse from any place of it */
  config.setBool(SETTINGS_SECTION_PLAYER, "easymove", state->easyMove != 0);

  /* the window of the player always in front of the other windows */
  config.setBool(SETTINGS_SECTION_PLAYER, "alwaysontop", window->isAlwaysOnTop());

  /* the place of the window on the screen */
  int x = 0, y = 0;
  window->getPosition(&x, &y);
  config.setInt(SETTINGS_SECTION_PLAYER, "main_x", x);
  config.setInt(SETTINGS_SECTION_PLAYER, "main_y", y);

  /* the window rolled up into a bar */
  config.setBool(SETTINGS_SECTION_PLAYER, "windowshade", window->getSkin()->isShaded());

  /* the buttons of the bottom of the playlist work with a single click */
  config.setBool(SETTINGS_SECTION_PLAYER, "oldschoolbuttons",
                 window->isOldSchoolPlaylistButtons());

  /* the window of the equalizer is twice the size when the main window
     is twice the size */
  config.setBool(SETTINGS_SECTION_PLAYER, "eqdsize", window->isEqualizerDoubleSize());

  /* the place of the song in the list of the songs is shown with the
     name of it */
  config.setBool(SETTINGS_SECTION_PLAYER, "dotitlenum",
                 window->getSkin()->getState()->showSongNumber);

  /*
    The font of the skin is used for the name of the song, when the option of it is on.
  */
  config.setBool(SETTINGS_SECTION_PLAYER, "bifont",
                 window->getSkin()->getState()->skinFont);

  /*
    The bar of the title of the windows is dimmed when they are not in
    front, when the option of
    it is on.
  */
  config.setBool(SETTINGS_SECTION_PLAYER, "hilite",
                 window->getSkin()->getState()->dimTitleBar);

  /*
    The bar of the buttons at the left of the window of the player is
    shown, when the option
    of it is on.
  */
  config.setBool(SETTINGS_SECTION_PLAYER, "clutterbar",
                 window->getSkin()->getState()->showClutterBar);

  /*
    The window of the list of the songs is made another size freely,
    and not in the steps of the pieces of the skin, when the option of it is on.
  */
  config.setBool(SETTINGS_SECTION_PLAYER, "freesize",
                 window->getPlaylistWindow()->isFreeSize());

  if (playback)
  {
    /* the bands of the equalizer */
    Equalizer *bands = playback->getEqualizer();
    if (bands)
    {
      config.setBool(SETTINGS_SECTION_EQUALIZER, "enabled", bands->isEnabled());

      for (int i = 0; i < EQUALIZER_BANDS; i++)
      {
        char key[32];
        snprintf(key, sizeof(key), "band%d", i);
        config.setInt(SETTINGS_SECTION_EQUALIZER, key, bands->getBand(i));
      }

      config.setInt(SETTINGS_SECTION_EQUALIZER, "preamp", bands->getPreamp());
    }
  }

  /*
    The settings of the song that plays are used by the equalizer, the
    same way the client of windows uses them.
  */
  if (playback)
  {
    Equalizer *bands = playback->getEqualizer();
    if (bands)
      config.setBool(SETTINGS_SECTION_PLAYER, "autoload_eq", bands->isAuto());
  }

  /* the place and the size of the window of the list of the songs */
  SkinPlaylistWindow *playlist = window->getPlaylistWindow();
  if (playlist && playlist->hwnd)
  {
    int px = 0, py = 0;
    playlist->getPosition(&px, &py);

    config.setInt(SETTINGS_SECTION_PLAYLIST, "x", px);
    config.setInt(SETTINGS_SECTION_PLAYLIST, "y", py);
    config.setInt(SETTINGS_SECTION_PLAYLIST, "width", playlist->getWidth());
    config.setInt(SETTINGS_SECTION_PLAYLIST, "height", playlist->getHeight());
    config.setBool(SETTINGS_SECTION_PLAYLIST, "shaded", playlist->isShaded());
    config.setBool(SETTINGS_SECTION_PLAYLIST, "open", window->isPlaylistOpen());
  }
  else
  {
    /* the window of the list of the songs is closed */
    config.setBool(SETTINGS_SECTION_PLAYLIST, "open", false);
  }

  /* the place and the size of the window of the equalizer */
  SkinEqualizerWindow *equalizer = window->getEqualizerWindow();
  if (equalizer && equalizer->hwnd)
  {
    int ex = 0, ey = 0;
    equalizer->getPosition(&ex, &ey);

    config.setInt(SETTINGS_SECTION_EQUALIZER, "x", ex);
    config.setInt(SETTINGS_SECTION_EQUALIZER, "y", ey);
    config.setInt(SETTINGS_SECTION_EQUALIZER, "width", equalizer->getWidth());
    config.setInt(SETTINGS_SECTION_EQUALIZER, "height", equalizer->getHeight());
    config.setBool(SETTINGS_SECTION_EQUALIZER, "shaded", equalizer->isShaded());
    config.setBool(SETTINGS_SECTION_EQUALIZER, "open", window->isEqualizerOpen());
  }
  else
  {
    /* the window of the equalizer is closed */
    config.setBool(SETTINGS_SECTION_EQUALIZER, "open", false);
  }
}
