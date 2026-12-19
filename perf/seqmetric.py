#!/usr/bin/env python
# perf/seqmetric.py <run> [<run> ...]: the frames of a sequence capture (seqcap.sh) one line each: the time it was
# shown, and whether it looks drawn at the DS's resolution (a captured picture shown again: 4x4 blocks; a low score) or
# rendered at 4x (3D: smooth edges; a high score): the mean difference, over 0-255, between the picture and itself
# reduced to 256x192 and repeated back 4x. A contact sheet of the frames beside them: <run>/sheet.png
import os, re, sys
from PIL import Image, ImageDraw
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs')
for run in sys.argv[1:]:
    d = os.path.join(R, run, 'seq')
    fs = sorted([f for f in os.listdir(d) if re.match(r'f\.\d+$', f)], key=lambda f: int(f.split('.')[1]))
    log = open(os.path.join(R, run, 'logs', run + '.log'), errors='replace').read()
    times = [float(x) for x in re.findall(r'\[kms\] frame_dump: \S+ at ([\d.]+) ms', log)]
    w, h = 341, 256
    cols = 6
    rows = (len(fs) + cols - 1) // cols
    out = Image.new('RGB', (cols * w, rows * (h + 14)), (30, 30, 30))
    dr = ImageDraw.Draw(out)
    scores = []
    for k, f in enumerate(fs):
        b = open(os.path.join(d, f), 'rb').read()
        im = Image.frombytes('RGB', (1024, 768), b[:1024 * 768 * 4], 'raw', 'BGRX')
        small = im.resize((256, 192), Image.BOX)
        back = small.resize((1024, 768), Image.NEAREST)
        a, p = im.tobytes(), back.tobytes()
        score = sum(abs(a[i] - p[i]) for i in range(0, len(a), 7 * 3)) / (len(a) // (7 * 3)) if len(a) == len(p) else -1
        t = times[k] / 1000.0 if k < len(times) else 0.0
        scores.append(score)
        print('%-26s %s at %6.2f s: 4x-ness %5.1f' % (run, f, t, score))
        x, y = (k % cols) * w, (k // cols) * (h + 14)
        out.paste(im.resize((w, h), Image.BILINEAR), (x, y + 14))
        dr.text((x + 4, y + 1), '%s %.1fs %5.1f' % (f, t, score), fill=(255, 255, 0))
    out.save(os.path.join(R, run, 'sheet.png'))
    lo = sum(1 for s in scores if s < 1.5)
    print('%-26s %d frames: %d look native (score < 1.5), %d look 4x' % (run, len(scores), lo, len(scores) - lo))
