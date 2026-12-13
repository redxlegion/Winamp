/*
  The presets of the equalizer.

  The client of windows keeps the presets of the equalizer in a file of
  its own, the same way it does: the file holds the name of every preset
  and the bands of the equalizer with them.  The file of this port has the
  same shape as the one of the client, so the presets can be moved from
  one to the other.
*/

#include "eq_presets.h"

#include "../text.h"

#include <string.h>

#import <Foundation/Foundation.h>

#include "equalizer.h"

/* the mark that says that the file holds the presets of the equalizer */
static const char kSignature[] = "Winamp EQ library file v1.1\x1A!--";

/*
  The name at the beginning of the file is written without the end of it.
*/
#define SIGNATURE_SIZE 31

/*
  The place where the presets of the file begin.  The file of the client
  of windows has the name of 31 bytes at the beginning of it, and the
  file that this port wrote before has one byte more, so both of them
  are read.
*/
static size_t signatureLength(const char *bytes, size_t length)
{
  if (length >= 32 && !memcmp(bytes, kSignature, 32))
    return 32;

  if (length >= SIGNATURE_SIZE && !memcmp(bytes, kSignature, SIGNATURE_SIZE))
    return SIGNATURE_SIZE;

  return 0;
}

/* the size of the name of a preset in the file */
#define PRESET_NAME_SIZE 256

/* the size of one preset in the file: the name, the bands and the volume */
#define PRESET_SIZE (PRESET_NAME_SIZE + EQUALIZER_BANDS + 1)

/*
  The names of the presets are compared without the case of the letters.
*/
static int compareNoCase(const char *one, const char *two)
{
  for (; *one && *two; one++, two++)
  {
    int a = (unsigned char)*one;
    int b = (unsigned char)*two;

    if (a >= 'a' && a <= 'z') a -= 'a' - 'A';
    if (b >= 'a' && b <= 'z') b -= 'a' - 'A';

    if (a != b)
      return a - b;
  }

  return (unsigned char)*one - (unsigned char)*two;
}

EqPresets::EqPresets() = default;

void EqPresets::setDirectory(const wchar_t *directory)
{
  this->directory = directory ? directory : L"";

  path = this->directory;
  if (!path.empty())
    path += L'/';

  /* the file of the presets has the name of the one of the client */
  path += L"Winamp.q1";

  /* the file of the presets that are taken for the songs */
  songPath = this->directory;
  if (!songPath.empty())
    songPath += L'/';
  songPath += L"Winamp.q2";
}

/*
  The presets that are in the file.  The name of every one of them is
  read.
*/
std::vector<std::wstring> EqPresets::list()
{
  std::vector<std::wstring> names;

  NSString *file = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
  if (!file)
    return names;

  NSData *data = [NSData dataWithContentsOfFile:file];
  if (!data)
    return names;

  const char *bytes = (const char *)[data bytes];
  size_t length = [data length];

  /* the mark of the file has to be there */
  size_t header = signatureLength(bytes, length);
  if (!header)
    return names;

  size_t at = header;

  while (at + PRESET_SIZE <= length)
  {
    char name[PRESET_NAME_SIZE];
    memcpy(name, bytes + at, PRESET_NAME_SIZE);
    name[PRESET_NAME_SIZE - 1] = 0;

    names.push_back(WideFromUtf8(name));

    at += PRESET_SIZE;
  }

  return names;
}

/*
  The bands of the equalizer are read out of a preset.
*/
bool EqPresets::load(const wchar_t *name, Equalizer *equalizer)
{
  return loadFrom(path, name, equalizer);
}

/*
  The bands of the equalizer are read out of a file of presets.  The
  name of the preset is compared without the case of the letters, the
  same way the client of windows compares them.
*/
bool EqPresets::loadFrom(const std::wstring &file, const wchar_t *name, Equalizer *equalizer)
{
  if (!name || !equalizer)
    return false;

  NSString *path = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
  if (!path)
    return false;

  NSData *data = [NSData dataWithContentsOfFile:path];
  if (!data)
    return false;

  const char *bytes = (const char *)[data bytes];
  size_t length = [data length];

  size_t header = signatureLength(bytes, length);
  if (!header)
    return false;

  std::string wanted = Utf8FromWide(name);

  size_t at = header;

  while (at + PRESET_SIZE <= length)
  {
    char preset[PRESET_SIZE];
    memcpy(preset, bytes + at, PRESET_SIZE);
    preset[PRESET_NAME_SIZE - 1] = 0;

    at += PRESET_SIZE;

    if (compareNoCase(preset, wanted.c_str()))
      continue;

    /* the bands of the equalizer and the volume in front of them */
    for (int i = 0; i < EQUALIZER_BANDS; i++)
      equalizer->setBand(i, (unsigned char)preset[PRESET_NAME_SIZE + i]);

    int preamp = (unsigned char)preset[PRESET_NAME_SIZE + EQUALIZER_BANDS];
    if (preamp > 64) preamp = 64;
    equalizer->setPreamp(preamp);

    return true;
  }

  return false;
}

