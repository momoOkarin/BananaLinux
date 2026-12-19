#!/bin/bash
# (run inside WSL) perf/buildlog-err.sh <name>: the errors of a build's log
grep -n -E "error|Error" /home/qianj/ffwork/perf/logs/$1.build.log | head -12 | cut -c1-300
