#!/usr/bin/env python
# perf/perf-doc.py: BananaDS's docs/PERF.md gets its last two sections again from the round's notes (.ref/notes/perf/):
# the fast-forward section from perf-section.md ("## Fast-forward at 4x: ...") and the display-capture section from
# capture-section.md ("## Games that capture the display ..."). A section runs from its heading to the next section's
# heading (the last one to the end of the file). The notes are where they are edited; a change there is copied here and
# committed (a Buildroot patch by mk-bds-patches.sh).   python perf-doc.py [--check]
import io, sys

R = 'E:/bananaos/.ref/'
DOC = R + 'bds-perf/bananads/docs/PERF.md'
SECTIONS = [
    ('notes/perf/perf-section.md', '## Fast-forward at 4x: the emulator'),
    ('notes/perf/capture-section.md', '## Games that capture the display'),
]


def read(path):
    return io.open(path, encoding='utf-8', newline='').read().replace('\r\n', '\n')


text = read(DOC)
for i, (notes, heading) in enumerate(SECTIONS):
    section = read(R + notes).strip('\n') + '\n'
    if heading not in text:   # (a new section: the end of the file)
        assert i == len(SECTIONS) - 1, 'the section before it is missing'
        text = text.rstrip('\n') + '\n\n' + section
        continue
    j = text.index(heading)
    assert j == 0 or text[j - 1] == '\n', 'the heading does not start a line'
    assert text.count(heading) == 1, 'the heading is not unique'
    # what the section replaces is followed by: the next known section's heading, or the end of the file
    end = len(text)
    for k in range(i + 1, len(SECTIONS)):
        p = text.find('\n' + SECTIONS[k][1], j)
        if p >= 0:
            end = min(end, p + 1)
    before = text[:j].rstrip('\n') + '\n\n' if j > 0 else ''   # (a blank line before a heading, as before)
    text = before + section + ('\n' if end < len(text) else '') + text[end:]
if '--check' in sys.argv:
    print('the same' if read(DOC) == text else 'DIFFERS: PERF.md is not what the notes give')
else:
    io.open(DOC, 'w', encoding='utf-8', newline='\n').write(text)
    print('PERF.md: %d sections written (%d bytes)' % (len(SECTIONS), len(text)))
