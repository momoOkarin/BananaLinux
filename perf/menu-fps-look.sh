#!/bin/bash
# (run inside WSL) perf/menu-fps-look.sh : the counter's host test over a white and a black picture too (its dumps:
# host-shots/fps*-<width>.bmp), the pictures as PNG beside them — to look at the words over snow and over night
set -e
P=/mnt/e/bananaos/.ref/perf
cd /mnt/e/bananaos/.ref/bds-perf/bananads
mkdir -p /home/qianj/ffwork/perf/host $P/host-shots/look
F=/mnt/e/bananaos/.ref/BananaLinux-zjz/ui/assets/rnds/fonts/PixelifySans-Medium.ttf
gcc -std=gnu11 -O1 -w -Isrc tests/menu_fps_test.c src/menu.c src/lang.c -o /home/qianj/ffwork/perf/host/menu-fps-test -pthread -lm
for bg in 556677 ffffff 000000; do
    mkdir -p $P/host-shots/look/$bg
    BANANADS_MENU_FONT=$F MENU_FPS_DUMP=$P/host-shots/look/$bg MENU_FPS_BG=$bg /home/qianj/ffwork/perf/host/menu-fps-test > $P/host-shots/look/$bg.txt
    grep -E "FAIL|all passed|FAILED" $P/host-shots/look/$bg.txt | tr '\n' ' '; echo " ($bg)"
done
echo MENU_FPS_LOOK_DONE
