//
//  Use this file to import your target's public headers that you would like to expose to Swift.
//


#import <AppKit/AppKit.h>

/// Brings QuickNotes to the front even though another app is active.
/// `NSApp.activate()` is only a request since macOS 14 and is often refused
/// when it comes from a global shortcut; the forced variant is deprecated
/// but still the one that works for that case.
static inline void QNActivateIgnoringOtherApps(void) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
}
