// Control-Up and Escape in the disposable Actions desktop. No clicks.
#import <AppKit/AppKit.h>
#import <unistd.h>
int main(int argc, char **argv) {
    @autoreleasepool {
        if (!getenv("GITHUB_ACTIONS") || argc != 2) return 2;
        bool up = !strcmp(argv[1], "up");
        CGKeyCode keys[] = {59, 126, 126, 59};
        CGEventFlags arrow = kCGEventFlagMaskControl | kCGEventFlagMaskSecondaryFn | kCGEventFlagMaskNumericPad;
        CGEventFlags flags[] = {kCGEventFlagMaskControl, arrow, arrow, 0};
        CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
        for (int i = 0; i < (up ? 4 : 2); ++i) {
            CGEventRef e = CGEventCreateKeyboardEvent(src, up ? keys[i] : 53, i < (up ? 2 : 1));
            CGEventSetFlags(e, up ? flags[i] : 0);
            CGEventPost(kCGHIDEventTap, e);
            CFRelease(e);
            usleep(40000);
        }
        if (src) CFRelease(src);
        return 0;
    }
}
