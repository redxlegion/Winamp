#ifndef NULLSOFT_WINAMP_OUT_H
#define NULLSOFT_WINAMP_OUT_H

/*
  The Winamp output plugin interface.

  This is the public interface of the Winamp plugin SDK: an output plugin
  exports a winampGetOutModule() function that returns a pointer to this
  structure.  The structure layout is part of the plugin ABI, so it must
  not change.
*/

#include <bfc/platform/platform.h>

#define OUT_VER 0x19
/* the version of the interface with the unicode build */
#define OUT_VER_U 0x19

typedef struct
{
	int version;           /* OUT_VER */
	char *description;      /* name shown in the preferences */
	int inOrdinal;          /* input ordinal */
	HWND hmainwindow;       /* the main window, so that the plugin can parent its windows */
	HINSTANCE hdllInstance; /* the module handle of the plugin */
	void (*Config)(HWND hwnd);      /* open the configuration window */
	void (*About)(HWND hwnd);       /* open the about window */
	void (*Init)();                 /* called when the plugin is loaded */
	void (*Quit)();                 /* called when the plugin is unloaded */
	int (*Open)(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms);
	void (*Close)();
	int (*Write)(char *buf, int len);
	int (*CanWrite)();
	int (*IsPlaying)();
	int (*Pause)(int pause);
	void (*SetVolume)(int volume);
	void (*SetPan)(int pan);
	void (*Flush)(int t);
	int (*GetOutputTime)();
	int (*GetWrittenTime)();
} Out_Module;

#endif
