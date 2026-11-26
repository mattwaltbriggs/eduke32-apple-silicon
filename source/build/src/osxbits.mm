#include "compat.h"
#include "osxbits.h"
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

#include <signal.h>
#include <stdlib.h>
#include <string.h>

#ifndef MAC_OS_X_VERSION_10_5
# define NSImageScaleNone NSScaleNone
#endif

#ifndef MAC_OS_X_VERSION_10_12
# define NSEventModifierFlagOption NSAlternateKeyMask
# define NSEventModifierFlagCommand NSCommandKeyMask
# define NSEventMaskAny NSAnyEventMask
# define NSWindowStyleMaskTitled NSTitledWindowMask
# define NSWindowStyleMaskClosable NSClosableWindowMask
# define NSWindowStyleMaskMiniaturizable NSMiniaturizableWindowMask
# define NSWindowStyleMaskResizable NSResizableWindowMask
# define NSAlertStyleInformational NSInformationalAlertStyle
# define NSControlSizeSmall NSSmallControlSize
#endif

#ifndef MAC_OS_VERSION_10_3
# define MAC_OS_VERSION_10_3 1030
#endif

id nsapp;

// Save the desktop display mode before SDL switches to fullscreen, and put it
// back if the process exits without going through SDL's normal cleanup.
static CGDirectDisplayID osx_saved_display = 0;
static CGDisplayModeRef osx_saved_display_mode = NULL;
static bool osx_display_restore_installed = false;

static bool osx_same_display_mode(CGDisplayModeRef a, CGDisplayModeRef b)
{
    if (a == b) return true;
    if (!a || !b) return false;

    return CGDisplayModeGetPixelWidth(a) == CGDisplayModeGetPixelWidth(b)
        && CGDisplayModeGetPixelHeight(a) == CGDisplayModeGetPixelHeight(b)
        && CGDisplayModeGetRefreshRate(a) == CGDisplayModeGetRefreshRate(b);
}

static void osx_restore_display_mode(void)
{
    CGDisplayModeRef const saved = osx_saved_display_mode;

    if (!saved || !CGDisplayIsActive(osx_saved_display))
        return;

    CGDisplayModeRef const current = CGDisplayCopyDisplayMode(osx_saved_display);
    bool const unchanged = osx_same_display_mode(current, saved);

    if (current)
        CGDisplayModeRelease(current);

    if (unchanged)
        return;

    CGDisplaySetDisplayMode(osx_saved_display, saved, NULL);
}

// Forward signals to the handler that was installed before us (normally
// loguru's crash handler), after restoring the display mode.
static struct sigaction osx_previous_signal_actions[NSIG];
static bool osx_previous_signal_valid[NSIG];

static void osx_restore_signal_handler(int signum)
{
    osx_restore_display_mode();

    if (signum < 0 || signum >= NSIG || !osx_previous_signal_valid[signum])
        return;

    struct sigaction const old = osx_previous_signal_actions[signum];

    if (old.sa_flags & SA_SIGINFO)
    {
        void (* const siginfo_handler)(int, siginfo_t *, void *) = old.sa_sigaction;

        if (siginfo_handler)
            siginfo_handler(signum, NULL, NULL);
        return;
    }

    old.sa_handler(signum);
}

static void osx_install_display_restore(void)
{
    if (osx_display_restore_installed)
        return;

    osx_display_restore_installed = true;

    osx_saved_display = CGMainDisplayID();
    osx_saved_display_mode = CGDisplayCopyDisplayMode(osx_saved_display);
    if (!osx_saved_display_mode)
        return;

    atexit(osx_restore_display_mode);

    static int const signals[] = { SIGHUP, SIGINT, SIGQUIT, SIGABRT, SIGILL, SIGFPE, SIGBUS, SIGSEGV, SIGTERM };
    for (size_t i = 0; i < sizeof(signals) / sizeof(signals[0]); ++i)
    {
        int const signum = signals[i];
        struct sigaction old;

        if (sigaction(signum, NULL, &old) != 0)
            continue;

        // Only wrap signals that already have a real handler. Leaving SIG_DFL
        // and SIG_IGN alone preserves the process's original termination behavior.
        if ((old.sa_flags & SA_SIGINFO) ? !old.sa_sigaction
                                        : (old.sa_handler == SIG_DFL || old.sa_handler == SIG_IGN))
            continue;

        osx_previous_signal_actions[signum] = old;
        osx_previous_signal_valid[signum] = true;

        struct sigaction action;
        memset(&action, 0, sizeof(action));
        action.sa_handler = osx_restore_signal_handler;
        sigemptyset(&action.sa_mask);
        sigaction(signum, &action, NULL);
    }
}

