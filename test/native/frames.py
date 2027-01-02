# The scene shows no window, so the engine would never see a frame end, and its frames would not overlap. In the copy
# that is tested every submission with real work counts as a frame, and what the overlap does is counted aloud.
import re, sys
p = sys.argv[1]; s = open(p).read()
if "ComputeByVertex" not in s: sys.exit(0)  # the old engine has none of this
def swap(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old)
    s = s.replace(old, new)
swap("  if (frame_id_ != frame_id)\n    first_id_of_frame_", "  first_id_of_frame_")
swap("  bool presented = false;\n", "  bool presented = encoder_count > 4;\n")
swap("static_cast<RenderEncoderData *>(current)->vertices_wait_for_pixels &&",
     '(static_cast<RenderEncoderData *>(current)->vertices_wait_for_pixels || getenv("FORCE_TAIL")) &&')
count = '{ static int n; if (++n == 1 || n == 10 || n == 100) fprintf(stderr, "%s: %%d times\\n", n); }\n'
swap("  on_tail_ = true;\n", "  on_tail_ = true;\n  " + count % "frames that went to the second queue")
# an Intel Mac wants a picture even where nothing is drawn; Apple's own chips do not
swap("  auto encoder = cmdbuf.renderCommandEncoder(info);\n  encoder.setLabel(WMT::String::string(\"ComputeByVertex\"",
     "  " + count % "jobs that ran as vertices" + """  static auto nothing = [&] {
    WMTTextureInfo one{};
    one.pixel_format = WMTPixelFormatRGBA8Unorm;
    one.width = one.height = one.depth = one.array_length = 1;
    one.type = WMTTextureType2D;
    one.mipmap_level_count = one.sample_count = 1;
    one.usage = WMTTextureUsageRenderTarget;
    one.options = WMTResourceStorageModePrivate;
    return device_.newTexture(one);
  }();
  info.colors[0].texture = nothing;
  info.colors[0].load_action = WMTLoadActionDontCare;
  info.colors[0].store_action = WMTStoreActionDontCare;
""" + "  auto encoder = cmdbuf.renderCommandEncoder(info);\n  encoder.setLabel(WMT::String::string(\"ComputeByVertex\"")
open(p, "w").write(s)
