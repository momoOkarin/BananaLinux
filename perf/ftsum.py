#!/usr/bin/env python
# perf/ftsum.py <game> <mode> [first-block]: queue16b's runs side by side, block by block. A block is 120 emulated
# frames (kms.frame_times=120), the same game content in every run of a game from boot; its emulated frames a second
# is 120 over the wall time of its frames (the four parts of each frame-times line summed, drawn and undrawn frames
# counted apart). Per setting and pass: every block's rate from `first-block` on, the mean over the blocks every run
# of the game has, and that mean beside the default's for each pass
#   python ftsum.py zeldaph ff 4
import os, re, sys

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs')
game, mode = sys.argv[1], sys.argv[2]
first = int(sys.argv[3]) if len(sys.argv) > 3 else 4
SET = ['def', 'wake3', 'help0', 'both']
pat = re.compile(r'\[kms\] frame times \((drawn|undrawn) frames, (\d+)\): before run_frame ([\d.]+) \(max [\d.]+\), '
                 r'run_frame ([\d.]+) \(max [\d.]+\), after ([\d.]+) \(max [\d.]+\), the pacer ([\d.]+) \(max [\d.]+\) ms')


def blocks(run):
    out, cur = [], None
    with open(os.path.join(R, run, 'logs', run + '.log'), errors='replace') as f:
        for line in f:
            m = pat.search(line)
            if not m:
                continue
            if m.group(1) == 'drawn':
                cur = [0.0, 0]
                out.append(cur)
            if cur is None:       # (a block with no drawn frame has its undrawn line alone)
                cur = [0.0, 0]
                out.append(cur)
            cur[0] += int(m.group(2)) * sum(float(m.group(i)) for i in range(3, 7))
            cur[1] += int(m.group(2))
            if m.group(1) == 'undrawn': cur = None   # (the block is complete: the next line is another block's)
    return [120.0 / b[0] * 1000.0 if b[0] > 0 else 0.0 for b in out]


have = {}
for p in (1, 2, 3):
    for s in SET:
        run = 'p16b-%s-%s-%s-p%d' % (game, mode, s, p)
        if os.path.isfile(os.path.join(R, run, 'logs', run + '.log')):   # (a run still going has no log yet)
            b = blocks(run)
            if b:
                have[(s, p)] = b
if not have:
    print('no runs of %s %s' % (game, mode))
    sys.exit(1)
last = min(len(b) for b in have.values())
print('%s, %s: emulated frames a second per block of 120 (blocks %d-%d are in every run)' % (game, mode, first, last - 1))
for (s, p), b in sorted(have.items(), key=lambda kv: (kv[0][1], SET.index(kv[0][0]))):
    part = b[first:last]
    print('%-6s pass %d  n=%2d  mean %5.1f  min %5.1f  | %s' % (s, p, len(part), sum(part) / len(part), min(part),
                                                             ' '.join('%.0f' % x for x in part)))
passes = sorted({p for _, p in have})
for p in passes:
    means = {s: sum(have[(s, p)][first:last]) / (last - first) for s in SET if (s, p) in have}
    if 'def' in means:
        print('pass %d: ' % p + '  '.join('%s %5.1f (%+.0f%%)' % (s, means[s], (means[s] / means['def'] - 1) * 100) for s in SET if s in means))
allm = {s: [sum(have[(s, p)][first:last]) / (last - first) for p in passes if (s, p) in have] for s in SET}
for s in SET:
    if allm.get(s):
        v = allm[s]
        d = allm.get('def')
        rel = ' (%+.1f%% of the default)' % ((sum(v) / len(v)) / (sum(d) / len(d)) - 1) * 100 if d else ''
        print('%-6s over %d passes: %s, mean %.1f%s' % (s, len(v), ' '.join('%.1f' % x for x in v), sum(v) / len(v), rel))
