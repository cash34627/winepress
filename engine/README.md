# The Winepress engine

This is a modified build of [DXMT](https://github.com/3Shain/dxmt) 0.81, which
translates DirectX 10 and 11 to Metal, with DirectX 12 in its beginnings. DXMT is by Feifan He and contributors, for
CodeWeavers, under the GNU LGPL 2.1 or newer (LICENSE, COPYING.LIB). The changes are
under the same license.

What is different (winepress.patch):

- Binding a buffer, a texture or a sampler no longer counts references. The context
  keeps one reference for a while, and an object that was in use is freed once the
  encoding thread is past it (`dxmt_graveyard.hpp`), so two threads no longer fight
  over the same counters thousands of times a frame.
- A recorded command is a function pointer and its data. Only the few that own
  something are visited again for cleaning up.
- What a draw reads of a buffer sits together in memory, and the slices of a dynamic
  buffer share one access tracker.
- Looking up a texture for a draw takes no lock.
- When a game rewrites a buffer, only the bindings that use that buffer are sent to
  Metal again, instead of all of them. Vertex offsets that did not change are not
  sent again.
- Fewer frames wait in line (`dxmt_latency.hpp`, with DXMT_LOW_LATENCY=1). The game
  goes on once the graphics chip has one frame left to do, instead of three. It
  first tries for a few seconds what that costs, and lets two or three wait where one
  would cost frames. With DXMT_LOW_LATENCY=2 it is always one.
- Render targets and shadow maps whose other views only differ in sRGB no longer ask
  for views in any format. Apple's chips keep textures compressed only without that
  request, which saves memory traffic.
- A draw's bindings are collected on the game's thread and travel as one packed command
  per draw, instead of one command per slot. What was already made ready for this pass
  isn't looked at again (`encodeBindings` in `dxmt_context.cpp`).
- When many new shaders come at once, enough threads compile them. An object in the
  world whose pipeline isn't compiled yet is left out for a few frames, where the whole
  picture used to stand still for it. (DXMT_WAIT_FOR_PIPELINES=1 waits as before.)
- Passes that replace every pixel don't read the old ones from memory first. The GPU
  counts whether a pass really does so (`dxmt_overwrite.hpp`), and one that ever falls
  short is never trusted again. Pictures that are cleared next aren't written out.
  The first is a trial and off unless DXMT_KEEP_LOADS=0 (Lean drawing in Winepress):
  its pictures have not been checked on an Apple chip.
- Small constant buffers that a game rewrites for each draw are not buffers of their own
  any more. Their bytes go straight into one stream that the chip reads, so a rewrite is
  one copy, without a new allocation, tracker or reference.
- What a game says it no longer needs (DiscardView, DiscardResource) is used: such a
  picture is neither read before the next pass nor written out after the last one.
- When the chip has nothing left to do, the finished part of a frame is handed over at
  once, where it used to wait for the end of the frame.
- A pass with many draws is written down by up to four threads at once, as parts of one
  Metal parallel encoder (`render_split.h`). Every part begins with the whole state that
  the draws before it left behind. DXMT_PASS_PARTS sets the number, 1 turns it off.
- A render target that a game *may* write to from shaders gets the right for that only
  when a shader is about to do it (`makeShaderWritable` in `dxmt_context.cpp`): new
  memory, and a copy. Until then Apple's chips can keep it compressed.
  DXMT_DELAY_SHADER_WRITE=0 turns it off. DirectX 11 and 10 only.
- DXMT_TEXTURE_DETAIL shifts the level of detail of every texture with levels, for
  pictures that are enlarged afterwards.
- Asking for the time no longer splits a pass in two.
- Fixed: after a buffer was bound a second time with another offset, a draw could read its
  constants from the old place. Version 0.81 itself has this fault.
- DirectX 12 was filled in for games:
  - Passes that go on where the last one stopped become one, across command lists too, and
    empty ones go. Each pass more makes Apple's chips write their picture out and read it
    back. What is cleared next isn't written out, and barriers only wait for the stages
    they name.
  - Work on the copy and compute queues runs beside the picture, with fences between them.
  - Textures that only the chip uses stay compressed in private memory.
  - Bundles, render passes, pipeline libraries, query heaps, root signatures of every version,
    placed and aliased memory, and a cache for translated shaders on disk.
  - The shaders fetch a whole structure at once instead of number by number, and read
    vertices without branches.
- HDR: what is brighter than the screen can show is rolled off at the top, and everything
  below keeps its brightness. The limits a game tells (SetHDRMetaData) are used.
- Passes wait for exactly what they read, at the stage that reads it, and the end of a frame goes
  through a second queue, so the next frame can begin meanwhile. Small jobs at the start of a frame
  run as vertex programs for the same reason. DirectX 10 and 11; `DXMT_TWO_LINES=0` turns it off.
- `d3d11_detail.cpp` and `detail.hlsl`: finds the pass with which a game blends its shifted frames,
  collects them in a picture of the screen's size (`DXMT_DETAIL=2880x1800`), and leaves that picture
  to the overlay.
- `nvapi64.dll`, built with NVIDIA's published headers (MIT, in `external/nvapi`), answers games that
  ask for HDR that way.
- It is built for x86-64-v2 with link-time and profile-guided optimization.

`source.tar.xz` is the complete modified source. `build.py` builds the five DLLs, using
`profile.profdata`, and `unix.sh` the Mac half (`winemetal.so`, which holds the shader
translator) on a Mac. To use your own build, replace the files in
`Winepress.app/Contents/Resources/metal`, then run the speed test in Winepress.
