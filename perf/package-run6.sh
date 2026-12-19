#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/package-run6.sh) — the 0.8.0.6 update package with the final
# build of the capture round (perf/push/final): package-run.sh with the 0.8.0.6 package script, notes and output folder
export BIN=final PK=package-0806.sh V=0.8.0.6
bash /mnt/e/bananaos/.ref/perf/package-run.sh
