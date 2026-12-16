#import <AppKit/AppKit.h>
#include <cmath>
#include <initializer_list>
// Small hand-drawn icons. Work in a 128-point square. Positive y points down.
using B = NSBezierPath *;
using C = NSColor *;
using P = NSPoint;
using Colors = std::initializer_list<int>;
static C rgb(int h, double a = 1) {
  return [NSColor colorWithSRGBRed:((h >> 16) & 255) / 255.
                             green:((h >> 8) & 255) / 255.
                              blue:(h & 255) / 255.
                             alpha:a];
}
static B R(float x, float y, float w, float h, float r = 0) {
  return [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, w, h)
                                         xRadius:r
                                         yRadius:r];
}
static B E(float x, float y, float w, float h) {
  return [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x, y, w, h)];
}
static B M(double x, double y) {
  B b = [NSBezierPath bezierPath];
  [b moveToPoint:P{x, y}];
  return b;
}
static void L(B b, double x, double y) { [b lineToPoint:P{x, y}]; }
static void Q(B b, double a, double c, double d, double e, double x, double y) {
  [b curveToPoint:P{x, y} controlPoint1:P{a, c} controlPoint2:P{d, e}];
}
static B poly(std::initializer_list<P> ps, bool z = true) {
  B b = [NSBezierPath bezierPath];
  bool first = true;
  for (P p : ps) {
    if (first)
      [b moveToPoint:p];
    else
      [b lineToPoint:p];
    first = false;
  }
  if (z)
    [b closePath];
  return b;
}
static void flat(B b, int h, double a = 1) {
  [rgb(h, a) setFill];
  [b fill];
}
static void edge(B b, int h, double w = 1.5, double a = 1) {
  b.lineWidth = w;
  b.lineJoinStyle = NSLineJoinStyleRound;
  b.lineCapStyle = NSLineCapStyleRound;
  [rgb(h, a) setStroke];
  [b stroke];
}
static void line(P a, P b, int h, double w = 1.5, double alpha = 1) {
  edge(poly({a, b}, false), h, w, alpha);
}
static void paint(B b, Colors colors, double angle = 90, int rim = -1,
                  double width = 1.6) {
  NSMutableArray *cs = [NSMutableArray array];
  for (auto h : colors)
    [cs addObject:rgb(h)];
  [[[NSGradient alloc] initWithColors:cs] drawInBezierPath:b angle:angle];
  if (rim >= 0)
    edge(b, rim, width);
}
static void scoped(void (^operation)(void)) {
  [NSGraphicsContext saveGraphicsState];
  operation();
  [NSGraphicsContext restoreGraphicsState];
}
static void shift(double x, double y, double deg = 0, double sx = 1,
                  double sy = 1) {
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:x yBy:y];
  [t rotateByDegrees:deg];
  [t scaleXBy:sx yBy:sy];
  [t concat];
}
static void castShade(double radius = 3, double dx = 1, double dy = 2,
                      double alpha = .40) {
  NSShadow *s = [NSShadow new];
  s.shadowBlurRadius = radius * 4;
  s.shadowOffset = NSMakeSize(4 * dx, -4 * dy);
  s.shadowColor = rgb(0x0d1523, alpha);
  [s set];
}
static void source(NSString *k, double x, double y, double w, double h) {
  NSImage *im = [[NSImage alloc]
      initWithContentsOfFile:[NSString stringWithFormat:@"Art/%@.png", k]];
  if (!im) {
    NSLog(@"Missing %@", k);
    exit(1);
  }
  scoped(^{
    shift(x, y + h, 0, 1, -1);
    [im drawInRect:NSMakeRect(0, 0, w, h)];
  });
}
static void draw(NSString *key, void (^f)(void)) {
  auto raster = ^(int side) {
    return
        [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                pixelsWide:side
                                                pixelsHigh:side
                                             bitsPerSample:8
                                           samplesPerPixel:4
                                                  hasAlpha:YES
                                                  isPlanar:NO
                                            colorSpaceName:NSDeviceRGBColorSpace
                                               bytesPerRow:side * 4
                                              bitsPerPixel:32];
  };
  NSBitmapImageRep *big = raster(512), *small = raster(160);
  scoped(^{
    NSGraphicsContext.currentContext =
        [NSGraphicsContext graphicsContextWithBitmapImageRep:big];
    NSGraphicsContext.currentContext.imageInterpolation =
        NSImageInterpolationHigh;
    shift(0, 512, 0, 4, -4);
    f();
  });
  scoped(^{
    NSGraphicsContext.currentContext =
        [NSGraphicsContext graphicsContextWithBitmapImageRep:small];
    NSGraphicsContext.currentContext.imageInterpolation =
        NSImageInterpolationHigh;
    [big drawInRect:NSMakeRect(0, 0, 160, 160)];
  });
  NSString *dest = [NSString stringWithFormat:@"%@/Desk-%@.png", @"Art", key];
  [[small representationUsingType:NSBitmapImageFileTypePNG
                       properties:@{}] writeToFile:dest atomically:YES];
}
static void keyboard() {
  source(@"XP-Keyboard", -2, -6, 126, 126);
  scoped(^{
    shift(61, 79, -29);
    castShade(3, 0, 2, .5);
    B top = poly({{0, 6}, {14, -7}, {51, -7}, {38, 6}});
    B side = poly({{38, 6}, {51, -7}, {51, 12}, {38, 26}});
    paint(side, {0xd38884, 0x974452}, 65, 0x76343a);
    paint(R(0, 6, 38, 20, 2), {0xf6a69c, 0xc95f60}, 90, 0x7d3940);
    paint(top, {0xffd7c6, 0xf99e90}, 90, 0xa95359);
    paint(poly({{12, 6}, {26, -7}, {42, -7}, {29, 6}}), {0xfffdf3, 0xe4ddca},
          65, 0x928979, 1);
    paint(R(12, 6, 17, 20), {0xdedcca, 0xb7af9d}, 90, 0x81796a, 1);
  });
}
static void booth() {
  scoped(^{
    shift(12, 21, 6);
    paint(R(0, 2, 70, 95, 2),
          {0xb84048, 0x7d1b32, 0xc45c61, 0x681b28, 0xd66b6b, 0x67152b}, 2,
          0x501829, 2);
    B drape = M(0, 0);
    Q(drape, 12, 35, 22, 47, 37, 48);
    Q(drape, 56, 46, 68, 31, 70, 0);
    paint(drape, {0x4d1627, 0x98253c}, 85, 0x5b1226);
    line({3, 55}, {19, 52}, 0xdcae61, 5);
  });
  scoped(^{
    shift(53, 5, 12);
    castShade(3, -2, 2, .48);
    paint(R(0, 0, 63, 109, 1), {0xffffff, 0xddd8cb}, 65, 0x44434a, 1.6);
    for (double y = 6; y < 94; y += 33) {
      B cell = R(5, y, 53, 30);
      paint(cell, {0x57727f, 0xe9f3ed}, 80, 0x423e37, 1.2);
      scoped(^{
        [cell addClip];
        shift(32, y + 18,
              (y == 6    ? -9
               : y == 39 ? 9
                         : -3),
              (y == 39 ? -1 : 1), 1);
        source(@"W7-165", -20, -15, 40, 40);
      });
    }
  });
}

