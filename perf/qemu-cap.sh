#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap.sh <binary> <tag> <frames> [<rom>=zeldaph] [--set k=v ...])
# A game from boot under qemu-user with the Banana 2D engine on its thread (render.2d_thread=on), at 4x with Gengis as
# on the handheld, writing after every frame a hash of main RAM (ram), of the video memory (vram: what a display capture
# wrote is in it) and the sound (audio): two runs of two builds, or of one build with a setting off and on, compare with
# cmp / diff. Output: /home/qianj/ffwork/perf/q/<tag>/
set -u
BIN=$1; TAG=$2; N=${3:-1200}; ROM=${4:-zeldaph}; shift 4 2>/dev/null || shift $#
R=/home/qianj/ffwork/rootfs
O=/home/qianj/ffwork/perf/q/$TAG; rm -rf "$O"; mkdir -p "$O/saves" "$O/states"
GAME=/mnt/e/bananaos/.ref/roms/regress/$ROM.nds
date +%T
qemu-aarch64 -L $R -cpu cortex-a55 "$BIN" --frontend headless --set save.dir=$O/saves --set state.dir=$O/states \
  --set resume.on_start=off --set resume.on_quit=off --set wifi.dns=off --set rtc.fixed=2026-12-19_20:00:00 --set core.arm9_mhz=133 --set headless.frames=$N \
  --set headless.audio_dump=$O/audio --set headless.ram_hash=$O/ram --set headless.vram_hash=$O/vram \
  --set render.2d=banana --set render.2d_thread=on --set render.scale=4 --set render.renderer=gengis \
  --set log.file=$O/log.txt "$@" "$GAME" > $O/stdout.txt 2>&1
echo EXIT=$?
date +%T
grep -E "headless\] [0-9]+ frames|state loaded|error|Error|Gengis Engine at|2D thread|cap" $O/log.txt | cut -c1-240 | tail -8
wc -l $O/ram $O/vram 2>&1 | head -3
