## Games that capture the display: the emulator's thread draws the native line, the 2D thread the screen's (2026-12-20, the capture round; RG DS Plus)

Zelda: Phantom Hourglass and Metroid Prime Hunters gained nothing from the fast-forward round (the table above). Both
set the display capture (DISPCAPCNT) in every frame: the DS copies each scanline of engine A's picture, as it is
scanned out, into VRAM, and the game draws from that copy. The copy is something the game reads, so it is emulation:
it has to be there, byte for byte, at the line's time. This section is about making it cheap.

**What was wrong.** The 2D engine (`render.2d_thread`) hands each line to the 2D thread and goes on. A line a capture
reads cannot be handed over: it is drawn on the emulator's thread, at the line's time, so that the capture finds it.
Until now it was drawn whole: `SetAInPlace` drained the 2D thread, made the engine write unit A's copies directly,
drew the 4x line (16 quarter composites, 4 KB written to the framebuffer at `render.scale=4`), captured its first
256 pixels and dropped the rest. The frontend helped none: a frame with a capture pending was always drawn and waited
for (`ff_draw_frame`'s `capture`, `wait_render()`), as before `kms.ff_render`. So in these two games every frame was a
0.8.0.4 frame. On the handheld (the release build 0.8.0.5, `prof.hz=1000`): 52% and 67% of the emulator's thread in
that drawing, 38.8 and 45.8 emulated frames a second at normal speed (the games at two thirds and three quarters of
their speed, a slow motion 0.8.0.4 had too), 38 and 45 in fast-forward.

**`render.cap_native` (default on).** The line a capture reads is drawn at the DS's resolution alone, on the
emulator's thread, by a second renderer of unit A (`Rend2D_A0`) that reads the GPU's memory as it is at the line: one
composite, no framebuffer written. Unit A's lines for the screen are the 2D thread's as in any other frame (it
composites them from the job's registers and 3D rows); nothing is drained or invalidated for a capture any more. The
sprite lines those captured lines composite are made the same way, by the second renderer. A frame that is not drawn
(`kms.ff_draw`, `kms.autoskip`) makes its captured lines alone: the changes of its memory go to the 2D thread in a job
at VBlank, and the frontend neither draws a frame for a capture nor waits for a drawn one (`Emu::cap_native()`).
A frame that captures has its 3D started at line 215 as a drawn frame has: with the lazy start it was asked for at
line 0, the render threads could not keep up with the emulator's thread through the frame, and that thread drew bins
itself while it waited (2-3 ms a frame in Phantom Hourglass).

**`render.gengis_ff_help` (default 0).** In fast-forward the emulator's thread waits for a Gengis bin it needs instead
of drawing one itself, as `render.gengis_help=1` has it do at other times. (`perf/queue16.sh`, `queue16b.sh`,
`queue17.sh`: every run of a game compared over the same emulated frames.) At normal speed the helping is worth 14-18%
in Phantom Hourglass's capture scenes — without it the emulator's thread is 541 ms/s busy instead of 930 and the game
runs at 45-52 emulated frames a second instead of 56 — but in fast-forward, where that thread goes from one frame to
the next with nothing to spare, it was busy a third more of its time for fewer frames with it:

| fast-forward 3x, two runs each (emulated frames a second) | with the helping (0.8.0.5) | waiting (`render.gengis_ff_help`) |
|---|---|---|
| Zelda: Phantom Hourglass, its capture scenes | 64.4, 53.2 | 69.9, 67.7 |
| Metroid Prime Hunters | 122.7, 121.1 | 135.0, 136.6 |
| Pokémon White (the owner's scene: that thread has no bin to wait for) | 143.8, 142.5 | 145.8, 142.1 |

So the frontend tells the emulator when it fast-forwards (`Emu::set_fast_forward`, between frames), and at normal
speed nothing changes. `render.gengis_wake=3` was measured too (every render thread at each frame's start): two passes
that agree on nothing (−11% and +2% at normal speed, +15% and +7% in fast-forward, in the spread of the default's own
two, 64.4 and 53.2); it stays 1.

**Exactness.** Under qemu-user (`perf/qemu-cap-all.sh`, `-more.sh`, `-pics.sh`; `render.2d_thread=on`, 4x, Gengis,
the clock fixed, from boot): Pokémon White against the reference hashes (audio and RAM); in both games, with it off
and on, the main RAM, the VRAM (every bank, the palette, OAM: `headless.vram_hash`), and the sound of 1,500 frames
are the same byte for byte, and so are the 10 pictures dumped along the run (`headless.dump_dir`); the release
binary's run against this build's; every frame drawn against three of four not drawn (`headless.undraw_every=4`); a
savestate saved and loaded back at frame 700. All of it once more on the final build, with `render.gengis_ff_help` and
the counter's change in. On the handheld, `render.cap_verify` (every captured line also drawn the old way, the native
line against quarter 0 of it): 196,608 lines checked in Phantom Hourglass, 131,072 again on the final build, 65,536 in
Hunters, 0 differ. The final build as the fast-forward round's was: the sound tap of 45 emulated seconds of fast-forward
in Pokémon White (5,898,240 bytes) and 34 3D checksum windows the 0.8.0.4 binary's; the six games' sound from boot the
baseline's byte for byte.

**Measured** (the handheld, from boot with no save, the title and the demo that follows it, the clock pinned at
1608 MHz, the shader `nds-color`; normal speed from at most 60 °C after the soak, fast-forward 3x from the first frame
from at most 50 °C; 15 s to settle and 25 s read; every line: every window's emulated frames a second):

| | 0.8.0.5 | this build |
|---|---|---|
| Zelda: Phantom Hourglass, normal speed | 58.7 47.9 38.8 38.8 38.9 38.9 39.1 39.1 33.2 32.3 30.8 29.2 | 58.7 59.9 60.0 59.9 59.6 55.1 48.7 54.5 53.7 (31 drawn a second) |
| Zelda: Phantom Hourglass, fast-forward 3x | 38 (35.0 … 29.5 window by window, the profiler on) | 91.5 77.7 51.9 56.8 43.8 |
| the same, held for 150 s | — | 93.0 78.6 52.8 56.9 44.2 44.1 50.6 51.1 65.5 83.4 48.2 53.9 43.4 40.0 55.1, then 175.6 182.8 … once the demo leaves its capture scenes |
| Metroid Prime Hunters, normal speed | 47.1 45.8 48.2 47.3 46.5 45.1 46.8 43.7 42.9 46.8 43.9 42.5 47.9 47.3 44.6 | 59.3 60.0 60.1 58.2 54.1 54.0 60.9 59.8 60.3 60.0 60.0 (36 drawn) |
| Metroid Prime Hunters, fast-forward 3x | 45 | 72.8 56.1 53.0 74.3 145.8 151.7 142.2 |

In the six games' table (30 s from boot, 10 s to settle): Phantom Hourglass 40 → 63, Hunters 44 → 102.

- Hunters is at its speed at normal speed (two windows at 54), where it was at three quarters. In fast-forward it runs
  at 146-152 where it captures and its 3D is light, 53-74 where both are heavy: 45 before.
- Phantom Hourglass is at 60 through its light scenes at normal speed, 49-55 in the heaviest one (38.8 before); in
  fast-forward 44-57 in that one (38 before), 78-93 around it, the speed asked for once the demo has no capture. Its
  capture scenes are heavy in 3D: every frame has a complete 4x raster for its captured lines' rows, drawn or not (36
  ms of Gengis a frame), and the emulator's thread, which needs each row at its line, waits for the render threads
  there: 819 ms/s busy in fast-forward (918-935 at normal speed, where it draws bins itself too). The threads in
  fast-forward: the emulator's 819 ms/s, Gengis 2085, the 2D thread 287 — 3.2 cores. Held for 150 s with the clock's
  floor at 1608 MHz and the cooling left to the kernel (started from 50 °C): the SoC came to 69.4 °C at the 54th second
  and the cooling states stayed on for the 43 s after it (state 2 for 25 of them, 3 for 15; 1416 MHz for 15 s), 70.6 °C
  at the most, the heaviest of those windows at 40-51 emulated frames a second; then the demo left its capture scenes
  and it cooled.
- The other four games of the table above capture nothing: unchanged (Mario Kart DS 129.8, New Super Mario Bros. 108.9,
  Castlevania 175.5, Professor Layton 179.0 in this build's run; 0.8.0.5's 129, 109, 176, 179).

**Open: Phantom Hourglass's picture alternates between sharp and blocky at 4x.** The owner's report on this build
("Zelda's picture is clear for a while and blurry for a while"). Found with `kms.frame_dump_seq` (`perf/seqcap.sh`,
`seqmetric.py`; a frame's "4x-ness" is its mean difference from itself reduced to 256x192 and repeated back 4x: 2-3 for
the demo's 3D drawn at 4x, 0.2 for a picture that is 4x4 blocks all over). In the demo's seagull scene: the frames the
panel gets are of two kinds in runs — the 3D drawn at 4x, and the whole picture in 4x4 blocks, the game showing the copy
it captured (256 pixels across the 1024 of the panel, as the DS shows it, where both look alike). 22-25 s in: 60 frames
in a row, all sharp. 26-46 s in, one frame every 8 refreshes: 19 of 60 blocky, in runs of 1-4 samples (0.3-1.3 s), the
rest sharp. Not settled: whether the game alternates the two frame by frame, so that `kms.autoskip`'s leaving out every
other frame of this scene (31 drawn of 57) lets one kind run for a while, or in slower phases of its own;
`render.cap_log` (a line a frame with engine A's DISPCNT, the 3D layer shown or not, the capture's state, the frame
drawn or not) is on the capture branch to tell, not run yet. 0.8.0.5 drew every frame of it at 38.8 a second. What would
make the picture one kind at 4x is the owner's decision, each way costing: every captured frame drawn (the heaviest
scene back toward 50), or the capture's hi-res original shown in the copy's place (a picture that is not what the game
wrote), or the 3D at 2x for this game.

**What is left, and why it was not done.** (1) The captured line still composites the 3D layer's row at the line's
time, so in these games the emulator's thread stays bound to the rasterizer's progress. It could be deferred: draw the
2D layers under the 3D at the line, composite the row when it arrives, write the capture before anything reads that
VRAM (the CPU, a DMA, the 2D engines as a background or a texture, the 3D as a texture, a savestate) — every reader
of VRAM would flush first, as DraStic renders up to the current line before a DMA that touches VRAM
(`.ref/notes/perf/gamma-drastic.md`). That takes the heaviest scene's 49-55 to 60 at normal speed; in fast-forward it
changes little, because (2) a captured frame needs its rows whether it is shown or not, so fast-forward in these games
is bounded by the 4x rasterization itself: 36 ms of Gengis a frame is 75-110 emulated frames a second by its arithmetic
on the cores there are, at a heat the SoC does not keep. (3) Drawing those frames's 3D at the DS's resolution alone for
the capture is not exact: the capture reads quarter 0 of the 4x picture, whose antialiased edges and edge marking are
made from the neighbouring subpixels, the kernels are generated NEON over whole units, and a 1x render is not that
quarter. (4) The 3D on the GPU, as GammaOS's DS emulators draw it: measured on this handheld
(`.ref/notes/perf/gamma.md`, `perf/gpubench.c`) — a DS pixel's work over 1024x768 costs the Mali-G52 7-13 ms a frame
at its highest clock, the bytes of a frame take 130 ms to come back to the CPU, the firmware's Mesa has no Vulkan —
not taken on.