// Draw the external files through AppKit at Aero's original tile sizes. This
// respects the embedded masks, ICC profiles and the representations in ICOs.
static void tile(NSString *sourcePath, NSString *name, int size) {
  NSImage *image = [[NSImage alloc] initWithContentsOfFile:sourcePath];
  if (!image || !image.isValid) {
    NSLog(@"Invalid image: %@", sourcePath);
    exit(1);
  }
  NSBitmapImageRep *rep =
      [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                              pixelsWide:size
                                              pixelsHigh:size
                                           bitsPerSample:8
                                         samplesPerPixel:4
                                                hasAlpha:YES
                                                isPlanar:NO
                                          colorSpaceName:NSDeviceRGBColorSpace
                                             bytesPerRow:size * 4
                                            bitsPerPixel:32];
  scoped(^{
    NSGraphicsContext.currentContext =
        [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    NSGraphicsContext.currentContext.imageInterpolation =
        NSImageInterpolationHigh;
    if ([name isEqualToString:@"Clippy"]) {
      // Resting frame: crop the first 124×93 sprite with its alpha mask.
      image.size = NSMakeSize(3348, 3162);
      [image drawInRect:NSMakeRect(2, 4, 94, 86)
               fromRect:NSMakeRect(17, 3162 - 91, 94, 86)
              operation:NSCompositingOperationSourceOver
               fraction:1];
    } else if ([sourcePath.pathExtension isEqualToString:@"svg"] &&
               ![name hasPrefix:@"Start_"]) {
      CGFloat factor = (size - 6) / MAX(image.size.width, image.size.height);
      CGFloat width = image.size.width * factor,
              height = image.size.height * factor;
      [image drawInRect:NSMakeRect((size - width) / 2, (size - height) / 2,
                                   width, height)];
    } else {
      [image drawInRect:NSMakeRect(0, 0, size, size)];
    }
  });
  NSString *dest = [NSString stringWithFormat:@"Art/%@.png", name];
  if (![[rep representationUsingType:NSBitmapImageFileTypePNG
                          properties:@{}] writeToFile:dest atomically:YES])
    exit(1);
}
int main() {
  @autoreleasepool {
    [NSApplication sharedApplication];
    for (NSString *file in
         [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@"Raw"
                                                             error:nil]) {
      @autoreleasepool {
        NSString *name = file.stringByDeletingPathExtension;
        NSString *input = [@"Raw" stringByAppendingPathComponent:file];
        if ([name isEqualToString:@"clippy-map"])
          tile(input, @"Clippy", 96);
        else
          tile(input, name,
               [name hasPrefix:@"Start_"] ||
                       [name isEqualToString:@"chrome2011"]
                   ? 144
                   : 128);
      }
    }
    draw(@"Gears", ^{
      source(@"W7-106", -17, -17, 162, 162);
    });
    draw(@"Keys", ^{
      keyboard();
    });
    draw(@"Booth", ^{
      booth();
    });
  }
  return 0;
}