void osx_preopen(void)
{
    // fix for "ld: absolute address to symbol _NSApp in a different linkage unit not supported"
    // (OS X 10.6) when building for PPC
    nsapp = [NSApplication sharedApplication];

    osx_install_display_restore();
}

void osx_postopen(void)
{
    [nsapp finishLaunching];
}

int osx_msgbox(const char *name, const char *msg)
{
	NSString *mmsg = [[NSString alloc] initWithUTF8String:msg];

#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_3
	NSAlert *alert = [[NSAlert alloc] init];
	[alert addButtonWithTitle: @"OK"];
	[alert setInformativeText: mmsg];
	[alert setAlertStyle: NSAlertStyleInformational];

	[alert runModal];

	[alert release];

#else
	NSRunAlertPanel(nil, mmsg, @"OK", nil, nil);
#endif

	[mmsg release];

	UNREFERENCED_PARAMETER(name);

	return 0;
}

int osx_ynbox(const char *name, const char *msg)
{
	NSString *mmsg = [[NSString alloc] initWithUTF8String:msg];
	int r;

#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_3
	NSAlert *alert = [[NSAlert alloc] init];

	[alert addButtonWithTitle:@"Yes"];
	[alert addButtonWithTitle:@"No"];
	[alert setInformativeText: mmsg];
	[alert setAlertStyle: NSAlertStyleInformational];

	r = ([alert runModal] == NSAlertFirstButtonReturn);

	[alert release];
#else
	r = (NSRunAlertPanel(nil, mmsg, @"Yes", @"No", nil) == NSAlertDefaultReturn);
#endif

	[mmsg release];

	UNREFERENCED_PARAMETER(name);

	return r;
}

char *osx_gethomedir(void)
{
    NSString *path = NSHomeDirectory();
    const char *Cpath = [path UTF8String];
    char *returnpath = NULL;

    if (Cpath)
        returnpath = Xstrdup(Cpath);

    [path release];

    return returnpath;
}

char *osx_getsupportdir(int32_t local)
{
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, local ? NSUserDomainMask : NSLocalDomainMask, YES);
    char *returnpath = NULL;

    if ([paths count] > 0)
    {
        const char *Cpath = [[paths objectAtIndex:0] UTF8String];

        if (Cpath)
            returnpath = Xstrdup(Cpath);
    }

    [paths release];

    return returnpath;
}

char *osx_getappdir(void)
{
    CFBundleRef mainBundle;
    CFURLRef resUrl, fullUrl;
    CFStringRef str;
    const char *s;
    char *dir = NULL;

    mainBundle = CFBundleGetMainBundle();
    if (!mainBundle) {
        return NULL;
    }

    resUrl = CFBundleCopyResourcesDirectoryURL(mainBundle);
    CFRelease(mainBundle);
    if (!resUrl) {
        return NULL;
    }
    fullUrl = CFURLCopyAbsoluteURL(resUrl);
    if (fullUrl) {
        CFRelease(resUrl);
        resUrl = fullUrl;
    }

    str = CFURLCopyFileSystemPath(resUrl, kCFURLPOSIXPathStyle);
    CFRelease(resUrl);
    if (!str) {
        return NULL;
    }

    s = CFStringGetCStringPtr(str, CFStringGetSystemEncoding());
    if (s) {
        dir = Xstrdup(s);
    }
    CFRelease(str);

    return dir;
}

char *osx_getapplicationsdir(int32_t local)
{
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSAllApplicationsDirectory, local ? NSUserDomainMask : NSLocalDomainMask, YES);
    char *returnpath = NULL;

    if ([paths count] > 0)
    {
        const char *Cpath = [[paths objectAtIndex:0] UTF8String];

        if (Cpath)
            returnpath = Xstrdup(Cpath);
    }

    [paths release];

    return returnpath;
}

char *osx_getdocumentsdir(int32_t local)
{
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, local ? NSUserDomainMask : NSLocalDomainMask, YES);
    char *returnpath = NULL;

    if ([paths count] > 0)
    {
        const char *Cpath = [[paths objectAtIndex:0] UTF8String];

        if (Cpath)
            returnpath = Xstrdup(Cpath);
    }

    [paths release];

    return returnpath;
}
