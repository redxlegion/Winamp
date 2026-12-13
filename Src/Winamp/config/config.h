/*
  The settings of the player.

  The client of windows keeps the settings of the player in a file of
  text with sections and keys, the same way the files of the system of
  windows do.  This is the same thing on macOS, and the file lives in the
  place where the system keeps the settings of an application.

  The settings are read when the player starts and written when it ends,
  so that the player comes back the way it was left.
*/

#ifndef NULLSOFT_WINAMP_CONFIG_H
#define NULLSOFT_WINAMP_CONFIG_H

#include <wchar.h>

#include <map>
#include <string>

#ifdef __OBJC__
/*
  The text of the foundation of macOS is its own, and the text of the
  player is written with the wide characters of the system of windows.
  These are the ways from one of them to the other.
*/
@class NSString;

/* the text of the wide characters as the text of the foundation */
NSString *WinampStringFromWide(const wchar_t *text, size_t length);

/* the text of the foundation as the text of the wide characters */
std::wstring WinampWideFromString(NSString *text);
#endif

class Config
{
public:
  Config();

  /* reads the file of the settings; the player keeps the settings it
     knows when the file is not there */
  bool open();

  /* writes the file of the settings */
  bool save();

  /* a number of the settings */
  int getInt(const char *section, const char *key, int def) const;
  void setInt(const char *section, const char *key, int value);

  /* a switch of the settings */
  bool getBool(const char *section, const char *key, bool def) const;
  void setBool(const char *section, const char *key, bool value);

  /* the text of a setting; the buffer that is given holds it, and the
     text that is given is the one that is used when the setting is not
     in the file */
  void getString(const char *section, const char *key, wchar_t *out, int maxCharacters,
                 const wchar_t *def) const;
  void setString(const char *section, const char *key, const wchar_t *value);

  /* the text of a setting, as it is written in the file */
  std::string getText(const char *section, const char *key, const char *def) const;
  void setText(const char *section, const char *key, const char *value);

  /* the path of the file of the settings */
  static const wchar_t *getPath();

  /*
    The file of the settings is the one of the system, unless another
    one is named here.
  */
  static void setPath(const wchar_t *path);

private:
  /* the sections of the file and the keys in them */
  std::map<std::string, std::map<std::string, std::string> > sections;

  /* reads the text of the file into the sections */
  void parse(const char *text);

  /* the text of the sections, the one that is written into the file */
  std::string serialize() const;
};

/*
  The text of the wide string of the system as the text of the system,
  for the files of the system are named with it.
*/
void ConfigUTF8FromWide(const wchar_t *text, char *out, int maxCharacters);

#endif
