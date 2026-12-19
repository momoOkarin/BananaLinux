# perf/patch-scripts.py: seqcap.sh passes EXTRA settings through; mk-perf-branch.sh's README lists the capture round's tools
import io
def patch(p, pairs):
    s = io.open(p, encoding='utf-8', newline='').read()
    for a, b in pairs:
        if s.count(a) != 1:
            raise SystemExit('%s: found %d times: %r' % (p, s.count(a), a[:70]))
        s = s.replace(a, b)
    io.open(p, 'w', encoding='utf-8', newline='\n').write(s)
patch('seqcap.sh', [
    ('kms.frame_dump_every=$EVERY \\n', 'kms.frame_dump_every=$EVERY ${EXTRA:-} \\n'),
    ('#   env BIN=seqd GAME=zeldaph AT=22000 N=60 EVERY=1 TMAX=600 bash seqcap.sh',
     '#   env BIN=seqd GAME=zeldaph AT=22000 N=60 EVERY=1 TMAX=600 EXTRA="render.cap_log=on" bash seqcap.sh'),
    ('r="seq-$GAME-$AT-$N-$EVERY"', 'r="seq-$GAME-$AT-$N-$EVERY"\nmkdir -p runs/$r/logs'),
])
patch('mk-perf-branch.sh', [
    ('''- `mk-bds-patches.sh`, `mk-melonds-patches.sh`, `install-patches.sh`: the Buildroot patch sets, checked to apply.''',
     '''- The display-capture round (2026-12-20; patches 0034-0037): `notes/capture.md` (the analysis, in Chinese),
  `notes/capture-section.md` (PERF.md's section), `notes/gamma.md` with `notes/gamma-drastic.md` and `notes/gamma-gpu.md`
  (how GammaOS's DS emulators and DraStic organise their work, and the GPU for the 3D measured on the handheld),
  `notes/STATUS.md` (where things stand). `qemu-cap-all.sh`/`-more.sh`/`-pics.sh`/`-check.sh` (a build against the
  release binary in the capture games under qemu-user), `queue14*.sh` (profiles), `queue15.sh` (the capture games on
  the handheld, with the self-check), `queue16.sh`/`queue16b.sh`/`queue17.sh` and `ftsum.py` (the 3D render settings,
  runs compared over the same emulated frames), `seqcap.sh`/`seqmetric.py` (the panel's frames one by one, and whether
  each looks drawn at 4x), `final-build.sh`/`final-device.sh` (a final build's checks), `build-push.sh` (a debug build),
  `gpubench.c`/`gpubench-build.sh`/`gpubench-run.sh` (the GPU's cost of a DS 3D frame at 4x and its readback),
  `gh-api.py` (GitHub's API through the proxy), `package-0806.sh`/`package-run6.sh` (the 0.8.0.6 package),
  `tidy-20261220.sh`/`wsl-tidy.sh`/`kit-tidy.sh` (what the tidy-up removed).
- `mk-bds-patches.sh`, `mk-melonds-patches.sh`, `install-patches.sh`: the Buildroot patch sets, checked to apply.'''),
    ('''# BananaDS's fast-forward at 4x: the round's tooling and reports (2026-12-19)''',
     '''# BananaDS's fast-forward at 4x and its display-capture games: the rounds' tooling and reports (2026-12-19/20)'''),
    ('''git -c user.name=qianjinqiu -c user.email=37774042+qianjinqiu@users.noreply.github.com commit -q -m "perf: the fast-forward round's tooling and reports (2026-12-19)''',
     '''git -c user.name=qianjinqiu -c user.email=37774042+qianjinqiu@users.noreply.github.com commit -q -m "perf: the fast-forward round's and the display-capture round's tooling and reports (2026-12-19/20)'''),
])
print('patched')
