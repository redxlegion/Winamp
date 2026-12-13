/*
  The settings of the player.

  The file of the settings is a file of text with sections and keys, the
  same way the file of the client of windows is.  The file of the system
  of macOS keeps the text as utf-8, so that the names of the files of the
  skins and of the songs can be in it.
*/

#include "config.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#import <Foundation/Foundation.h>

/* the name of the file of the settings and of the directory it is in */
static NSString *CONFIG_FILE_NAME = @"Winamp.ini";
static NSString *CONFIG_DIRECTORY_NAME = @"Winamp";

/* the file of the settings when it is not the one of the system */
static wchar_t g_configPath[1024];
static bool g_configPathKnown = false;

/*
  The wide string of the system is utf-32 on macOS, while the text of
  the system is utf-16, so the characters outside of the basic plane come
  as two of them.
*/
static NSString *StringFromWide(const wchar_t *text)
{
  if (!text)
    return nil;

  size_t length = wcslen(text);
  NSMutableString *out = [NSMutableString stringWithCapacity:length];

  for (size_t i = 0; i < length; i++)
  {
    unsigned int code = (unsigned int)text[i];

    if (code > 0xFFFF)
    {
      code -= 0x10000;
      [out appendFormat:@"%C%C", (unichar)(0xD800 + (code >> 10)),
                           (unichar)(0xDC00 + (code & 0x3FF))];
    }
    else
      [out appendFormat:@"%C", (unichar)code];
  }

  return out;
}

/* the text of the system as a wide string of the system */
static void WideFromString(NSString *text, wchar_t *out, size_t maxCharacters)
{
  if (!out || maxCharacters == 0)
    return;

  out[0] = 0;
  if (!text)
    return;

  size_t length = [text length];
  size_t at = 0;

  for (size_t i = 0; i < length; i++)
  {
    unichar c = [text characterAtIndex:i];
    unsigned int code = c;

    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < length)
    {
      unichar next = [text characterAtIndex:i + 1];
      if (next >= 0xDC00 && next <= 0xDFFF)
      {
        code = 0x10000 + (((unsigned int)c - 0xD800) << 10) + ((unsigned int)next - 0xDC00);
        i++;
      }
    }

    if (at < maxCharacters - 1)
      out[at++] = (wchar_t)code;
  }

  out[at] = 0;
}

/*
  The text of the wide characters of the system becomes the text of the
  foundation of macOS.
*/
NSString *WinampStringFromWide(const wchar_t *text, size_t length)
{
  if (!text)
    return nil;

  NSMutableString *out = [NSMutableString stringWithCapacity:length];

  for (size_t i = 0; i < length; i++)
  {
    unsigned int code = (unsigned int)text[i];

    if (code > 0xFFFF)
    {
      code -= 0x10000;
      [out appendFormat:@"%C%C", (unichar)(0xD800 + (code >> 10)),
                           (unichar)(0xDC00 + (code & 0x3FF))];
    }
    else
      [out appendFormat:@"%C", (unichar)code];
  }

  return out;
}

/*
  The text of the foundation of macOS becomes the text of the wide
  characters of the system.
*/
std::wstring WinampWideFromString(NSString *text)
{
  std::wstring wide;
  if (!text)
    return wide;

  size_t length = [text length];

  for (size_t i = 0; i < length; i++)
  {
    unichar c = [text characterAtIndex:i];
    unsigned int code = c;

    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < length)
    {
      unichar next = [text characterAtIndex:i + 1];
      if (next >= 0xDC00 && next <= 0xDFFF)
      {
        code = 0x10000 + (((unsigned int)c - 0xD800) << 10) + ((unsigned int)next - 0xDC00);
        i++;
      }
    }

    wide += (wchar_t)code;
  }

  return wide;
}

/* the path of the file of the settings */
static NSString *ConfigPath()
{
  if (g_configPathKnown && g_configPath[0])
    return StringFromWide(g_configPath);

  NSArray *directories = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                             NSUserDomainMask, YES);
  NSString *base = [directories firstObject];
  if (!base)
    return nil;

  return [[base stringByAppendingPathComponent:CONFIG_DIRECTORY_NAME]
             stringByAppendingPathComponent:CONFIG_FILE_NAME];
}

Config::Config() = default;

/* the spaces around a piece of text are of no matter */
static std::string Trim(const std::string &text)
{
  size_t first = 0;
  while (first < text.size() && (text[first] == ' ' || text[first] == '\t' ||
                                 text[first] == '\r' || text[first] == '\n'))
    first++;

  size_t last = text.size();
  while (last > first && (text[last - 1] == ' ' || text[last - 1] == '\t' ||
                           text[last - 1] == '\r' || text[last - 1] == '\n'))
    last--;

  return text.substr(first, last - first);
}

void Config::parse(const char *text)
{
  if (!text)
    return;

  std::string section;

  const char *at = text;
  while (*at)
  {
    const char *end = strchr(at, '\n');
    std::string line = Trim(std::string(at, end ? (size_t)(end - at) : strlen(at)));
    at = end ? end + 1 : at + strlen(at);

    /* the lines that say nothing are skipped */
    if (line.empty() || line[0] == ';' || line[0] == '#')
      continue;

    /* a section holds the keys that come after it */
    if (line[0] == '[')
    {
      size_t close = line.find(']');
      if (close != std::string::npos)
        section = line.substr(1, close - 1);
      continue;
    }

    size_t equals = line.find('=');
    if (equals == std::string::npos)
      continue;

    std::string key = Trim(line.substr(0, equals));
    std::string value = Trim(line.substr(equals + 1));
    if (key.empty())
      continue;

    sections[section][key] = value;
  }
}

