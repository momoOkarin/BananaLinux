#!/bin/bash
set -e
W=/home/qianj/ffwork
Z=/mnt/e/bananaos/.ref/BananaLinux-zjz
VER=0.8.0.6
BASE=$W/base/banana-rgds-plus-0.8.0.update
DIR=banana-rgds-plus-$VER.update
OUT=$W/out
R=$W/rootfs
TCD=/home/qianj/bootlin/aarch64--glibc--stable-2025.08-1/bin
TC=$TCD/aarch64-buildroot-linux-gnu-
PBIN=$W/perf/final/bananads
UBIN=$W/ui/banana-ui
test -x $PBIN
test -x $UBIN
echo '--- source/binaries ---'
ls -la $PBIN $UBIN
cmp -s $PBIN $W/bds-a64-verify/bananads && echo "WARN pgo binary identical to non-pgo" || echo "pgo binary differs from non-pgo (expected)"
echo '--- strip binaries ---'
${TC}strip $PBIN $UBIN
ls -la $PBIN $UBIN
file $PBIN $UBIN | cut -c1-160
echo '--- clean rootfs from base ---'
sudo rm -rf $R
sudo unsquashfs -q -d $R $BASE/rootfs.squashfs
echo -n 'base rootfs version: '; cat $R/etc/banana/version; echo
echo '--- deps/versions ---'
for B in $PBIN $UBIN; do
  echo "=== $B ==="
  ${TC}readelf -d $B | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | tr '\n' ' '; echo
  ${TC}readelf -V $B 2>/dev/null | grep -oE 'Name: (GLIBC|GLIBCXX)_[0-9.]+' | awk '{print $2}' | sort -Vu | tail -3
  for l in $(${TC}readelf -d $B | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'); do
    if [ ! -e "$R/lib/$l" ] && [ ! -e "$R/usr/lib/$l" ]; then echo "MISSING $l"; exit 1; fi
  done
done
echo '--- strings ---'
for s in 'ff_sound' 'kms.ff_draw' 'cpugov.cap_4x_khz' 'jit.flagstub' 'alsa_ff_rate' 'kms.ff_render' 'kms.autoskip' 'render.2d_skip_a' 'gengis_trimtrl' 'kms.frame_dump' 'kms] counter:' 'render.cap_native' 'render.cap_verify' 'render.gengis_ff_help' 'headless.vram_hash' 'emu %d.%d'; do printf '%s: ' "$s"; strings $PBIN | grep -c -F "$s" || true; done
echo '--- install ---'
sudo install -m 0755 $PBIN $R/usr/bin/bananads
sudo install -m 0755 $UBIN $R/usr/bin/banana-ui
sudo install -m 0644 $Z/ui/assets/lang/zh-cn.tsv $R/usr/share/banana/lang/zh-cn.tsv
sudo install -m 0644 $Z/ui/assets/lang/zh-hant.tsv $R/usr/share/banana/lang/zh-hant.tsv
printf '%s\n' $VER | sudo tee $R/etc/banana/version >/dev/null
sudo chmod 0644 $R/etc/banana/version
echo '--- repack ---'
rm -rf $OUT && mkdir -p $OUT/$DIR
sudo mksquashfs $R $OUT/$DIR/rootfs.squashfs -comp zstd -b 131072 -noappend -quiet
sudo chown qianj:qianj $OUT/$DIR/rootfs.squashfs
cp -a $BASE/Image $BASE/boot-confirm $BASE/rk3568-anbernic-rg-ds-plus.dtb $BASE/board $OUT/$DIR/
printf '%s\n' $VER > $OUT/$DIR/VERSION
( cd $OUT/$DIR && sha256sum Image *.dtb rootfs.squashfs boot-confirm > sha256sums )
tar -cf $OUT/banana-rgds-plus-$VER.update.tar -C $OUT $DIR
( cd $OUT && sha256sum banana-rgds-plus-$VER.update.tar > SHA256SUMS-rgds-plus.txt )
echo '--- verify ---'
rm -rf $W/verify && mkdir -p $W/verify
tar -xf $OUT/banana-rgds-plus-$VER.update.tar -C $W/verify
( cd $W/verify/$DIR && sha256sum -c sha256sums )
S=$OUT/$DIR
echo -n 'version: '; unsquashfs -cat $S/rootfs.squashfs etc/banana/version
echo -n 'board: '; unsquashfs -cat $S/rootfs.squashfs etc/banana/board
echo -n 'zh-cn entry: '; unsquashfs -cat $S/rootfs.squashfs usr/share/banana/lang/zh-cn.tsv | grep 'at its own pitch' || true
echo '-- hashes squashfs vs built --'
unsquashfs -cat $S/rootfs.squashfs usr/bin/bananads | sha256sum; sha256sum $PBIN
unsquashfs -cat $S/rootfs.squashfs usr/bin/banana-ui | sha256sum; sha256sum $UBIN
echo -n 'CN extras: '; unsquashfs -ll $S/rootfs.squashfs 2>/dev/null | grep -cE 'net-boost|filemanager|boxart-zh.tsv|ime.dict' || true
echo '--- deliverables ---'
printf '0.8.0.5' > $Z/VERSION
D=/mnt/e/bananaos/output/zjz-cn-$VER
rm -rf $D && mkdir -p $D
cp $OUT/banana-rgds-plus-$VER.update.tar $OUT/SHA256SUMS-rgds-plus.txt $D/
cd $Z && git add -A && git diff --cached v0.8.0-bananaosCN > $D/zjz-cn-$VER-source.patch
cp /mnt/e/bananaos/.ref/perf/notes-0806.txt $D/PGO-build-notes.txt
ls -la $D
cat $D/SHA256SUMS-rgds-plus.txt
sha256sum $D/banana-rgds-plus-$VER.update.tar
echo '=== PACKAGE_0806_DONE ==='
