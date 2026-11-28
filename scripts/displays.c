#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <CoreGraphics/CoreGraphics.h>
int main(int argc, char **argv) {
    CGDirectDisplayID d = CGMainDisplayID();
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(d, NULL);
    if (!modes) return 1;
    if (argc == 1) {
        printf("当前: %zux%zu @ %.2f Hz\n", CGDisplayPixelsWide(d), CGDisplayPixelsHigh(d),
               CGDisplayModeGetRefreshRate(CGDisplayCopyDisplayMode(d)));
        return 0;
    }
    long w = atol(argv[1]), h = atol(argv[2]);
    double want = argc > 3 ? atof(argv[3]) : 0;
    CGDisplayModeRef best = NULL; double bestErr = 1e9;
    for (CFIndex i = 0; i < CFArrayGetCount(modes); i++) {
        CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
        if ((long)CGDisplayModeGetWidth(m) != w || (long)CGDisplayModeGetHeight(m) != h) continue;
        double hz = CGDisplayModeGetRefreshRate(m);
        double err = want > 0 ? fabs(hz - want) : -hz;
        if (err < bestErr) { bestErr = err; best = m; }
    }
    if (!best) { printf("没有 %ldx%ld\n", w, h); return 2; }
    printf("切换 -> %zux%zu @ %.2f Hz\n", CGDisplayModeGetWidth(best), CGDisplayModeGetHeight(best),
           CGDisplayModeGetRefreshRate(best));
    return CGDisplaySetDisplayMode(d, best, NULL) == kCGErrorSuccess ? 0 : 3;
}
