#!/bin/bash
# perf/push-all.sh : what is not on GitHub yet, to the owner's fork (https://github.com/qianjinqiu/BananaLinux): the
# firmware repository's branch ff-sound (the BananaDS Buildroot patches 0018+ with the docs), and the rounds' tooling
# and reports, rebuilt as perf/ff-round by mk-perf-branch.sh (forced with a lease on the branch's old commit).
# Needs the token in the environment, for this command only:
#   GH_USER=qianjinqiu GH_TOKEN=<a token with the repo scope> bash push-all.sh
# (GIT_ASKPASS=perf/gh-askpass.bat hands it to git; it is written to no file). The SuperDrastic worktree (.ref/bds-perf,
# the commits behind the patches) has no fork of its own: its branches are on the PC only.
set -eu
R=/e/bananaos/.ref
FORK=https://github.com/qianjinqiu/BananaLinux.git
: "${GH_USER:?set GH_USER}" "${GH_TOKEN:?set GH_TOKEN in the environment}"
export GIT_ASKPASS='E:\bananaos\.ref\perf\gh-askpass.bat' GH_USER GH_TOKEN
G() { git -c http.proxy=http://127.0.0.1:10808 -c credential.helper= "$@"; }
cd /e/bananaos
echo "--- ff-sound: $(git rev-parse --short ff-sound)"
G push "$FORK" ff-sound:ff-sound
OLD=$(git -C $R/bananaos-perf rev-parse perf/ff-round 2>/dev/null || true)
bash $R/perf/mk-perf-branch.sh | tail -3
NEW=$(git -C $R/bananaos-perf rev-parse HEAD)
echo "--- perf/ff-round: ${OLD:0:8} -> ${NEW:0:8}"
if [ -n "$OLD" ] && [ "$OLD" != "$NEW" ]; then G push --force-with-lease=perf/ff-round:$OLD "$FORK" perf/ff-round:perf/ff-round
else G push "$FORK" perf/ff-round:perf/ff-round; fi
echo PUSH_ALL_DONE
