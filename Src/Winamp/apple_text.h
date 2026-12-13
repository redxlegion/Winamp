/*
  The text of the system, and the bytes of UTF-8 of it.

  The files of macOS and the names of the songs in them are UTF-8, and
  the player keeps the names of them in the wide form, for the client of
  windows keeps them in it too.  These are the changes between the two
  forms of a text of the system.

  The text of the system is never nothing here: the places that want a
  text of it, such as the titles of the menus, do not take nothing.
*/

#ifndef NULLSOFT_WINAMP_APPLE_TEXT_H
#define NULLSOFT_WINAMP_APPLE_TEXT_H

#include <string>

#import <Foundation/Foundation.h>

/*
  The text of the system of the bytes of UTF-8.  The bytes that are not
  UTF-8 are the text of nothing.
*/
inline NSString * _Nonnull NSStringFromUtf8(const std::string &bytes)
{
  NSString *text = [NSString stringWithUTF8String:bytes.c_str()];
  return text ? text : @"";
}

/*
  The bytes of UTF-8 of the text of the system.  The text that is not
  there, or that cannot be turned into bytes, is empty.
*/
inline std::string Utf8FromNSString(NSString * _Nullable text)
{
  if (!text)
    return std::string();

  const char *bytes = text.UTF8String;
  if (!bytes)
    return std::string();

  return std::string(bytes);
}

#endif
