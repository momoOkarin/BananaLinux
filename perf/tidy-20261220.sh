#!/bin/bash
# perf/tidy-20261220.sh — the workspace slimmed on 2026-12-20, at the owner's request ("整理工程，瘦身工程"). Everything
# removed here is regenerable or superseded, and every path is written out (no rm -rf on a path built from a variable):
#  - perf/runs/seq-*/seq: the raw frames of the Zelda frame captures (f.N, 3 MB each) and their PNG copies; the contact
#    sheets, the metrics (notes/perf/checks/zelda-demo-frames-20261220.txt) and four pictures stay
#  - perf/runs: the sound taps of intermediate builds (the baseline's and the final build's stay: validate.sh compares
#    against them) and the raw panel dumps (their PNGs stay)
#  - perf/push: the binaries of intermediate builds (baseline = 0.8.0.4's, fps3 = 0.8.0.5's, final = 0.8.0.6's stay)
#  - perf: the one-off scripts (their changes are in the sources)
#  - .ref/gamma: the two clones that served (their documents copied to notes/perf/gamma-ref first); the decompiled
#    DraStic source stays (gamma-drastic.md cites its lines)
#  - .ref/zjz/base: the upstream release archives of an earlier survey (its findings are in the notes)
#  - .ref/roms/regress: the four test ROMs no current measurement uses (pick-roms.py extracts them again from
#    E:\Download\NDS); the six of the regression, the owner's Pokémon White copy, saves and states stay
# Run once, in Git Bash. Reports the size before and after.
set -u
R=/e/bananaos/.ref
P=$R/perf
before=$(du -sh $R | cut -f1)

echo "--- frame captures"
find /e/bananaos/.ref/perf/runs/seq-zeldaph-22000-60-1/seq -type f -name 'f.*' -delete
find /e/bananaos/.ref/perf/runs/seq-zeldaph-22000-60-1 -maxdepth 1 -type f -name 'p*.png' -delete
find /e/bananaos/.ref/perf/runs/seq-zeldaph-26000-60-8/seq -type f -name 'f.*' -delete
find /e/bananaos/.ref/perf/runs/seq-zeldaph-34000-60-8/seq -type f -name 'f.*' -delete
find /e/bananaos/.ref/perf/runs/seq-zeldaph-42000-60-8/seq -type f -name 'f.*' -delete
find /e/bananaos/.ref/perf/runs/seq-zeldaph-27000-80-3/seq -type f -name 'f.*' -delete

echo "--- sound taps and panel dumps of intermediate builds"
find /e/bananaos/.ref/perf/runs -type f -name 'tap.raw' ! -path '*/valff-base/*' ! -path '*/valff-final/*' -delete
find /e/bananaos/.ref/perf/runs -type f -name '*.xrgb' -delete

echo "--- superseded binaries"
rm -f /e/bananaos/.ref/perf/push/cap1 /e/bananaos/.ref/perf/push/cap2 /e/bananaos/.ref/perf/push/cap3 /e/bananaos/.ref/perf/push/cap4
rm -f /e/bananaos/.ref/perf/push/seqd /e/bananaos/.ref/perf/push/micro /e/bananaos/.ref/perf/push/jitfix /e/bananaos/.ref/perf/push/base-pgo
rm -f /e/bananaos/.ref/perf/push/dcache /e/bananaos/.ref/perf/push/cpushader /e/bananaos/.ref/perf/push/core
rm -f /e/bananaos/.ref/perf/push/int1 /e/bananaos/.ref/perf/push/int2 /e/bananaos/.ref/perf/push/int3 /e/bananaos/.ref/perf/push/int4
rm -f /e/bananaos/.ref/perf/push/int5 /e/bananaos/.ref/perf/push/int6 /e/bananaos/.ref/perf/push/int7 /e/bananaos/.ref/perf/push/int8
rm -f /e/bananaos/.ref/perf/push/int9 /e/bananaos/.ref/perf/push/int10 /e/bananaos/.ref/perf/push/int11 /e/bananaos/.ref/perf/push/int12
rm -f /e/bananaos/.ref/perf/push/int13 /e/bananaos/.ref/perf/push/int14 /e/bananaos/.ref/perf/push/int15
rm -f /e/bananaos/.ref/perf/push/idle2 /e/bananaos/.ref/perf/push/idle3 /e/bananaos/.ref/perf/push/idle4 /e/bananaos/.ref/perf/push/idle5
rm -f /e/bananaos/.ref/perf/push/fps1 /e/bananaos/.ref/perf/push/fps2
ls /e/bananaos/.ref/perf/push | tr '\n' ' '; echo

echo "--- one-off scripts"
rm -f /e/bananaos/.ref/perf/fix-gpubench.py /e/bananaos/.ref/perf/fix-fpstest.py /e/bananaos/.ref/perf/fix-docs.py /e/bananaos/.ref/perf/split-commit.py
rm -f /e/bananaos/.ref/perf/split/a.patch /e/bananaos/.ref/perf/split/b.patch
rmdir /e/bananaos/.ref/perf/split 2>/dev/null

echo "--- the GammaOS material"
G=/e/bananaos/.ref/notes/perf/gamma-ref
mkdir -p $G
cp /e/bananaos/.ref/gamma/drastic-android-mod/docs/NATIVE_BINARY_FINDINGS.md $G/drastic-android-mod-NATIVE_BINARY_FINDINGS.md
cp /e/bananaos/.ref/gamma/drastic-android-mod/docs/ANTI_TAMPER_ANALYSIS.md $G/drastic-android-mod-ANTI_TAMPER_ANALYSIS.md
cp /e/bananaos/.ref/gamma/drastic-android-mod/native/summary.txt $G/drastic-android-mod-native-summary.txt
cp /e/bananaos/.ref/gamma/readme/drastic-android-mod_main_README.md $G/README-drastic-android-mod.md
cp /e/bananaos/.ref/gamma/readme/drastic_main_README.md $G/README-lualiliu-drastic.md
cp /e/bananaos/.ref/gamma/readme/melonDS-android_master_README.md $G/README-TheGammaSqueeze-melonDS-android.md
ls $G | tr '\n' ' '; echo
rm -rf /e/bananaos/.ref/gamma/drastic-android-mod
rm -rf /e/bananaos/.ref/gamma/melonDS-android
rm -rf /e/bananaos/.ref/gamma/readme

echo "--- upstream release archives of the earlier survey"
rm -rf /e/bananaos/.ref/zjz/base

echo "--- test ROMs no current measurement uses"
rm -f /e/bananaos/.ref/roms/regress/dq9.nds /e/bananaos/.ref/roms/regress/kirby.nds /e/bananaos/.ref/roms/regress/ouendan.nds /e/bananaos/.ref/roms/regress/sonicrush.nds

after=$(du -sh $R | cut -f1)
echo "--- .ref: $before before, $after after"
du -sh $R/* 2>/dev/null | sort -rh | head -12
echo TIDY_DONE
