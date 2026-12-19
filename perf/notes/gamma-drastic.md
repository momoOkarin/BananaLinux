# DraStic (Linux r2.5.2.2): how emulation, 2D, 3D and presentation are organised

Architectural study of the closed-source emulator from the existing Ghidra decompile
`E:\bananaos\.ref\gamma\drastic\source_ref.cpp` (all `Lnnnnn` below are line numbers in that file).
Read-only, static; nothing was run or modified. Purpose: compare with BananaDS, whose emulation
thread renders per scanline and, in games that use display capture every frame, is coupled to the
3D rasterizer's progress.

Version evidence: `L4933` `"Starting DraStic (version %s)\n\n","r2.5.2.2"`.

---

## 0. Conventions and corrections to the brief

**Decompiler artefact 1 (important).** In many functions Ghidra prints
`nds_system + param_1 + X` where `param_1` is already the base pointer of the single global state
struct (`undefined1[62042112] nds_system;` `L941`). The real address is `param_1 + X + 0x4fc000`
(the symbol's own address is rendered as an addend). Cross-checked on three independent cases:

| decompiled expression | with +0x4fc000 | known meaning |
|---|---|---|
| `nds_system + param_1 + 0x31d8dc8` (`L16530`) | ctx(0x36d1ec0)+0x2e78+0x90 | engine A **DISPCNT** |
| `nds_system + param_1 + 0x31d5bf8` (`L16532`) | 0x36d1bc8+0x30 | DMA0 control register |
| `nds_system[param_1 + 0x30f39a4]` (`L16621`) | 0x35ef9a4 | ARM9 DISPSTAT (same field is read unshifted at `L16770` as `param_1 + 0x35ef9a4`) |

Consequences for the brief's findings:

* "config bit 17 of the word at nds_system+0x31d8dc8" is **not a config bit**: it is bit 17 of
  engine A's DISPCNT, i.e. display mode 2/3 (VRAM / main-memory framebuffer display). See Q2.
* The per-game bytes are at real offsets 0x3b2a9a0 (force undeferred 2D), 0x3b2a99d (VCOUNT hack),
  0x3b2a99f (swap stalls geometry), 0x3b2a9a4 (skip-frame flag).

**Decompiler artefact 2.** `polygon_sort_list_15121 + param_1 + X` and `polygon_sort_list_13776 + param_1 + X`
are plain offsets into the same struct (the labels are addresses inside `nds_system`). Several 3D functions
appear twice (a clone: `FUN_00158f0c` = `update_frame_3d_4x`, `FUN_0015286c` = `update_frame_3d_1x`,
`FUN_0015942c` = `video_3d_run_thread`), and `FUN_0011d59c` (`L16495`) is a byte-identical clone of
`event_hblank_start_function`.

**Decompiler artefact 3.** Arguments are sometimes dropped (`video_2d_queue_event(lVar10,...,uVar9,1);`
without the line argument; `update_frame_3d_1x()` without arguments). The semantics below were reconstructed
from the functions themselves.

**Map of the state (offsets inside `nds_system`):**

| Offset | Content |
|---|---|
| 0x14 | VCOUNT (u16); +0 frame counter |
| 0x1b070 | ARM9 I/O mirror (DISPCAPCNT at 0x1b0d4, MASTER_BRIGHT at 0x1b0d8) |
| 0x15070 / 0x15470 | OAM copy of engine A / B (what the renderer reads) |
| 0x15870 | OAM shadow (what the CPU reads back while "deferred" is active) |
| 0x16070 / 0x16470 | palette copy of engine A / B |
| 0x16870 | palette shadow |
| 0x35ef9a0 | ARM9 I/O (DISPSTAT etc. as seen by event code) |
| 0x36d1bc8 | DMA channels; 0x36d1ec0 = **video ctx** |
| ctx+0x2e78 / ctx+0x84298 | 2D engine A / B (engine size 0x81420) |
| ctx+0x356cf0 | geometry ctx (GX registers, command queue, polygon lists) |
| ctx+0x1056c0 | raster ctx R: two 256x192x32 framebuffers (R+0, R+0xc0000); pointer A (back) at R+0x249498, pointer B (front) at R+0x2494a0 |
| ctx+0x458820 | capture control block (0x57 bytes) |
| ctx+0x458894 | "last rendered line + 1" (both engines) |
| 0x3b2a978.. | frame pacing state |
| 0x855a8 | config base; `ctx[1]` points here, hence `*(ctx[1]+0x4a0)` = 0x85a48 |
| 0x859e8 / 0x859ec | `frameskip_type` / `frameskip_value` (`L132824-132825`) |
| 0x85a04 | `fast_forward` |
| 0x85a10 | `threaded_3d` |
| 0x85a34 | `frame_interval` |
| 0x85a38 | `batch_threads_3d_count` (hidden key, `L133640`) |
| 0x85a44 / 0x85a48 / 0x85a4c | `disable_edge_marking` / `hires_3d` / `bypass_3d` (hidden key, `L133644`) |
| 0x85a54 | `safe_frameskip` |
| 0x8a374 | runtime flags word, writer not found (bits 2..6, see Q3/Q5/Q6) |

---

## Q1. Event recording

### Where events come from

**(a) 2D registers — the ARM9 MMIO store handlers.** `store_io_register_arm9_8/16/32` (`L9864`, `L10322`, `L10803`).
The JIT calls them from `arm64_store_memory*_arm9` when the address has top byte 4 (`L150386`, `L150527`).
For offsets 0x000-0x055 and 0x06c-0x06f (engine A) and 0x1000-0x1055, 0x106c-0x106f (engine B):

```c
// L10035-10041 (8-bit, engine A)
          lVar10 = *(long *)(param_1 + 0xfba70) + 0x2e78;          // engine A
          if (*(ushort *)(*(long *)(param_1 + 0xfba68) + 0x14) < 0xc0) goto LAB_00114c14;   // VCOUNT < 192
        LAB_00114d3c:
          ...
          video_2d_process_event(lVar10,&local_18);                // VBlank: apply immediately
// L9990-9991  LAB_00114c14:
      video_2d_queue_event(lVar10,param_2 & 0xffffffff,uVar9,1);    // active period: queue (line arg dropped by Ghidra)
```

So: writes while VCOUNT < 192 become events; writes in VBlank (VCOUNT >= 192) are applied to the
engine state at once (the frame is already rendered by then, so they apply to the next frame).
The 16/32-bit variants do the same (`L10351-10369`, `L10456-10470`, `L10870-10880`, `L10885-10917`).
DISP3DCNT (0x60) is handled inline: `*(uint *)(*(long *)(param_1 + 0xfba78) + 0x9a88) = uVar5 & 0xffffcfff;` (`L10880-10882`).
DISPCAPCNT (0x64) is **not** an event: a 32-bit write falls through to two 16-bit writes that only hit
the I/O mirror (`L10870-10876` -> `L10901-10902` -> `L10371-10372` -> mirror store `L10309`). It is consumed once per frame by
`start_frame` (Q4).

A POWCNT1 write that toggles bit 7 (LCD swap in DraStic's mirror encoding) during the active period queues
event 0x305 to both engines (`L9914-9920`); `video_2d_process_event` case 0x305 reloads the screen pointer (`L77627-77644`).

**(b) Palette / OAM — "deferred" store handlers.** These live in the memory-map handler table that the JIT's slow
path (`extended_store*`, `L12808-13026`) and the DMA (`L18455-18456`) use. Two modes alternate each frame:

* `remap_palette_oam_deferred` (`L14987`), called by `start_frame`: installs `load_*_deferred_first*` and
  `store_*_deferred_first*` and unmaps the region from the JIT page table so CPU accesses go through the handlers.
  The first access after the switch copies the renderer's table into the shadow (`L7872`: `memcpy(__dest,(void *)(param_1 + 0x16070),0x800);`)
  and installs the plain `store_*_deferred*` handlers.
* A store records an event **only if the value differs from the shadow**:

```c
// L6945-6953  store_palette_deferred16(param_1 = mem, addr, value)
  uVar1 = param_2 & 0x7ff;
  if (*(short *)(param_1 + 0x16870 + (ulong)uVar1) != param_3) {
    lVar2 = *(long *)(param_1 + 0xfba70) + 0x84298;          // engine B palette (0x05000400+)
    if ((param_2 & 0x400) == 0) {
      lVar2 = *(long *)(param_1 + 0xfba70) + 0x2e78;          // engine A palette
    }
    video_2d_queue_event
              (lVar2,uVar1 + 0x100000,param_3,2,*(undefined2 *)(*(long *)(param_1 + 0xfba68) + 0x14));
    *(short *)(param_1 + 0x16870 + (ulong)uVar1) = param_3;
  }
```

OAM is identical with `0x200000 + (addr & 0x7ff)` (`L7005-7023`). Address ranges in an event:
`< 0x100000` = register offset, `0x100000..` = palette (`engine[3]`, `param_2 & 0x3ff`), `0x200000..` = OAM
(`engine[6]`, sets the OAM-dirty byte at engine+0xb6) (`L77603-77624`).

**(c) VRAM — no events.** VRAM writes take the JIT fast path (`L150611-150614`: `if ((uVar9 >> 0x3e & 1) == 0) { *(int *)(lVar1 + uVar7) = param_2; return; }`)
straight into the shared memory; the renderer reads the same bytes when it renders (Q8). Only VRAM *mapping*
changes (VRAMCNT) are deferred, via a page dirty mask (Q8).

### What is recorded, how it is stamped, how the list ends

```c
// L78102-78111  video_2d_queue_event(engine, address, value, size, line)
  uVar1 = *(uint *)(param_1 + 0x8141c);                 // count
  if (uVar1 == 0x8000) { puts("VIDEO EVENT BUFFER FULL"); }
  lVar2 = param_1 + (ulong)uVar1 * 0xc;                 // 12 bytes per event at engine+0x21418
  *(undefined1 *)(lVar2 + 0x21420) = param_5;           // +10: line
  *(undefined4 *)(lVar2 + 0x21418) = param_2;           // +0 : address
  *(undefined4 *)(lVar2 + 0x2141c) = param_3;           // +4 : value
  *(undefined1 *)(lVar2 + 0x21421) = param_4;           // +9 : size 1/2/4
  *(uint *)(param_1 + 0x8141c) = uVar1 + 1;
```

* Per event: address, value, access size, and a **scanline number** = the VCOUNT at the time of the write
  (`*(undefined2 *)(*(long *)(param_1 + 0xfba68) + 0x14)`). There is **no finer timing** (no dot count,
  no HBlank position). The only sub-line distinction is "VBlank or not" (immediate vs queued).
* Capacity: 0x8000 events per engine per frame; overflow only prints a message.
* End marker: the renderer writes a sentinel with line 0xff at index `count` before iterating:

```c
// L78139-78143, L78146-78150  video_2d_render_scanlines(engine, first, last, capture)
  uVar12 = *(uint *)(param_1 + 0x10283);                                    // read cursor
  uVar9 = *(uint *)((long)param_1 + 0x8141c);                               // count
  *(undefined1 *)((long)param_1 + (ulong)uVar9 * 0xc + 0x21420) = 0xff;     // sentinel line = 0xff
  ...
    if (param_1[7] != 0) {                                                   // screen pointer non-null
      render_scanline(param_1,param_1[7] + (ulong)(param_2 * *(int *)(param_1 + 8)),param_2,param_4);
    }
      while (uVar12 <= param_2) {                                            // apply events with line <= line just rendered
```

  Order per line: **render line N, then apply every event stamped N** (so a write in line N affects N+1..).
  Palette/OAM events are written into the renderer's copy; register events go through `video_2d_process_event` (`L77576`).
* Per-frame reset: `start_frame` zeroes the read cursor of both engines (`L34332-34333`: `param_1[0x10852] = 0; param_1[0x20ad6] = 0;`,
  i.e. engine+0x81418) and re-installs the deferred palette/OAM handlers. The count is not reset there; it is reduced by the
  number consumed at the end of each pass (`L78665-78666`). Ghidra's arithmetic for that tail is self-inconsistent
  (`(int)((long)puVar10 - (long)(param_1 + 0x4283) >> 2) * -0x55555555` evaluates to -2*consumed, which is nonsense),
  so the exact bookkeeping is not recoverable from the decompile; structurally it must be "count -= consumed, unprocessed
  events stay". Since every queued event is stamped with the current VCOUNT and the whole-frame pass ends at line 0xbf,
  nothing is left over at frame end in deferred mode.

---

## Q2. Deferred vs undeferred 2D

```c
// L16643-16658  event_hblank_start_function (clone at L16528-16543)
  if (*(ushort *)(param_1 + 0x14) < 0xc0) {
    lVar6 = param_1 + 0x36d1bc8;
    if (((*(uint *)(nds_system + param_1 + 0x31d8dc8) >> 0x11 & 1) == 0) &&      // DISPCNT_A bit 17 == 0
       (nds_system[param_1 + 0x362e9a0] == '\0')) {                              // and no forced hack
      iVar1 = *(int *)(nds_system + param_1 + 0x31d5bf8);
    }
    else {
      video_render_scanlines(param_1 + 0x36d1ec0);                              // render up to current line (arg lost)
      iVar1 = *(int *)(nds_system + param_1 + 0x31d5bf8);
    }
    if ((iVar1 < 0) && (nds_system[param_1 + 0x31d5bfc] == '\x02')) {            // HBlank DMA, enabled
      if (*(int *)(nds_system + param_1 + 0x31d5bf4) + 0xfa000000U < 0x800000) { // source in 0x06000000-0x067fffff
        video_render_scanlines(param_1 + 0x36d1ec0,*(undefined2 *)(param_1 + 0x14));
      }
      dma_transfer(lVar6,param_1 + 0x36d1bd8);
    }
```

Precise rules (VCOUNT < 192, at every HBlank-start event):

1. **Undeferred (per-line)** iff engine A's DISPCNT has bit 17 set, i.e. display mode = 2 (VRAM framebuffer) or 3
   (main-memory framebuffer), **or** the per-game byte 0x3b2a9a0 is set. Then `video_render_scanlines(ctx, <VCOUNT>)`
   renders lines (last+1 .. VCOUNT) for both engines on the emulation thread through the non-threaded path
   (`L34473-34476`; the threaded path needs `param_2 == 0xbf && last == 0`). The second argument is dropped by Ghidra
   in this call (the sibling decompile `drastic.cpp:5289` shows a literal 0, which would render only line 0 and cannot be
   intended); by the semantics of `video_2d_render_scanlines(engine, first, last, ..)` and by the explicit
   `VCOUNT` in the DMA-path call it must be the current VCOUNT. **Not verified against disassembly.**
2. **Deferred (default)**: nothing is rendered during the active period; the whole frame is rendered at the start of
   line 192 (`update_frame` -> `video_render_scanlines(ctx, 0xbf)`, `L34498`).
3. In both modes, before an **HBlank DMA (timing 2) whose source address is in VRAM** the lines up to VCOUNT are rendered
   first (`L16538-16541`, `L16653-16657`). This is the only place where rendering is forced out of the deferred schedule
   in normal games: it makes capture output and VRAM-display lines that the game copies out during the frame up to date.

`video_render_scanlines` (`L34405`): renders from `last+1` to its argument for engine A (`param_1 + 0x5cf`, with the capture
block as 4th argument) and engine B (`param_1 + 0x10853`, no capture). The special case `param_2 == 0xbf && last == 0`
(`L34421-34441`) signals the 2D-B thread, renders engine A on the caller, then waits on a condition variable:

```c
// L34424-34429, L34431-34438
      pthread_mutex_lock((pthread_mutex_t *)(param_1 + 0x8b114));
      *(undefined1 *)(param_1 + 0x8b12c) = 1;
      pthread_cond_signal((pthread_cond_t *)(param_1 + 0x8b120));
      pthread_mutex_unlock((pthread_mutex_t *)(param_1 + 0x8b114));
      video_2d_render_scanlines(param_1 + 0x5cf,*(undefined2 *)((long)param_1 + 0x458894),0xbf,param_1 + 0x8b104);
      ...
      while (cVar1 == '\0') {
        pthread_cond_wait((pthread_cond_t *)(param_1 + 0x8b126),__mutex);
```

**What "bit 17" is.** DISPCNT bits 16-17 of engine A. With display mode 2/3 the game supplies pixels itself (a linear
framebuffer in VRAM or main memory, typically fed by per-line HBlank DMA), so the 2D engine must fetch each line at
the time it is displayed; rendering the whole frame at line 192 would show the end-of-frame VRAM for every line. That
is why this mode forces per-line rendering. It is not a user option.

**Per-game hacks** (`apply_cycle_adjustment_hacks`, `L6109-6222`):

* `L6141-6146` `"Florist Shop: force undeferred 2D"` -> `nds_system[param_1 + 0x362e9a0] = 1;` — the only game in
  this list with the force byte. Likely reason (inference): the game changes VRAM/registers per line and shows a
  wrong picture when the whole frame is drawn from end-of-frame memory; the other differences of deferred mode
  (captures and HBlank-DMA results only existing after line 192, see Q1/Q4) could also be the trigger.
* `L6135-6139` `"Art Academy: Applying vcount 192 hack."` -> 0x3b2a99d. Effect (`L16680-16683`): at the HBlank of
  line 0xbf both CPUs' VCOUNT copies are set to 0xc0, i.e. the game sees VCOUNT 192 one line early, before
  `update_frame` renders the frame at the scanline-start event of line 192. Inference: the game waits for
  VCOUNT 192 and then changes state that must still be visible in the frame DraStic renders at that event.
* `L6148-6151`, `L6219-6220` "swap stalls geometry" (Imagine: Champion Rider, American Girl) -> 0x3b2a99f, see Q5.
* The other entries are cycle/DMA/geometry timing adjustments (`0x362e988` etc.), unrelated to rendering.

---

## Q3. Frame skip

**Decision** (`system_frame_sync`, `L5687`, called at line 0xd7 = 215 from `L16839`). State: target tick count
(0x3b2a980), skip flag (0x3b2a9a4, as `*(bool *)(param_1 + 0x3b2a9a4)` at `L5754`), counters.

```c
// L5707-5731 (abridged)
  uVar11 = *(uint *)(param_1 + 0x85a34);                    // frame_interval (ticks; 3 ticks per us)
  if (uVar11 == 0) { uVar8 = 50000; uVar11 = 50000; }        // 16.67 ms
  *(long *)(nds_system + param_1 + 0x362e980) = uVar8 + *(long *)(...);   // target += interval
  if (*(int *)(param_1 + 0x85a04) != 0) {                   // fast_forward
    if (*(int *)(param_1 + 0x8a378) == 0) { iVar9 = 1; iVar12 = 6; }   // force type 1, value 6
    *(long *)(nds_system + param_1 + 0x362e980) = local_10; // target = now: never sleep
  }
```

* `frameskip_type` 0: never skip (`L5793-5794`).
* `frameskip_type` 1 (fixed interval): counter increments per frame, `skip = (ctr != 0)`, wraps at `value+1`
  (`L5753-5757`) -> one rendered frame out of every `value` frames. Fast-forward uses this with value 6 (5 of 6 skipped).
* `frameskip_type` 2 (auto): skip only while "behind"; a consecutive-behind counter increments (`L5814-5815`), each
  behind frame sets `skip = 1` (`L5827`) until the counter reaches `value`, then one frame is rendered and the target time is
  re-anchored, dropping the backlog (`L5816-5824`). An on-time frame clears the counter (`L5832`). There is an extra
  limiter involving an int at 0x3b2fa04 (`L5801-5811`) whose meaning I could not determine.
* "Behind" = `target - now < 1` (`L5746`); more than 0x30d41 ticks (~4 frames) behind resyncs target := now (`L5788`).

The skip flag set at line 215 of frame N is consumed by `start_frame` of frame N+1 (line 263 -> 0):

```c
// L34300-34327 (abridged; cVar4 = byte 0x3b2a9a4 == skip flag, uVar3 = DISPCAPCNT)
  if (*(int *)(lVar13 + 0x85a54) == 0) {                 // safe_frameskip == 0
    uVar9 = *(uint *)(lVar13 + 0x8a374) & 4;
LAB_0013095c:
    if (cVar4 == '\0' && uVar9 == 0) {
LAB_00130a30:
      video_2d_reorder_obj(param_1 + 0x5cf);  video_2d_map_bg_direct_layers(param_1 + 0x5cf);
      *(undefined1 *)(param_1 + 0x5e6) = 0;  goto LAB_0013097c;
    }
  }
  else {                                                 // safe_frameskip != 0
    uVar9 = *(uint *)(lVar13 + 0x8a374) & 4;
    if (-1 < (int)uVar3) goto LAB_0013095c;               // capture not armed: as above
    if (uVar9 == 0) goto LAB_00130a30;                    // capture armed: ignore the skip flag
  }
  lVar10 = 0;  *(undefined1 *)(param_1 + 0x5e6) = 1;      // engine A: no screen this frame
LAB_0013097c:
  if ((cVar4 == '\0') && ((*(uint *)(lVar13 + 0x8a374) >> 2 & 1) == 0)) { ... engine B normal ... }
  else { lVar11 = 0; *(undefined1 *)(param_1 + 0x1086a) = 1; }
```

**How a skipped frame is produced.** The engine's screen pointer is set to null (`ctx[0x5d6] = lVar10`, `L34328`) and a
"no screen" byte is set (engine+0xb8 = ctx+0x2f30, `L34317`). The same is done by `video_2d_reload_screen_ptr`
(`L77565-77568`: `if (*(char *)(param_1 + 0x17) != '\0') { uVar3 = 0; } param_1[7] = uVar3;`).
In `video_2d_render_scanlines` a null pointer skips `render_scanline` for that line (`L78146`), but events are still
consumed, so register/palette/OAM state stays correct. Therefore in a skipped frame:

* 2D lines are not rendered at all, and **display captures are not executed** (the capture code lives inside
  `render_scanline_2d`, Q4). `safe_frameskip = 1` exists exactly for this: with it, an armed capture overrides the
  skip flag for engine A (`L34313-34314`), so capture games keep working at the price of not skipping.
* Nothing is presented: with both engines skipped `update_screen`/`update_screens` are not called (`L34560-34581`).
* **3D is also skipped**, with the skip flag of engine A passed as second argument (`L16840-16849`:
  `uVar2 = (undefined1)param_1[0x6da9be]; if ((*(uint *)((long)param_1 + 0x8a374) & 8) != 0) { uVar2 = 1; }`).
  In `update_frame_3d_1x` (`L98163-98172`, `L98368-98371`) a skipped frame is not rasterized unless the texture
  cache changed, and the previous image is copied into the target so the 2D layer keeps showing something:

```c
  if (param_2 == 0) {                                     // frame is to be rendered
    bVar8 = (bool)(bVar8 ^ 1);
    if (polygon_sort_list_15121[param_1 + 0xf717f] != '\0') { bVar8 = false; }
    if (!bVar8) goto LAB_0015292c;                        // -> rasterize
  }
  ...
  memcpy(__dest,*(void **)(polygon_sort_list_15121 + param_1 + 0xe5528),0x30000);
```

`frames_total/frames_rendered` (`L34531-34557`) are only the on-screen performance counter
(`"%05.1lf%% %05.1lf%% %.2lfm/%.2lfm"`, shown when `show_frame_counter` is on); they play no part in the decision.

Runtime flag word 0x8a374 (bits used: 2 = treat as skipped for 2D, 3 = force 3D skip and do not wait for 3D,
4 = discard geometry commands (`L114863`), 5 = do not present (`L34529`), 6 = no SPU update/audio sync): consistent
with a "run without producing output" mode, but the code that writes it is not in the decompile.

---

## Q4. Display capture

**Arming.** DISPCAPCNT is read from the I/O mirror once per frame, at the 263->0 boundary:

```c
// L34283, L34336-34343 (start_frame)
  uVar3 = *(uint *)(lVar10 + 0x1b0d4);                          // DISPCAPCNT
  ...
  if ((int)uVar3 < 0) {                                         // bit 31 set
    uVar12 = (ulong)(uVar3 >> 0x10) & 3;                        // VRAM write block
    *(undefined1 *)((long)param_1 + 0x458876) = 1;              // "capture active this frame"
    if (((int)param_1[uVar12 * 2 + 2] == 6) && (0x1ff < *(uint *)(param_1 + uVar12 * 2 + 3))) {
      param_1[0x8b109] = param_1[uVar12 + 0x414];               // capture+0x28 = host pointer of that VRAM bank
```

Decoded into the capture block (ctx+0x458820): +0x48 write offset (bits 18-19, `<< 0xe`), +0x4c width
(128/256/256/256 by size, bits 20-21), +0x4e write block, +0x4f VRAM block currently selected by DISPCNT for
display, +0x50 lines (128/64/128/192 — the decompile shows the constants as `(byte)0x40000000`/`(byte)0xc0000000`,
i.e. 0x40/0xc0 after a lost shift), +0x51 source (bit 24 + 1: 1 = 2D composite, 2 = 3D layer), +0x52 mode
(bits 25/29-30: 0, 3 or 4), +0x53 blend enable (bit 30) with +0x54/+0x55 = EVA/EVB clamped to 16
(`L34344-34375`). The exact hardware-bit naming of bits 24-30 could not be matched to the usual descriptions;
the functional behaviour is given below. Completion: `update_frame` clears bit 31 right after rendering the frame
(`L34504-34505`: `*(undefined1 *)(param_1 + 0x458876) = 0; *(uint *)(*param_1 + 0x1b0d4) &= 0x7fffffff;`).

**Execution.** The capture is not a separate pass; it is done line by line inside the same whole-frame render, after
each line has been composited:

```c
// L74936-74947 (render_scanline_2d)
    render_scanline_2d_composite(param_1,param_2,auStack_1bb0,&local_1bd8,local_1c70,puVar32,uStack_1bf0._4_4_,uVar12,uVar15,uVar29);
    if ((param_4 != 0) && (cVar10 = *(char *)(param_4 + 0x51), cVar10 != '\0')) {   // capture block present and source != 0
LAB_0013f6b0:
      if (uVar29 < *(byte *)(param_4 + 0x50)) {              // line < number of captured lines
        lVar13 = *(long *)(param_4 + 0x40);                  // source pointer prepared by render_scanline
        uVar12 = *(int *)(param_4 + 0x48) + *(ushort *)(param_4 + 0x4c) * uVar29;
        lVar25 = *(long *)(param_4 + 0x28) + (ulong)(ushort)uVar12 * 2;    // destination row in VRAM (15-bit)
```

then `render_scanline_capture_direct_asm` / `_blended` (2D source, `L74950-74954`), `..._direct_3d_asm` / `_blended_3d`
(3D source, `L75096-75102`), or nothing if the 3D line pointer is null. `render_scanline` (`L76004`) prepares the
source per line (`L76239-76269`): for mode 3 it is engine A's own composited line (`param_1[2] + line*0x200`,
only if the destination bank's mapping type is 6); otherwise the framebuffer that VRAM-display mode shows, which is
either the host address of an "HBlank DMA timing 4" source (`dma_transfer_display`, `L18116-18172`: returns
`src + line*0x200` without copying anything) or a white row. If the capture block is absent or inactive the function
skips straight to display (`L76239` `if (!bVar9) goto LAB_00140950;`).

Buffers read: the **planar 8-bit composite of the native line** (`param_2`: plane 0 = B, +0x100 = G, +0x200 = R,
see `L67317-67320` `(ushort)(*(byte *)(param_3 + 0x200 + lVar1) >> 1) << 10 | (ushort)(*(byte *)(param_3 + 0x100 + lVar1) >> 1) << 5 | *(byte *)(param_3 + lVar1) >> 1 | 0x8000`)
and the **native 32-bit 3D line** returned by `render_scanline_3d` (`L74049`).

Consequences:

* A capture never forces per-line rendering and never waits for the 3D unit: it reads whatever 3D front buffer the
  display path reads (Q5). The only capture-related forcing is the generic "VRAM-source HBlank DMA" rule of Q2.
* The captured image appears in VRAM at line 192, in one burst. A game that reads the destination before that (or
  expects bit 31 to clear earlier) sees the previous contents.
* With hi-res 3D enabled and a capture armed, `start_frame` allocates a 0x60000-byte buffer per VRAM write block and
  points capture+0x30 at it (`L34381-34390`: `memalign(0x10,0x60000)`), and `render_scanline` passes
  `hires_3d & 1` as 5th argument to `render_scanline_2d` (`L76198`, `L76274`). In that mode the capture branch writes
  three extra rows into that buffer (`L74960-74976`: `lVar18 = *(long *)(param_4 + 0x30) + (ulong)((uVar12 & 0xffff) * 3) * 2;`,
  rows at +0x200/+0x400 fed from the 2x2 sub-rows) and the VRAM row only through the 3D-source conversion
  (`L75096-75102`). The hi-res composite path itself (`L75110-75988`) contains no capture code but jumps into the
  shared capture block when a capture is active (`L75989`). **Undetermined:** I found no reader of capture+0x30, and
  whether a 2D-source capture reaches VRAM in hi-res mode could not be established.
* The non-hi-res 3D path reads either framebuffer A (not threaded) or B (threaded) (`L108595-108602`); with `hires_3d`
  set but bit 0 clear, the 4x frame is rendered and each line is 2x2-downsampled into a static buffer
  (`render_scanline_3d_downsample_4x`, `L108529`; `L108614-108657`), i.e. supersampling without a hi-res screen.

---

## Q5. 3D pipeline

**Emulation thread (commands).** GX FIFO writes are packed into a command queue (`queue_geometry_command`, `L114950`;
`queue_geometry_command_packed`, `L115089`) and processed in bursts of 0x400 bytes (`L114989-114991`) or at frame end.
`process_geometry` (`L114848`) -> `geometry_transform_vertexes` -> `geometry_flush_polygons`. GXSTAT is synthesised on read
(`geometry_load_gxstat`, `L114943-114945`): bit 27 "not busy" is the byte at geom+0x9ac8, which is only set when a frame
boundary swaps the lists. Geometry commands are discarded when runtime flag 0x8a374 bit 4 is set (`L114863-114874`).

**Frame boundary, line 192 (`update_frame`, `L34583-34590`) — this is where the polygon list is swapped:**

```c
// L115052-115067 (update_frame_geometry, ctx+0x356cf0)
  process_geometry(param_1);
  geometry_transform_vertexes(param_1);
  geometry_flush_polygons(param_1);
  if (*(char *)(param_1 + 0x9ac8) != '\0') {                 // engine idle
    uVar2 = *(byte *)(param_1 + 0x9ac0) ^ 1;                 // toggle polygon-list index
    *(char *)(param_1 + 0x9ac0) = (char)uVar2;
    ...
    *(undefined4 *)(lVar4 + 0x49ae0) = 0;                    // reset bin list counts
    *(undefined4 *)(lVar4 + 0x69af0) = 0;
    ...
    *(undefined1 *)(param_1 + 0x9ac8) = 0;
  }
```

It also latches the clear colour/alpha and, if a command was held back by the "swap stalls geometry" hack, re-queues it
and re-evaluates the ARM9 interrupt lines (`L115068-115083`). That hack (`L114963-114964`, `L114997-115004`): after a
SWAP_BUFFERS command the next command is parked and the geometry IRQ line is masked until this frame-boundary code, so a
game that busy-waits on the geometry engine is stalled until the next frame.

**Start of rasterization, line 215 (`L16838-16849`):**

```c
  else if (uVar13 == 0xd7) {
    system_frame_sync();
    uVar2 = (undefined1)param_1[0x6da9be];                   // engine A "no screen" byte = skip flag
    if ((*(uint *)((long)param_1 + 0x8a374) & 8) != 0) { uVar2 = 1; }
    if ((int)param_1[0x10b42] == 0) {                        // threaded_3d == 0
      update_frame_3d(param_1 + 0x6da3d8,uVar2);              // bin + rasterize on the emulation thread
    }
    else {
      video_3d_start_rendering();                            // only signal
    }
```

**Threads.** `initialize_video_3d` (`L108464-108525`) always creates three `video_3d_render_thread` workers (`L108498`) and one
`video_3d_run_thread` "3D thread" (`L108518`). The 3D thread waits for the start flag, runs `update_frame_3d_1x/4x`
by `hires_3d` (`L108367-108372`), then clears its busy byte and signals (`L108373-108376`); with `threaded_3d == 0` it
sleeps on a wake condvar instead (`L108356-108357`, `L108379-108382`). `video_3d_start_rendering` sets the start flag and
the skip argument and copies DISP3DCNT for the rasterizer (`L108422-108436`). `video_3d_finish_rendering` waits for
busy == 0 and then publishes the back buffer (`L108450-108457`):

```c
  while (cVar1 == '\x01') {
    pthread_cond_wait(...);                                   // 3D thread still busy
  }
  *(undefined8 *)(... + 0x2494a0) = *(undefined8 *)(... + 0x249498);   // front (B) := back (A)
```

**One 3D frame (`update_frame_3d_1x`, `L98115`; 4x twin `L108040`).**
1. `update_texture_cache()`; `bVar8` = "something must be redrawn" (texture change, or DISP3DCNT bit 14 and texture dirty bits, `L98143-98151`).
2. Choose target. Not threaded: the single buffer A (`L98162`). Threaded: the buffer that is not the front one (`L98174-98182`).
3. Skip logic (Q3). If skipped, `memcpy` the previous 192 KB and return (`L98368-98371`).
4. Latch DISP3DCNT/fog alpha/clear colour, `video_3d_bin_polygons_y_sort_1x` and `video_3d_bin_polygons_1x` (`L98307-98309`).
5. Hand-out to workers (`L98313-98348`): only if `batch_threads_3d_count` (0x85a38, hidden key, default 0) >= 2.
   For each worker: store slice count and edge-mark flag, lock its mutex, set start byte, `pthread_cond_signal`,
   unlock; then rasterize its own share (`video_3d_render_bins_1x(param_1 + 0x29d740)`); then for each worker lock the
   mutex, `pthread_cond_wait` until its done byte is set, clear it. Work split (`L97673-97691`): 12 bins of 16 lines,
   `bin = thread_index + slice_count * k`, `12 / slice_count` bins per thread.
   Worker loop (`video_3d_render_thread`, `L107745-107774`): lock, `while (start == 0) pthread_cond_wait`, clear start,
   unlock, `video_3d_render_bins_1x/4x(own)`, lock, done = 1, `pthread_cond_signal`, unlock.
6. Fog / edge-mark "gap" resolve passes on the calling thread (`L98350-98364`).

So the emulation thread rasterizes itself only when `threaded_3d == 0` (then it also does the binning and waits for the
batch workers); with `threaded_3d == 1` the binning and the "own share" are done by the 3D thread.

**Where the emulation thread waits for 3D:** exactly one place with `threaded_3d == 1` — `video_3d_finish_rendering`
at line 192, after the 2D render and the presentation (`L34584-34586`, skipped when runtime flag bit 3 is set). With
`threaded_3d == 0`, the whole of `update_frame_3d` at line 215, including the batch-worker waits.

**Which 3D frame the 2D lines composite.** `render_scanline_3d` (`L108582`) returns A when `threaded_3d == 0`, B when
threaded (`L108596-108602`). Timeline (L_k = polygon list flushed at line 192 of frame k, 2D_k = 2D render of frame k):

* not threaded: at line 215 of frame k `update_frame_3d` rasterizes L_k into A; at line 192 of frame k+1, 2D_{k+1}
  composites A = L_k.
* threaded: at line 215 of frame k the 3D thread rasterizes L_k into the back buffer; at line 192 of frame k+1, 2D_{k+1}
  is rendered **before** `video_3d_finish_rendering` publishes it, so 2D_{k+1} composites L_{k-1} and 2D_{k+2} is the
  first to show L_k. One frame more 3D latency than the non-threaded path.

No race with an unfinished frame in either mode: non-threaded renders synchronously; threaded renders into the back
buffer while 2D reads the front buffer, and the lists/textures are only swapped at line 192 after the wait. The 3D
thread does read textures and polygon lists while the emulation thread runs, so a game that rewrites texture VRAM between
lines 215 and 192 can be sampled mid-change (inherent in the design; not protected).

---

## Q6. Pacing

* `system_frame_sync` at line 215 (Q3). Units: `get_ticks_us() * 3` (`L5646`, `L5713`). `frame_interval` is
  `5000000 / speed_percent` (`L139006-139012`), i.e. 50000 at 100 %; menu presets 50 %, 150 %, 200 %, 250 %, 300 %,
  350 %, 400 % and "unlimited" (0 -> nominal 50000). When ahead of target it sleeps `delay_us(delta / 3)` (`L5748`);
  there is no separate fast-forward multiplier — fast-forward is `target = now` plus forced skip 5-of-6 (Q3), unless
  the unknown int at 0x8a378 is set.
* `audio_sync` (`L144977-144988`) is a busy-wait `delay_us(10)` until the audio ring buffer is at most 3/4 full
  (`(size * 3) >> 2 <= (write - read)`). It is called at line 192 only when `frame_interval == 0`, not fast-forward and
  runtime flag bit 6 clear (`L16803-16807`): with no frame interval the emulator is throttled by audio consumption.
* `screen_wait_for_vsync` is empty (`L146940-146944`).

---

## Q7. Presentation

* Two CPU screen buffers, one per LCD (256x192, or 512x384 in hi-res), `malloc`/`realloc`ated in
  `set_screen_hires_mode` (`L146498-146542`); `get_screen_ptr(idx)` returns `buffers[idx ^ screen_swap]` (`L146841-146854`).
  There is **no temporal double buffer**: the 2D render writes directly into the buffer that is uploaded.
* At line 192 `update_screen` (`L146441-146483`) does `SDL_LockTexture` + one `memcpy` of the whole screen +
  `SDL_UnlockTexture`, then `update_screens` (`L146721-146763`) does `SDL_RenderCopy` x2 and `SDL_RenderPresent`.
  All of this runs synchronously on the emulation thread inside `update_frame` (`L34560-34581`).
* There is no `waitScreen`/`signalScreen` in this build (those are 4-byte JNI stubs in the Android r2.6 library,
  `NATIVE_BINARY_FINDINGS.md`); the only way the emulation thread can block on presentation is the SDL driver inside
  `SDL_LockTexture`/`SDL_RenderPresent` (vsync/compositor). Engine B is rendered on the 2D-B thread but is waited for
  before presentation (`L34430-34438`).
* Skipped frames do not touch the textures (Q3).

---

## Q8. Memory sharing

* Main RAM, VRAM, palette, OAM live in `shm_open`-backed files mapped twice: a 64 MB low mirror for the JIT's flat address
  space and a 4 MB "high" view (`L15714-15779`), plus a 0xa8000-byte VRAM/palette/OAM file and an 8 MB "LCDC VRAM" window
  (`L15818-15860`). VRAM banks: A-D 128 KB each, E/F 64 KB, G 32 KB, H/I 16 KB (`L15851-15860`).
* **VRAM is shared without copies.** The CPU writes through the JIT fast path; the renderer reads the same bytes via
  per-bank host pointers (`ctx[0x414..0x41c]`, `L34621-34629`; `video_2d_map_bg_direct_layers`). What `remap_address_region_vram`
  (`L8233-8266`) does is `munmap`/`mmap` (or `remap_file_pages`) of 16 KB pages of the LCDC window when a VRAMCNT
  write changes a bank's mapping (`map_vram_page_region_arm9`, `L33438-33466`, which also clears the JIT page-table entry).
* The **dirty mask** `ctx + 0x444` (bit per group of 32 pages) with per-group 32-bit masks at `ctx + 0x21e0` marks pages
  whose mapping changed since the last render; `video_render_scanlines` applies the pending remaps before rendering
  (`L34419-34470`). In deferred mode a VRAMCNT write at line 100 therefore affects the whole frame rendered at line 192;
  in undeferred mode it takes effect at the next HBlank.
* **Palette/OAM are copied, with per-write events** (Q1). The CPU sees its own shadow during the active period; in VBlank
  `remap_palette_oam_direct` (`L15072-15138`, called at `L34527`) points the CPU straight at the renderer's copies.

So, for a frame rendered at line 192: register, palette and OAM changes are scanline-timed through the event list (each
line is drawn with the state as of its own start); **VRAM content and VRAM mapping are not timed at all** — every line is
drawn from the memory as it is at line 192. HBlank DMAs into VRAM are executed at their HBlank, but the image only
reflects them at the frame-end render. The same holds for 3D textures (snapshot by the texture cache when rasterization
starts).

---

## Q9. Cost structure of one 2D line

`render_scanline(engine, screen_row_ptr, line, capture)` (`L76004`):

1. `bypass_3d` set and engine A: convert the 3D line straight to the screen (`L76090-76195`) and return.
2. If `line == 0xbf`: run the "timing 4" display DMA bookkeeping (`L76205-76230`); advance the affine reference
   coordinates; set up the capture source if a capture is active (`L76239-76269`).
3. Dispatch on DISPCNT display mode (`L76271-76361`): 0 -> white (`memset 0xff`), 1 -> `render_scanline_2d`,
   2 -> `render_scanline_expand_6bit_split_asm` (15-bit VRAM row to planar) then `render_scanline_2d` for effects,
   3 -> memset with the main-memory row (or white).
4. Master brightness (mode 1 brighten / 2 darken, `engine + 0xa6`) and colour conversion to 16- or 32-bit screen rows
   (`render_scanline_color_convert_{direct,shade}_{16,32}_{1x,2x}`, `L76362-76840`).

`render_scanline_2d(engine, planar_out, line, capture, hires)` (`L73908`):

* If BG0 is enabled and is the 3D layer (or the capture needs 3D): fetch the 3D line (`L74043-74052`).
* `render_scanline_bg` (`L58877`): per-layer descriptors at engine+0xc0+i*0xb0, each with a **function pointer**
  (`render_scanline_tiled_ext`, `render_scanline_affine_normal_ext`, `render_scanline_affine_extended_ext`,
  `render_scanline_bitmap_8bpp`, `_16bpp`, `_null`, installed by `video_2d_update_bg_mode` `L77253-77322`), producing a
  256-entry 16-bit line (palette index + attributes) plus 32-byte per-pixel enable masks; mosaic is applied as mask
  dilation (`L58939-59005`). `render_scanline_obj_c` does the same for sprites (`L74053-74057`), preceded by an OAM
  reorder when OAM changed (`L74026-74029`).
* `render_scanline_generate_window_masks` (`L74071`), then `render_scanline_apply_windows`,
  `render_scanline_disable_blank_layers_asm`, `render_scanline_set_3d_visibility` and
  `render_scanline_2d_composite(..., 3d_line, ...)` (`L74105-74112`, `L74936-74940`) into three 8-bit planes.
* Capture (Q4).
* Hi-res output: when `hires` is set and the line uses the 3D layer, the composite runs four times (2x2 sub-rows, the
  3D line being two 0x800-byte hi-res rows) into four planar rows (`L75110-75988`), which step 4 above converts into
  two screen rows. No "extfx" code exists in this build; `interframe_blend` is only a config field here.

Per line the emulation thread does: 4 BG + sprites + windows + one composite (+ capture conversion, ~1 us-scale) —
all on native 256-pixel rows; the whole 192-line frame for engine A is one synchronous block at line 192.

---

## DraStic's design in one page

**Threads (Linux build).**

| Thread | Created at | Work |
|---|---|---|
| emulation | main (`L4954`) | ARM9 + ARM7, events, I/O, DMA; at line 192: render 2D engine A (0..191, incl. capture), present, wait 3D, swap polygon lists; at line 215: pace + skip decision, start/perform 3D |
| 2D-B (`video_render_thread`) | `L34644` | woken at line 192: `video_2d_render_scanlines(engineB,0,0xbf,0)` (`L33516`), signals done |
| 3D (`video_3d_run_thread`) | `L108518` | woken at line 215 when `threaded_3d`: texture cache, bin polygons, rasterize its share, wait workers |
| 3D workers x3 (`video_3d_render_thread`) | `L108498` | rasterize 16-line bins; only used when `batch_threads_3d_count >= 2` (hidden key) |

**Frame timeline (emulation-thread scanlines; one thread runs both CPUs and all events).**

```
line 263->0  start_frame: palette/OAM -> deferred mode; latch DISPCAPCNT; skip decision -> screen pointers;
             reset 2D event cursors; VBlank-end DMAs; frame++
lines 0..191 emulation. MMIO/palette/OAM writes -> events stamped with VCOUNT.
             HBlank start: if DISPCNT_A bit 17 or Florist Shop -> render both engines up to VCOUNT (emulation thread);
             HBlank DMAs (timing 2) with VRAM source: render up to VCOUNT first, then DMA
line 192      update_frame:
               a. apply pending VRAM page remaps
               b. render engine A lines 0..191 (+capture) while 2D-B renders engine B; wait 2D-B
               c. capture done: clear DISPCAPCNT bit 31; palette/OAM -> direct mode
               d. stats; SDL_LockTexture+memcpy+UnlockTexture, RenderCopy x2, RenderPresent   (emulation thread)
               e. threaded_3d: wait for the 3D thread to be idle; front := back
               f. update_frame_geometry: process/flush polygon list, swap lists, raise geometry IRQ
               g. input, autosave, SPU; audio_sync busy-wait if frame_interval == 0; VBlank DMAs
lines 192..214 emulation (VBlank IRQ etc.); 3D thread rasterizes in the background
line 215      system_frame_sync (sleep until target / frameskip decision); then
               threaded_3d ? signal 3D thread : bin + rasterize 3D here (with workers)
lines 215..262 emulation; 3D thread + workers rasterize
```

**Synchronisation points where the emulation thread blocks.**

1. line 192: wait for the 2D-B thread (`L34430-34438`).
2. line 192: SDL texture lock and present (driver-dependent).
3. line 192: `video_3d_finish_rendering` (threaded 3D only, `L108450-108455`).
4. line 192: `audio_sync` busy-wait (frame_interval == 0 only).
5. line 215: `delay_us` in `system_frame_sync`.
6. line 215 (not threaded): binning, own rasterization and worker waits of `update_frame_3d`.
7. undeferred mode only: per-line rendering cost on the emulation thread at every HBlank.

There is no producer/consumer handshake for frames beyond these; the screen buffers are single-buffered per LCD.

**Where the design is not scanline-exact.**

* 2D is drawn in one burst at line 192 (default). Registers, palette and OAM are scanline-timed through events;
  VRAM content and VRAM bank mapping are end-of-frame for every line; HBlank DMAs into VRAM are late by up to a frame.
* Events have line granularity and are applied after their line; nothing distinguishes "during drawing" from "during HBlank".
* Display capture: result lands in VRAM at line 192; bit 31 clears at line 192; the capture is lost on a skipped
  frame unless `safe_frameskip`; no per-line availability.
* HBlank DMA timing 4 is not executed; the display path reads the DMA source directly.
* 3D: geometry is processed in bursts and rasterized asynchronously; the composited 3D image is the previous frame's
  list (one frame older still with `threaded_3d`); skipped frames drop their 3D; textures are sampled from live memory
  during rasterization. GXSTAT busy/IRQ is emulated at frame granularity ("swap stalls geometry" hack for two games).
* Frame pacing and the frameskip decision happen at line 215 with host sleeps.
* Per-game: Art Academy sees VCOUNT 192 one line early; Florist Shop forces per-line rendering.

---

## What this means for a per-scanline-exact emulator (BananaDS)

1. DraStic's capture games cost the same as any other game: the capture is a by-product of the end-of-frame batch render,
   done where the line is already composited, and never involves a wait for the 3D rasterizer. The price is that the
   game can only observe captured VRAM after line 192, and that frameskip has to be disabled for capture frames to stay
   correct (`safe_frameskip`).
2. The only emulation-thread -> renderer coupling DraStic needs is a scanline-stamped write list (registers, palette, OAM)
   plus shared VRAM. Everything pixel-related happens off the emulation thread's critical path except one batch at line 192
   (engine A, presentation) and one optional wait for 3D.
3. For BananaDS the cheap direction is the mirror image: keep taking the per-line state snapshot (cheap) but move the
   pixel work for captured rows out of the emulation thread, and only do it synchronously when the game can actually
   observe the result before line 192. DraStic's "VRAM-source HBlank DMA forces a render up to the current line" is
   exactly such an observable-read trigger; the general form would be "lazily produce captured rows up to line N when
   the CPU or a DMA reads the capture destination, otherwise at frame end". This keeps byte-exact output for games that
   consume the capture mid-frame and gives DraStic's cost profile to games that do not.
4. The 3D layer used for capture need not come from the current frame's rasterizer progress. DraStic composites the
   last *finished* 3D image (front buffer). Hardware cannot display a 3D image before it has been rendered either, so a
   "capture reads the last swapped 3D frame, never waits" rule is a candidate for removing BananaDS's per-line
   `GetLine` wait — but it changes which frame is captured relative to BananaDS's current per-line-coupled output, so it
   must be validated against hardware captures before adopting it. (Inference from the design, not verified.)
5. DraStic's inexactness list above is the price it pays; any of those items that BananaDS keeps exact (VRAM timing,
   per-line capture availability, current-frame 3D) is a real fidelity advantage, and the data here suggests the cost
   of keeping them lies almost entirely in *where the pixel work runs*, not in the snapshotting.

---

## Not determined

* The second argument of the per-HBlank `video_render_scanlines` call (reconstructed as VCOUNT; `drastic.cpp:5289` shows 0).
* The event-count arithmetic at the end of `video_2d_render_scanlines` (`L78665-78666`); the count is not reset in `start_frame`.
* The writer and full meaning of runtime flags at 0x8a374 (bits 2-6) and of the int at 0x8a378; the int at 0x3b2fa04
  used by the type-2 frameskip limiter; the exact meaning of the "mapping type == 6" checks around capture.
* The DISPCAPCNT bit names for bits 24-30 as DraStic decodes them (behaviour described functionally in Q4).
* Hi-res capture data flow: the consumer of the per-block 0x60000 buffer, and whether a 2D-source capture is written to
  VRAM when `hires_3d` is on.
* Why Art Academy and Florist Shop need their hacks (guesses only).
* Internals of the hand-written helpers (`render_scanline_2d_composite`, window/mosaic asm, `render_scanline_tiled_ext`
  etc.) and of `geometry_flush_polygons` beyond their role.
* `interframe_blend`'s consumer; any "extfx" path (absent from this build; Android only).
* Nothing was verified dynamically; the Android r2.6.0.4a disassembly in `drastic-android-mod/native` is a different
  version with different offsets and was only used through the existing findings document (which agrees on the thread
  model: 1 emulation thread, 3 rasterizer workers, 1 dispatcher, `threaded_3d` at config base+0x468).
