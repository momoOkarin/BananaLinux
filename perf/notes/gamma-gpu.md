# GPU 3D for BananaDS on the RG DS Plus: what exists, how others do it, and whether the Mali-G52 can carry a 4x frame

Technical note, 2026-12-20. Read-only research: local trees were read (nothing built or run), the GammaOS author's
clones under `E:\bananaos\.ref\gamma` were only read, and web sources were fetched. Facts carry a source (file:line
for local files, URL for web). Anything not checked is marked **UNVERIFIED**; the numbers in section C are reasoned
estimates and are marked **ESTIMATE**.

Short answers:

- BananaDS already ships with, but does not compile, a complete GPU 3D renderer: melonDS's OpenGL renderer is in the
  melonDS tree it builds against (`ENABLE_OGLRENDERER` is forced OFF). Its frontend has a working GLES 2 context
  through Panfrost and the dma-buf import path, but nothing else a 3D renderer needs (no GLES 3, no PBO, no fence in
  use, and melonDS's GL renderer cannot feed the CPU 2D compositor at all: its `GetLine` returns `nullptr`).
- GammaOS's renderers are not published. What is published is a GPL Vulkan 3D renderer in WatermelonDS (the project
  TheGammaSqueeze forked), which does feed the CPU compositor.
- **ESTIMATE:** 60 fps at 4x on this GPU is plausible for most scenes only near 800 MHz; at 200 MHz it is out of the
  question and at 400 MHz the heaviest scenes miss. At 2x and 3x it is comfortable. The CPU gain is real (about two
  cores at 4x), but the exactness of captured 3D pixels and of edge cases is lost.

---

## A. Local facts

### A1. Does melonDS's OpenGL renderer exist in these trees?

Yes, complete, in the melonDS tree BananaDS builds against. `E:\bananaos\.ref\melonDS-perf` is a worktree of
`E:\bananaos\.ref\melonDS` (its `.git` is a gitdir pointer) at BananaDS's pinned commit `906e9ebb` ("baseline:
BananaDS patches applied"). It has:

- `src/GPU3D_OpenGL.cpp` (1491 lines), `GPU3D_OpenGL.h`, `GPU3D_Compute.cpp/.h` (the GL 4.3 compute renderer),
  `GPU3D_TexcacheOpenGL.*`, `GPU_OpenGL.cpp` (the GL compositor), `GPU2D_OpenGL.cpp`, `OpenGLSupport.cpp`, and
  `src/OpenGL_shaders/` with `3DRenderVS/FS.glsl`, `3DFinalPassEdgeFS.glsl`, `3DFinalPassFogFS.glsl`, `3DClear*.glsl`,
  `Capture*.glsl`.
- melonDS's own build adds them only under the option: `src/CMakeLists.txt:99-110` (`if (ENABLE_OGLRENDERER)` adds
  `GPU_OpenGL.cpp`, `GPU3D_OpenGL.cpp`, `GPU3D_Compute.cpp` and defines `OGLRENDERER_ENABLED`).
- BananaDS turns the option off: `bananads/CMakeLists.txt:72-75` (`set(ENABLE_OGLRENDERER OFF CACHE BOOL "" FORCE)`
  is line 73). Nothing GL is linked: the KMS target links only `PkgConfig::DRM` (`CMakeLists.txt:268-271`), and every
  GL entry point in `src/shader.c` is `dlopen`ed.
- Upstream state: on 2026-12-20 `GPU3D_OpenGL.cpp`, `GPU3D_Compute.cpp`, `GPU_OpenGL.cpp` and `GPU3D_Soft.cpp` on
  `melonDS-emu/melonDS` master hash identically to the local copies (after CR stripping); `GPU3D_OpenGL.h` differs only
  by default member initialisers; `GPU3D.cpp` differs because BananaDS patches it. There is no `GPU3D_Vulkan*` or
  `VulkanContext*` on upstream master (file probes return 404). So upstream has no Vulkan renderer.

Selection: the GL renderer exists only as `GLRenderer` (`GPU_OpenGL.cpp:45-50`: `GLRenderer3D` or
`ComputeRenderer3D`), which is a whole-renderer choice made by the Qt frontend; melonDS's `Renderer3D` interface is
`src/GPU3D.h:473-498` (`RenderFrame`, `FinishRendering`, `RestartFrame`, `GetLine`, shader compile hooks).

### A2. The GL context of the output shader (`frontend_kms.cpp`, `shader.c`)

