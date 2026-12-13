/*
  The songs that come from the network.

  The place of the network is taken down into a file of the system, and
  the file has the song of it in it.
*/

#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <string>
#include <sys/socket.h>
#include <unistd.h>

#import <Foundation/Foundation.h>

#include "network.h"

static int g_failures = 0;

static void Check(bool value, const char *what)
{
  if (!value)
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
  else
    printf("ok: %s\n", what);
}

/*
  A small place on the network that gives a song to whoever asks for it.
*/
class Server
{
public:
  Server()
  {
    handle = socket(AF_INET, SOCK_STREAM, 0);
    if (handle < 0)
    {
      Check(false, "socket");
      port = 0;
      return;
    }

    int yes = 1;
    setsockopt(handle, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;

    if (bind(handle, (struct sockaddr *)&address, sizeof(address)) != 0 ||
        listen(handle, 4) != 0)
      Check(false, "bind/listen");

    socklen_t size = sizeof(address);
    getsockname(handle, (struct sockaddr *)&address, &size);
    port = ntohs(address.sin_port);
  }

  ~Server()
  {
    if (handle)
      close(handle);
  }

  /* the place gives the song to the one that asks for it */
  void Serve(const char *body) const
  {
    int client = accept(handle, NULL, NULL);
    if (client < 0)
      return;

    char request[1024];
    ssize_t got = recv(client, request, sizeof(request) - 1, 0);
    if (got < 0)
      got = 0;
    request[got] = 0;

    char answer[1024];
    int size = snprintf(answer, sizeof(answer),
                         "HTTP/1.1 200 OK\r\n"
                         "Content-Type: audio/mpeg\r\n"
                         "Content-Length: %d\r\n"
                         "\r\n"
                         "%s",
                         (int)strlen(body), body);

    send(client, answer, size, 0);
    close(client);
  }

  int port;

private:
  mutable int handle;
};

int main()
{
  @autoreleasepool
  {
    Server server;

    /* the song of the place is the sound of it */
    const char *song = "ID3\x03\x00\x00\x00\x00\x00\x00the sound of the song";

    /* the place is asked for in a thread of its own */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
      server.Serve(song);
    });

    char address[256];
    snprintf(address, sizeof(address), "http://127.0.0.1:%d/song.mp3", server.port);

    std::wstring place;
    for (const char *at = address; *at; at++)
      place += (wchar_t)(unsigned char)*at;

    /* the place is taken down into a file of the system */
    std::wstring path = NetworkDownload(place);

    Check(!path.empty(), "the place of the network is taken down");

    if (!path.empty())
    {
      /* the name of the file is made of the bytes of it */
      std::string narrow;
      for (size_t at = 0; at < path.size(); at++)
        narrow += (char)(path[at] & 0xFF);

      FILE *file = fopen(narrow.c_str(), "rb");
      Check(file != nullptr, "the song that was taken down is in a file");

      if (file)
      {
        char buffer[256];
        size_t size = fread(buffer, 1, sizeof(buffer) - 1, file);
        buffer[size] = 0;
        fclose(file);

        Check(size == strlen(song) && memcmp(buffer, song, size) == 0,
              "the song that was taken down is the song of the place");
      }

      unlink(narrow.c_str());
    }
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
