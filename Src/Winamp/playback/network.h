/*
  The songs that come from the network.

  A song that has a place on the network in it is taken down into a file
  of the system, the same way the client of windows takes it down into a
  file of its own.
*/

#ifndef NULLSOFT_WINAMP_NETWORK_H
#define NULLSOFT_WINAMP_NETWORK_H

#include <bfc/platform/platform.h>

#include <string>

/*
  The place of the network that is given is taken down into a file of the
  system, and the name of that file is given back.  The name is empty
  when the place cannot be taken down.
*/
std::wstring NetworkDownload(const std::wstring &url);

/*
  The way the player is in the network:

    0 - the player is always in the network,
    1 - the player is in the network only when the mac is in one,
    2 - the player is never in the network.

  The same way the client of windows has it.
*/
void NetworkSetInternetMode(int mode);

/* the player is in the network or it is not */
bool NetworkIsAvailable();

/*
  The place of the network that the songs come through, in the way the
  client of windows has it: the place of it and the number of the port
  of it, with a colon between them.
*/
void NetworkSetProxy(const wchar_t *proxy);

/*
  The text of a place of the network is asked for, and the text of it is
  given to the function that is called.  The function is called with
  nothing when the place cannot be reached.
*/
void NetworkFetchText(const wchar_t *url,
                      void (*done)(const wchar_t *text, void *context),
                      void *context);

#endif
