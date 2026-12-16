// Read the committed setting in a fresh client. Its connection to Core Audio
// causes the mixer's process-list listener to refresh even during steady
// playback. No audio unit, recording, device writes, timers or resident
// process.
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <math.h>
#include <stdlib.h>
int main(int argc, char **argv) {
  if (argc != 3)
    return 1;
  CFStringRef app =
      CFStringCreateWithCString(NULL, argv[1], kCFStringEncodingUTF8);
  if (!app)
    return 1;
  CFPropertyListRef prefs = CFPreferencesCopyAppValue(
      CFSTR("appVolumes"), CFSTR("com.vorssaint.utils"));
  double saved = 1;
  int valid = 1;
  if (prefs) {
    if (CFGetTypeID(prefs) == CFDictionaryGetTypeID()) {
      CFNumberRef value = CFDictionaryGetValue(prefs, app);
      if (value)
        valid = CFGetTypeID(value) == CFNumberGetTypeID() &&
                CFNumberGetValue(value, kCFNumberDoubleType, &saved);
    } else
      valid = 0;
    CFRelease(prefs);
  }
  CFRelease(app);
  if (!valid || fabs(saved - strtod(argv[2], NULL)) > 0.0011)
    return 2;
  AudioObjectPropertyAddress clients = {kAudioHardwarePropertyProcessObjectList,
                                        kAudioObjectPropertyScopeGlobal, 0};
  UInt32 size = 0;
  return AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &clients, 0,
                                        0, &size) != noErr ||
                 size == 0
             ? 3
             : 0;
}
