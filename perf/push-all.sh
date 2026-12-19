#!/bin/bash
# perf/push-all.sh : what changed, to the GitHub account git's credential helper has stored (momoOkarin, 2026-12-20): the
# firmware repository's branch ff-sound and this round's tooling and reports (perf/ff-round, rebuilt by mk-perf-branch.sh),
# and the BananaDS source's branches (the SuperDrastic worktree). Through the local proxy, with the stored credential.
set -eu
R=/e/bananaos/.ref
G() { git -c http.proxy=http://127.0.0.1:10808 "$@"; }
cd /e/bananaos
echo "--- ff-sound: $(git rev-parse --short ff-sound)"
G push fork ff-sound:ff-sound
OLD=$(git rev-parse perf/ff-round 2>/dev/null || true)
bash $R/perf/mk-perf-branch.sh > /dev/null
G -C $R/bananaos-perf push ${OLD:+--force-with-lease=perf/ff-round:$OLD} fork perf/ff-round:perf/ff-round
echo "--- perf/ff-round: $(git rev-parse --short perf/ff-round)"
echo "--- SuperDrastic's branches"
G -C $R/SuperDrastic push fork --all
echo PUSH_ALL_DONE