/*
  The bands of the equalizer are read out of the preset of the song that
  plays, when it is not there the
  preset that is the default one is taken.
*/
bool EqPresets::loadAuto(const wchar_t *song, Equalizer *equalizer)
{
  if (!song || !song[0] || !equalizer)
    return false;

  /* the name of the song without the way to it */
  std::wstring name = song;
  size_t at = name.find_last_of(L"/\\");
  if (at != std::wstring::npos)
    name = name.substr(at + 1);

  /* the preset of the song is looked for */
  if (loadFrom(songPath, name.c_str(), equalizer))
    return true;

  /* when it is not there, the preset that is the default one is taken */
  return loadFrom(path, L"Default", equalizer);
}

/*
  The bands of the equalizer are written into a preset.  The preset that
  has the name is written over.
*/
bool EqPresets::save(const wchar_t *name, Equalizer *equalizer)
{
  return saveTo(path, name, equalizer);
}

/*
  The bands of the equalizer are written into a preset of a song.  The
  presets of the songs are kept in a file of their own.
*/
bool EqPresets::saveSong(const wchar_t *name, Equalizer *equalizer)
{
  return saveTo(songPath, name, equalizer);
}

/*
  The bands of the equalizer are written into a preset of a file.  The
  preset that has the name is written over.
*/
bool EqPresets::saveTo(const std::wstring &file, const wchar_t *name, Equalizer *equalizer)
{
  if (!name || !equalizer)
    return false;

  NSString *path = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
  if (!path)
    return false;

  /* the file is read first, so that the other presets stay in it */
  std::vector<std::string> presets;

  NSData *data = [NSData dataWithContentsOfFile:path];
  if (data)
  {
    const char *bytes = (const char *)[data bytes];
    size_t length = [data length];

    size_t header = signatureLength(bytes, length);
    if (header)
    {
      size_t at = header;

      while (at + PRESET_SIZE <= length)
      {
        char preset[PRESET_SIZE];
        memcpy(preset, bytes + at, PRESET_SIZE);
        preset[PRESET_NAME_SIZE - 1] = 0;

        at += PRESET_SIZE;

        /* the preset that has the name is left out */
        if (compareNoCase(preset, Utf8FromWide(name).c_str()))
          presets.push_back(std::string(preset, sizeof(preset)));
      }
    }
  }

  /* the new preset is made */
  char preset[PRESET_SIZE];
  memset(preset, 0, sizeof(preset));

  strncpy(preset, Utf8FromWide(name).c_str(), PRESET_NAME_SIZE - 1);

  for (int i = 0; i < EQUALIZER_BANDS; i++)
    preset[PRESET_NAME_SIZE + i] = (char)equalizer->getBand(i);

  preset[PRESET_NAME_SIZE + EQUALIZER_BANDS] = (char)equalizer->getPreamp();

  presets.push_back(std::string(preset, sizeof(preset)));

  /* the file is written again with all of them */
  NSMutableData *out = [NSMutableData dataWithBytes:kSignature length:SIGNATURE_SIZE];
  if (!out)
    return false;

  for (size_t i = 0; i < presets.size(); i++)
    [out appendBytes:presets[i].data() length:PRESET_SIZE];

  return [out writeToFile:path atomically:YES];
}

/*
  A preset is taken out of the file.
*/
bool EqPresets::remove(const wchar_t *name)
{
  return removeFrom(path, name);
}

/*
  A preset of a song is taken out of the file of the songs.
*/
bool EqPresets::removeSong(const wchar_t *name)
{
  return removeFrom(songPath, name);
}

/*
  A preset is taken out of a file of presets.
*/
bool EqPresets::removeFrom(const std::wstring &file, const wchar_t *name)
{
  if (!name)
    return false;

  NSString *path = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
  if (!path)
    return false;

  NSData *data = [NSData dataWithContentsOfFile:path];
  if (!data)
    return false;

  const char *bytes = (const char *)[data bytes];
  size_t length = [data length];

  size_t header = signatureLength(bytes, length);
  if (!header)
    return false;

  std::vector<std::string> presets;

  size_t at = header;

  while (at + PRESET_SIZE <= length)
  {
    char preset[PRESET_SIZE];
    memcpy(preset, bytes + at, PRESET_SIZE);
    preset[PRESET_NAME_SIZE - 1] = 0;

    at += PRESET_SIZE;

    if (compareNoCase(preset, Utf8FromWide(name).c_str()))
      presets.push_back(std::string(preset, sizeof(preset)));
  }

  NSMutableData *out = [NSMutableData dataWithBytes:kSignature length:SIGNATURE_SIZE];
  if (!out)
    return false;

  for (size_t i = 0; i < presets.size(); i++)
    [out appendBytes:presets[i].data() length:PRESET_SIZE];

  return [out writeToFile:path atomically:YES];
}
