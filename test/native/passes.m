// Draws the same long pass through the Mac half of the engine in one piece and in parts, on
// real Metal: the picture has to be the same, and this tells how long recording takes.
//   clang -fobjc-arc ... passes.m; DXMT_PASS_PARTS=1|3 ./passes winemetal.so
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <dlfcn.h>
#include <time.h>
#define WINEMETAL_API
#include "winemetal.h"
#include "winemetal_thunks.h"
static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e6; }
static uint32_t seed = 7;
static uint32_t rnd(uint32_t n) { seed = seed * 1664525 + 1013904223; return (seed >> 8) % n; }
static char *heap, *top;
static struct wmtcmd_base *last;
static void *add(int type, size_t size) {
  struct wmtcmd_base *c = (void *)top; top += (size + 15) & ~15ul; memset(c, 0, size); c->type = type;
  if (last) last->next.ptr = c;
  return last = c;
}
#define ADD(T, S) ((struct wmtcmd_render_##S *)add(WMTRenderCommand##T, sizeof(struct wmtcmd_render_##S)))
enum { SIZE = 1024, OBJECTS = 6000 };
int main(int argc, char **argv) {
  @autoreleasepool {
    int (**calls)(void *) = dlsym(dlopen(argv[1], RTLD_NOW), "__wine_unix_call_funcs");
    if (!calls) { puts(dlerror()); return 2; }
    id<MTLDevice> d = MTLCreateSystemDefaultDevice(); NSError *e = nil;
    if (!d) { puts("no Metal here"); return 0; }
    id<MTLLibrary> lib = [d newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;struct O{float4 p[[position]];float4 c;};"
      "vertex O v(uint i[[vertex_id]],constant float4*o[[buffer(1)]],constant float4*t[[buffer(2)]]){float2 q=float2(i%2,i/2)*2-1;O r;r.p=float4(q*o[0].z+o[0].xy,o[0].w,1);r.c=o[1]+t[0];return r;}"
      "fragment float4 f(O i[[stage_in]],constant float4*t[[buffer(3)]]){return i.c*t[0];}"
      "fragment float4 g(O i[[stage_in]],constant float4*t[[buffer(3)]]){return float4(i.c.bgr,1)*t[0];}" options:nil error:&e];
    if (!lib) { NSLog(@"%@", e); return 2; }
    id<MTLRenderPipelineState> pso[2];
    for (int i = 0; i < 2; i++) {
      MTLRenderPipelineDescriptor *p = [MTLRenderPipelineDescriptor new];
      p.vertexFunction = [lib newFunctionWithName:@"v"]; p.fragmentFunction = [lib newFunctionWithName:i ? @"g" : @"f"];
      p.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm; p.depthAttachmentPixelFormat = p.stencilAttachmentPixelFormat = MTLPixelFormatDepth32Float_Stencil8;
      p.colorAttachments[0].blendingEnabled = i; p.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorBlendColor; p.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusBlendColor;
      pso[i] = [d newRenderPipelineStateWithDescriptor:p error:&e]; if (!pso[i]) { NSLog(@"%@", e); return 2; }
    }
    id<MTLDepthStencilState> ds[2];
    for (int i = 0; i < 2; i++) {
      MTLDepthStencilDescriptor *p = [MTLDepthStencilDescriptor new]; p.depthWriteEnabled = YES; p.depthCompareFunction = i ? MTLCompareFunctionLessEqual : MTLCompareFunctionAlways;
      MTLStencilDescriptor *s = [MTLStencilDescriptor new]; s.stencilCompareFunction = i ? MTLCompareFunctionGreaterEqual : MTLCompareFunctionAlways; s.depthStencilPassOperation = MTLStencilOperationReplace; p.frontFaceStencil = p.backFaceStencil = s;
      ds[i] = [d newDepthStencilStateWithDescriptor:p];
    }
    MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:SIZE height:SIZE mipmapped:NO]; t.usage = MTLTextureUsageRenderTarget; t.storageMode = MTLStorageModePrivate;
    id<MTLTexture> color = [d newTextureWithDescriptor:t]; t.pixelFormat = MTLPixelFormatDepth32Float_Stencil8; id<MTLTexture> depth = [d newTextureWithDescriptor:t];
    id<MTLBuffer> data = [d newBufferWithLength:OBJECTS * 256 options:0], index = [d newBufferWithLength:64 options:0], seen = [d newBufferWithLength:4096 options:0], out = [d newBufferWithLength:SIZE * SIZE * 4 options:0];
    float *v = data.contents; uint16_t *ix = index.contents; for (int i = 0; i < 4; i++) ix[i] = i;
    for (int i = 0; i < OBJECTS; i++) for (int k = 0; k < 64; k++) v[i * 64 + k] = k < 2 ? rnd(2000) / 1000.f - 1 : k == 2 ? .01f + rnd(100) / 1500.f : rnd(1000) / 1000.f;
    id<MTLFence> fence = [d newFence]; id<MTLCommandQueue> q = [d newCommandQueue];
    heap = malloc(64 << 20); double record = 0, best = 1e9; int rounds = 40;
#define H(x) ((obj_handle_t)(__bridge void *)(x))
    for (int round = 0; round < rounds; round++) { @autoreleasepool {
      seed = 11; top = heap; last = NULL; struct WMTMemoryPointer lists[3] = {{heap}, {NULL}, {NULL}};
      struct wmtcmd_render_fence_op *w = ADD(WaitForFence, fence_op); w->fence = H(fence); w->stages = WMTRenderStageVertex;
      struct wmtcmd_render_setbuffer *b;
#define BIND(K, I, O) b = ADD(Set##K##Buffer, setbuffer); b->buffer = H(data); b->offset = O; b->index = I;
      BIND(Vertex, 1, 0) BIND(Vertex, 2, 0) BIND(Fragment, 3, 0)
      last = NULL; lists[1].ptr = top;
      struct wmtcmd_render_setviewport *vp = ADD(SetViewport, setviewport); vp->viewport = (struct WMTViewport){0, 0, SIZE, SIZE, 0, 1};
      struct wmtcmd_render_setrasterizerstate *rs = ADD(SetRasterizerState, setrasterizerstate); rs->winding = WMTWindingCounterClockwise;
      for (int i = 0; i < OBJECTS; i++) {
        if (i % 50 == 0) ADD(SetPSO, setpso)->pso = H(pso[rnd(2)]);
        if (i % 70 == 0) { struct wmtcmd_render_setdsso *c = ADD(SetDSSO, setdsso); c->dsso = H(ds[rnd(2)]); c->stencil_ref = rnd(4); }
        if (i % 90 == 5) ADD(SetStencilRef, setstencilref)->stencil_ref = rnd(4);
        if (i % 110 == 0) { struct wmtcmd_render_setblendcolor *c = ADD(SetBlendFactorAndStencilRef, setblendcolor); c->red = .5; c->green = .25; c->blue = .75; c->alpha = 1; c->stencil_ref = rnd(4); }
        if (i % 300 == 7) { uint32_t x = rnd(300), y = rnd(300); ADD(SetScissorRect, setscissorrect)->scissor_rect = (struct WMTScissorRect){x, y, SIZE - x - rnd(300), SIZE - y}; }
        if (i % 130 == 3) { struct wmtcmd_render_setbufferoffset *c = ADD(SetFragmentBufferOffset, setbufferoffset); c->index = 3; c->offset = rnd(OBJECTS) * 256; }
        if (i % 170 == 9) { BIND(Vertex, 2, rnd(OBJECTS) * 256) }
        int count = i % 1000 == 400; struct wmtcmd_render_setvisibilitymode *m;
        if (count) { m = ADD(SetVisibilityMode, setvisibilitymode); m->mode = WMTVisibilityResultModeCounting; m->offset = i / 1000 * 8; }
        struct wmtcmd_render_setbufferoffset *c = ADD(SetVertexBufferOffset, setbufferoffset); c->index = 1; c->offset = i * 256;
        if (i % 3) { struct wmtcmd_render_draw *x = ADD(Draw, draw); x->primitive_type = WMTPrimitiveTypeTriangleStrip; x->vertex_count = 4; x->instance_count = 1; }
        else { struct wmtcmd_render_draw_indexed *x = ADD(DrawIndexed, draw_indexed); x->primitive_type = WMTPrimitiveTypeTriangleStrip; x->index_count = 4; x->instance_count = 1; x->index_buffer = H(index); }
        if (i % 1000 == 420) ADD(SetVisibilityMode, setvisibilitymode);
      }
      last = NULL; lists[2].ptr = top; w = ADD(UpdateFence, fence_op); w->fence = H(fence); w->stages = WMTRenderStageFragment;
      struct WMTRenderPassInfo info; memset(&info, 0, sizeof info);
      info.colors[0].texture = H(color); info.colors[0].load_action = WMTLoadActionClear; info.colors[0].store_action = WMTStoreActionStore; info.colors[0].clear_color.a = 1; info.colors[0].clear_color.g = .25;
      info.depth.texture = info.stencil.texture = H(depth); info.depth.load_action = info.stencil.load_action = WMTLoadActionClear; info.depth.clear_depth = 1;
      info.render_target_width = info.render_target_height = SIZE; info.visibility_buffer = H(seen);
      struct wmtcmd_render_whole_pass pass; memset(&pass, 0, sizeof pass); pass.type = WMTRenderCommandWholePass; pass.info.ptr = &info; pass.lists.ptr = lists; pass.count = 3;
      id<MTLCommandBuffer> cb = [q commandBuffer]; struct unixcall_generic_obj_cmd_noret call; memset(&call, 0, sizeof call); call.encoder = H(cb); call.cmd_head.ptr = &pass;
      double a = now(); calls[38](&call); a = now() - a; if (round > 4) { record += a; if (a < best) best = a; }
      if (round == rounds - 1) { id<MTLBlitCommandEncoder> c = [cb blitCommandEncoder]; [c waitForFence:fence]; [c copyFromTexture:color sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(SIZE, SIZE, 1) toBuffer:out destinationOffset:0 destinationBytesPerRow:SIZE * 4 destinationBytesPerImage:SIZE * SIZE * 4]; [c endEncoding]; }
      [cb commit]; [cb waitUntilCompleted]; if (cb.error) { NSLog(@"%@", cb.error); return 3; }
    } }
    uint64_t hash = 1469598103934665603ull; for (int i = 0; i < SIZE * SIZE; i++) hash = (hash ^ ((uint32_t *)out.contents)[i]) * 1099511628211ull;
    uint64_t *s = seen.contents, all = 0; for (int i = 0; i < 6; i++) all = all * 1000003 + s[i];
    printf("PICTURE %016llx SEEN %016llx\n", hash, all); fprintf(stderr, "%s: recording %d objects takes %.3f ms, at best %.3f ms (%.0f ns an object) on %s with %ld cores\n", getenv("DXMT_PASS_PARTS") ?: "default", OBJECTS, record / (rounds - 5), best, best * 1e6 / OBJECTS, d.name.UTF8String, sysconf(_SC_NPROCESSORS_ONLN));
  }
  return 0;
}
