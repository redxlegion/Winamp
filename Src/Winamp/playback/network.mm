/*
  The songs that come from the network.

  A song that has a place on the network in it is taken down into a file
  of the system.
*/

#include "network.h"

#include "../text.h"

#include <string>

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <Network/Network.h>

/*
  The way the player is in the network, and the place of the network
  that the songs come through.
*/
static int g_internetMode = 0;
static std::string g_proxy;

/*
  The text of the port is put into the text of the system.
*/
static NSString *NetworkStringFromWide(const std::wstring &text)
{
  return [NSString stringWithUTF8String:Utf8FromWide(text).c_str()];
}

static std::wstring NetworkWideFromString(NSString *text)
{
  if (!text)
    return std::wstring();

  return WideFromUtf8([text UTF8String]);
}

/*
  The way the player is in the network.
*/
void NetworkSetInternetMode(int mode)
{
  if (mode < 0) mode = 0;
  if (mode > 2) mode = 2;

  g_internetMode = mode;
}

/*
  The place of the network that the songs come through.
*/
void NetworkSetProxy(const wchar_t *proxy)
{
  g_proxy = Utf8FromWide(proxy);
}

/*
  The mac is in a network or it is not.  The way of the network is
  asked of the system.
*/
static bool NetworkIsConnected()
{
  __block bool connected = false;
  __block bool told = false;

  dispatch_semaphore_t done = dispatch_semaphore_create(0);

  nw_path_monitor_t monitor = nw_path_monitor_create();
  if (!monitor)
    return false;

  nw_path_monitor_set_queue(monitor, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
  nw_path_monitor_set_update_handler(monitor, ^(nw_path_t path) {
    if (told)
      return;

    told = true;
    connected = (nw_path_get_status(path) == nw_path_status_satisfied);
    dispatch_semaphore_signal(done);
  });

  nw_path_monitor_start(monitor);

  /* the way of the network is told in a moment */
  dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)));

  nw_path_monitor_cancel(monitor);

  return connected;
}

/*
  The player is in the network or it is not.
*/
bool NetworkIsAvailable()
{
  switch (g_internetMode)
  {
    case 2:
      /* the player is never in the network */
      return false;

    case 1:
      /* the player is in the network only when the mac is in one */
      return NetworkIsConnected();

    default:
      /* the player is always in the network */
      return true;
  }
}

/*
  The session of the network.  It goes through the place of the network
  that the songs come through, when there is one.
*/
static NSURLSession *NetworkSession()
{
  NSURLSessionConfiguration *configuration =
      [NSURLSessionConfiguration defaultSessionConfiguration];

  if (!g_proxy.empty())
  {
    /* the place of the network is the place of it and the number of the
       port of it, with a colon between them */
    std::string place = g_proxy;
    std::string host = place;
    std::string port = "80";

    size_t colon = place.find(':');
    if (colon != std::string::npos)
    {
      host = place.substr(0, colon);
      port = place.substr(colon + 1);
    }

    NSString *hostName = [NSString stringWithUTF8String:host.c_str()];
    NSString *portName = [NSString stringWithUTF8String:port.c_str()];

    if (!host.empty() && hostName && portName)
    {
      configuration.connectionProxyDictionary = @{
        @"HTTPEnable" : @YES,
        @"HTTPProxy" : hostName,
        @"HTTPPort" : portName,
        @"HTTPSEnable" : @YES,
        @"HTTPSProxy" : hostName,
        @"HTTPSPort" : portName
      };
    }
  }

  return [NSURLSession sessionWithConfiguration:configuration];
}

/*
  The place of the network that is given is taken down into a file of the
  system, and the name of that file is given back.  The name is empty
  when the place cannot be taken down.
*/
std::wstring NetworkDownload(const std::wstring &url)
{
  /* the player is not in the network, so the place cannot be reached */
  if (!NetworkIsAvailable())
    return std::wstring();

  /* the place of the network is made of the bytes of the name of it */
  std::string address;
  for (size_t at = 0; at < url.size(); at++)
    address += (char)(url[at] & 0xFF);

  if (address.empty())
    return std::wstring();

  NSString *text = [NSString stringWithUTF8String:address.c_str()];
  if (!text)
    return std::wstring();

  NSURL *place = [NSURL URLWithString:text];
  if (!place)
    return std::wstring();

  /*
    The place is taken down into a file of the system.  The file is in
    the folder of the temporary things of the system, and it has the name
    of the song that comes from it.
  */
  NSString *name = [place lastPathComponent];
  if (!name.length)
    name = @"song";

  NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"winamp"];
  [[NSFileManager defaultManager] createDirectoryAtPath:folder
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:nil];

  NSString *path = [folder stringByAppendingPathComponent:name];

  NSURLSessionDownloadTask *task = [NetworkSession()
      downloadTaskWithURL:place
    completionHandler:^(NSURL *where, NSURLResponse *answer, NSError *wrong) {
      if (!where || wrong)
        return;

      /* the place that was taken down goes to the file of it */
      [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
      [[NSFileManager defaultManager] moveItemAtURL:where toURL:[NSURL fileURLWithPath:path] error:nil];
    }];

  [task resume];

  /*
    The taking down of the place waits for it, for the song plays out of
    the file of it.
  */
  while (task.state == NSURLSessionTaskStateRunning)
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];

  if (![[NSFileManager defaultManager] fileExistsAtPath:path])
    return std::wstring();

  return WideFromUtf8([path fileSystemRepresentation]);
}

/*
  The text of a place of the network is asked for, and the text of it is
  given to the function that is called.  The function is called with
  nothing when the place cannot be reached.
*/
void NetworkFetchText(const wchar_t *url,
                      void (*done)(const wchar_t *text, void *context),
                      void *context)
{
  if (!done)
    return;

  /* the player is not in the network, so the place cannot be reached */
  if (!NetworkIsAvailable())
  {
    done(nullptr, context);
    return;
  }

  std::string address = Utf8FromWide(url);

  if (address.empty())
  {
    done(nullptr, context);
    return;
  }

  NSString *text = [NSString stringWithUTF8String:address.c_str()];
  if (!text)
  {
    done(nullptr, context);
    return;
  }

  NSURL *place = [NSURL URLWithString:text];
  if (!place)
  {
    done(nullptr, context);
    return;
  }

  NSURLSessionDataTask *task = [NetworkSession()
      dataTaskWithURL:place
    completionHandler:^(NSData *data, NSURLResponse *answer, NSError *wrong) {
      if (!data || wrong)
      {
        done(nullptr, context);
        return;
      }

      NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
      if (!text)
      {
        done(nullptr, context);
        return;
      }

      std::wstring wide = NetworkWideFromString(text);
      done(wide.c_str(), context);
    }];

  [task resume];
}