std::string Config::serialize() const
{
  std::string out;

  for (std::map<std::string, std::map<std::string, std::string> >::const_iterator s = sections.begin();
       s != sections.end(); s++)
  {
    out += '[';
    out += s->first;
    out += "]\n";

    for (std::map<std::string, std::string>::const_iterator k = s->second.begin();
         k != s->second.end(); k++)
    {
      out += k->first;
      out += '=';
      out += k->second;
      out += '\n';
    }

    out += '\n';
  }

  return out;
}

bool Config::open()
{
  NSString *path = ConfigPath();
  if (!path)
    return false;

  NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
  if (!text)
    return false;

  parse([text UTF8String]);
  return true;
}

bool Config::save()
{
  NSString *path = ConfigPath();
  if (!path)
    return false;

  /* the directory of the settings is made when it is not there */
  NSString *directory = [path stringByDeletingLastPathComponent];
  [[NSFileManager defaultManager] createDirectoryAtPath:directory
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];

  std::string text = serialize();
  NSString *contents = [NSString stringWithUTF8String:text.c_str()];
  if (!contents)
    return false;

  return [contents writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

/* the value of a setting, the one that is given when it is not there */
static const std::string *ConfigValue(const std::map<std::string, std::map<std::string, std::string> > &sections,
                                      const char *section, const char *key)
{
  std::map<std::string, std::map<std::string, std::string> >::const_iterator s = sections.find(section);
  if (s == sections.end())
    return nullptr;

  std::map<std::string, std::string>::const_iterator k = s->second.find(key);
  if (k == s->second.end())
    return nullptr;

  return &k->second;
}

int Config::getInt(const char *section, const char *key, int def) const
{
  const std::string *value = ConfigValue(sections, section, key);
  if (!value || value->empty())
    return def;

  return (int)strtol(value->c_str(), nullptr, 10);
}

void Config::setInt(const char *section, const char *key, int value)
{
  char text[32];
  snprintf(text, sizeof(text), "%d", value);
  sections[section][key] = text;
}

bool Config::getBool(const char *section, const char *key, bool def) const
{
  const std::string *value = ConfigValue(sections, section, key);
  if (!value || value->empty())
    return def;

  return strtol(value->c_str(), nullptr, 10) != 0;
}

void Config::setBool(const char *section, const char *key, bool value)
{
  sections[section][key] = value ? "1" : "0";
}

void Config::getString(const char *section, const char *key, wchar_t *out, int maxCharacters,
                       const wchar_t *def) const
{
  if (!out || maxCharacters <= 0)
    return;

  out[0] = 0;

  const std::string *value = ConfigValue(sections, section, key);
  if (!value || value->empty())
  {
    if (def)
    {
      size_t at = 0;
      for (; def[at] && at < (size_t)maxCharacters - 1; at++)
        out[at] = def[at];
      out[at] = 0;
    }
    return;
  }

  /* the text of the file is utf-8 */
  NSString *text = [NSString stringWithUTF8String:value->c_str()];
  if (!text)
    return;

  WideFromString(text, out, (size_t)maxCharacters);
}

void Config::setString(const char *section, const char *key, const wchar_t *value)
{
  if (!value)
    value = L"";

  /* the text of the file is utf-8 */
  NSString *text = StringFromWide(value);
  if (!text)
  {
    sections[section][key] = "";
    return;
  }

  NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
  if (!data)
  {
    sections[section][key] = "";
    return;
  }

  sections[section][key] = std::string((const char *)[data bytes], [data length]);
}

/*
  The text of a setting, as it is written in the file.  The text of the
  file is utf-8, so it is the same here.
*/
std::string Config::getText(const char *section, const char *key, const char *def) const
{
  const std::string *value = ConfigValue(sections, section, key);
  if (!value || value->empty())
    return def ? std::string(def) : std::string();

  return *value;
}

void Config::setText(const char *section, const char *key, const char *value)
{
  sections[section][key] = value ? std::string(value) : std::string();
}

const wchar_t *Config::getPath()
{
  static wchar_t path[1024];
  static bool known = false;

  if (known)
    return path[0] ? path : nullptr;

  known = true;

  NSString *file = ConfigPath();
  if (!file)
    return nullptr;

  WideFromString(file, path, sizeof(path) / sizeof(path[0]));
  return path;
}

void Config::setPath(const wchar_t *path)
{
  g_configPathKnown = true;

  size_t at = 0;
  for (; path && path[at] && at < sizeof(g_configPath) / sizeof(g_configPath[0]) - 1; at++)
    g_configPath[at] = path[at];
  g_configPath[at] = 0;
}

void ConfigUTF8FromWide(const wchar_t *text, char *out, int maxCharacters)
{
  if (!out || maxCharacters <= 0)
    return;

  out[0] = 0;
  if (!text || !text[0])
    return;

  NSString *string = StringFromWide(text);
  if (!string)
    return;

  const char *utf8 = [string UTF8String];
  if (!utf8)
    return;

  size_t at = 0;
  for (; utf8[at] && at < (size_t)maxCharacters - 1; at++)
    out[at] = utf8[at];
  out[at] = 0;
}
