#!/bin/bash
# perf/gpubench-run.sh : gpubench on the handheld at each GPU clock its devfreq gives: powersave (200 MHz), performance
# with the limit at 400, 600 and 800 MHz, and simple_ondemand as the system has it under load; the governor and the
# limit put back at the end; the SoC's temperature before and after each pass. The GPU alone: no display, no game.
#   bash gpubench-run.sh          (after gpubench-build.sh)
cd /e/bananaos/.ref/perf
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
SCP="scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes"
K=/data/bananads/prof
$SCP push/gpubench root@192.168.5.12:$K/bin/gpubench
cat > scratch-gpubench.sh <<'EOS'
#!/bin/sh
D=/sys/class/devfreq/fde60000.gpu
B=/data/bananads/prof/bin/gpubench
gov=$(cat $D/governor); max=$(cat $D/max_freq)
temp() { for z in /sys/class/thermal/thermal_zone*; do cat $z/temp 2>/dev/null; done | sort -n | tail -1; }
tenths() { echo $(($1/1000)).$(($1%1000/100)); }
run() {   # run <label> <frames> <mode> <arg>
    t0=$(temp); out=$($B $2 $3 $4 2>&1); t1=$(temp)
    echo "--- $1: $(echo "$out" | tail -n +3 | tr '\n' ';' | cut -c1-420)  [SoC $(tenths $t0) -> $(tenths $t1) C]"
}
chmod 755 $B
$B 2 fill 1 | head -3
echo "powersave: $(cat $D/cur_freq)"
run "powersave, fill 1x" 120 fill 1
run "powersave, fill 2x" 120 fill 2
run "powersave, readback 2x" 120 readback 2
echo performance > $D/governor
for f in 400000000 600000000 800000000; do
    echo $f > $D/max_freq 2>&1; sleep 1
    echo "performance, max $f: now $(cat $D/cur_freq)"
    run "max $f, fill 1x" 120 fill 1
    run "max $f, fill 2x" 120 fill 2
    run "max $f, fill 4x" 120 fill 4
    run "max $f, quads 1 layer (768 of 32x32)" 120 quads 1
    run "max $f, quads 4 layers" 120 quads 4
    run "max $f, readback 2x" 120 readback 2
    run "max $f, readback 4x" 120 readback 4
done
echo simple_ondemand > $D/governor; echo $max > $D/max_freq; sleep 1
run "simple_ondemand, fill 2x" 120 fill 2
echo "simple_ondemand after: $(cat $D/cur_freq)"
echo $gov > $D/governor; echo $max > $D/max_freq
echo "restored: governor $(cat $D/governor), max $(cat $D/max_freq), now $(cat $D/cur_freq)"
echo GPUBENCH_DONE
EOS
$SCP scratch-gpubench.sh root@192.168.5.12:$K/scratch/gpubench.sh
rm -f scratch-gpubench.sh
$S "sh $K/scratch/gpubench.sh"
