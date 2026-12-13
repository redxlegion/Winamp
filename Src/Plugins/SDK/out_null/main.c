#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>

#include "../../winamp/out.h"

#define PI_VER2 "v1.2"

/* #ifdef __alpha
#define PI_VER PI_VER2 " (AXP)"
#else
#define PI_VER PI_VER2 " (x86)"
#endif */

/*
  The functions are prefixed, because the plain names clash with the ones
  of the C library when the plugin is built as C++.
*/

int out_getwrittentime();
int out_getoutputtime();

int srate, numchan, bps, active;
volatile int writtentime, w_offset;

static int last_pause=0;

void out_config(HWND hwnd)
{
}

void out_about(HWND hwnd)
{
}

void out_init()
{
}

void out_quit()
{
}

int start_t;

int out_open(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms)
{
	start_t=Wasabi::Std::getTickCount();
 	w_offset = writtentime = 0;
	active=1;
	numchan = numchannels;
	srate = samplerate;
	bps = bitspersamp;
	return 1;
}

void out_close()
{
}

int out_write(char *buf, int len)
{
	writtentime += len;
	return 0;
}

int out_canwrite()
{
	if (last_pause) return 0;
	if (out_getwrittentime() < out_getoutputtime()+MulDiv(65536,1000,srate*bps*numchan/8)) return 65536;
	return 0;
}

int out_isplaying()
{
	return 0;
}

int out_pause(int pause)
{
	int t=last_pause;
	if (!last_pause && pause) { w_offset+=Wasabi::Std::getTickCount()-start_t;  writtentime=0; }
	if (last_pause && !pause) { start_t=Wasabi::Std::getTickCount(); }
	last_pause=pause;
	return t;
}

void out_setvolume(int volume)
{
}

void out_setpan(int pan)
{
}

void out_flush(int t)
{
  w_offset=t;
  start_t=Wasabi::Std::getTickCount();
  writtentime=0;
}

int out_getoutputtime()
{
	if (last_pause)
		return w_offset;
	return Wasabi::Std::getTickCount()-start_t + w_offset;
}

int out_getwrittentime()
{
	int t=srate*numchan,l;
	int ms=writtentime;

	if (t)
	{
	l=ms%t;
	ms /= t;
	ms *= 1000;
	ms += (l*1000)/t;

	ms/=(bps/8);

	return ms + w_offset;
	}
	else
		return ms;
}

Out_Module out = {
	OUT_VER,
	(char *)"Nullsoft NULL Output " PI_VER2
	
	,
	65,
	0, // hmainwindow
	0, // hdllinstance
	out_config,
	out_about,
	out_init,
	out_quit,
	out_open,
	out_close,
	out_write,
	out_canwrite,
	out_isplaying,
	out_pause,
	out_setvolume,
	out_setpan,
	out_flush,
	out_getoutputtime,
	out_getwrittentime
};

extern "C" WASABI_PLUGIN_EXPORT Out_Module * winampGetOutModule()
{
	return &out;
}
