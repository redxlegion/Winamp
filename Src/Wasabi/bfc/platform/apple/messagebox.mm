/*
  macOS implementation of Wasabi::Std::messageBox().

  This lives in its own Objective-C++ translation unit because NSAlert is
  not reachable from plain C++.
*/

#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>

#import <AppKit/AppKit.h>

static NSString *WASABI_NSSTRING(const wchar_t *str)
{
	if (!str) return nil;
	// wchar_t is UTF-32 on macOS
	CFStringRef cfstr = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str,
	                                            wcslen(str) * sizeof(wchar_t), kCFStringEncodingUTF32LE, false);
	if (!cfstr) return nil;
	/* the string of the core foundation is taken over by the runtime of it */
	return (__bridge_transfer NSString *)cfstr;
}

int Wasabi::Std::messageBox(const wchar_t *txt, const wchar_t *title, int flags)
{
	NSString *text = WASABI_NSSTRING(txt);
	NSString *caption = WASABI_NSSTRING(title);

	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:text ? text : @""];

	NSAlertStyle style;
	switch (flags & 0xF0)
	{
		case MB_ICONHAND:
		case MB_ICONERROR:   style = NSAlertStyleCritical;    break;
		case MB_ICONQUESTION: style = NSAlertStyleInformational; break;
		default:             style = NSAlertStyleWarning;      break;
	}
	[alert setAlertStyle:style];

	if (caption)
		[alert setInformativeText:caption];

	switch (flags & 0x0F)
	{
		case MB_OKCANCEL:
			[alert addButtonWithTitle:@"OK"];
			[alert addButtonWithTitle:@"Cancel"];
			break;
		case MB_YESNO:
			[alert addButtonWithTitle:@"Yes"];
			[alert addButtonWithTitle:@"No"];
			break;
		case MB_YESNOCANCEL:
			[alert addButtonWithTitle:@"Yes"];
			[alert addButtonWithTitle:@"No"];
			[alert addButtonWithTitle:@"Cancel"];
			break;
		case MB_RETRYCANCEL:
			[alert addButtonWithTitle:@"Retry"];
			[alert addButtonWithTitle:@"Cancel"];
			break;
		case MB_ABORTRETRYIGNORE:
			[alert addButtonWithTitle:@"Abort"];
			[alert addButtonWithTitle:@"Retry"];
			[alert addButtonWithTitle:@"Ignore"];
			break;
		default:
			[alert addButtonWithTitle:@"OK"];
			break;
	}

	[alert runModal];
	return NSAlertFirstButtonReturn;
}
