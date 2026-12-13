/*
  The letters of the names of the songs and of the files of them.

  The files of macOS and the names of the songs in them are UTF-8, and
  the player keeps the names of them in the wide form, for the client of
  windows keeps them in it too.  These are the changes between the two
  forms: the letters that are not of the latin alphabet are kept as they
  are, and the ones that are broken are made into the sign of a question.

  The wide form is UTF-32 on macOS, so that every letter of it is a
  letter of the whole of the unicode, and the bytes of it are UTF-8.
*/

#ifndef NULLSOFT_WINAMP_TEXT_H
#define NULLSOFT_WINAMP_TEXT_H

#include <stdlib.h>

#include <iomanip>
#include <sstream>
#include <string>

#include <bfc/string/utf8.h>

/*
  The text of a number, in the wide form.

  The names of the songs are wide, and the numbers that are written with
  them are wide too.  The functions of the printf of the system on macOS
  turn the wide strings into the letters of the locale, and they fail
  when they are not of it, so the wide text of the player is made here
  and not with them.
*/
inline std::wstring WideNumber(long long number)
{
  std::wostringstream out;
  out << number;
  return out.str();
}

/*
  The text of the time of a song, in the wide form: the minutes and the
  seconds, with a zero in front of the seconds when they are less than
  ten.
*/
inline std::wstring WideTime(int minutes, int seconds)
{
  std::wostringstream out;
  out << minutes << L":" << std::setfill(L'0') << std::setw(2) << seconds;
  return out.str();
}

/*
  The wide form of the bytes of UTF-8.  The bytes that are not UTF-8 are
  kept as they are, one letter for every byte, so that nothing is lost.
*/
inline std::wstring WideFromUtf8(const char *bytes)
{
  std::wstring wide;

  if (!bytes || !bytes[0])
    return wide;

  wchar_t *converted = UTF8_to_WCHAR(bytes);
  if (!converted)
    return wide;

  wide = converted;
  free(converted);

  return wide;
}

/*
  The wide form of the bytes of UTF-8.
*/
inline std::wstring WideFromUtf8(const std::string &bytes)
{
  return WideFromUtf8(bytes.c_str());
}

/*
  The wide form of the given number of bytes of UTF-8.
*/
inline std::wstring WideFromUtf8(const char *bytes, size_t length)
{
  if (!bytes || !length)
    return std::wstring();

  std::string text(bytes, length);

  return WideFromUtf8(text.c_str());
}

/*
  The bytes of UTF-8 of the wide form.  The letters that are not of the
  unicode are made into the sign of a question.
*/
inline std::string Utf8FromWide(const wchar_t *text)
{
  std::string bytes;

  if (!text || !text[0])
    return bytes;

  char *converted = WCHAR_to_UTF8(text);
  if (!converted)
    return bytes;

  bytes = converted;
  free(converted);

  return bytes;
}

/*
  The bytes of UTF-8 of the wide form.
*/
inline std::string Utf8FromWide(const std::wstring &text)
{
  return Utf8FromWide(text.c_str());
}

/*
  One letter of the unicode is put into the bytes of UTF-8.
*/
inline void AddUtf8Letter(std::string *text, unsigned int letter)
{
  if (letter < 0x80)
  {
    *text += (char)letter;
  }
  else if (letter < 0x800)
  {
    *text += (char)(0xC0 | (letter >> 6));
    *text += (char)(0x80 | (letter & 0x3F));
  }
  else if (letter < 0x10000)
  {
    *text += (char)(0xE0 | (letter >> 12));
    *text += (char)(0x80 | ((letter >> 6) & 0x3F));
    *text += (char)(0x80 | (letter & 0x3F));
  }
  else
  {
    *text += (char)(0xF0 | (letter >> 18));
    *text += (char)(0x80 | ((letter >> 12) & 0x3F));
    *text += (char)(0x80 | ((letter >> 6) & 0x3F));
    *text += (char)(0x80 | (letter & 0x3F));
  }
}

/*
  The bytes of UTF-8 of the letters of the latin alphabet of one byte.
  Every one of them is the letter of the same number of the unicode, and
  the files of the old times have their names in that form.
*/
inline std::string Utf8FromLatin1(const char *bytes, size_t length)
{
  std::string text;

  if (!bytes)
    return text;

  for (size_t at = 0; at < length && bytes[at]; at++)
    AddUtf8Letter(&text, (unsigned char)bytes[at]);

  return text;
}

/*
  The bytes of UTF-8 of the letters of the latin alphabet of one byte.
*/
inline std::string Utf8FromLatin1(const std::string &bytes)
{
  return Utf8FromLatin1(bytes.c_str(), bytes.size());
}

#endif
