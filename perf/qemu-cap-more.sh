#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap-more.sh)
# The capture games under qemu (qemu-cap.sh: the 2D thread, 4x, Gengis, 1500 frames from boot), on the build push/$1:
#  1. the release binary (push/$2) against the build with render.cap_native on: RAM and sound (the release has no VRAM hash)
#  2. the build with headless.undraw_every=4 (three frames in four not drawn: the capture's lines alone) against it with
#     every frame drawn: RAM, VRAM, sound
#  3. the build with headless.reload_at=700 (the state saved and loaded back while the capture runs) against a run with
#     the same reload and the setting off, and against the release binary's: RAM and sound after the reload are the
#     same bytes only if the savestate path carries nothing of the second renderer (it has no state of its own: so
#     they must equal the run without a reload)
#  4. Pokémon White from the owner's resume state with the 2D thread, 4x and Gengis: the release binary against the build
#   env FRAMES=1500
set -u
P=/mnt/e/bananaos/.ref/perf
B=$P/push/$1; REL=$P/push/${2:-fps3}; N=${FRAMES:-1500}
Q=/home/qianj/ffwork/perf/q
same() {  # same <file> <tag a> <tag b> <what>
    if cmp -s $Q/$2/$1 $Q/$3/$1; then echo "   $4: $1 IDENTICAL ($(stat -c %s $Q/$2/$1) bytes)"; else echo "   $4: $1 DIFFER: $(cmp $Q/$2/$1 $Q/$3/$1 2>&1 | head -1 | sed 's/.*q\///')"; fi
}
for rom in zeldaph mphunters; do
    echo "=== $rom"
    bash $P/qemu-cap.sh "$REL" "m-$rom-rel" $N $rom
    bash $P/qemu-cap.sh "$B" "m-$rom-undraw" $N $rom --set render.cap_native=on --set headless.undraw_every=4
    bash $P/qemu-cap.sh "$B" "m-$rom-reload-on" $N $rom --set render.cap_native=on --set headless.reload_at=700
    bash $P/qemu-cap.sh "$B" "m-$rom-reload-off" $N $rom --set render.cap_native=off --set headless.reload_at=700
    grep -h "2D thread:" $Q/m-$rom-undraw/log.txt | cut -c1-260
    echo "  1. the release binary against the build with it on"
    same ram "m-$rom-rel" "cap-$rom-on" "release against on"; same audio "m-$rom-rel" "cap-$rom-on" "release against on"
    echo "  2. three frames in four not drawn (the capture's lines alone) against every frame drawn"
    same ram "m-$rom-undraw" "cap-$rom-on" "undrawn against drawn"; same vram "m-$rom-undraw" "cap-$rom-on" "undrawn against drawn"; same audio "m-$rom-undraw" "cap-$rom-on" "undrawn against drawn"
    echo "  3. a savestate loaded at frame 700, the setting on against off"
    same ram "m-$rom-reload-on" "m-$rom-reload-off" "reload, on against off"; same vram "m-$rom-reload-on" "m-$rom-reload-off" "reload, on against off"; same audio "m-$rom-reload-on" "m-$rom-reload-off" "reload, on against off"
    echo "     and the reload against no reload (the first 700 lines must be the same; the rest say whether a reload changes the game's timeline at all)"
    head -700 $Q/m-$rom-reload-on/ram > /tmp/ram-a.txt; head -700 $Q/cap-$rom-on/ram > /tmp/ram-b.txt; cmp -s /tmp/ram-a.txt /tmp/ram-b.txt && echo "     ram up to the reload: IDENTICAL" || echo "     ram up to the reload: DIFFER"
    cmp -s $Q/m-$rom-reload-on/vram $Q/cap-$rom-on/vram && echo "     vram whole run with reload against without: IDENTICAL" || echo "     vram whole run with reload against without: differs from line $(cmp $Q/m-$rom-reload-on/vram $Q/cap-$rom-on/vram | head -1 | sed 's/.*line //')"
done
echo "=== white (the owner's resume state)"
W=/home/qianj/ffwork/perf/q
runwhite() {  # runwhite <binary> <tag>
    rm -rf $W/$2; mkdir -p $W/$2/saves $W/$2/states
    cp /mnt/e/bananaos/.ref/roms/states/white.resume.mst $W/$2/states/; cp /mnt/e/bananaos/.ref/roms/saves/white.sav $W/$2/saves/
    qemu-aarch64 -L /home/qianj/ffwork/rootfs -cpu cortex-a55 "$1" --frontend headless --set save.dir=$W/$2/saves --set state.dir=$W/$2/states \
      --set resume.on_start=on --set resume.on_quit=off --set wifi.dns=off --set rtc.fixed=2026-12-19_20:00:00 --set core.arm9_mhz=133 --set headless.frames=$N \
      --set headless.audio_dump=$W/$2/audio --set headless.ram_hash=$W/$2/ram --set headless.vram_hash=$W/$2/vram \
      --set render.2d=banana --set render.2d_thread=on --set render.scale=4 --set render.renderer=gengis --set log.file=$W/$2/log.txt \
      /mnt/e/bananaos/.ref/roms/nds/white.nds > $W/$2/stdout.txt 2>&1
    grep -h "headless\] [0-9]* frames in" $W/$2/log.txt | cut -c1-120
}
runwhite "$REL" m-white-rel; runwhite "$B" m-white-on
same ram m-white-rel m-white-on "white: release against on"; same audio m-white-rel m-white-on "white: release against on"
echo CAP_MORE_DONE