All of it is in `bananads/src/shader.c` (SuperDrastic's `shader.c`, unchanged below its header), called from the
presenter thread in `frontend_kms.cpp`.

| Question | What the code does | Source |
|---|---|---|
| How is the context made | `dlopen("/usr/lib/mali/libEGL.so.1")` + `libGLESv2.so.2` (Arm's libmali, with `MALI_DEFAULT_DISPLAY=gbm`), else the system `libEGL.so.1`/`libGLESv2.so.2`. Display: `eglGetDisplay(0)` (the default display), falling back to `eglGetPlatformDisplayEXT(EGL_PLATFORM_SURFACELESS_MESA)`. Context: surfaceless, `eglMakeCurrent(dpy, 0, 0, ctx)`. No GBM device is created by BananaDS itself. | `shader.c:17-20`, `:335-343`, `:362-379` |
| GLES version | **GLES 2 only**: `EGL_CONTEXT_CLIENT_VERSION = 2`, no-config context if `EGL_KHR_no_config_context`, else `EGL_OPENGL_ES2_BIT`. | `shader.c:371-379` |
| Required extension | `EGL_EXT_image_dma_buf_import` (no dma-buf import, no shader). | `shader.c:369-370` |
| How frames reach the display | DRM dumb buffers (XRGB8888 or RGB565, `DRM_IOCTL_MODE_CREATE_DUMB`, `drmModeAddFB2`), scanned out by the display plane in one atomic commit with `PAGE_FLIP_EVENT` (nonblocking, or blocking on a SCHED_FIFO commit thread). The Banana 2D engine writes each screen straight into the scanout buffer; no GPU, no copy. | `frontend_kms.cpp:368-391` (`mkbuf`), `:983-990`, `:1098-1144`, `:1160-1213` |
| GPU path with a shader | The source scanout buffer is exported (`drmPrimeHandleToFD`), imported as an `EGLImage` (`EGL_LINUX_DMA_BUF_EXT`), bound with `glEGLImageTargetTexture2DOES`, sampled into a second panel-sized dumb buffer used as an FBO colour attachment. Draw: one quad, `GL_TRIANGLE_STRIP`, client-side vertex arrays (stride 0), `glViewport`, a `glClear` first (tile-based GPU), `glDrawArrays`, then `glFinish()` after the second panel. Output buffers: 3 per panel (`sbuf[2][3]`), 7 frame slots. | `shader.c:208-246`, `:455-475`, `:594-603`; `frontend_kms.cpp:185`, `:229-230`, `:1271-1304` |
| FBOs / textures / PBOs / integer textures | FBOs yes (one per imported target, plus test FBOs). Textures: XRGB8888 dumb buffers and RGBA8/GL_BGRA uploads. **No pixel buffer objects, no integer textures, no sampler arrays, no UBOs, no VAOs.** `glReadPixels` is used only in two one-off self-tests (the "fast twin" check and the 4x grid LUT): synchronous. | `shader.c:56-77`, `:480-527`, `:535-591`, `:618-641` |
| Fences | `shader_fence()` wraps `EGL_SYNC_NATIVE_FENCE_ANDROID` + `eglDupNativeFenceFDANDROID`, with `glFinish()` as the fallback. It is defined but never called by `frontend_kms.cpp`; `shader_draw_mem` (texture upload path) is unused too. | `shader.c:52-54`, `:605-613`, `:618-641` |
| Timing | Wall-clock around the two `shader_draw` calls (`now_us`), averaged in the `kms.stats` line `[kms] shader: %.1f ms a frame on average, %.1f at most`. No GPU timers. | `frontend_kms.cpp:1280-1287`, `:3163-3167` |
| GPU clock policy | With a shader the devfreq `min_freq` of `/sys/class/devfreq/*gpu*` is raised to the highest OPP under 600 MHz, or under 400 MHz once the fast twin draws, and put back afterwards. Reason in the comment: "its on-demand governor ramps too slowly for a pass every refresh". | `frontend_kms.cpp:1316-1349`, `:1289-1296`; `docs/SETTINGS.md:181` |

Measurements on the RG DS Plus that the sources record (the only GPU numbers measured on this device):

| Pass (both 1024x768 panels, 1.57 Mpx, reads 6 MB, writes 6 MB) | Time | Source |
|---|---|---|
| Dot (MiZai) shader | 13.6 ms a frame, "40 frames shown a second of 60" | `frontend_kms.cpp:985-986` |
| Any shader, drawn ahead of the flip | 10-14 ms a frame | `frontend_kms.cpp:1246-1247` |
| `nds-color` | 9.8 ms at normal speed, 8.2 fast-forwarding | `docs/PERF.md:1588` |
| `4xlcd-subpixel-warm` | 8.9 / 7.5 ms | `docs/PERF.md:1588` |
| `ds-grid-2x`'s fast twin (simplest shader) | about 5 ms at 400 MHz; 300 MHz also held at 6.3 ms | `frontend_kms.cpp:1289-1290`, `docs/SETTINGS.md:181` |
| at 3x (768x576 panels) | "reads and writes ~10 MB (~7 ms of the refresh ...)" | `docs/SETTINGS.md:169` |

Two consequences recorded in the docs: a full-screen shader pass does not fit every frame in a 16.7 ms refresh next
to the game (frames were 40 a second; `kms.grid_cpu` moves the grid into the CPU writers instead: 37.9 to 43.0 fps,
presenter 11.7% to 6.4%, `docs/SETTINGS.md:167`), and `kms.pace_phase` moves the emulator's frames away from the pass
because the pass keeps the memory bus busy (`docs/SETTINGS.md:169`).

### A3. `render.renderer` values and what the docs say about OpenGL / GPU 3D

- `src/emu.cpp:1211-1213`: `render.renderer` is `gengis` (default) and **anything else** is the software path
  (`BananaRenderer` or melonDS's `SoftRenderer`, `emu.cpp:1265-1279`). `docs/SETTINGS.md:89` documents `gengis` and
  `soft`. There is no `gl` value. `render.scale` 2/3/4 needs gengis + the Banana 2D engine (`emu.cpp:1204-1209`,
  `:1324-1325`).
- Why no GPU 3D: `docs/PLAN.md:67-75` (milestone F) says "melonDS has two hi-res renderers, OpenGL (desktop GL 3.2) and
  compute shaders (GL 4.3). The handhelds have Mali GPUs with GLES 3.2, so neither runs as it is", lists porting the GL
  renderer to GLES 3.x as option 1 with "the hard part is the 2D compositor on the GPU", and Gengis as option 2;
  "decided after B" (the device measurements). `docs/CORE.md:21-25`: "The Qt frontend, the OpenGL and compute renderers
  (desktop GL; the handhelds have GLES, see PLAN.md F) ... are left out".
- `docs/GENGIS.md:55-68` lists where Gengis (DraStic's rules) differs from melonDS's software renderer: float
  perspective weights, BGR555 colour, DraStic's fog interpolation, the toon index `r >> 1`, edge-marking rules, no
  anti-aliasing at 2x, shadow polygons and vertex counts 10-15 "left to DraStic". So Gengis is already a third picture,
  neither the DS's nor melonDS's.
- The 3D interface a GPU renderer would plug into: `Renderer3D::GetLine` (one scanline, X scroll applied,
  "used in software renderers", `GPU3D.h:488-490`); the Banana 2D engine takes "quarters" of each DS line from the 3D
  renderer through `SetHires(QuarterFn, ctx, QuarterRowsFn, scale)` and `SetHiresRows(row, gen, wait)`
  (`gpu2d/GPU_Banana.h:125-137`), Gengis implementing them at `src/gengis_renderer.h:90-115`. The 3D frame starts at
  VCount 215 (`GPU.cpp:1172-1175` → `Start3DRendering`, Banana override at `gpu2d/GPU_Banana.cpp:2538-2548`) and its
  rows are read by the next frame's lines, on the lazy 2D thread.

### A4. The firmware's GPU: driver, clocks, policy

- Driver: **Mesa 25.0.7 Panfrost only**, built for EGL on DRM, GLES 2+ and GBM, with Vulkan explicitly empty:
  `buildroot/package/mesa3d-panfrost/mesa3d-panfrost.mk:7`, `:17-28` (`-Dgallium-drivers=panfrost`,
  `-Dvulkan-drivers=`, `-Dplatforms=`, `-Dgles2=enabled`). Enabled in
  `buildroot/configs/banana_rgds_plus_defconfig:101`; no libmali package exists under `buildroot/package`.
  `docs/EMULATORS.md:46`: "GPU | Panfrost (Mali-G52), EGL on GBM, OpenGL ES 3.1; loaded by rcS after the menu";
  `docs/ARCHITECTURE.md:736-739`. So on BananaLinux `shader.c` takes the system-libEGL branch, and `shader.c`'s
  libmali comment describes ROCKNIX's RG DS, not this image (inference from the build files; the logs were not read).
- Kernel: `CONFIG_DRM_PANFROST=m`, `# CONFIG_DRM_PANTHOR is not set`
  (`buildroot/board/rgds/linux-rocknix.config:4403-4404`; `linux-banana.fragment:30-31`), loaded by
  `modprobe -a panfrost` in `system/rootfs/etc/init.d/rcS:146-148`. Devfreq: `CONFIG_PM_DEVFREQ=y`,
  `GOV_SIMPLE_ONDEMAND=y`, `GOV_PERFORMANCE=y` (`linux-rocknix.config:6014-6020`), `CONFIG_DEVFREQ_THERMAL=y`
  (`:3303`), thermal governor `step_wise` (`:3293`).
- GPU clock policy: `system/rootfs/usr/bin/banana-perf:30-37` sets the devfreq governor per profile: `ui` →
  `powersave`; `powersave`, `balanced`, `steady`, `superdrastic` (the Nintendo DS profile) → `simple_ondemand`;
  `performance` → `performance`. For DS the comment says "the GPU stays on demand" (`:13-15`). BananaDS adds a
  `min_freq` floor itself while a shader runs (A2). The table is `docs/ARCHITECTURE.md:770-779`.
- OPPs: the board device tree only sets `mali-supply` (`buildroot/board/rgds/dts/rk3568-anbernic-rg-ds-plus.dts:696-699`)
  and no kernel patch touches the GPU table, so the SoC's table applies. Mainline `rk3568.dtsi` (`gpu_opp_table`,
  https://raw.githubusercontent.com/torvalds/linux/master/arch/arm64/boot/dts/rockchip/rk3568.dtsi, lines 65-97):
  200, 300 and 400 MHz at 0.85 V; 600 MHz at 0.90 V; 700 MHz at 0.95 V; 800 MHz at 1.0 V. This matches
  `docs/SETTINGS.md:181` (200/300/400 "at the same voltage"). `docs/PERFORMANCE-0.5.0.md:54`: "the GPU clock is halved
  (800 to 400 MHz)" with the fast twin.
- Vulkan on this device: not in the image, but the firmware already knows the way. `docs/EMULATORS.md:481-500`:
  EasyPSP and EasyCast (artmanul7's PPSSPP and Flycast builds for the RG DS Plus) bring "Arm's Mali driver for Vulkan";
  "While a game runs they unload Panfrost and load Arm's kernel driver (`mali_kbase.ko`), and swap back at the end";
  `system/rootfs/usr/libexec/banana/run-easy:9-13`. The blob is proprietary and not in this repository, so its variant
  was not checked.

### A5. The GammaOS clones (`E:\bananaos\.ref\gamma`)

- `melonDS-android` is a clone of **TheGammaSqueeze/melonDS-android** (`.git/config`: single branch `master`; shallow).
  It is a fork of `SapphireRhodonite/WatermelonDS`, itself a fork of `rafaelvcaetano/melonDS-android` (GitHub:
  created 2025-11-15, last pushed 2025-11-12, so no pushes of its own). Branches: `master`, `Dual-Screen-PR`,
  `Feat_Compute_Shader`, `Fet_Base`, `Fet_GBARumble*`, `Fet_RetroShaders`, all inherited: the `Feat_Compute_Shader`
  head `9f74bc22` is "feat: Add support for GBA Rumble Pak" by sapphirerd (2025-10-06), the `Dual-Screen-PR` head is by
  Rafael Caetano (2025-10-05), `master` by huesos_96 (2025-08-05).
- **No Vulkan and no compute-shader 3D renderer in its tree.** `grep -ril vulkan` finds 0 files on `master`; in the
  `Feat_Compute_Shader` tree `git grep -il vulkan` finds nothing and `VideoRenderer.kt` has only `SOFTWARE(0)`,
  `OPENGL(1)`. The core (`melonDS-android-lib`, a submodule pointing at rafaelvcaetano's library at `bef22de4`) is
  not checked out. TheGammaSqueeze's own core fork `TheGammaSqueeze/melonDS-android-lib` (master, pushed 2025-10-29)
  has `GPU3D_OpenGL*` and `GPU3D_Compute*` and no Vulkan file (GitHub tree listing).
- The other clones: `drastic` (a fork carrying decompiled DraStic: its README says "the source_ref.cpp is decompiled
  reference code"), `drastic-android-mod` (smali patches; `docs/NATIVE_BINARY_FINDINGS.md` documents
  `libdrastic_arm64.so`: links `libGLESv2` (`:16`), presents by `glTexSubImage2D` upload (`:37`, `:51-63`), 3D
  rasteriser pool of 3 workers plus a dispatcher (`:73-131`), and on an RK3568 with `_Hires3D=true` + `_Threaded3D=true`:
  main DS thread 74.3%, three rasteriser workers 30.7 / 25.6 / 23.0%, Java GLThread 20.5% (`:227-241`)). Neither is
  source BananaDS can use (its README: "DraStic is not involved").
- Saved READMEs in `.ref/gamma/readme/`. **WatermelonDS** (`SapphireRhodonite/WatermelonDS`, default branch `Develop`,
  pushed 2026-12-16; https://github.com/SapphireRhodonite/WatermelonDS): "A controller-first Nintendo DS and DSi
  emulator for Android focused on faithful emulation, with a Vulkan renderer, local multiplayer, and layouts for
  foldables and dual-screen handhelds. Built on melonDS and melonDS Android." Renderers: "Software, OpenGL, Vulkan and
  compute renderers, with internal resolution scaling"; "Vulkan includes a fast presentation profile"; RetroArch shader
  presets through librashader; Adrenotools custom drivers on the GitHub flavor only. "Choose WatermelonDS for
  high-fidelity Nintendo DS emulation ... Choose SeedlessDS if you prefer better performance on lower-powered Android
  handhelds and are comfortable trading some emulation accuracy for speed."

---

## B. Survey

### B1. melonDS's OpenGL renderer (upstream; read in the local copy, which is byte-identical to master)

**How polygons are drawn.** One vertex/fragment shader pair, compiled twice (Z-buffer and W-buffer variants through
`#define WBuffer`): `GPU3D_OpenGL.cpp:40-95`. There are no per-polygon-type shaders; the polygon mode, texture layer,
size and flags travel as flat per-vertex integers (`3DRenderVS.glsl:15-18`, `:62`). Each polygon becomes one VBO slice
of 7 x u32 per vertex: x, y (from `HiresPosition * ScaleFactor >> 4` at scale > 1), z shifted into 16 bits, w, RGBA8
(the 6-bit colour expanded, `>> 1`), st, attributes (`GPU3D_OpenGL.cpp:423-482`). Quads and larger polygons are fans
from the first vertex, or from a computed centre vertex with "better polygon splitting" (`:629-754`); lines are
`GL_LINES` (`:582-610`). Consecutive polygons with the same render key (depth function, depth write, fog, polygon ID,
translucent/shadow flags, texture, wrap mode) are merged into one `glDrawElements` (`:820-845`), otherwise the state
changes per polygon: depth function, stencil function/op/mask (`:918-938`).

**The fragment shader** (`3DRenderFS.glsl`): toon (`uToonColors[int(vcol.r * 31)]`) or highlight, a `usampler2DArray`
fetch with `texelFetch` (wrap modes are sampler state), decal or modulate in float, highlight add; opaque pass discards
alpha < 31 and writes polygon ID and fog flag to a second colour attachment; translucent pass keeps 1..30
(`:94-124`); `gl_FragDepth` only in W-buffer mode (`:126-128`).

**Depth, polygon order, shadows.** A real depth/stencil buffer (`GL_DEPTH24_STENCIL8`) with `GL_LESS`, or `GL_LEQUAL`
when the polygon asks for the equal test. The comment at `:881-883`: "TODO: proper 'equal' depth test! (has margin of
+-0x200 in Z-buffer mode, +-0xFF in W-buffer mode) for now we're using GL_LEQUAL to make it work to some extent". The
DS's per-pixel polygon order is emulated with 8 stencil bits (`:885-897`): `1111'1111` background, `1111'1110` shadow
mask against background, `00pp'pppp` opaque ID, `01pp'pppp` translucent ID, bit 7 the shadow mask. Three passes
(`:899-1210`): opaque; translucent polygons that fall on a zero-alpha background drawn without blending; translucent
polygons with the stencil rule that a polygon does not draw over its own ID. Shadow masks set stencil bits where they
z-fail (`GL_INVERT` / `GL_REPLACE`), shadow polygons draw only where the bit is set and the ID differs. The software
renderer's exact rules are elsewhere: equal windows `GPU3D_Soft.cpp:377-401`, front-facing over opaque back-facing
uses `<=` (`:411-423`), same-ID skip (`:580-586`).

**Fog and edge marking** are full-screen passes after the geometry (`:1213-1270`), reading the depth and attribute
textures. Edge marking compares the four neighbours one **hi-res** pixel away (`3DFinalPassEdgeFS.glsl:43`: `int scale
= 1;//int(uScreenSize.x / 256);`), with a simplified depth test (`:20-28`: `a < b`; the tolerance is commented out) and
"this isn't quite accurate, but it will have to do" for the edge alpha with fog (`:71-75`); "TODO: depth/polyid values
at screen edges" (`GPU3D_OpenGL.cpp:1238`). Fog: density computed in float from the depth texture
(`3DFinalPassFogFS.glsl:20-49`).

**How the 3D framebuffer reaches the 2D compositor: it does not.** `GLRenderer3D::GetLine` returns `nullptr`
(`GPU3D_OpenGL.cpp:1486-1489`). There is no per-line readback; the 3D colour buffer is a GPU texture (`OutputTex3D`)
sampled by the GL compositor (`GPU_OpenGL.cpp:675`). melonDS's software compositor calls `GetLine` for every visible
scanline (`GPU_Soft.cpp:115`), so the GL renderer only works with the GL 2D compositor: this is the "hard part" of
`docs/PLAN.md:71`.

**Display capture.** On the GPU: a capture shader renders into texture arrays kept at the render scale
(`GPU_OpenGL.cpp:635-830`, with a blit when source and destination are the same VRAM bank). The pixels come back to
emulated VRAM only when the game reads that VRAM: a downscale shader then a synchronous `glReadPixels` of 128x128 or
256x256 RGBA5551 (`:843-912`). So the captured pixels are a GPU downscale, not the DS's native pixels.

**Savestates.** No emulated state lives on the GPU; `PostSavestate` resets the renderer and the 2D layers
(`GPU_OpenGL.cpp:311-319`). Frames identical to the previous one are skipped through the texture cache's "clear bitmap
dirty" test (`GPU3D_OpenGL.cpp:1277-1280`).

**Documented inexactness.** In the code: the equal-depth test, edge marking (three TODOs), "TODO: check whether 'clear
polygon ID' affects translucent polyID" (`:1406-1407`), "TODO might break bit0 of polyID" (`:1060`), the centre-vertex
splitting "doesn't get rid of the error while splitting a bigger polygon into triangles" (`:657-658`). No anti-aliasing
of any kind. By the author: the blog post "OpenGL progress" (https://melonds.kuribo64.net/?p=19, 2019-05-02) says
lower-GL renderers would be "sacrificing some accuracy (they will render certain cases wrong and that will not be
fixed)". Issue titles verified on GitHub: #427 "Red Checkerboard in NSMBDS", #971 "Regression: Screen flickering and
output freezing.", #2047 "Compute renderer displays garbage at high IRs" (all under
https://github.com/melonDS-emu/melonDS/issues/). Their contents were not read.

**Performance pitfalls.** (1) A synchronous `glReadPixels` in `SyncVRAMCapture` whenever captured VRAM is read. (2)
`discard` in the fragment shader and `gl_FragDepth` in W-buffer mode defeat early depth testing. (3) State changes per
polygon make many small draws. (4) The fog and edge passes read attachments written in the same frame, which on a
tile-based GPU costs a tile flush and reload. (5) It needs GL 3.1 class features (its own header: "texelFetch: 3.0 ...
UBO: 3.1", `GPU3D_OpenGL.h:51-53`), shaders are `#version 140`.

**Vulkan upstream:** none (A1). The libretro core `libretro/melonDS` (melonDS DS) has `GPU3D_OpenGL.cpp` and no
compute or Vulkan file; its frontend offers `Software` and `OpenGLRenderer` and a GL scale factor 0-8
(`src/libretro/libretro.cpp:72-79`, `:466-493`; raw files probed on 2026-12-20).

### B2. GammaOS's renderers

What is published, with the wording:

| Claim | Where |
|---|---|
| "melonds-nano has its own Vulkan renderer." "A build of melonDS with its own Vulkan renderer and a direct-to-display front end" "3D resolution up to 8x" | https://gammaos.net |
| "On the RG DS and the 1 GB RG DS Plus it holds 60 frames per second at four times the DS resolution, stepping down only for the frames that would otherwise miss, and straight back up." | https://gammaos.net |
| "melonDS with a Vulkan renderer on the GPU, drawing the DS's 3D at 4x its own resolution, which is the RG DS Plus's 1024x768 panels pixel for pixel" | https://wiki.gammaos.net/rg-ds-plus |
| melonds-nano (1.5.1): "System > Accuracy offers Fast for a few percent more speed, and Display > Close Polygon Seams removes the lines between the ground tiles of 3D maps above 1x, as in Pokemon Diamond and Pearl." | https://wiki.gammaos.net/whats-new |
| DraStic-nano (v1.4.2): "GPU-accelerated hi-res 3D. The DS 3D scene renders on the GPU with multisampling, DS-accurate blending, toon shading and stencil shadows, so hi-res 3D no longer costs CPU frames." | https://wiki.gammaos.net/changelog |
| v1.4.3: "The GPU path now walks each polygon's spans exactly the way DraStic does and samples along them, so minified textures come out the same as on the CPU path, at native and hi-res, with no frame rate cost." Also "GPU 3D and 4x now apply with Threaded 3D off." | same |
| "The 3D layer is shown one frame late (two on the heaviest frames) to keep a steady frame rate." "Hi-res 3D: Doubles the internal 3D resolution" "GPU 3D 4x Supersampling ... It costs more GPU time, so turn shaders off while you use it." | https://wiki.gammaos.net/drastic-nano |
| "a GPU renderer (experimental, off by default) that reads DraStic's own polygon and texture data and draws it on the GPU ... It was built to match DraStic's CPU renderer" ... "If the GPU renderer cannot keep up with a scene, DraStic Nano drops back to the CPU renderer for the rest of the session rather than stutter." "SMAA removed. DraStic's SMAA shader needs desktop OpenGL features that phone GPUs do not have." | https://wiki.gammaos.net/drastic-nano-vs-drastic |
| "DraStic Nano uses the closed DraStic emulator core"; "The Android system source of each public release is on GitHub"; "Some parts are not open" | https://gammaos.net |

**Is the source published? No.** On 2026-12-20 the public repositories of TheGammaSqueeze (129, listed through the
GitHub API) contain no melonds-nano or DraStic-nano source: `melonDS-android` and `melonDS-android-lib` were last
pushed in November and October 2025 and hold no Vulkan code (A5); `GammaOSNext`, `GammaOSCore`, `GammaOS-RK3566` are
manifest-scale repositories (6, 2 and 4 entries) and `GammaOSCoreVendor` ships only a proprietary `vulkan.ceres.so`
for another SoC; `drastic` and `drastic-android-mod` are the decompiled binary's tree and smali patches. The wiki
repository `TheGammaSqueeze/GammaOSNano-WIKI` holds pages and research notes only. Patreon posts were not readable
without JavaScript (**UNVERIFIED**, no technical detail found there).

What the claims imply, read with the wiki text:

- melonds-nano's "4x" is the full 4x frame on the panel, with dynamic resolution: frames that would miss are rendered
  lower. The "Close Polygon Seams" option is an admission of the classic GPU hi-res artifact (gaps between adjacent
  polygons).
- DraStic-nano's GPU renderer runs at 1x or 2x ("Hi-res 3D" doubles the resolution; "4x" there is supersampling, not
  resolution), is shown one frame late, two on heavy frames, and falls back to the CPU renderer when the GPU cannot
  keep up. That is a GPU renderer at a quarter of a 4x frame's pixels still needing a frame of slack and a fallback.
- Both run on Android (LineageOS 21) with the vendor's or Gamma's own GPU driver; which Vulkan driver serves the G52 on
  the RG DS Plus is **UNVERIFIED** (Rockchip's RK3568 brief datasheet lists OpenGL ES 3.2 and Vulkan 1.1 for "G52-2EE"
  with Arm's driver: https://www.rock-chips.com/uploads/pdf/2022.8.26/191/RK3568%20Brief%20Datasheet.pdf, per search
  result).
- The changelogs show the cost of exactness in such a renderer: game-by-game fixes for Mario Kart DS, Pokemon White 2,
  GTA Chinatown Wars, Mario and Luigi, Crash of the Titans (texture sampling), Hotel Dusk (a 128x128 capture overran
  "DraStic's high resolution copy" of VRAM), and "No garbage or flicker in games that show their own screen captures".

**The published renderer closest to the claim: WatermelonDS** (GPL-3.0, `SapphireRhodonite/melonDS-android-lib`,
branch `DevelopSub`, pushed 2026-12-16). Read: the headers and the GLSL sources, not the 15,843-line
`GPU3D_Vulkan.cpp`.

- Files: `GPU3D_Vulkan.cpp` (693 KB), `GPU3D_Vulkan.h` (49 KB), `GPU3D_AcceleratedFrontend.*` (a scene builder shared
  with the GL renderer), `GPU3D_TexcacheVulkan.*`, `VulkanContext.*`, `VulkanDispatch.*` (no Vulkan SDK), plus
  SPIR-V headers: a raster `.vert`/`.frag`, Clear, Edge, EdgeMarkAlpha, EdgeFog, Fog, NoColor, Final shaders, about
  ten specialised raster variants, and `GPU3D_Vulkan_CaptureLineExportShader.comp`.
- Integer colour math in the fragment shader in the DS's own widths: `Color6A5` (6-bit RGB, 5-bit alpha), modulate
  `((texel + 1) * (src + 1) - 1) >> 6`, decal `(tex * a + src * (31 - a)) >> 5`, toon `toonValues[r >> 1]`, alpha
  test against `alphaRef`, and three outputs: colour, attributes, and the depth value as a colour attachment
  (`GPU3D_Vulkan_GraphicsRasterShader.frag:110-141`, `:286-384`, `:534-642`; `GraphicsClearShader.frag:29-32`).
- Depth: `gl_FragDepth` from a `noperspective` linear or a perspective-correct value, with the equal-test window
  folded in as a bias of 512 (W) or 1024 (Z) depth units when polygon bit 14 is set (`...RasterShader.vert:33-34`,
  `:48-51`).
- Variants selected per draw: fast opaque modulate, toon modes, full-alpha (no discard), colour-only, no fragment
  depth (`...RasterShader.frag:3-33`); pipelines by W mode x depth compare x depth write x fog write x blend
  (`GPU3D_Vulkan.h:689-703`); three render contexts in flight (`VulkanPipelinePolicy.h:35-45`); textures through
  7-descriptor pages of array textures (`VulkanPipelinePolicy.h:64-168`).
- **It does feed the CPU compositor.** `u32* GetLine(int line) override` (`GPU3D_Vulkan.h:73`) calls
  `FinishFramePreparation()` and serves lines from a cache (`GPU3D_Vulkan.cpp:1558-1603`), filled either by the capture
  line export compute shader, which reads each DS pixel's centre sample of the scaled colour texture and packs 6-bit
  colour / 5-bit alpha into a 256x192 buffer (`CaptureLineExportShader.comp:46-61`), or by a fallback readback
  (`CapturePathMode { CaptureLineExport = 1, FallbackReadback = 2 }`, per-context `VkFence`, `finalizeCaptureLineFrame(bool
  blocking)`, `GPU3D_Vulkan.h:239-246`, `:297-331`, `:492-535`). Commit "GPU2D_Soft: update 3D capture logic for
  structured Vulkan renderer" (2026-05-14).
- Also visible: a "coverage fix" that expands polygons by a fraction of a pixel (`GPU3D_AcceleratedFrontend.h:13-31`),
  and game-specific heuristics in the shader keyed on a texture's VRAM page (`...RasterShader.frag:209-275`).
  Its commit log is a list of the same class of fixes GammaOS published ("Fix text sampling and polygon edges in
  Vulkan", "Preserve scanline backdrop colors in Vulkan", "Fix 4 Mario Kart Geometry", "Fix 1 Etrian").
- Not determined (**UNVERIFIED**): whether WatermelonDS shows hi-res 3D through its CPU compositor or scales
  elsewhere, and how its `GetLine` lines relate to the "3D up to 8x" setting.

`SapphireRhodonite/SeedlessDS-Core` ("reconstructed from DraStic r2.6.0.4a", GPL-3.0-or-later, default branch
`mainSub`) has only software rasteriser sources (`src/gpu/gpu3d/raster/`: bands, compose_band, depth_effects, interp,
span, texture, workers) and no GPU renderer (tree listing, 285 entries).

### B3. Other GPU renderers, and how each DS feature is handled

| DS feature | Hardware (as melonDS's software renderer models it) | melonDS GL (upstream) | WatermelonDS Vulkan | DeSmuME GL | Where GPU renderers deviate |
|---|---|---|---|---|---|
| Per-pixel depth and polygon order | 24-bit depth per pixel; `z < dst` or equal within a window (+-0x200 Z, +-0xFF W); front-facing over opaque back-facing uses `<=`; polygons drawn in Y-sorted order | depth buffer `LESS`/`LEQUAL` | same, window folded into the depth | `gl_FragDepth` from `1/w` or a quantised `gl_FragCoord.z` (`OGLRender.cpp:446-449`) | equal window, front/back rule and interleaved translucent order are approximations |
| Polygon IDs | 6-bit ID and flags per pixel | second colour attachment (`attr.r = id/63`) | `oAttr` | `gl_FragData[ATTACHMENT_POLY_ID]` | exact up to 8-bit rounding |
| Translucent polygons never overwrite their own ID | per-pixel test | stencil `NOTEQUAL` on `0x40 \| id` | pipeline rule | stated as a rule DraStic-nano reproduces | order of intersecting translucent polygons follows submission |
| Edge marking | 4 DS-pixel neighbours, ID and depth compare, 12-bit direction table | full-screen pass, neighbours 1 **hi-res** pixel away, `a < b` depth test, alpha 0.5 with fog "not quite accurate" | edge-mark pass writes an attribute flag, then EdgeMarkAlpha / Edge / EdgeFog pipelines | GLSL 1.00 pass with `depth[0] >= depth[n]` and border cases (`OGLRender.cpp:505-575`) | at scale > 1 edges are 1 output pixel thin; the depth rule and screen borders differ |
| Fog with per-vertex depth | 32-entry density table indexed from the 24-bit depth with offset and shift | full-screen pass, density from `int(depth * 16777216)` in float | Fog and EdgeFog passes | fog pass with a 1D density texture (`OGLRender.cpp:595-611`) | float depth in a texture loses low bits; "fog only alpha" via blend state |
| Toon and highlight | `ToonTable[red5 >> 1]` (`GPU3D_Soft.cpp:481,544`) | UBO array lookup in float (`int(vcol.r * 31)`) | integer `r >> 1` | 1D texture (`OGLRender.cpp:378`) | rounding paths differ; equivalent for the levels checked (index 1, 2, 3, 10, 13, 16, 31) |
| Anti-aliasing by coverage | 10-bit edge coverage; edge flag in the attribute's low bits; translucent pixels blend with the pixel beneath an anti-aliased edge (a second layer, `GPU3D_Soft.cpp:1122-1144`, `:1171-1177`) | **none** | "coverage fix" expansion | MSAA renderbuffer if available (`OGLRender.cpp:198-202`) | hi-res replaces AA; at 1x edges alias; the two-layer blend under AA edges is not modelled |
| W-buffering, alpha test | depth = 1/w; alpha `<= ALPHA_REF` rejected (`GPU3D_Soft.cpp:837,1161`) | `gl_FragDepth` in W mode; discard thresholds `30.5/31`, `0.5/31` | `noperspective` depth, integer alpha test | `USE_NDS_DEPTH_CALCULATION` | float depth buffer precision; early depth test lost |
| 1-bit stencil "shadow volume" | shadow mask polygons set a stencil bit where they z-fail; shadow polygons draw only where the bit is set and the ID differs | stencil `INVERT`/`REPLACE` in three passes; "might break bit0 of polyID" | stated as reproduced "in the DS's own order" | not checked | mask against background vs against opaque, clear-plane ID |
| Lines | 1-pixel lines with their own fill rule | `GL_LINES`, width 1 | edge index buffers (`GraphicsEdgeIndexBuffer`) | `polyIsWireframe` flag kept out of edge marking | rasterisation rule |
| Clear plane and clear bitmap | a plane at the clear depth with the clear ID, or a 256x256 bitmap | drawn as geometry (`3DClear*.glsl`) | Clear pass from a clear buffer | not checked | the clear ID's effect on translucent polygons is a TODO |
| Texture wrap, mirror, clamp | sampler state on array textures | same, `texelFetch` | integer fetch, wrap in the shader | texture cache | clamp at texture borders |
| Rasterisation and interpolation | sub-pixel edge positions, 1/w interpolation | GPU fill rule, float interpolation | boundary flags per triangle, coverage fix | GPU | seams between polygons at hi-res, "fine texture detail" in minified textures (both patched by GammaOS in 1.4.3 and 1.5.1) |

**How the image gets back to a CPU compositor.** DeSmuME reads the 3D framebuffer back every frame: two
`GL_STREAM_READ` pixel buffer objects on desktop GL, and on OpenGL ES a synchronous `glReadPixels` on purpose. The
comment there (`desmume/src/OGLRender.cpp:1051-1063`, https://raw.githubusercontent.com/TASEmulators/desmume/master/desmume/src/OGLRender.cpp):
"many ARM-based mobile devices use integrated GPUs of varying degrees of memory latency and implementation quality.
... In fact, many ARM-based devices suffer devastating performance drops when trying to do asynchronous framebuffer
reads. Therefore, since most OpenGL ES users will be running an ARM-based iGPU, we will disable PBOs for OpenGL ES and
stick with a traditional synchronous glReadPixels() call instead." Its shaders are GLSL 1.00 (`gl_FragData`), toon
table, edge marking and fog are post-process shaders, and `glFinish()` appears before its buffer maps.

**Azahar** is a Nintendo 3DS core (https://docs.libretro.com/library/azahar/), not a DS emulator; it has no DS core.
OpenEmu's DeSmuME core uses DeSmuME's core-profile 3.2 renderer (`OGLRender_3_2.cpp` exists in the tree); the GLES
side of DeSmuME is `OGLRender.cpp` with the ES variant switch quoted above. No other open GPU DS renderer with a
Vulkan path was found besides WatermelonDS.

### B4. Mali-G52 2EE on RK3568

- Two shader cores, Bifrost, a tile-based deferred renderer; Rockchip names it "G52-2EE". Arm's driver: OpenGL ES
  3.2, Vulkan 1.1 (RK3568 brief datasheet, per search result; **UNVERIFIED** in the PDF itself).
- **Panfrost, as BananaOS builds it: OpenGL ES 3.1, no Vulkan.** Mesa's documentation lists Bifrost (v6) "G31, G51,
  G52, G76" with OpenGL ES 3.1 and no Vulkan entry, and "Mali-G52 OpenGL ES 3.1 submission"
  (https://docs.mesa3d.org/drivers/panfrost.html). The build has `-Dvulkan-drivers=` empty (A4). Everything melonDS's
  GL renderer needs exists in ES 3.1 (integer textures, sampler arrays, multiple render targets, uniform blocks,
  `gl_FragDepth`, per-attachment colour masks, stencil ops), except the shader version (`#version 140` desktop) and
  `glLineWidth` > 1.
- libmali: the Linux "gbm" variants of `libmali-bifrost-g52-g13p0` are reported to carry OpenGL ES 3.2 and no Vulkan
  entry points (Radxa forum, https://forum.radxa.com/t/30132: "the libmali-bifrost-g52-g13p0-x11-wayland-gbm.so file
  (or any other variants I found in different repos), does not actually contain the Vulkan API"; the same user reports
  Vulkan 1.1 in the Android image). **UNVERIFIED** beyond that post: Arm's own variant table was not reachable
  (rockchip-linux/libmali is gone from GitHub; developer.arm.com answered 403). The RG DS Plus does have a working
  Vulkan driver under Linux in EasyPSP's runtime (A4).
- Clocks: 200-800 MHz in six OPPs, 0.85 V up to 400 MHz, 1.0 V at 800 MHz (A4). At 200 MHz the GPU has a quarter of
  the 800 MHz clock; the low three OPPs share one voltage, so 400 MHz costs no more voltage than 200.
- Fill-rate class: **ESTIMATE**, no measurement found for this device beyond A2: a few hundred Mpx/s effective for
  shaded, blended passes with depth and MRT; the binding limit in BananaDS's own numbers is memory traffic, not
  shading (5 ms for 12 MB at 400 MHz).
- Readback of a 3 MB frame per vsync: 3.1 MB x 60 = 188 MB/s, trivial as bandwidth. The cost is the stall: a
  synchronous `glReadPixels` makes the CPU wait for every tile of the frame to be rendered and written. Arm's guidance
  (Mali GPU Best Practices Developer Guide 101897_0201_00_en, text extracted from
  https://armkeil.blob.core.windows.net/developer/Arm%20Developer%20Community/PDF/Arm%20Mali%20GPU%20Best%20Practices.pdf):
  do "Pipeline any glReadPixels() calls to read asynchronously into a pixel buffer object"; don't "Use operations
  which enforce the synchronous behavior of OpenGL ES: glFinish(), Synchronous glReadPixels(), glMapBufferRange()
  without GL_MAP_UNSYNCHRONIZED on buffer still referenced by a draw call"; also "Do not let the GPU go idle unless
  the target performance is reached" and "Pipeline any use of fences and query objects; don't wait on them too early".
  The price of the asynchronous form is one frame of latency. BananaDS's shader pass does what the guide says not to
  (`glFinish`), which is right for a frame about to be flipped and wrong for a 3D renderer.

---

## C. Feasibility assessment (all of this section is ESTIMATE unless a source is given)

### C1. Can the Mali-G52 2EE carry a 1024x768 DS 3D frame in 16.7 ms?

**Calibration from the only measurements on this device** (A2). The same simplest shader at two clocks gives a cost
model: 5 ms at 400 MHz and 6.3 ms at 300 MHz fit "1.1 ms fixed + 3.9 ms at 400 MHz", i.e. about 0.33 ms per MB of
traffic at 400 MHz (12 MB per pass). Heavier shaders at 600 MHz took 8-14 ms for the same traffic, so shading cost and
driver CPU time do not shrink with the clock. Panfrost does much of its submission work on CPU threads, which is what
the fixed part is.

**Work in a 4x frame with a melonDS-GL-like pipeline** (1024x768 = 0.79 Mpx):

- Traffic: colour, attribute and depth attachments written out 8.7 MB; the edge-marking and fog passes read them and
  rewrite colour, about 8 MB; the readback 3.1 MB (XRGB8888) or 1.6 MB (RGB565). About 20 MB a frame, 1.2 GB/s at
  60 fps. By the model above: about 7.7 ms at 400 MHz, about 4.4 ms at 800 MHz if it scales, about 14 ms at 200 MHz.
- Shading: overdraw of the heaviest scenes measured with Gengis is 2-5x (Mario Kart DS: 1.3-2.9 M opaque and up to
  1.2 M translucent span pixels, `docs/PERF.md:1417`; Pokemon White: 4.09 M span pixels, `:1481`). A few ms more on
  this GPU, with blending and with `discard` or fragment depth where the game uses them.
- Driver time: hundreds of draws with state changes (melonDS GL changes depth and stencil state per polygon that
  differs from the last), on the GPU thread.

| 3D scale | Pixels | Traffic (est.) | 200 MHz | 400 MHz | 800 MHz |
|---|---|---|---|---|---|
| 4x | 0.79 M | ~20 MB | ~14-18 ms: misses | ~8-12 ms: heaviest scenes miss | ~5-9 ms: fits, little spare |
| 3x | 0.44 M | ~11 MB | ~8-10 ms | ~4-6 ms | ~3-4 ms |
| 2x | 0.20 M | ~5 MB | ~4-5 ms | ~2.5-3.5 ms | ~2 ms |

So: at **200 MHz**, 60 fps at 4x is out of the question (the traffic alone is most of a refresh); at **400 MHz** it
holds for light and medium scenes, and the heaviest overrun the 7 ms window after which the 2D thread waits (the
picture stays on time only if the queue absorbs it); at **800 MHz** it fits inside that window with little spare,
which costs 1.0 V and the governor's `min_freq` floor (as the output shader already needs). The frequency would have
to be managed like BananaDS's CPU governor: a floor that keeps the frame, lowered when the scene is light. The
vendor Vulkan driver GammaOS uses is likely faster than Panfrost (**UNVERIFIED**, no benchmark taken), and even there
melonds-nano steps the resolution down for frames that would miss, and DraStic-nano's renderer, at a quarter of the
pixels, is shown a frame late and falls back to the CPU. That is consistent with this estimate: a 4x frame is at the
edge of this GPU.

Two limits from BananaDS's own experience apply on top:

- A 4x 3D frame leaves no room for an output shader: the shader pass alone costs 5-14 ms (A2). With GPU 3D the grid
  would have to come from the CPU writers (`kms.grid_cpu`) or not at all.
- Heat: at 4x the two 6 MB XRGB frames were already "a memory-bandwidth- and heat-bound scene"
  (`docs/PERF.md:1432-1433`). A GPU 3D frame adds about 20 MB of traffic per frame. At normal speed, one frame a
  refresh, that is 1.2 GB/s through the DDR controller besides the two A55 cores the GPU replaces (2.1 cores of
  Gengis at 4x, `docs/PERF.md:1512`). Whether the package ends up cooler is not known; the GPU at 800 MHz and 1.0 V
  under load probably draws a large fraction of what two A55 cores do. In fast-forward with `kms.ff_draw=4` the GPU
  would draw one frame in four, where the saving would be clear.

### C2. What the CPU side still pays

- Geometry, unchanged: the GX FIFO, transforms, clipping and polygon setup are 11.9% of the emulator's thread
  (`docs/PERF.md:48`). No GPU renderer removes this; melonDS computes vertices on the CPU for all its renderers.
- Scene building and upload: melonDS GL rebuilds a vertex and index buffer each frame and uploads it with
  `glBufferSubData` (`GPU3D_OpenGL.cpp:1456-1480`); a few hundred polygons are tens of kilobytes, well under 0.5 ms.
  Texture decoding when texture VRAM changes is CPU work that Gengis does today as well.
- Driver time on the GPU thread: **ESTIMATE** 1-4 ms per frame on Panfrost for several hundred draws, plus the
  submission and the readback. That replaces about 1.5-2 cores at 4x.
- Readback: with the frame copied into a mapped buffer, the 2D engine's quarter rows can point into it (the
  `QuarterRow` hook takes rows without a copy, `src/gengis_renderer.h:104-109`), with the X scroll applied where
  Gengis applies it today. A copy would be 3 MB, about 1 ms of a core.
- The CPU 2D compositor, unchanged: 16 composites of every 3D line at 4x (`docs/SETTINGS.md:90`), 61-71% of a core
  (`docs/PERF.md:1409-1411`). A GPU compositor would remove that too, but it means giving up the pixel-for-pixel 2D
  engine, which is a different decision.

### C3. Keeping the emulator's thread free of GPU waits

The timing that exists today: 3D frame N starts at VCount 215, 48 lines (3.0 ms) before frame N+1's line 0; frame
N+1's lines 0-191 show 3D frame N; the 2D thread is lazy (`render.2d_lazy`, on by default,
`frontend_kms.cpp:2146-2147`: at a frame's end the emulator waits only for the frame before's jobs) and is kicked
every 64 jobs (about 64 lines, 4 ms; `src/emu.cpp:1309-1311`). So the 2D thread asks for 3D frame N's rows about
7 ms after they were submitted (**ESTIMATE** from those constants, not measured). Three deadlines follow: with the
rows there by about 7 ms nothing waits; arriving later, the 2D thread waits (not the emulator) and the frame is
shown a refresh late unless the KMS queue's one refresh of slack absorbs it, which puts the limit for an on-time
picture at roughly 20 ms after submission; arriving after the next frame's end (13.7 ms later), the emulator's
thread waits at `SwapBuffers`, and that is the one case that slows the game itself.

A design that keeps every wait off the emulator's thread:

1. A GPU thread of its own with the only GL context for 3D (or its own Vulkan queue). The presenter keeps its context
   for the output shader; the emulator's thread never calls into GL.
2. At `Start3DRendering` (VCount 215) the GPU thread takes the finished polygon list (melonDS keeps it in
   `RenderPolygonRAM`; identical frames are already detected) and submits clear, geometry, fog, edge marking, then a
   copy of the colour attachment into one of three pixel buffer objects, then a fence.
3. Frame N is rendered and read back during frame N's own vblank and frame N+1's first lines, i.e. the GPU works
   while the emulator runs ahead, as the question puts it, with no extra latency: frame N is shown in frame N+1 as it
   is today.
4. The GPU thread waits on frame N's fence itself (the earliest moment the rows can exist) and publishes a generation
   number; the 2D thread's `WaitRows(line)` waits for that generation, which is what it does for Gengis's bins through
   `SetHiresRows` today. The 2D thread stalls, not the emulator; and only when the GPU is late.
5. The emulator's thread waits only where it must see the picture: savestates, reset, quit, the in-game menu's
   screenshot, and a frame that captures (below). `FinishRendering()` is the hook for it.
6. The asynchronous form of readback (map frame N-1's buffer while frame N renders) buys about one more frame of GPU
   time and costs one DS frame of input lag on the whole screen. BananaDS's low-latency and run-ahead work is spent
   on exactly that frame, so it is the wrong trade unless the GPU cannot finish inside the window; GammaOS takes it.
7. When the GPU is late for frame N, the cheaper answer is to show the previous 3D frame for one refresh under the
   current 2D layers (a 3D-only repeat, as `kms.autoskip` and `kms.ff_draw` already accept for whole frames), or the
   step-down in resolution GammaOS uses.

Fast-forward: with `kms.ff_draw=4` one drawn frame in four gives the GPU 67 ms per frame at any clock. But "a frame is
always drawn ... while the game has a display capture running or armed" (`docs/SETTINGS.md:172`), and in a game that
captures every frame at 140 emulated frames a second (Pokemon White, `docs/PERF.md:1519-1522`) the GPU would have
7 ms per frame, which at 4x is borderline even at 800 MHz.

### C4. What is lost in exactness

Against melonDS's software renderer, the table in B3: the equal-depth window, the front/back rule, edge marking at
output-pixel width with a simplified depth rule, no anti-aliasing and no second layer under anti-aliased edges, fog
from a float depth, shadow masks against the background, polygon seams and interpolation at hi-res. Against Gengis,
which is what BananaDS shows today, several of these would change again (Gengis follows DraStic: `docs/GENGIS.md:57-64`);
every "exactness" check in `docs/PERF.md` compares against Gengis's checksums, so all baselines would move.

**Games that capture the 3D layer** are the real cost. The DS captures native 256x192 pixels of the last rendered 3D
frame, at capture time, and a game can draw them back as a texture. With a GPU renderer the CPU has no native picture:

- Reading quarter 0 of the hi-res frame (how capture works with Gengis today, `docs/SETTINGS.md:90`) gives the pixel
  at the top-left corner of each DS pixel's cell, not what the DS rasteriser put at the pixel's centre. Lines and text
  one DS pixel wide can be lost or shifted in what the game captures and shows again.
- Sampling the DS pixel's centre from the hi-res frame (WatermelonDS's compute shader) is closer, but still the GPU's
  rasteriser and interpolation, not the DS's.
- Rendering the capture pass again at 1x on the GPU costs about a sixteenth of the 4x frame plus a 192 KB readback,
  per captured frame, and must be synchronous (the game reads the pixels in the same frame).
- Or the software renderer draws the captured lines alone, natively, as `render.cap_native` does today for the 2D
  side (`docs/SETTINGS.md:85`): exact, but it re-adds the CPU cost exactly in the games that need it (Zelda: Phantom
  Hourglass and Metroid Prime Hunters capture every frame).

The captured pixels would differ from both the DS and from today's Gengis picture. GammaOS's changelogs show the same
games needing fixes one by one after their GPU renderer (Hotel Dusk's small captures, Pokemon White 2's and Golden
Sun's capture effects, fast-forward "garbage or flicker in games that show their own screen captures").

Also unexact by construction: the 3D layer of a frame that was never drawn on the GPU (fast-forward, autoskip) has
to be produced when something reads it, and a savestate's picture is the last drawn frame.

### C5. Verdict and what would settle it

- GPU 3D on this device is real but not free: the competition's own behaviour (dynamic resolution at 4x, one frame
  late, CPU fallback, shaders off while supersampling) matches the estimate that a 4x frame is at the edge of the
  Mali-G52 2EE. 2x and 3x are safe; 4x needs 800 MHz and still misses on the heaviest scenes.
- The benefit is CPU: about two cores at 4x and most of the heat they make, given a GPU that stays under about
  600 MHz, which means 2x-3x rather than 4x for the heaviest games.
- BananaDS has less to build on than it might seem: a GLES 2 context and a dma-buf import, not a GLES 3 renderer. The
  GL renderer in its melonDS tree needs a GLES 3.1 port of its shaders and a readback path it never had; the
  WatermelonDS Vulkan renderer has that path but needs Vulkan, which BananaOS does not have without swapping the
  kernel module to Arm's for the session (as EasyPSP does).
- A measured answer is cheap to get before any port: on the device, under Panfrost at 200, 400 and 800 MHz, time a
  GLES 3.1 pass of clear + a few full-screen quads with depth and two colour attachments + a 3 MB readback, with and
  without a PBO and fence. That gives the fixed cost and the ms per MB for this pipeline in an afternoon, and replaces
  the model in C1.

---

## Sources

Local (all read-only, 2026-12-20):

- `E:\bananaos\.ref\bds-perf\bananads\CMakeLists.txt`, `src\emu.cpp`, `src\frontend_kms.cpp`, `src\shader.c`,
  `src\gengis_renderer.h`, `gpu2d\GPU_Banana.h`, `gpu2d\GPU_Banana.cpp`, `docs\PLAN.md`, `docs\CORE.md`,
  `docs\GENGIS.md`, `docs\SETTINGS.md`, `docs\PERF.md`, `README.md` (line numbers in the text).
- `E:\bananaos\.ref\melonDS-perf\src\`: `CMakeLists.txt`, `GPU3D.h`, `GPU3D.cpp`, `GPU3D_OpenGL.h/.cpp`,
  `GPU3D_Soft.cpp`, `GPU_Soft.cpp`, `GPU_OpenGL.cpp`, `GPU.cpp`, `OpenGL_shaders\*.glsl`.
- `E:\bananaos\buildroot\package\mesa3d-panfrost\` (`.mk`, `Config.in`), `buildroot\configs\banana_rgds_plus_defconfig`,
  `buildroot\board\rgds\linux-rocknix.config`, `linux-banana.fragment`, `dts\rk3568-anbernic-rg-ds-plus.dts`,
  `linux-patches\`; `E:\bananaos\system\rootfs\usr\bin\banana-perf`, `system\rootfs\etc\init.d\rcS`,
  `system\rootfs\usr\libexec\banana\run-easy`; `E:\bananaos\docs\EMULATORS.md`, `docs\ARCHITECTURE.md`,
  `docs\PERFORMANCE-0.5.0.md`.
- `E:\bananaos\.ref\gamma\melonDS-android\` (`.git\config`, `.git\FETCH_HEAD`, `.gitmodules`, `README.md`, tree of
  `master` and of `Feat_Compute_Shader`), `E:\bananaos\.ref\gamma\readme\*.md`,
  `E:\bananaos\.ref\gamma\drastic-android-mod\README.md` and `docs\NATIVE_BINARY_FINDINGS.md`, `urepos-1.json`,
  `urepos-2.json`.

Web (2026-12-20):

- https://gammaos.net ; https://wiki.gammaos.net/changelog ; https://wiki.gammaos.net/whats-new-1-5-0 ;
  https://wiki.gammaos.net/whats-new ; https://wiki.gammaos.net/melonds-nano ; https://wiki.gammaos.net/drastic-nano ;
  https://wiki.gammaos.net/drastic-nano-vs-drastic ; https://wiki.gammaos.net/rg-ds-plus ;
  https://wiki.gammaos.net/install-anbernic-rg-ds-plus ; https://github.com/TheGammaSqueeze/GammaOSNext/releases
- GitHub API and raw files: `users/TheGammaSqueeze/repos`, `users/SapphireRhodonite/repos`,
  `repos/TheGammaSqueeze/melonDS-android*` (branches, trees), `repos/SapphireRhodonite/WatermelonDS` (README,
  `.gitmodules`), `repos/SapphireRhodonite/melonDS-android-lib` (tree of `DevelopSub`, commits, `src/GPU3D_Vulkan.h`,
  `src/GPU3D_Vulkan.cpp` lines 1558-1603, `src/GPU3D_AcceleratedFrontend.h`, `src/VulkanPipelinePolicy.h`,
  `src/VulkanPerfStats.h`, `src/GPU3D_Vulkan_*.vert/.frag/.comp`), `repos/SapphireRhodonite/SeedlessDS-Core` (README,
  LICENSING, trees), `repos/libretro/melonDS` (`src/libretro/libretro.cpp`), `repos/TASEmulators/desmume`
  (`desmume/src/OGLRender.cpp`), `repos/melonDS-emu/melonDS` (file probes, issue titles), `torvalds/linux`
  (`arch/arm64/boot/dts/rockchip/rk3568.dtsi`).
- https://melonds.kuribo64.net/?p=19 ; https://docs.mesa3d.org/drivers/panfrost.html ;
  https://docs.libretro.com/library/azahar/ ; https://forum.radxa.com/t/30132 ;
  https://armkeil.blob.core.windows.net/developer/Arm%20Developer%20Community/PDF/Arm%20Mali%20GPU%20Best%20Practices.pdf ;
  https://www.rock-chips.com/uploads/pdf/2022.8.26/191/RK3568%20Brief%20Datasheet.pdf (search result only).

## Not verified

- Which GPU driver (vendor Vulkan or another) melonds-nano and DraStic-nano use on the RG DS Plus, and any technical
  detail on Patreon (pages need JavaScript).
- Whether WatermelonDS's CPU compositor shows hi-res 3D lines, and the behaviour inside its 15,843-line
  `GPU3D_Vulkan.cpp` beyond `GetLine`.
- The contents of melonDS issues #427, #971, #2047 (titles only).
- Arm's libmali variant table (GLES and Vulkan per variant); the libmali variant EasyPSP installs.
- The RK3568 brief datasheet (quoted through a search result).
- Which `shader.c` branch (libmali GBM display or Mesa surfaceless) runs on BananaLinux; the kernel's effective GPU
  OPP table on the device (the board files add none; no runtime check was made).
- Every number in section C: nothing GPU-side of a DS 3D frame was measured on the device.
