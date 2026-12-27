// Control-Up and Escape in the disposable Actions desktop. No clicks.
#import <AppKit/AppKit.h>
#import <unistd.h>
// From crabrowser/cra scripts/hid-key/key.m (b968ce9a, MIT), the helper for #2810.
// Only the timing below changes. Hold halfway so an old-size preview is easy to see.
/// One report of a three-finger swipe up or down: how far it is (1 is all the way into Mission Control) and its phase (1 it
/// begins, 2 it moves, 8 it is given up). CGEvent has no names for these fields; they are what a trackpad's events hold.
static void Swipe(double far, int phase) {
  CGEventRef gesture = CGEventCreate(NULL), swipe = CGEventCreate(NULL);
  union { uint32_t bits; float value; } vertical = {.bits = 2}, offset = {.value = (float)far};
  CGEventSetDoubleValueField(gesture, (CGEventField)55, 29);
  CGEventSetDoubleValueField(gesture, (CGEventField)41, 33231);
  CGEventSetDoubleValueField(swipe, (CGEventField)55, 30);
  CGEventSetDoubleValueField(swipe, (CGEventField)41, 33231);
  CGEventSetDoubleValueField(swipe, (CGEventField)110, 23);
  CGEventSetDoubleValueField(swipe, (CGEventField)132, phase);
  CGEventSetDoubleValueField(swipe, (CGEventField)134, phase);
  CGEventSetDoubleValueField(swipe, (CGEventField)124, far);
  CGEventSetIntegerValueField(swipe, (CGEventField)135, offset.bits);
  CGEventSetDoubleValueField(swipe, (CGEventField)119, vertical.value);
  CGEventSetDoubleValueField(swipe, (CGEventField)139, vertical.value);
  CGEventSetDoubleValueField(swipe, (CGEventField)123, 2);
  CGEventSetDoubleValueField(swipe, (CGEventField)165, 2);
  CGEventPost(kCGSessionEventTap, swipe);
  CGEventPost(kCGSessionEventTap, gesture);
  CFRelease(swipe);
  CFRelease(gesture);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (!getenv("GITHUB_ACTIONS") || argc != 2) return 2;
        if (!strcmp(argv[1], "swipe")) {
            Swipe(0.002, 1);
            for (int i = 1; i <= 150; ++i) {
                usleep(16666);
                double progress = fmin(i, 150 - i) / 90.0;
                Swipe(fmax(0.002, fmin(0.50, progress)), 2);
            }
            Swipe(0.002, 8);
            return 0;
        }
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
