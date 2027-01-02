// Draws a moving picture with Metal, the way the engines do for a Windows game, with
// Winepress's in-game part loaded, and measures what each feature does.
// wineglass OVERLAY.dylib FOLDER GPU-MILLISECONDS PASSES
// The name has to start with "wine", because the in-game part only looks at those.
#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>

@interface WineApplication : NSApplication @end
@implementation WineApplication @end
@interface Glass : NSView @end
@implementation Glass
- (BOOL)isFlipped { return YES; }
- (BOOL)wantsUpdateLayer { return YES; }
@end

static NSString *folder;
static void put(NSString *key, NSString *value) { [value writeToFile:[folder stringByAppendingPathComponent:key] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
static NSString *shader = @"#include <metal_stdlib>\nusing namespace metal;\n"
  "struct V { float4 p [[position]]; float2 uv; };\n"
  "vertex V v(uint i [[vertex_id]]) { float2 q = float2((i << 1) & 2, i & 2); return { float4(q * 2 - 1, 0, 1), q }; }\n"
  "fragment float4 f(V in [[stage_in]], constant float4 &u [[buffer(0)]]) {\n"
  "  float2 at = in.uv * float2(16, 10) + float2(u.x * 3, 0); float n = 0; float2 q = at;\n"
  "  for (int i = 0; i < int(u.y); i++) { n += sin(q.x + n) * cos(q.y - n); q = q * 1.0001 + 0.01; }\n"
  "  float2 c = floor(at); float s = fract(sin(dot(c, float2(12.9, 78.2))) * 43758.5);\n"
  "  float2 e = abs(fract(at) - 0.5); float line = step(0.46, max(e.x, e.y));\n"
  "  return float4(mix(float3(0.2 + 0.6 * s, 0.3 + 0.4 * fract(s * 7), 0.7 - 0.4 * s), float3(1), line) + n * 1e-9, 1); }\n";

static CAMetalLayer *layer; static id<MTLDevice> device; static id<MTLCommandQueue> queue; static id<MTLRenderPipelineState> drawing;
static volatile double lastGPU, behind; static volatile int counted; static int passes = 8; static float work = 50; static double thinking; // what the game's own work takes, in seconds

// What the Winepress engine tells about its large pictures; here one in a color that nothing else has, sure of itself on the left half only.
static struct { char magic[8]; volatile uint64_t texture, off; char text[1000]; } large = {{'w','p','l','a','r','g','e','1'}, 0, 0, "a test"};
static id<MTLTexture> largest;
static void tell(void) {
  MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:1280 height:800 mipmapped:NO];
  d.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget; largest = [device newTextureWithDescriptor:d];
  uint32_t *p = malloc(1280 * 800 * 4); for (int i = 0; i < 1280 * 800; i++) p[i] = (i % 1280 < 640 ? 0xffff00ff : 0x00ff00ff);
  [largest replaceRegion:MTLRegionMake2D(0, 0, 1280, 800) mipmapLevel:0 withBytes:p bytesPerRow:1280 * 4]; free(p);
  put(@"large-1", [NSString stringWithFormat:@"%016llx\n", (unsigned long long)(uintptr_t)&large]);
}
// Photographs the screen and looks for that color on both halves.
static void look(const char *what, BOOL left) {
  NSString *file = [folder stringByAppendingPathComponent:@"large.png"];
  [[NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/sbin/screencapture"] arguments:@[@"-x", file] error:nil terminationHandler:nil] waitUntilExit];
  NSBitmapImageRep *i = [NSBitmapImageRep imageRepWithData:[NSData dataWithContentsOfFile:file]]; __block NSPoint o;
  dispatch_sync(dispatch_get_main_queue(), ^{ NSWindow *w = NSApp.windows.firstObject; o = NSMakePoint(w.frame.origin.x, w.screen.frame.size.height - NSMaxY(w.frame)); });
  double k = i.pixelsWide / NSScreen.mainScreen.frame.size.width; int hits[2] = {0, 0};
  for (int h = 0; h < 2; h++) for (int n = 0; n < 40; n++) {
    NSColor *c = [[i colorAtX:(NSInteger)((o.x + 200 + h * 640 + n * 6) * k) y:(NSInteger)((o.y + 300 + n * 3) * k)] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    hits[h] += c.redComponent > 0.8 && c.greenComponent < 0.35 && c.blueComponent > 0.8;
  }
  printf("%s %s: %d of 40 on the left, %d on the right, wanted by the overlay: %s\n", (left ? hits[0] > 36 : !hits[0]) && !hits[1] ? "ok  " : "BAD ", what, hits[0], hits[1], large.off ? "no" : "yes"); fflush(stdout);
}

static void frame(double t, BOOL show) {
  if (thinking > 0) usleep(thinking * 1e6);
  @autoreleasepool {
    id<CAMetalDrawable> d = [layer nextDrawable]; if (!d) return;
    id<MTLCommandBuffer> b = [queue commandBuffer];
    for (int i = 0; i < passes; i++) { // a game's picture takes many steps
      MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
      r.colorAttachments[0].texture = d.texture; r.colorAttachments[0].loadAction = MTLLoadActionDontCare; r.colorAttachments[0].storeAction = MTLStoreActionStore;
      id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:r];
      float u[4] = {(float)t, work, 0, 0};
      [e setRenderPipelineState:drawing]; [e setFragmentBytes:u length:sizeof u atIndex:0]; [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [e endEncoding];
    }
    [b addCompletedHandler:^(id<MTLCommandBuffer> x) { lastGPU = x.GPUEndTime - x.GPUStartTime; behind += x.GPUEndTime - t; counted++; }];
    large.texture = (uint64_t)(uintptr_t)(__bridge void *)largest; [b presentDrawable:d]; large.texture = 0; [b commit]; (void)show;
  }
}
// Draws for some seconds, and reads from the in-game part's own notes what came of it.
static void phase(const char *name, double lasting) {
  [[NSFileManager defaultManager] removeItemAtPath:[folder stringByAppendingPathComponent:@"trace"] error:nil];
  double start = CACurrentMediaTime(); int n = 0;
  while (CACurrentMediaTime() - start < lasting) { frame(CACurrentMediaTime(), YES); n++; }
  NSString *all = [NSString stringWithContentsOfFile:[folder stringByAppendingPathComponent:@"trace"] encoding:NSUTF8StringEncoding error:nil];
  NSArray *lines = [[all stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsSeparatedByString:@"\n"];
  double game = 0, shown = 0, wait = 0, cost = 0, pure = 0; int k = 0; NSString *size = @"-"; NSMutableString *way = [NSMutableString string];
  for (NSString *l in lines) { NSArray *w = [l componentsSeparatedByString:@" "]; if (w.count < 18) continue; [way appendString:[w[3] doubleValue] > 1 ? @"#" : [w[13] intValue] ? @"." : @"-"]; }
  for (NSUInteger i = lines.count / 2; i < lines.count; i++) {
    NSArray *w = [lines[i] componentsSeparatedByString:@" "]; if (w.count < 18) continue;
    game += [w[1] doubleValue]; shown += [w[3] doubleValue]; wait += [w[7] doubleValue]; cost += [w[11] doubleValue]; size = w[15]; pure += [w[17] doubleValue]; k++;
  }
  if (!k) k = 1;
  printf("| %s | %.0f | %.0f | %.0f | %.1f | %.1f | %.1f | %s | `%s` |\n", name, n / lasting, game / k, shown / k, wait / k, cost / k, pure / k, size.UTF8String, way.UTF8String); fflush(stdout);
}

// How long the game's work waits in line, from the start of a frame to the end of its picture.
static void delay(const char *name, double cpu, double settling, double lasting) {
  double start = 0; int n = 0;
  for (double from = CACurrentMediaTime(); CACurrentMediaTime() - from < lasting + settling; n++) {
    double t = CACurrentMediaTime(); if (!start && t - from > settling) { start = t; n = 0; behind = 0; counted = 0; }
    while (CACurrentMediaTime() - t < cpu / 1e3) usleep(200);
    frame(t, YES);
  }
  printf("| %s | %.0f | %.1f | %.1f |\n", name, cpu, n / (CACurrentMediaTime() - start), counted ? behind / counted * 1e3 : 0); fflush(stdout);
}

// What Winepress's own layer is like now, and a word on whether that is right.
static BOOL top(const char *what, NSUInteger format, NSString *space, BOOL bright) {
  for (CALayer *l in layer.sublayers.copy) { if (![l isKindOfClass:CAMetalLayer.class]) continue;
    CAMetalLayer *m = (CAMetalLayer *)l; NSString *has = m.colorspace ? (__bridge_transfer NSString *)CGColorSpaceCopyName(m.colorspace) : @"none";
    BOOL good = !m.hidden && m.pixelFormat == format && m.wantsExtendedDynamicRangeContent == bright && [has isEqualToString:space];
    printf("%s %s: %s, format %lu, %s, bright %d, %.0f x %.0f\n", good ? "ok  " : "BAD ", what, m.hidden ? "hidden" : "shown", (unsigned long)m.pixelFormat, has.UTF8String, m.wantsExtendedDynamicRangeContent, m.drawableSize.width, m.drawableSize.height); fflush(stdout); return good; }
  printf("BAD  %s: no layer of Winepress's\n", what); fflush(stdout); return NO;
}
// Every kind of picture with more light than a plain one, and a plain one that gets more.
static void hdr(MTLRenderPipelineDescriptor *d, id<MTLLibrary> lib) {
  puts("\n| Phase | Drawn | Game | On screen | Waiting ms | Our picture ms | of that drawing | Size | Half seconds |\n|---|---|---|---|---|---|---|---|---|");
  id<MTLRenderPipelineState> was = drawing; d.vertexFunction = [lib newFunctionWithName:@"v"]; d.fragmentFunction = [lib newFunctionWithName:@"f"];
  struct { const char *name; NSUInteger format; CFStringRef space; NSUInteger to; CFStringRef into; BOOL bright; } kinds[] = {
    {"linear light", 115, kCGColorSpaceExtendedLinearSRGB, 115, kCGColorSpaceExtendedSRGB, YES},
    {"PQ", 90, kCGColorSpaceITUR_2100_PQ, 90, kCGColorSpaceITUR_2100_PQ, YES},
    {"plain made brighter", 80, kCGColorSpaceSRGB, 115, kCGColorSpaceExtendedSRGB, NO},
    {"plain left alone", 80, kCGColorSpaceSRGB, 80, kCGColorSpaceSRGB, NO} };
  for (int k = 0; k < 4; k++) {
    d.colorAttachments[0].pixelFormat = kinds[k].format; drawing = [device newRenderPipelineStateWithDescriptor:d error:nil];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kinds[k].space);
    layer.pixelFormat = kinds[k].format; layer.colorspace = space; layer.wantsExtendedDynamicRangeContent = kinds[k].bright; layer.drawableSize = CGSizeMake(800, 500); CGColorSpaceRelease(space);
    put(@"hdr", k == 2 ? @"on" : @"game");
    for (int way = k == 2 ? 0 : 1; way < 4; way++) { // alone, upscaler, Frame Boost, both
      put(@"sharp", way & 1 ? @"on" : @"off"); put(@"boost", way & 2 ? @"on" : @"off");
      if (way & 2) thinking = 0.03; else thinking = 0;
      char name[80]; snprintf(name, sizeof name, "%s, %s", kinds[k].name, (const char *[]){"alone", "upscaler", "Frame Boost", "both"}[way]);
      phase(name, 5); top(name, kinds[k].to, (__bridge NSString *)kinds[k].into, kinds[k].bright || k == 2);
    }
  }
  thinking = 0; put(@"sharp", @"off"); put(@"boost", @"off"); put(@"hdr", @"on"); drawing = was; layer.pixelFormat = MTLPixelFormatBGRA8Unorm; layer.wantsExtendedDynamicRangeContent = NO; sleep(1);
}

int main(int argc, char **argv) {
  @autoreleasepool {
    if (argc < 5) return 2;
    folder = @(argv[2]); double wanted = atof(argv[3]); passes = atoi(argv[4]);
    [WineApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    NSRect r = NSMakeRect(0, 0, 1280, 800);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    Glass *view = [[Glass alloc] initWithFrame:r];
    device = MTLCreateSystemDefaultDevice(); if (!device) { puts("no graphics chip that Metal can use on this Mac"); return 77; }
    layer = [CAMetalLayer layer]; layer.device = device; layer.pixelFormat = MTLPixelFormatBGRA8Unorm; layer.drawableSize = CGSizeMake(1280, 800);
    view.wantsLayer = YES; view.layer = layer; layer.delegate = (id)view; w.contentView = view; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
    NSError *error = nil; id<MTLLibrary> lib = [device newLibraryWithSource:shader options:nil error:&error]; if (!lib) { NSLog(@"%@", error); return 3; }
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new]; d.vertexFunction = [lib newFunctionWithName:@"v"]; d.fragmentFunction = [lib newFunctionWithName:@"f"]; d.colorAttachments[0].pixelFormat = layer.pixelFormat;
    drawing = [device newRenderPipelineStateWithDescriptor:d error:&error]; if (!drawing) { NSLog(@"%@", error); return 3; }
    queue = [device newCommandQueue];
    if (!dlopen(argv[1], RTLD_NOW)) { puts(dlerror()); return 4; }
    NSScreen *s = NSScreen.mainScreen;
    printf("%s, screen %.0f x %.0f at %ld Hz, scale %.0f, aiming at %.0f ms in %d steps\n\n", device.name.UTF8String, s.frame.size.width, s.frame.size.height, (long)s.maximumFramesPerSecond, s.backingScaleFactor, wanted, passes);
    [NSThread detachNewThreadWithBlock:^{
      sleep(1);
      layer.displaySyncEnabled = NO;
      for (int i = 0; i < 60; i++) { frame(CACurrentMediaTime(), NO); if (i % 6 == 5 && lastGPU > 0) { double by = wanted / 1e3 / lastGPU; work = fmin(fmax(work * fmin(fmax(by, 0.4), 2.5), 1), 200000); } }
      layer.displaySyncEnabled = YES;
      printf("A picture takes the chip %.1f ms (load %.0f)\n\n| Phase | Drawn | Game | On screen | Waiting ms | Our picture ms | of that drawing | Size | Half seconds |\n|---|---|---|---|---|---|---|---|---|\n", lastGPU * 1e3, work);
      if (getenv("DELAY")) {
        put(@"sync", @"off"); printf("\n| Quick response | Game's own ms | FPS | Delay ms |\n|---|---|---|---|\n");
        for (int i = 0; i < 2; i++) for (int k = 0; k < 3; k++) { // "on" tries for a while what a shorter line costs: two times 192 frames
          put(@"quick", @[@"off", @"on", @"max"][k]); delay((const char *[]){"off", "on", "max"}[k], i ? wanted * 0.6 : 3, k == 1 ? 4 + 400 * wanted / 1e3 : 1.5, 5);
        }
        put(@"sync", @"on"); put(@"quick", @"on");
      }
      phase("alone", 5); put(@"sync", @"off"); phase("not waiting for the screen", 5); put(@"sync", @"on");
      put(@"boost", @"on"); phase("Frame Boost", 24);
      [[NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/sbin/screencapture"] arguments:@[@"-x", [folder stringByAppendingPathComponent:@"boost.png"]] error:nil terminationHandler:nil] waitUntilExit];
      put(@"boost", @"off");
      layer.drawableSize = CGSizeMake(800, 500); put(@"sharp", @"on"); phase("upscaler", 6);
      [[NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/sbin/screencapture"] arguments:@[@"-x", [folder stringByAppendingPathComponent:@"sharp.png"]] error:nil terminationHandler:nil] waitUntilExit];
      put(@"look", @"soft"); phase("upscaler, soft pictures", 6); put(@"look", @"");
      [[NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/sbin/screencapture"] arguments:@[@"-x", [folder stringByAppendingPathComponent:@"soft.png"]] error:nil terminationHandler:nil] waitUntilExit];
      tell(); sleep(1); phase("upscaler, large picture", 6); look("large picture", YES);
      put(@"boost", @"on"); thinking = 0.03; phase("the same with Frame Boost", 8); look("with Frame Boost", YES); put(@"boost", @"off"); thinking = 0;
      put(@"sharp", @"off"); phase("small picture alone", 5); look("upscaler off", NO); largest = nil;
      // Slow games whose processor is the limit: Frame Boost has to fill a screen of any rate.
      { int had = passes; float much = work; passes = 1; work = 1; layer.drawableSize = CGSizeMake(640, 400); put(@"boost", @"on");
        for (int i = 0; i < 3; i++) {
          thinking = (double[]){0.120, 0.050, 0.076}[i]; put(@"boost", @"off"); phase((const char *[]){"8 FPS alone", "20 FPS alone", "13 FPS alone"}[i], 5);
          put(@"boost", @"on"); phase((const char *[]){"Frame Boost at 8 FPS", "Frame Boost at 20 FPS", "Frame Boost at 13 FPS"}[i], 14);
        }
        put(@"boost", @"off"); thinking = 0; passes = had; work = much; layer.drawableSize = CGSizeMake(800, 500); sleep(1); }
      // An engine asks not to wait for the screen, which would tear the picture.
      layer.displaySyncEnabled = NO; frame(CACurrentMediaTime(), YES); BOOL whole = layer.displaySyncEnabled;
      put(@"sync", @"off"); sleep(1); frame(CACurrentMediaTime(), YES); BOOL free_ = !layer.displaySyncEnabled; put(@"sync", @"on"); sleep(1); frame(CACurrentMediaTime(), YES);
      printf("\nPictures stay whole: %s, unless the player wants otherwise: %s, and again: %s\n", whole ? "yes" : "NO", free_ ? "yes" : "NO", layer.displaySyncEnabled ? "yes" : "NO");
      // The picture stands still: once for nothing, once for shaders.
      for (int i = 0; i < 90; i++) frame(CACurrentMediaTime(), YES);
      usleep(400000); for (int i = 0; i < 90; i++) frame(CACurrentMediaTime(), YES);
      double from = CACurrentMediaTime();
      for (int i = 0; CACurrentMediaTime() - from < 0.5; i++) { // new to macOS as well
        NSString *more = [shader stringByReplacingOccurrencesOfString:@"1.0001" withString:[NSString stringWithFormat:@"1.%u%d", arc4random(), i]];
        id<MTLLibrary> l = [device newLibraryWithSource:more options:nil error:nil]; d.vertexFunction = [l newFunctionWithName:@"v"]; d.fragmentFunction = [l newFunctionWithName:@"f"]; [device newRenderPipelineStateWithDescriptor:d error:nil];
      }
      put(@"take", @"1"); double t0 = CACurrentMediaTime(); while (CACurrentMediaTime() - t0 < 13) frame(CACurrentMediaTime(), YES);
      // One half of a comparison: nothing may hold the game back while it measures.
      put(@"boost", @"on"); put(@"limit", @"30"); sleep(1); put(@"compare", @"1"); t0 = CACurrentMediaTime(); while (CACurrentMediaTime() - t0 < 3.5) frame(CACurrentMediaTime(), YES);
      phase("comparing", 8); put(@"limit", @"0"); put(@"boost", @"off"); t0 = CACurrentMediaTime(); while (CACurrentMediaTime() - t0 < 6) frame(CACurrentMediaTime(), YES);
      if (passes > 1) hdr(d, lib);
      for (NSString *f in @[@"versus", @"versus.next", @"request", @"stalls", @"report.txt"]) printf("\n--- %s\n%s\n", f.UTF8String, [NSString stringWithContentsOfFile:[folder stringByAppendingPathComponent:f] encoding:NSUTF8StringEncoding error:nil].UTF8String ?: "MISSING");
      puts(""); NSString *log = [NSString stringWithContentsOfFile:[folder stringByAppendingPathComponent:@"overlay.log"] encoding:NSUTF8StringEncoding error:nil];
      printf("%s", log.UTF8String ?: "no notes\n"); fflush(stdout); _exit(0);
    }];
    [NSApp run];
  }
  return 0;
}
